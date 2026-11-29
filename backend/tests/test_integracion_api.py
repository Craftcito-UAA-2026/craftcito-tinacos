"""Pruebas de integración REALES contra tres nodos PostgreSQL efímeros.

Levantar antes el entorno aislado (nunca la base de desarrollo):
    docker compose -f compose.test.yaml up -d --wait
    CRAFTCITO_TEST_DB=1 pytest tests/test_integracion_api.py

En CI los nodos se crean como servicios de GitHub Actions con los mismos puertos.
"""
import os
import uuid

import pytest

pytestmark = pytest.mark.skipif(
    os.getenv("CRAFTCITO_TEST_DB") != "1",
    reason="Requiere el entorno PostgreSQL efímero de compose.test.yaml",
)

PNG = b"\x89PNG\r\n\x1a\n" + b"\x00" * 64


@pytest.fixture(scope="module")
def client():
    from fastapi.testclient import TestClient

    from app.main import app
    from app.seed import seed
    from scripts.migrate_roles import migrate

    from app.config import ZONES
    from app.db import connect

    migrate()
    seed()
    # Inventario holgado: cada corrida es independiente de las anteriores.
    for zona in ZONES:
        with connect(zona) as conn, conn.cursor() as cur:
            cur.execute("UPDATE inventario_sucursal SET existencias=1000")
    with TestClient(app) as test_client:
        yield test_client


def _auth(token: str) -> dict:
    return {"Authorization": f"Bearer {token}"}


def _staff_token(rol: str) -> tuple[int, str]:
    """Crea una cuenta privilegiada directo en BD, como lo haría scripts/create_admin."""
    from app.auth import hash_password, issue_token
    from app.db import connect

    email = f"{rol}-{uuid.uuid4().hex[:8]}@example.org"
    with connect("centro") as conn, conn.cursor() as cur:
        cur.execute(
            "INSERT INTO usuarios(nombre,email,password_hash,rol) VALUES (%s,%s,%s,%s) RETURNING id",
            (f"Prueba {rol}", email, hash_password("ClaveSegura123"), rol),
        )
        user_id = cur.fetchone()["id"]
    return user_id, issue_token(user_id, rol)


def _register(client) -> str:
    email = f"cliente-{uuid.uuid4().hex[:8]}@example.org"
    response = client.post("/v1/auth/register", json={
        "nombre": "Cliente Prueba", "email": email, "password": "ClaveSegura123"})
    assert response.status_code == 201
    return email


def _product_id(client, zona: str = "centro") -> int:
    data = client.get("/v1/products", params={"zona": zona}).json()
    items = data["products"] if isinstance(data, dict) else data
    return items[0]["id"]


def test_health_reporta_tres_nodos(client):
    body = client.get("/health").json()
    assert body["ready"] is True
    assert set(body["postgres"]) == {"norte", "centro", "sur"}


def test_registro_login_y_perfil(client):
    email = _register(client)
    assert client.post("/v1/auth/register", json={
        "nombre": "Otro", "email": email, "password": "ClaveSegura123"}).status_code == 409
    assert client.post("/v1/auth/login", json={
        "email": email, "password": "incorrecta"}).status_code == 401
    login = client.post("/v1/auth/login", json={"email": email, "password": "ClaveSegura123"})
    assert login.status_code == 200
    me = client.get("/v1/auth/me", headers=_auth(login.json()["token"])).json()
    assert me["email"] == email and me["role"] == "cliente"


def test_token_invalido_o_de_usuario_inexistente(client):
    from app.auth import issue_token

    assert client.get("/v1/auth/me", headers=_auth("basura")).status_code == 401
    assert client.get("/v1/auth/me", headers=_auth(issue_token(999999, "cliente"))).status_code == 401


