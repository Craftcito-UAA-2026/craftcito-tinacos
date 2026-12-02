"""Promociones, cotización y confirmación segura contra los tres PostgreSQL efímeros.

    docker compose -f compose.test.yaml -p craftcito-test up -d --wait
    CRAFTCITO_TEST_DB=1 pytest tests/test_promociones_pedidos_integracion.py
"""
import os
import uuid
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta, timezone
from decimal import Decimal

import pytest

from tests.ayudas import comprar

pytestmark = pytest.mark.skipif(
    os.getenv("CRAFTCITO_TEST_DB") != "1",
    reason="Requiere el entorno PostgreSQL efímero de compose.test.yaml",
)

ZONAS = ("norte", "centro", "sur")
TABLAS = ("pedidos", "detalle_pedido", "movimientos_inventario", "entregas", "pagos_simulados",
          "eventos_outbox")


def _conteos(zona="centro"):
    from app.db import connect

    with connect(zona) as conn, conn.cursor() as cur:
        res = {}
        for tabla in TABLAS:
            cur.execute(f"SELECT COUNT(*) AS n FROM {tabla}")
            res[tabla] = cur.fetchone()["n"]
        cur.execute("SELECT COALESCE(SUM(existencias),0) AS n FROM inventario_sucursal")
        res["existencias"] = cur.fetchone()["n"]
        return res


def _id(sku, zona="centro"):
    from app.db import connect

    with connect(zona) as conn, conn.cursor() as cur:
        cur.execute("SELECT id FROM productos WHERE sku=%s", (sku,))
        return cur.fetchone()["id"]


def _stock(sku, zona="centro"):
    from app.db import connect

    with connect(zona) as conn, conn.cursor() as cur:
        cur.execute("""SELECT i.existencias FROM inventario_sucursal i JOIN productos p ON p.id=i.producto_id
                       JOIN sucursales s ON s.id=i.sucursal_id AND s.zona=%s WHERE p.sku=%s""", (zona, sku))
        return cur.fetchone()["existencias"]


def _poner_stock(sku, n, zona="centro"):
    from app.db import connect

    with connect(zona) as conn, conn.cursor() as cur:
        cur.execute("""UPDATE inventario_sucursal i SET existencias=%s FROM productos p, sucursales s
                       WHERE p.id=i.producto_id AND s.id=i.sucursal_id AND s.zona=%s AND p.sku=%s""",
                    (n, zona, sku))


@pytest.fixture(scope="module")
def entorno():
    from fastapi.testclient import TestClient

    from app.auth import hash_password, issue_token
    from app.db import connect
    from app.main import app
    from app.seed import seed
    from scripts.catalogo_demo import cargar_zona
    from scripts.migrate_roles import migrate

    migrate()
    seed()
    for zona in ZONAS:
        cargar_zona(zona, aplicar=True)
    migrate()   # la promoción inicial necesita la categoría "Bombas de agua"
    for sku in ("BOM-05", "TIN-450", "BOM-075P", "PRE-24"):
        _poner_stock(sku, 500)
    with connect("centro") as conn, conn.cursor() as cur:
        # Promoción inicial vigente y en 10 % aunque otra corrida la haya cambiado.
        cur.execute("""UPDATE promociones SET porcentaje=10, activa=TRUE,
                       inicio=now() - interval '1 day', fin=now() + interval '30 days'
                       WHERE codigo='bombas-10'""")
        cur.execute("UPDATE promociones SET activa=FALSE WHERE codigo <> 'bombas-10'")
    for zona in ("norte", "sur"):
        with connect(zona) as conn, conn.cursor() as cur:
            cur.execute("""UPDATE promociones SET porcentaje=10, activa=TRUE,
                           inicio=now() - interval '1 day', fin=now() + interval '30 days'
                           WHERE codigo='bombas-10'""")
            cur.execute("UPDATE promociones SET activa=FALSE WHERE codigo <> 'bombas-10'")

    def cuenta(rol):
        email = f"{rol}-{uuid.uuid4().hex[:8]}@example.org"
        with connect("centro") as conn, conn.cursor() as cur:
            cur.execute("INSERT INTO usuarios(nombre,email,password_hash,rol) VALUES (%s,%s,%s,%s) RETURNING id",
                        (f"Prueba {rol}", email, hash_password("ClaveSegura123"), rol))
            uid = cur.fetchone()["id"]
        return uid, {"Authorization": f"Bearer {issue_token(uid, rol)}"}

    with TestClient(app) as client:
        cliente_id, cliente = cuenta("cliente")
        _, admin = cuenta("admin")
        yield {"client": client, "cliente": cliente, "cliente_id": cliente_id, "admin": admin}


