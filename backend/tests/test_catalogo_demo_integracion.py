"""Carga del catálogo contra los tres PostgreSQL efímeros.

    docker compose -f compose.test.yaml -p craftcito-test up -d --wait
    CRAFTCITO_TEST_DB=1 pytest tests/test_catalogo_demo_integracion.py
"""
import os
import uuid

import pytest

from app.catalogo_variantes import OBJETIVO

pytestmark = pytest.mark.skipif(
    os.getenv("CRAFTCITO_TEST_DB") != "1",
    reason="Requiere el entorno PostgreSQL efímero de compose.test.yaml",
)

ZONAS = ("norte", "centro", "sur")
TABLAS_CONSERVADAS = ("usuarios", "pedidos", "detalle_pedido", "entregas",
                      "movimientos_inventario", "pagos_simulados", "eventos_outbox")


def _conteos():
    from app.db import connect

    conteo = {}
    for zona in ZONAS:
        with connect(zona) as conn, conn.cursor() as cur:
            for tabla in TABLAS_CONSERVADAS:
                cur.execute(f"SELECT COUNT(*) AS n FROM {tabla}")
                conteo[(zona, tabla)] = cur.fetchone()["n"]
    return conteo


def _stock(zona, sku):
    from app.db import connect

    with connect(zona) as conn, conn.cursor() as cur:
        cur.execute("""SELECT i.existencias FROM inventario_sucursal i
                       JOIN productos p ON p.id=i.producto_id
                       JOIN sucursales s ON s.id=i.sucursal_id AND s.zona=%s
                       WHERE p.sku=%s""", (zona, sku))
        return cur.fetchone()["existencias"]


def _producto_id(zona, sku):
    from app.db import connect

    with connect(zona) as conn, conn.cursor() as cur:
        cur.execute("SELECT id FROM productos WHERE sku=%s", (sku,))
        return cur.fetchone()["id"]


@pytest.fixture(scope="module")
def estado():
    from fastapi.testclient import TestClient

    from app.catalogo_demo import PRODUCTOS, SKU_ORIGINALES
    from app.db import connect
    from app.main import app
    from app.seed import seed
    from scripts.catalogo_demo import cargar_zona
    from scripts.migrate_roles import migrate

    migrate()
    seed()
    antes = _conteos()
    originales = {}
    with connect("centro") as conn, conn.cursor() as cur:
        cur.execute("SELECT sku,nombre,precio FROM productos WHERE sku = ANY(%s)", (sorted(SKU_ORIGINALES),))
        originales = {r["sku"]: (r["nombre"], r["precio"]) for r in cur.fetchall()}
    stock_original = {z: _stock(z, "TIN-1100") for z in ZONAS}

    # Simulacro: no debe guardar nada.
    simulacro = {z: cargar_zona(z, aplicar=False) for z in ZONAS}
    cargas = {z: cargar_zona(z, aplicar=True) for z in ZONAS}
    despues = _conteos()

    # Otras pruebas del mismo entorno pueden haber cambiado existencias: se dejan
    # los valores de demostración para que las comprobaciones sean deterministas.
    for i, zona in enumerate(ZONAS):
        with connect(zona) as conn, conn.cursor() as cur:
            for p in PRODUCTOS:
                if p.sku not in SKU_ORIGINALES:
                    cur.execute("""UPDATE inventario_sucursal SET existencias=%s
                                   WHERE producto_id=(SELECT id FROM productos WHERE sku=%s)""",
                                (p.existencias[i], p.sku))
    with TestClient(app) as client:
        yield {"client": client, "antes": antes, "originales": originales, "simulacro": simulacro,
               "cargas": cargas, "stock_original": stock_original, "despues": despues}


def _cliente(client):
    email = f"cat-{uuid.uuid4().hex[:8]}@example.org"
    r = client.post("/v1/auth/register", json={"nombre": "Cliente Catálogo", "email": email,
                                               "password": "ClaveSegura123"})
    assert r.status_code == 201
    return {"Authorization": f"Bearer {r.json()['token']}"}


def test_carga_crea_productos_sin_duplicados(estado):
    from app.catalogo_demo import PRODUCTOS
    from app.db import connect
    from scripts.catalogo_demo import cargar_zona

    for zona in ZONAS:
        assert estado["cargas"][zona]["fichas_completadas"] == len(PRODUCTOS)
        repetir = cargar_zona(zona, aplicar=True)
        assert repetir["productos_nuevos"] == 0 and repetir["inventarios_nuevos"] == 0
        with connect(zona) as conn, conn.cursor() as cur:
            cur.execute("SELECT sku, COUNT(*) FROM productos GROUP BY sku HAVING COUNT(*) > 1")
            assert cur.fetchall() == []
            cur.execute("SELECT COUNT(*) AS n FROM productos WHERE sku = ANY(%s)", ([p.sku for p in PRODUCTOS],))
            assert cur.fetchone()["n"] == len(PRODUCTOS)


def test_simulacro_no_guarda(estado):
    # El simulacro corrió antes de aplicar y reportó lo que haría; la carga real
    # agregó exactamente eso (si el entorno estaba vacío de estos SKU).
    for zona in ZONAS:
        assert estado["simulacro"][zona]["productos_nuevos"] == estado["cargas"][zona]["productos_nuevos"]


def test_conserva_datos_y_productos_existentes(estado):
    from app.db import connect

    # Ni usuarios, ni pedidos, ni entregas, ni movimientos cambian al cargar el catálogo.
    assert estado["despues"] == estado["antes"]
    with connect("centro") as conn, conn.cursor() as cur:
        cur.execute("SELECT sku,nombre,precio,marca,imagen FROM productos WHERE sku = ANY(%s)",
                    (sorted(estado["originales"]),))
        for fila in cur.fetchall():
            assert (fila["nombre"], fila["precio"]) == estado["originales"][fila["sku"]]
            assert fila["marca"] and fila["imagen"]  # ficha completada, no reemplazada
    for zona in ZONAS:
        assert _stock(zona, "TIN-1100") == estado["stock_original"][zona]


