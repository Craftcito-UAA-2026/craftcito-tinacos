"""Desalineación de promociones entre zonas: detección, corrección y casos que no se adivinan."""
import os
import uuid
from datetime import datetime, timedelta, timezone
from decimal import Decimal

import psycopg
import pytest

from app import alineacion_promociones as al
from app.alineacion_promociones import Diferencia, Version, comparar

T = datetime(2026, 12, 2, tzinfo=timezone.utc)
VIEJA, NUEVA, OTRA = Version(T, ("10",)), Version(T + timedelta(seconds=1), ("20",)), Version(T, ("30",))


@pytest.mark.parametrize("zonas, esperado", [
    ({"norte": {"p": VIEJA}, "centro": {"p": VIEJA}, "sur": {"p": VIEJA}}, []),
    # Mismo contenido con otra fecha no es una diferencia.
    ({"norte": {"p": VIEJA}, "centro": {"p": Version(T + timedelta(days=1), ("10",))}}, []),
    ({"norte": {"p": NUEVA}, "centro": {"p": NUEVA}, "sur": {"p": VIEJA}}, [Diferencia("p", "norte", ("sur",))]),
    ({"norte": {"p": VIEJA}, "centro": {"p": NUEVA}, "sur": {}}, [Diferencia("p", "centro", ("norte", "sur"))]),
    ({"norte": {"p": VIEJA}, "centro": {"p": OTRA}}, [Diferencia("p", None, ("norte", "centro"))]),
])
def test_comparar(zonas, esperado):
    assert comparar(zonas) == esperado


def test_vigilante_anota_solo_los_cambios_de_estado(monkeypatch):
    eventos = []
    monkeypatch.setattr(al, "registrar", lambda evento, **d: eventos.append(evento))
    r = {"corregidas": [], "pendientes": [], "sin_respuesta": ["sur"]}
    monkeypatch.setattr(al, "revisar", lambda aplicar: r)
    v = al.Vigilante(60)
    v.paso()
    v.paso()
    assert eventos == ["promociones_desalineadas"]
    r["sin_respuesta"], r["corregidas"] = [], [{"codigo": "p", "zona": "sur", "fuente": "norte"}]
    v.paso()
    assert eventos[-1] == "promociones_reconciliadas" and len(eventos) == 2

    def falla(aplicar):
        raise ValueError("x")
    monkeypatch.setattr(al, "revisar", falla)
    v.paso()   # no propaga la excepción
    assert eventos[-1] == "promociones_revision_fallida"


@pytest.mark.parametrize("valor, activo", [("", False), ("0", False), ("x", False), ("60", True)])
def test_vigilante_segun_entorno(monkeypatch, valor, activo):
    monkeypatch.setenv("PROMOCIONES_REVISION_SEG", valor)
    assert (al.vigilante_del_entorno() is not None) is activo


# ------------------------------------------------------------------ con los tres PostgreSQL
con_bd = pytest.mark.skipif(os.getenv("CRAFTCITO_TEST_DB") != "1", reason="Requiere compose.test.yaml")


@pytest.fixture
def promo():
    from app import promociones
    from app.seed import seed
    from scripts.migrate_roles import migrate

    migrate()
    seed()
    al.revisar(aplicar=True)
    codigo = f"alinea-{uuid.uuid4().hex[:8]}"
    datos = (codigo, "Prueba de alineación", Decimal("10"), T, T + timedelta(days=30))
    promociones.guardar(*datos, True, "Tinacos", None, crear=True)
    yield codigo, datos
    al.revisar(aplicar=True)
    promociones.guardar(*datos, False, "Tinacos", None, crear=False)


def _pct(codigo):
    from app.config import ZONES
    from app.db import connect

    res = {}
    for zona in ZONES:
        with connect(zona) as conn, conn.cursor() as cur:
            cur.execute("SELECT porcentaje, actualizado_en FROM promociones WHERE codigo=%s", (codigo,))
            fila = cur.fetchone()
            res[zona] = (int(fila["porcentaje"]), fila["actualizado_en"]) if fila else None
    return res


def _caer(monkeypatch, *zonas):
    """Simula que esas zonas se pierden justo al confirmar."""
    from app import promociones

    def confirmar(zona, conn):
        if zona in zonas:
            conn.close()
            raise psycopg.OperationalError("conexión perdida")
        conn.commit()
    monkeypatch.setattr(promociones, "_confirmar", confirmar)


@con_bd
def test_guardado_parcial_se_detecta_y_se_corrige(promo, monkeypatch):
    from app import promociones

    codigo, (_, nombre, _, inicio, fin) = promo
    assert len({v[1] for v in _pct(codigo).values()}) == 1   # misma versión en las tres zonas
    _caer(monkeypatch, "sur")
    with pytest.raises(promociones.PromocionParcialError, match="sur"):
        promociones.guardar(codigo, nombre, Decimal("20"), inicio, fin, True, "Tinacos", None, crear=False)
    assert {z: v[0] for z, v in _pct(codigo).items()} == {"norte": 20, "centro": 20, "sur": 10}
    revision = al.revisar(aplicar=False)
    assert revision["alineadas"] is False
    assert {"codigo": codigo, "fuente": "norte", "atrasadas": ["sur"]} in revision["diferencias"]
    assert _pct(codigo)["sur"][0] == 10   # revisar no escribe
    assert {"codigo": codigo, "zona": "sur", "fuente": "norte"} in al.revisar(aplicar=True)["corregidas"]
    assert len(set(_pct(codigo).values())) == 1 and _pct(codigo)["sur"][0] == 20
    assert al.revisar(aplicar=True)["corregidas"] == []   # idempotente