def _items(*pares):
    return [{"producto_id": _id(sku), "cantidad": n} for sku, n in pares]


def _cotizar(e, *pares):
    r = e["client"].post("/v1/orders/quote", headers=e["cliente"],
                         json={"zona": "centro", "sucursal_id": 1, "items": _items(*pares)})
    assert r.status_code == 200, r.text
    return r.json()


def _promo_body(codigo, pct, **extra):
    ahora = datetime.now(timezone.utc)
    base = {"codigo": codigo, "nombre": f"Prueba {codigo}", "porcentaje": pct,
            "inicio": (ahora - timedelta(days=1)).isoformat(), "fin": (ahora + timedelta(days=5)).isoformat(),
            "activa": True}
    base.update(extra)
    return base


# ------------------------------------------------------------------- catálogo y banner
def test_catalogo_muestra_el_10_por_ciento_en_bombas(entorno):
    c = entorno["client"]
    bomba = c.get("/v1/products", params={"zona": "centro", "q": "BOM-05"}).json()["products"][0]
    assert bomba["precio"] == 1599.0 and bomba["precio_final"] == 1439.1
    assert bomba["descuento_pct"] == 10.0 and bomba["ahorro"] == pytest.approx(159.9)
    assert bomba["promocion"]["codigo"] == "bombas-10"
    tinaco = c.get("/v1/products", params={"zona": "centro", "q": "TIN-450"}).json()["products"][0]
    assert tinaco["promocion"] is None and tinaco["precio_final"] == tinaco["precio"]
    banner = c.get("/v1/promotions", params={"zona": "centro"}).json()["promotions"]
    assert [p["codigo"] for p in banner] == ["bombas-10"]


def test_filtro_y_orden_por_promocion(entorno):
    c = entorno["client"]
    pagina = c.get("/v1/products", params={"zona": "sur", "promocion": True, "page_size": 100}).json()
    assert pagina["pagination"]["total"] == 80
    assert {p["categoria"] for p in pagina["products"]} == {"Bombas de agua"}
    assert all(p["descuento_pct"] == 10.0 for p in pagina["products"])
    orden = c.get("/v1/products", params={"zona": "norte", "orden": "precio_asc", "page_size": 50}).json()
    finales = [p["precio_final"] for p in orden["products"]]
    assert finales == sorted(finales)
    desc = c.get("/v1/products", params={"zona": "norte", "orden": "precio_desc", "page_size": 5}).json()
    assert [p["precio_final"] for p in desc["products"]] == sorted(
        [p["precio_final"] for p in desc["products"]], reverse=True)
    disponibles = c.get("/v1/products", params={"zona": "sur", "disponible": True, "page_size": 100}).json()
    assert all(p["existencias"] > 0 for p in disponibles["products"])


def test_paginacion_del_catalogo_masivo(entorno):
    c = entorno["client"]
    p1 = c.get("/v1/products", params={"zona": "centro", "page": 1, "page_size": 24}).json()
    p2 = c.get("/v1/products", params={"zona": "centro", "page": 2, "page_size": 24}).json()
    assert p1["pagination"]["total"] >= 1000 and len(p1["products"]) == 24
    assert not {p["id"] for p in p1["products"]} & {p["id"] for p in p2["products"]}
    assert c.get("/v1/products", params={"zona": "centro", "page_size": 101}).status_code == 422


