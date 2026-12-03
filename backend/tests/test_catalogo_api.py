"""Contrato del catálogo: compatible con cliente antiguo y paginación segura."""
from decimal import Decimal

import pytest
from fastapi.testclient import TestClient
import app.main as main


class FakeDb:
    def __init__(self):
        self.executions = []
        self.rows = []

    def __enter__(self):
        return self

    def __exit__(self, *_args):
        return None

    def cursor(self):
        return self

    def execute(self, sql, params):
        self.executions.append((sql, params))
        if "COUNT(*) AS total" in sql:
            self.rows = [{"total": 39}]
        elif "COUNT(DISTINCT p.id)" in sql:
            self.rows = [{"nombre": "Tubería PVC hidráulico", "productos": 30}]
        else:
            self.rows = [{
                "id": 13, "sku": "HID-PVC-0001",
                "nombre": "Tubo PVC hidráulico 1/2 pulg",
                "precio": Decimal("90.00"), "existencias": 50,
                "sucursal_id": 1, "categoria": "Tubería PVC hidráulico",
                "precio_final": Decimal("90.00"), "promo_codigo": None, "promo_nombre": None,
                "promo_porcentaje": None,
            }]

    def fetchone(self):
        return self.rows[0]

    def fetchall(self):
        return self.rows


@pytest.fixture
def fake_db(monkeypatch):
    db = FakeDb()
    monkeypatch.setattr(main, "connect", lambda _zona: db)
    return db


def test_catalogo_antiguo_sin_paginacion(fake_db):
    response = TestClient(main.app).get("/v1/products?zona=centro")
    assert response.status_code == 200
    assert "pagination" not in response.json()
    assert response.json()["products"][0]["precio"] == 90.0
    assert len(fake_db.executions) == 1
    assert "LIMIT %s OFFSET" not in fake_db.executions[0][0]   # sin paginación (LIMIT 1 es de la promoción)


def test_busqueda_categorias_y_paginacion(fake_db):
    response = TestClient(main.app).get(
        "/v1/products",
        params={"zona": "centro", "q": "tubo",
                "categoria": "Tubería PVC hidráulico", "page": 2, "page_size": 10},
    )
    assert response.status_code == 200
    assert response.json()["pagination"] == {
        "page": 2, "page_size": 10, "total": 39, "total_pages": 4,
        "has_next": True,
    }
    assert len(fake_db.executions) == 2
    assert " ILIKE " in fake_db.executions[0][0]
    assert " LIMIT %s OFFSET %s" in fake_db.executions[1][0]
    assert fake_db.executions[1][1] == [
        "centro", "%tubo%", "%tubo%", "%tubo%", "%tubo%", "Tubería PVC hidráulico", 10, 10,
    ]
    assert "p.marca ILIKE" in fake_db.executions[0][0]


def test_busqueda_escapa_comodines(fake_db):
    TestClient(main.app).get("/v1/products", params={"zona": "sur", "q": "50%_x"})
    assert fake_db.executions[0][1][1] == r"%50\%\_x%"


def test_respuesta_incluye_ficha(fake_db):
    fake_db.rows = []
    original = fake_db.execute

    def con_ficha(sql, params):
        original(sql, params)
        if "SELECT p.id" in sql:
            fake_db.rows[0].update(descripcion="Tubo", marca="Tubonorte",
                                   imagen="assets/productos/tub-pvc12.svg",
                                   especificaciones=[["Diámetro", "1/2 pulg"]])
    fake_db.execute = con_ficha
    producto = TestClient(main.app).get("/v1/products?zona=centro").json()["products"][0]
    assert producto["marca"] == "Tubonorte"
    assert producto["especificaciones"] == [["Diámetro", "1/2 pulg"]]
    assert "p.descripcion" in fake_db.executions[0][0]


@pytest.mark.parametrize("query", ["page=0", "page_size=101", "zona=oriente"])
def test_parametros_invalidos_rechazados(fake_db, query):
    response = TestClient(main.app).get(f"/v1/products?{query}")
    assert response.status_code == 422
    assert fake_db.executions == []


def test_categorias_por_zona(fake_db):
    response = TestClient(main.app).get("/v1/categories?zona=norte")
    assert response.status_code == 200
    assert response.json()["categories"] == [
        {"nombre": "Tubería PVC hidráulico", "productos": 30},
    ]
    assert fake_db.executions[0][1] == ("norte",)
