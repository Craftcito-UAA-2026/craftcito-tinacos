"""Simulador contra los tres PostgreSQL efímeros: pedido real → oferta → entrega con código.

    docker compose -f compose.test.yaml up -d --wait
    CRAFTCITO_TEST_DB=1 pytest tests/test_simulador_integracion.py
"""
import os
import uuid

import pytest

pytestmark = pytest.mark.skipif(
    os.getenv("CRAFTCITO_TEST_DB") != "1",
    reason="Requiere el entorno PostgreSQL efímero de compose.test.yaml",
)


@pytest.fixture(scope="module")
def client():
    from fastapi.testclient import TestClient

    from app.config import ZONES
    from app.db import connect
    from app.main import app
    from app.seed import seed
    from scripts.migrate_roles import migrate

    migrate()
    seed()
    for zona in ZONES:
        with connect(zona) as conn, conn.cursor() as cur:
            cur.execute("UPDATE inventario_sucursal SET existencias=1000")
    with TestClient(app) as test_client:
        yield test_client


def _auth(token):
    return {"Authorization": f"Bearer {token}"}


def _cliente(client):
    email = f"sim-{uuid.uuid4().hex[:8]}@example.org"
    assert client.post("/v1/auth/register", json={
        "nombre": "Cliente Sim", "email": email, "password": "ClaveSegura123"}).status_code == 201
    return client.post("/v1/auth/login", json={"email": email, "password": "ClaveSegura123"}).json()["token"]


def _staff(rol):
    from app.auth import hash_password, issue_token
    from app.db import connect

    with connect("centro") as conn, conn.cursor() as cur:
        cur.execute("INSERT INTO usuarios(nombre,email,password_hash,rol) VALUES (%s,%s,%s,%s) RETURNING id",
                    (f"Sim {rol}", f"{rol}-{uuid.uuid4().hex[:8]}@example.org",
                     hash_password("ClaveSegura123"), rol))
        uid = cur.fetchone()["id"]
    return uid, issue_token(uid, rol)


def _producto(client, zona="centro"):
    return client.get("/v1/products", params={"zona": zona}).json()["products"][0]


def _existencias(zona, producto_id):
    from app.db import connect

    with connect(zona) as conn, conn.cursor() as cur:
        cur.execute("SELECT existencias FROM inventario_sucursal WHERE sucursal_id=1 AND producto_id=%s",
                    (producto_id,))
        return cur.fetchone()["existencias"]


def _entrega(zona, pedido_id):
    from app.db import connect

    with connect(zona) as conn, conn.cursor() as cur:
        cur.execute("""SELECT e.estado,e.repartidor_usuario_id,e.destino_nodo,e.codigo_entrega,p.estado AS pedido
                       FROM entregas e JOIN pedidos p ON p.id=e.pedido_id WHERE e.pedido_id=%s""", (pedido_id,))
        return cur.fetchone()


def test_pedido_con_destino_mapa_publico_y_simulador_apagado(client):
    token = _cliente(client)
    producto = _producto(client)
    r = client.post("/v1/orders", headers=_auth(token), json={
        "zona": "centro", "sucursal_id": 1, "destino_nodo": 40,
        "items": [{"producto_id": producto["id"], "cantidad": 1}]})
    assert r.status_code == 201, r.text
    fila = _entrega("centro", r.json()["id"])
    assert fila["destino_nodo"] == 40 and len(fila["codigo_entrega"]) == 4
    assert client.post("/v1/orders", headers=_auth(token), json={
        "zona": "centro", "sucursal_id": 1, "destino_nodo": 99,
        "items": [{"producto_id": producto["id"], "cantidad": 1}]}).status_code == 422
    seguimiento = client.get(f"/v1/orders/centro/{r.json()['id']}/tracking", headers=_auth(token)).json()
    assert seguimiento["sim"] is None                        # motor apagado en pruebas
    mapa = client.get("/v1/sim/mapa").json()
    assert len(mapa["nodos"]) == 49 and len(mapa["sucursales"]) == 3
    _, admin = _staff("admin")
    assert client.get("/v1/sim/flota", headers=_auth(admin)).status_code == 503
    assert client.get("/v1/sim/flota", headers=_auth(token)).status_code == 403
    assert client.get("/v1/sim/estado").json()["activo"] is False