# ------------------------------------------------------------------------ cotización
def test_cotizacion_calcula_en_api_y_no_escribe_nada(entorno):
    antes = _conteos()
    q = _cotizar(entorno, ("BOM-05", 2), ("TIN-450", 1))
    assert (q["subtotal"], q["descuento"], q["envio"], q["total"]) == ("4847.00", "319.80", "0.00", "4527.20")
    bomba = next(x for x in q["lineas"] if x["sku"] == "BOM-05")
    assert bomba["precio_original"] == "1599.00" and bomba["precio_unitario"] == "1439.10"
    assert bomba["promocion"]["codigo"] == "bombas-10" and bomba["importe"] == "2878.20"
    assert q["disponible"] is True and q["sucursal_id"] == 1
    assert _conteos() == antes   # ni pedidos, ni inventario, ni movimientos, ni eventos


@pytest.mark.parametrize("cuerpo", [
    {"zona": "centro", "sucursal_id": 1, "items": [{"producto_id": 1, "cantidad": 1, "precio": 1}]},
    {"zona": "centro", "sucursal_id": 1, "items": [{"producto_id": 1, "cantidad": 1}], "descuento": 90},
    {"zona": "centro", "sucursal_id": 1, "items": [{"producto_id": 1, "cantidad": 0}]},
    {"zona": "centro", "sucursal_id": 1, "items": [{"producto_id": 1, "cantidad": 21}]},
    {"zona": "centro", "sucursal_id": 1, "items": []},
])
def test_manipulacion_de_precios_rechazada(entorno, cuerpo):
    c = entorno["client"]
    assert c.post("/v1/orders/quote", headers=entorno["cliente"], json=cuerpo).status_code == 422
    confirmacion = {**cuerpo, "total_esperado": "1.00", "clave_idempotencia": str(uuid.uuid4())}
    assert c.post("/v1/orders", headers=entorno["cliente"], json=confirmacion).status_code == 422


def test_total_esperado_con_formato_invalido(entorno):
    base = {"zona": "centro", "sucursal_id": 1, "items": _items(("TIN-450", 1)),
            "total_esperado": "1649.00", "clave_idempotencia": str(uuid.uuid4())}
    for cambio in ({"total_esperado": "-5"}, {"total_esperado": None}, {"clave_idempotencia": ""},
                   {"clave_idempotencia": "corta"}, {"clave_idempotencia": None}):
        r = entorno["client"].post("/v1/orders", headers=entorno["cliente"], json={**base, **cambio})
        assert r.status_code == 422, cambio


@pytest.mark.parametrize("enviados", [(), ("total_esperado",), ("clave_idempotencia",)])
def test_app_anterior_no_puede_confirmar_sin_vista_previa(entorno, enviados):
    """Sin los dos campos no se registra nada; el texto lo muestran las versiones anteriores."""
    q = _cotizar(entorno, ("TIN-450", 1))
    valores = {"total_esperado": q["total"], "clave_idempotencia": str(uuid.uuid4())}
    antes = _conteos()
    cuerpo = {"zona": "centro", "sucursal_id": 1, "items": _items(("TIN-450", 1)),
              **{k: valores[k] for k in enviados}}
    r = entorno["client"].post("/v1/orders", headers=entorno["cliente"], json=cuerpo)
    assert r.status_code == 426
    assert isinstance(r.json()["detail"], str) and "Actualiza" in r.json()["detail"]
    assert _conteos() == antes
    # El rol se comprueba antes que los campos.
    assert entorno["client"].post("/v1/orders", headers=entorno["admin"], json=cuerpo).status_code == 403


def test_cotizacion_requiere_cuenta_cliente(entorno):
    c = entorno["client"]
    cuerpo = {"zona": "centro", "sucursal_id": 1, "items": _items(("TIN-450", 1))}
    assert c.post("/v1/orders/quote", json=cuerpo).status_code == 401
    assert c.post("/v1/orders/quote", headers=entorno["admin"], json=cuerpo).status_code == 403