def test_no_sobrescribe_precio_ni_ficha_editados(estado):
    from app.db import connect
    from scripts.catalogo_demo import cargar_zona

    with connect("norte") as conn, conn.cursor() as cur:
        cur.execute("UPDATE productos SET precio=1500, descripcion='Editado por admin' WHERE sku='TIN-450'")
    cargar_zona("norte", aplicar=True)
    with connect("norte") as conn, conn.cursor() as cur:
        cur.execute("SELECT precio, descripcion FROM productos WHERE sku='TIN-450'")
        fila = cur.fetchone()
    assert (float(fila["precio"]), fila["descripcion"]) == (1500.0, "Editado por admin")


def test_inventario_independiente_por_zona(estado):
    client = estado["client"]
    stocks = {z: _stock(z, "TIN-600") for z in ZONAS}
    assert stocks == {"norte": 9, "centro": 11, "sur": 0}
    headers = _cliente(client)
    r = client.post("/v1/orders", headers=headers, json={
        "zona": "norte", "sucursal_id": 1,
        "items": [{"producto_id": _producto_id("norte", "TIN-600"), "cantidad": 2}]})
    assert r.status_code == 201, r.text
    assert {z: _stock(z, "TIN-600") for z in ZONAS} == {"norte": 7, "centro": 11, "sur": 0}


def test_reaplicar_no_restablece_existencias_vendidas(estado):
    from scripts.catalogo_demo import cargar_zona

    client = estado["client"]
    headers = _cliente(client)
    antes = _stock("centro", "PRE-CTL")
    r = client.post("/v1/orders", headers=headers, json={
        "zona": "centro", "sucursal_id": 1,
        "items": [{"producto_id": _producto_id("centro", "PRE-CTL"), "cantidad": 3}]})
    assert r.status_code == 201, r.text
    cargar_zona("centro", aplicar=True)
    assert _stock("centro", "PRE-CTL") == antes - 3


def test_busqueda_y_filtros_del_catalogo(estado):
    client = estado["client"]
    filtro = client.get("/v1/products", params={"zona": "centro", "categoria": "Filtros de agua"}).json()
    assert filtro["pagination"]["total"] == OBJETIVO["Filtros de agua"]
    assert {p["categoria"] for p in filtro["products"]} == {"Filtros de agua"}
    assert all(p["imagen"].startswith("assets/productos/") for p in filtro["products"])

    marca = client.get("/v1/products", params={"zona": "centro", "q": "puragota"}).json()
    todos = client.get("/v1/products", params={"zona": "centro", "q": "puragota", "page_size": 100}).json()
    assert {"FIL-SED10", "FIL-CAR10", "FIL-ENT", "FIL-RO5"} <= {p["sku"] for p in todos["products"]}
    assert all(p["marca"] == "PuraGota" for p in marca["products"])

    texto = client.get("/v1/products", params={"zona": "sur", "q": "presurizador"}).json()
    assert texto["pagination"]["total"] >= 2
    assert client.get("/v1/products", params={"zona": "sur", "q": "100%"}).json()["products"] == []

    combinado = client.get("/v1/products", params={
        "zona": "norte", "q": "pvc", "categoria": "Conexiones hidráulicas"}).json()
    assert combinado["products"] and all(p["categoria"] == "Conexiones hidráulicas"
                                         for p in combinado["products"])

    categorias = {c["nombre"]: c["productos"] for c in
                  client.get("/v1/categories", params={"zona": "sur"}).json()["categories"]}
    assert categorias == OBJETIVO
    ficha = next(p for p in client.get("/v1/products", params={"zona": "centro", "q": "FIL-RO5"})
                 .json()["products"])
    assert ficha["marca"] == "PuraGota" and ["Etapas", "5"] in ficha["especificaciones"]
    assert ficha["especificaciones"][0] == ["Etapas", "5"]  # orden de lectura conservado


def test_pedido_descuenta_hasta_agotar_y_luego_rechaza(estado):
    from app.db import connect

    client = estado["client"]
    headers = _cliente(client)
    pid = _producto_id("sur", "TIN-1200")
    assert _stock("sur", "TIN-1200") == 2
    pedido = {"zona": "sur", "sucursal_id": 1, "items": [{"producto_id": pid, "cantidad": 2}]}
    assert client.post("/v1/orders", headers=headers, json=pedido).status_code == 201
    assert _stock("sur", "TIN-1200") == 0
    visible = client.get("/v1/products", params={"zona": "sur", "q": "TIN-1200"}).json()["products"][0]
    assert visible["existencias"] == 0

    with connect("sur") as conn, conn.cursor() as cur:
        cur.execute("SELECT COUNT(*) AS n FROM pedidos")
        pedidos_antes = cur.fetchone()["n"]
    pedido["items"][0]["cantidad"] = 1
    r = client.post("/v1/orders", headers=headers, json=pedido)
    assert r.status_code == 409
    # Producto agotado desde el inicio (TIN-600 en sur): también se rechaza.
    r = client.post("/v1/orders", headers=headers, json={
        "zona": "sur", "sucursal_id": 1,
        "items": [{"producto_id": _producto_id("sur", "TIN-600"), "cantidad": 1}]})
    assert r.status_code == 409
    with connect("sur") as conn, conn.cursor() as cur:
        cur.execute("SELECT COUNT(*) AS n FROM pedidos")
        assert cur.fetchone()["n"] == pedidos_antes  # transacción revertida completa
    assert _stock("sur", "TIN-1200") == 0