def test_catalogo_busqueda_y_categorias(client):
    assert client.get("/v1/products", params={"zona": "sur"}).status_code == 200
    filtrado = client.get("/v1/products", params={"zona": "centro", "q": "Tinaco", "page": 1})
    assert filtrado.status_code == 200
    assert client.get("/v1/categories", params={"zona": "norte"}).status_code == 200
    # Entrada maliciosa: se trata como texto literal (consulta parametrizada).
    inyeccion = client.get("/v1/products", params={"zona": "centro", "q": "' OR 1=1 --"})
    assert inyeccion.status_code == 200


def test_flujo_completo_pedido_asignacion_y_entrega(client):
    email = _register(client)
    token = client.post("/v1/auth/login", json={
        "email": email, "password": "ClaveSegura123"}).json()["token"]
    producto = _product_id(client)

    pedido = client.post("/v1/orders", headers=_auth(token), json={
        "zona": "centro", "sucursal_id": 1, "items": [{"producto_id": producto, "cantidad": 1}]})
    assert pedido.status_code == 201, pedido.text
    order_id = pedido.json()["id"]

    assert any(o["id"] == order_id for o in client.get("/v1/orders/me", headers=_auth(token)).json())
    seguimiento = client.get(f"/v1/orders/centro/{order_id}/tracking", headers=_auth(token)).json()
    assert seguimiento["stage"] == "sin_asignar" and seguimiento["real_gps"] is False

    _, admin = _staff_token("admin")
    driver_email = f"driver-{uuid.uuid4().hex[:8]}@example.org"
    driver = client.post("/v1/admin/drivers", headers=_auth(admin), json={
        "nombre": "Repartidor Prueba", "email": driver_email, "password": "ClaveSegura123"})
    assert driver.status_code == 201
    assert client.post("/v1/admin/drivers", headers=_auth(admin), json={
        "nombre": "Dup", "email": driver_email, "password": "ClaveSegura123"}).status_code == 409
    driver_id = driver.json()["id"]
    assert any(d["id"] == driver_id for d in
               client.get("/v1/admin/drivers", headers=_auth(admin)).json()["drivers"])
    assert client.get("/v1/admin/overview", headers=_auth(admin)).status_code == 200
    assert client.get("/v1/admin/orders", headers=_auth(admin),
                      params={"zona": "centro"}).status_code == 200

    assign_url = f"/v1/admin/orders/centro/{order_id}/assign"
    assert client.post(assign_url, headers=_auth(admin),
                       json={"repartidor_usuario_id": 999999}).status_code == 404
    assert client.post(assign_url, headers=_auth(admin),
                       json={"repartidor_usuario_id": driver_id}).status_code == 200
    assert client.post(assign_url, headers=_auth(admin),
                       json={"repartidor_usuario_id": driver_id}).status_code == 409

    driver_token = client.post("/v1/auth/login", json={
        "email": driver_email, "password": "ClaveSegura123"}).json()["token"]
    assert any(o["id"] == order_id for o in
               client.get("/v1/driver/orders", headers=_auth(driver_token)).json()["orders"])
    status_url = f"/v1/driver/orders/centro/{order_id}/status"
    assert client.post(status_url, headers=_auth(driver_token),
                       json={"estado": "en_ruta"}).status_code == 409
    for etapa in ["aceptado", "recogido", "en_ruta"]:
        assert client.post(status_url, headers=_auth(driver_token),
                           json={"estado": etapa}).status_code == 200
    en_ruta = client.get(f"/v1/orders/centro/{order_id}/tracking", headers=_auth(driver_token)).json()
    assert en_ruta["stage"] == "en_ruta" and en_ruta["driver_assigned"] is True

    evidence_url = f"/v1/orders/centro/{order_id}/evidence"
    assert client.post(evidence_url, headers=_auth(driver_token),
                       files={"file": ("x.gif", b"GIF89a", "image/gif")}).status_code == 415
    assert client.post(evidence_url, headers=_auth(driver_token),
                       files={"file": ("x.png", b"no-es-png", "image/png")}).status_code == 415
    ok = client.post(evidence_url, headers=_auth(driver_token),
                     files={"file": ("x.png", PNG, "image/png")})
    assert ok.status_code == 200 and ok.json()["public"] is False
    assert client.post(evidence_url, headers=_auth(token),
                       files={"file": ("x.png", PNG, "image/png")}).status_code == 403

    assert client.post(status_url, headers=_auth(driver_token),
                       json={"estado": "entregado"}).status_code == 200
    assert client.post(status_url, headers=_auth(driver_token),
                       json={"estado": "entregado"}).status_code == 409