# --------------------------------------------------------------------- confirmación
def test_confirmacion_guarda_precio_historico_y_evento(entorno):
    from app.db import connect

    c = entorno["client"]
    q = _cotizar(entorno, ("BOM-05", 2), ("TIN-450", 1))
    stock = _stock("BOM-05")
    r = c.post("/v1/orders", headers=entorno["cliente"], json={
        "zona": "centro", "sucursal_id": 1, "items": _items(("BOM-05", 2), ("TIN-450", 1)),
        "total_esperado": q["total"], "clave_idempotencia": str(uuid.uuid4())})
    assert r.status_code == 201, r.text
    pedido = r.json()
    assert pedido["total_texto"] == "4527.20" and pedido["descuento"] == "319.80" and not pedido["repetido"]
    assert _stock("BOM-05") == stock - 2
    with connect("centro") as conn, conn.cursor() as cur:
        cur.execute("SELECT subtotal, descuento_total, total FROM pedidos WHERE id=%s", (pedido["id"],))
        assert tuple(cur.fetchone().values()) == (Decimal("4847.00"), Decimal("319.80"), Decimal("4527.20"))
        cur.execute("""SELECT p.sku, d.precio_original, d.precio_unitario, d.descuento_pct, d.promocion_codigo
                       FROM detalle_pedido d JOIN productos p ON p.id=d.producto_id
                       WHERE d.pedido_id=%s ORDER BY p.sku""", (pedido["id"],))
        lineas = cur.fetchall()
        assert lineas[0] == {"sku": "BOM-05", "precio_original": Decimal("1599.00"),
                             "precio_unitario": Decimal("1439.10"), "descuento_pct": Decimal("10.00"),
                             "promocion_codigo": "bombas-10"}
        assert lineas[1]["promocion_codigo"] is None and lineas[1]["descuento_pct"] == 0
        cur.execute("""SELECT payload FROM eventos_outbox WHERE tipo='pedido_confirmado'
                       AND (payload->>'order_id')::bigint=%s""", (pedido["id"],))
        evento = cur.fetchone()["payload"]
    assert evento["descuento"] == pytest.approx(319.8) and evento["promociones"] == ["bombas-10"]
    assert {x["sku"] for x in evento["lineas"]} == {"BOM-05", "TIN-450"}
    detalle = c.get(f"/v1/orders/centro/{pedido['id']}", headers=entorno["cliente"]).json()
    assert detalle["total"] == "4527.20" and detalle["descuento"] == "319.80"
    historial = c.get("/v1/orders/me", headers=entorno["cliente"]).json()
    assert any(x["id"] == pedido["id"] and x["descuento_total"] == pytest.approx(319.8) for x in historial)
    entorno["pedido_historico"] = pedido["id"]


def test_idempotencia_un_reintento_no_duplica(entorno):
    c = entorno["client"]
    clave = str(uuid.uuid4())
    cuerpo = {"zona": "centro", "sucursal_id": 1, "items": _items(("PRE-24", 1)), "clave_idempotencia": clave,
              "total_esperado": _cotizar(entorno, ("PRE-24", 1))["total"]}
    antes, stock = _conteos(), _stock("PRE-24")
    primero = c.post("/v1/orders", headers=entorno["cliente"], json=cuerpo)
    segundo = c.post("/v1/orders", headers=entorno["cliente"], json=cuerpo)
    assert primero.status_code == segundo.status_code == 201
    assert primero.json()["id"] == segundo.json()["id"] and segundo.json()["repetido"] is True
    assert _conteos()["pedidos"] == antes["pedidos"] + 1
    assert _stock("PRE-24") == stock - 1


