"""Pruebas de aislamiento por rol; no requieren PostgreSQL real."""
import pytest
from fastapi.testclient import TestClient

from app.auth import current_user
from app.main import app


@pytest.fixture
def client():
    app.dependency_overrides.clear()
    with TestClient(app) as test_client:
        yield test_client
    app.dependency_overrides.clear()


@pytest.mark.parametrize("endpoint", [
    "/v1/auth/me",
    "/v1/admin/overview",
    "/v1/admin/orders",
    "/v1/admin/drivers",
    "/v1/driver/orders",
])
def test_endpoints_protegidos_sin_token(client, endpoint):
    assert client.get(endpoint).status_code == 401


def test_cliente_no_accede_a_admin_ni_repartidor(client):
    app.dependency_overrides[current_user] = lambda: {
        "id": 1, "rol": "cliente", "nombre": "Prueba", "email": "prueba@example.org"}
    assert client.get("/v1/admin/overview").status_code == 403
    assert client.get("/v1/admin/drivers").status_code == 403
    assert client.get("/v1/driver/orders").status_code == 403


def test_repartidor_no_accede_a_admin_ni_compra(client):
    app.dependency_overrides[current_user] = lambda: {
        "id": 10, "rol": "repartidor", "nombre": "Demo", "email": "demo@example.org"}
    assert client.get("/v1/admin/overview").status_code == 403
    order = {"zona": "centro", "sucursal_id": 1,
             "items": [{"producto_id": 1, "cantidad": 1}]}
    assert client.post("/v1/orders", json=order).status_code == 403


def test_admin_no_compra_como_cliente(client):
    app.dependency_overrides[current_user] = lambda: {
        "id": 2, "rol": "admin", "nombre": "Demo", "email": "demo@example.org"}
    order = {"zona": "centro", "sucursal_id": 1,
             "items": [{"producto_id": 1, "cantidad": 1}]}
    assert client.post("/v1/orders", json=order).status_code == 403