@con_bd
def test_si_ninguna_zona_confirma_no_cambia_nada(promo, monkeypatch):
    from app import promociones

    codigo, (_, nombre, _, inicio, fin) = promo
    antes = _pct(codigo)
    _caer(monkeypatch, "norte", "centro", "sur")
    with pytest.raises(promociones.PromocionError, match="ninguna zona cambió"):
        promociones.guardar(codigo, nombre, Decimal("20"), inicio, fin, True, "Tinacos", None, crear=False)
    assert _pct(codigo) == antes


@con_bd
def test_creacion_que_no_llego_a_una_zona_se_completa(promo, monkeypatch):
    from app import promociones

    _, (_, nombre, pct, inicio, fin) = promo
    codigo = f"alinea-{uuid.uuid4().hex[:8]}"
    _caer(monkeypatch, "norte")
    with pytest.raises(promociones.PromocionParcialError):
        promociones.guardar(codigo, nombre, pct, inicio, fin, False, "Tinacos", None, crear=True)
    assert _pct(codigo)["norte"] is None
    al.revisar(aplicar=True)
    assert len(set(_pct(codigo).values())) == 1 and _pct(codigo)["norte"] is not None


@con_bd
def test_edicion_manual_es_conflicto_y_el_panel_lo_resuelve(promo):
    from app import promociones
    from app.db import connect

    codigo, (_, nombre, _, inicio, fin) = promo
    with connect("centro") as conn, conn.cursor() as cur:
        cur.execute("UPDATE promociones SET porcentaje=55 WHERE codigo=%s", (codigo,))
    r = al.revisar(aplicar=True)
    assert r["alineadas"] is False and [p["codigo"] for p in r["pendientes"]] == [codigo]
    assert _pct(codigo)["norte"][0] == 10 and _pct(codigo)["centro"][0] == 55   # no se adivina
    promociones.guardar(codigo, nombre, Decimal("15"), inicio, fin, True, "Tinacos", None, crear=False)
    assert al.revisar(aplicar=False)["alineadas"] and len(set(_pct(codigo).values())) == 1


@con_bd
def test_zona_caida_no_impide_alinear_las_demas(promo, monkeypatch):
    from app.db import connect

    codigo, _ = promo
    with connect("centro") as conn, conn.cursor() as cur:
        cur.execute("UPDATE promociones SET porcentaje=5, actualizado_en=%s WHERE codigo=%s", (T, codigo))

    def conectar(zona):
        if zona == "sur":
            raise psycopg.OperationalError("sin red")
        return connect(zona)
    monkeypatch.setattr(al, "connect", conectar)
    r = al.revisar(aplicar=True)
    assert r["sin_respuesta"] == ["sur"] and r["alineadas"] is False
    assert _pct(codigo)["centro"][0] == 10


@con_bd
def test_api_admin_de_alineacion(promo, monkeypatch):
    from fastapi.testclient import TestClient

    from app import main
    from app.auth import current_user

    codigo, (_, nombre, _, inicio, fin) = promo
    bitacora = []
    monkeypatch.setattr(main, "registrar", lambda evento, **d: bitacora.append(evento))
    c = TestClient(main.app)
    usuario = {"id": 1, "rol": "cliente", "nombre": "x", "email": "x@example.org"}
    main.app.dependency_overrides[current_user] = lambda: usuario
    try:
        assert c.post("/v1/admin/promotions/reconciliar").status_code == 403
        usuario["rol"] = "admin"
        _caer(monkeypatch, "sur")
        # La zona vuelve enseguida: la API completa el guardado y responde con éxito.
        r = c.put(f"/v1/admin/promotions/{codigo}", json={
            "codigo": codigo, "nombre": nombre, "porcentaje": "25", "categoria": "Tinacos",
            "inicio": inicio.isoformat(), "fin": fin.isoformat()})
        assert r.status_code == 200, r.text
        assert len(set(_pct(codigo).values())) == 1 and _pct(codigo)["sur"][0] == 25
        assert bitacora == ["promocion_parcial", "promocion_modificada"]
        # Sigue caída: 503 con explicación y el panel la ve desalineada.
        monkeypatch.setattr(main.alineacion, "revisar", lambda aplicar, _r=al.revisar: _r(False))
        r = c.patch(f"/v1/admin/promotions/{codigo}", json={"activa": False})
        assert r.status_code == 503 and "sur" in r.json()["detail"]
        assert c.get("/v1/admin/promotions").json()["alineacion"]["alineadas"] is False
    finally:
        main.app.dependency_overrides.clear()


@con_bd
def test_comando_de_alineacion(promo, capsys):
    from scripts.promociones_alineacion import main

    from app.db import connect

    codigo, _ = promo
    assert main([]) == 0
    with connect("norte") as conn, conn.cursor() as cur:
        cur.execute("UPDATE promociones SET porcentaje=7, actualizado_en=%s WHERE codigo=%s", (T, codigo))
    assert main([]) == 1 and "SIN ALINEAR" in capsys.readouterr().out
    assert main(["--apply"]) == 0
    assert main([]) == 0