def test_idempotencia_con_confirmaciones_simultaneas(entorno):
    from app.pedidos import registrar_pedido

    clave = str(uuid.uuid4())
    antes = _conteos()["pedidos"]
    pid = _id("PRE-24")
    with ThreadPoolExecutor(max_workers=4) as pool:
        resultados = list(pool.map(lambda _: registrar_pedido(
            "centro", 1, [(pid, 1)], entorno["cliente_id"], clave=clave), range(4)))
    assert len({r["id"] for r in resultados}) == 1
    assert sum(1 for r in resultados if not r["repetido"]) == 1
    assert _conteos()["pedidos"] == antes + 1


def test_precio_cambiado_entre_cotizacion_y_confirmacion(entorno):
    c = entorno["client"]
    vieja = _cotizar(entorno, ("BOM-075P", 1))
    # Administración sube la promoción de bombas al 20 % después de la vista previa.
    body = _promo_body("bombas-10", "20", categoria="Bombas de agua", nombre="Bombas de agua -20 %")
    assert c.put("/v1/admin/promotions/bombas-10", headers=entorno["admin"], json=body).status_code == 200
    try:
        _verificar_cambio_de_precio(entorno, vieja)
    finally:
        body = _promo_body("bombas-10", "10", categoria="Bombas de agua", nombre="Bombas de agua -10 %")
        assert c.put("/v1/admin/promotions/bombas-10", headers=entorno["admin"], json=body).status_code == 200


def _verificar_cambio_de_precio(entorno, vieja):
    c = entorno["client"]
    antes = _conteos()
    r = c.post("/v1/orders", headers=entorno["cliente"], json={
        "zona": "centro", "sucursal_id": 1, "items": _items(("BOM-075P", 1)),
        "total_esperado": vieja["total"], "clave_idempotencia": str(uuid.uuid4())})
    assert r.status_code == 409
    detalle = r.json()["detail"]
    assert detalle["codigo"] == "cotizacion_cambiada"
    nueva = detalle["cotizacion"]
    assert nueva["lineas"][0]["descuento_pct"] == "20" and nueva["total"] != vieja["total"]
    assert _conteos() == antes   # nada registrado
    # Con la nueva cotización confirmada por el cliente sí procede.
    r = c.post("/v1/orders", headers=entorno["cliente"], json={
        "zona": "centro", "sucursal_id": 1, "items": _items(("BOM-075P", 1)),
        "total_esperado": nueva["total"], "clave_idempotencia": str(uuid.uuid4())})
    assert r.status_code == 201
    # Los pedidos anteriores conservan su precio histórico.
    historico = c.get(f"/v1/orders/centro/{entorno['pedido_historico']}", headers=entorno["cliente"]).json()
    assert historico["total"] == "4527.20"
    assert next(x for x in historico["lineas"] if x["sku"] == "BOM-05")["precio_unitario"] == "1439.10"


def test_stock_insuficiente_no_registra_y_lo_informa(entorno):
    c = entorno["client"]
    _poner_stock("TIN-600", 1)
    antes = _conteos()
    r = comprar(c, entorno["cliente"], {
        "zona": "centro", "sucursal_id": 1, "items": _items(("TIN-600", 2))})
    assert r.status_code == 409
    assert r.json()["detail"]["codigo"] == "stock_insuficiente"
    assert _conteos() == antes
    q = _cotizar(entorno, ("TIN-600", 2))
    assert q["disponible"] is False and q["lineas"][0]["existencias"] == 1


# ------------------------------------------------------------------- administración
def test_promociones_requieren_admin(entorno):
    c = entorno["client"]
    body = _promo_body("prueba-rbac", "15", sku="TIN-450")
    assert c.post("/v1/admin/promotions", json=body).status_code == 401
    assert c.post("/v1/admin/promotions", headers=entorno["cliente"], json=body).status_code == 403
    assert c.get("/v1/admin/promotions", headers=entorno["cliente"]).status_code == 403
    assert c.patch("/v1/admin/promotions/bombas-10", headers=entorno["cliente"],
                   json={"activa": False}).status_code == 403