def test_cancelar_repone_existencias_y_solo_el_duenio(client):
    token, otro = _cliente(client), _cliente(client)
    producto = _producto(client, "sur")
    antes = _existencias("sur", producto["id"])
    pedido = client.post("/v1/orders", headers=_auth(token), json={
        "zona": "sur", "sucursal_id": 1, "items": [{"producto_id": producto["id"], "cantidad": 2}]}).json()
    assert _existencias("sur", producto["id"]) == antes - 2
    url = f"/v1/orders/sur/{pedido['id']}/cancel"
    assert client.post(url, headers=_auth(otro)).status_code == 404
    assert client.post(url, headers=_auth(token)).status_code == 200
    assert _existencias("sur", producto["id"]) == antes
    assert _entrega("sur", pedido["id"])["pedido"] == "cancelado"
    assert client.post(url, headers=_auth(token)).status_code == 409


def test_flujo_completo_con_motor_y_repositorio_real(client):
    from app.simulacion import rutas
    from app.simulacion.motor import Motor
    from app.simulacion.repositorio import RepositorioPostgres

    motor = Motor(RepositorioPostgres(), semilla=11)
    rutas._estado["motor"] = motor
    try:
        driver_id, _ = _staff("repartidor")
        from app.auth import issue_token
        driver = issue_token(driver_id, "repartidor")
        _, admin = _staff("admin")
        token = _cliente(client)
        producto = _producto(client, "norte")
        pedido = client.post("/v1/orders", headers=_auth(token), json={
            "zona": "norte", "sucursal_id": 1, "destino_nodo": 33,
            "items": [{"producto_id": producto["id"], "cantidad": 1}]}).json()
        clave = ("norte", pedido["id"])

        motor.sincronizar()
        assert sum(r.bot for r in motor.repartidores.values()) == 4     # bots sembrados
        assert clave in motor.pedidos
        for k, p in motor.pedidos.items():                              # aislar de otros pedidos de prueba
            if k != clave:
                p.estado = "externo"
        motor.bots_aceptan = False
        assert client.post("/v1/driver/sim/conexion", headers=_auth(driver),
                           json={"en_linea": True}).status_code == 200
        motor.paso(0.3)
        estado = client.get("/v1/driver/sim", headers=_auth(driver)).json()
        assert estado["oferta"]["pedido"]["id"] == pedido["id"]
        assert client.post("/v1/driver/sim/conexion", headers=_auth(driver),
                           json={"en_linea": False}).status_code == 409
        assert client.post("/v1/driver/sim/oferta", headers=_auth(driver),
                           json={"aceptar": True}).json()["aceptado"] is True
        fila = _entrega("norte", pedido["id"])
        assert fila["estado"] == "aceptado" and fila["repartidor_usuario_id"] == driver_id

        seguimiento = client.get(f"/v1/orders/norte/{pedido['id']}/tracking", headers=_auth(token)).json()
        assert seguimiento["sim"]["repartidor"]["id"] == driver_id
        codigo = seguimiento["sim"]["codigo_entrega"]
        assert codigo == fila["codigo_entrega"]
        visto_admin = client.get(f"/v1/orders/norte/{pedido['id']}/tracking", headers=_auth(admin)).json()
        assert "codigo_entrega" not in visto_admin["sim"]                # solo el dueño ve el código

        for _ in range(6000):
            motor.paso(0.25)
            if motor.pedidos[clave].estado == "en_puerta":
                break
        assert _entrega("norte", pedido["id"])["estado"] == "en_ruta"
        malo = "0000" if codigo != "0000" else "1111"
        assert client.post("/v1/driver/sim/entregar", headers=_auth(driver),
                           json={"codigo": malo}).status_code == 422
        assert client.post("/v1/driver/sim/entregar", headers=_auth(driver),
                           json={"codigo": codigo}).status_code == 200
        fila = _entrega("norte", pedido["id"])
        assert fila["estado"] == "entregado" and fila["pedido"] == "entregado"

        flota = client.get("/v1/sim/flota", headers=_auth(admin)).json()
        assert flota["indicadores"]["entregados"] >= 1
        generado = client.post("/v1/sim/control", headers=_auth(admin), json={"accion": "generar_pedido"})
        assert generado.status_code == 200
        assert "codigo_entrega" not in generado.json()["pedido"]   # el código es solo del cliente
        assert client.post("/v1/sim/control", headers=_auth(admin),
                           json={"accion": "velocidad", "valor": 45}).status_code == 422
        assert client.post("/v1/sim/control", headers=_auth(admin),
                           json={"accion": "cerrar_calle"}).json()["cerrada"]
        assert client.post("/v1/sim/control", headers=_auth(admin),
                           json={"accion": "abrir_calles"}).status_code == 200
        assert client.post("/v1/sim/control", headers=_auth(token),
                           json={"accion": "abrir_calles"}).status_code == 403
    finally:
        rutas._estado["motor"] = None