def test_pedidos_invalidos(client):
    email = _register(client)
    token = client.post("/v1/auth/login", json={
        "email": email, "password": "ClaveSegura123"}).json()["token"]
    producto = _product_id(client)
    duplicado = {"zona": "centro", "sucursal_id": 1, "items": [
        {"producto_id": producto, "cantidad": 1}, {"producto_id": producto, "cantidad": 1}]}
    assert client.post("/v1/orders", headers=_auth(token), json=duplicado).status_code == 422
    assert client.post("/v1/orders", headers=_auth(token), json={
        "zona": "centro", "sucursal_id": 999, "items": [
            {"producto_id": producto, "cantidad": 1}]}).status_code == 404
    assert client.post("/v1/orders", headers=_auth(token), json={
        "zona": "centro", "sucursal_id": 1, "items": [
            {"producto_id": 99999999, "cantidad": 1}]}).status_code == 404
    # Pedido ajeno: otro cliente no lo ve (404 para no revelar existencia).
    otro = client.post("/v1/auth/login", json={
        "email": _register(client), "password": "ClaveSegura123"}).json()["token"]
    pedido = client.post("/v1/orders", headers=_auth(token), json={
        "zona": "centro", "sucursal_id": 1, "items": [{"producto_id": producto, "cantidad": 1}]})
    order_id = pedido.json()["id"]
    assert client.get(f"/v1/orders/centro/{order_id}/tracking",
                      headers=_auth(otro)).status_code == 404
    assert client.get("/v1/orders/centro/99999999/tracking", headers=_auth(otro)).status_code == 404


def test_stock_insuficiente_revierte_pedido(client):
    from app.db import connect

    email = _register(client)
    token = client.post("/v1/auth/login", json={
        "email": email, "password": "ClaveSegura123"}).json()["token"]
    producto = _product_id(client, "sur")
    with connect("sur") as conn, conn.cursor() as cur:
        cur.execute("SELECT COUNT(*) AS n FROM pedidos")
        antes = cur.fetchone()["n"]
        cur.execute("UPDATE inventario_sucursal SET existencias=0 WHERE sucursal_id=1 AND producto_id=%s",
                    (producto,))
    respuesta = client.post("/v1/orders", headers=_auth(token), json={
        "zona": "sur", "sucursal_id": 1, "items": [{"producto_id": producto, "cantidad": 1}]})
    assert respuesta.status_code == 409
    with connect("sur") as conn, conn.cursor() as cur:
        cur.execute("SELECT COUNT(*) AS n FROM pedidos")
        assert cur.fetchone()["n"] == antes
        cur.execute("UPDATE inventario_sucursal SET existencias=5 WHERE sucursal_id=1 AND producto_id=%s",
                    (producto,))


def test_ajuste_inventario_y_metricas(client):
    _, operador = _staff_token("operador")
    producto = _product_id(client, "norte")
    ajuste = client.post("/v1/inventory/adjust", headers=_auth(operador), json={
        "zona": "norte", "sucursal_id": 1, "producto_id": producto, "delta": 3})
    assert ajuste.status_code == 200, ajuste.text
    assert client.post("/v1/inventory/adjust", headers=_auth(operador), json={
        "zona": "norte", "sucursal_id": 1, "producto_id": producto,
        "delta": -10000}).status_code == 409
    metricas = client.get("/v1/admin/metrics", headers=_auth(operador)).json()
    assert metricas["centro"]["almacenamiento_bytes"] > 0
    assert metricas["centro"]["conexiones"] >= 1