@pytest.mark.parametrize("cambio", [{"porcentaje": "95"}, {"porcentaje": "0"}, {"porcentaje": "10.555"},
                                    {"categoria": "Tinacos", "sku": "TIN-450"}, {"codigo": "Mayúsculas"},
                                    {"fin": "2020-01-01T00:00:00+00:00"}, {"inicio": "2026-12-01T00:00:00"}])
def test_promociones_invalidas(entorno, cambio):
    body = _promo_body("prueba-invalida", "10", categoria="Tinacos")
    body.update(cambio)
    r = entorno["client"].post("/v1/admin/promotions", headers=entorno["admin"], json=body)
    assert r.status_code == 422, r.text


def test_promocion_por_producto_desactivacion_y_vencidas(entorno, monkeypatch):
    import app.main as main
    from app.db import connect

    bitacora = []
    monkeypatch.setattr(main, "registrar", lambda evento, **datos: bitacora.append((evento, datos)))
    c = entorno["client"]
    codigo = f"tin450-{uuid.uuid4().hex[:6]}"
    r = c.post("/v1/admin/promotions", headers=entorno["admin"],
               json=_promo_body(codigo, "25", sku="TIN-450"))
    assert r.status_code == 201, r.text
    assert c.post("/v1/admin/promotions", headers=entorno["admin"],
                  json=_promo_body(codigo, "25", sku="TIN-450")).status_code == 409
    for zona in ZONAS:   # replicada en los tres fragmentos
        with connect(zona) as conn, conn.cursor() as cur:
            cur.execute("SELECT porcentaje FROM promociones WHERE codigo=%s", (codigo,))
            assert cur.fetchone()["porcentaje"] == Decimal("25.00")
    assert _cotizar(entorno, ("TIN-450", 1))["lineas"][0]["precio_unitario"] == "1236.75"
    assert c.patch(f"/v1/admin/promotions/{codigo}", headers=entorno["admin"],
                   json={"activa": False}).status_code == 200
    assert _cotizar(entorno, ("TIN-450", 1))["lineas"][0]["descuento_pct"] == "0"
    eventos = [e for e, _ in bitacora]
    assert eventos == ["promocion_creada", "promocion_desactivada"]
    assert all("password" not in str(d).lower() and "token" not in str(d).lower() for _, d in bitacora)
    # Vencida y futura: no aplican aunque estén activas.
    ahora = datetime.now(timezone.utc)
    for sufijo, ini, fin in (("venc", ahora - timedelta(days=9), ahora - timedelta(days=2)),
                             ("futu", ahora + timedelta(days=2), ahora + timedelta(days=9))):
        assert c.post("/v1/admin/promotions", headers=entorno["admin"], json=_promo_body(
            f"{codigo}-{sufijo}", "30", sku="TIN-450", inicio=ini.isoformat(), fin=fin.isoformat())
        ).status_code == 201
    assert _cotizar(entorno, ("TIN-450", 1))["lineas"][0]["descuento_pct"] == "0"


def test_no_se_acumulan_promociones(entorno):
    c = entorno["client"]
    codigo = f"bom05-{uuid.uuid4().hex[:6]}"
    assert c.post("/v1/admin/promotions", headers=entorno["admin"],
                  json=_promo_body(codigo, "15", sku="BOM-05")).status_code == 201
    linea = _cotizar(entorno, ("BOM-05", 1))["lineas"][0]
    assert linea["precio_unitario"] == "1359.15" and linea["promocion"]["codigo"] == codigo
    assert c.patch(f"/v1/admin/promotions/{codigo}", headers=entorno["admin"],
                   json={"activa": False}).status_code == 200
    assert _cotizar(entorno, ("BOM-05", 1))["lineas"][0]["precio_unitario"] == "1439.10"


def test_metricas_incluyen_descuentos(entorno):
    m = entorno["client"].get("/v1/admin/metrics", headers=entorno["admin"]).json()
    assert m["centro"]["descuentos_otorgados"] > 0 and m["centro"]["pedidos_con_descuento"] >= 1
