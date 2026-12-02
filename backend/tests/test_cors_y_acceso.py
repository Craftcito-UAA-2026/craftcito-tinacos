"""CORS, cabeceras y control de acceso sin base de datos (auditoría ZAP 2026-12-01).

Complementa test_seguridad_internet.py:
- CORS: un origen no autorizado no recibe Access-Control-Allow-Origin ni pasa el preflight.
- La autenticación no depende de CORS: sin token, con token falso, con `alg: none` o
  vencido, las rutas protegidas responden 401 aunque el origen sea el permitido.
- Cabeceras: HSTS una sola vez y Cache-Control no-store también en respuestas de error.
"""
from datetime import datetime, timedelta, timezone

import jwt
import pytest
from fastapi.testclient import TestClient

from app.config import cors_origins, jwt_secret
from app.main import app

ORIGEN_PERMITIDO = cors_origins()[0]
ORIGEN_AJENO = "https://atacante.example"

RUTAS_PROTEGIDAS = [
    ("GET", "/v1/auth/me"),
    ("GET", "/v1/orders/me"),
    ("GET", "/v1/admin/overview"),
    ("GET", "/v1/admin/orders"),
    ("GET", "/v1/admin/metrics"),
    ("GET", "/v1/driver/orders"),
    ("GET", "/v1/sim/flota"),
    ("POST", "/v1/inventory/adjust"),
    ("POST", "/v1/orders"),
]


@pytest.fixture(autouse=True)
def clave_jwt(monkeypatch):
    """Sin BD efímera no hay JWT_SECRET; se fija uno de prueba solo para este módulo."""
    import os
    if len(os.environ.get("JWT_SECRET", "")) < 32:
        monkeypatch.setenv("JWT_SECRET", "prueba-cors-" + "y" * 40)


@pytest.fixture
def cliente():
    return TestClient(app)


def test_preflight_de_origen_permitido(cliente):
    r = cliente.options("/v1/orders", headers={
        "Origin": ORIGEN_PERMITIDO,
        "Access-Control-Request-Method": "POST",
        "Access-Control-Request-Headers": "authorization,content-type",
    })
    assert r.status_code == 200
    assert r.headers["access-control-allow-origin"] == ORIGEN_PERMITIDO
    assert "access-control-allow-credentials" not in r.headers


def test_preflight_de_origen_ajeno_se_rechaza(cliente):
    r = cliente.options("/v1/orders", headers={
        "Origin": ORIGEN_AJENO,
        "Access-Control-Request-Method": "POST",
        "Access-Control-Request-Headers": "authorization,content-type",
    })
    assert r.status_code == 400
    assert "access-control-allow-origin" not in r.headers


@pytest.mark.parametrize("metodo", ["PUT", "PATCH"])
def test_preflight_de_edicion_de_promociones(cliente, metodo):
    r = cliente.options("/v1/admin/promotions/bombas-10", headers={
        "Origin": ORIGEN_PERMITIDO, "Access-Control-Request-Method": metodo,
        "Access-Control-Request-Headers": "authorization,content-type"})
    assert r.status_code == 200 and metodo in r.headers["access-control-allow-methods"]


def test_metodo_no_permitido_en_preflight(cliente):
    r = cliente.options("/v1/orders", headers={
        "Origin": ORIGEN_PERMITIDO, "Access-Control-Request-Method": "DELETE"})
    assert r.status_code == 400


def test_peticion_simple_de_origen_ajeno_no_recibe_permiso(cliente):
    r = cliente.get("/health", headers={"Origin": ORIGEN_AJENO})
    assert "access-control-allow-origin" not in r.headers
    r = cliente.get("/health", headers={"Origin": ORIGEN_PERMITIDO})
    assert r.headers["access-control-allow-origin"] == ORIGEN_PERMITIDO
    assert "*" not in r.headers["access-control-allow-origin"]


@pytest.mark.parametrize(("metodo", "ruta"), RUTAS_PROTEGIDAS)
def test_rutas_protegidas_sin_token_responden_401(cliente, metodo, ruta):
    r = cliente.request(metodo, ruta, headers={"Origin": ORIGEN_PERMITIDO}, json={})
    assert r.status_code == 401


def _token(clave: str, **extra) -> str:
    claims = {"sub": "1", "role": "admin",
              "exp": datetime.now(timezone.utc) + timedelta(hours=1)} | extra
    return jwt.encode(claims, clave, algorithm="HS256")


@pytest.mark.parametrize("token", [
    "no-es-un-jwt",
    _token("clave-equivocada-de-al-menos-32-caracteres!!"),
    jwt.encode({"sub": "1", "role": "admin"}, None, algorithm="none"),
])
def test_tokens_falsificados_responden_401(cliente, token):
    r = cliente.get("/v1/admin/overview", headers={"Authorization": f"Bearer {token}"})
    assert r.status_code == 401


def test_token_vencido_responde_401(cliente):
    vencido = _token(jwt_secret(), exp=datetime.now(timezone.utc) - timedelta(minutes=1))
    r = cliente.get("/v1/auth/me", headers={"Authorization": f"Bearer {vencido}"})
    assert r.status_code == 401


def test_sin_token_tampoco_con_origen_permitido(cliente):
    """CORS solo decide qué navegador puede LEER la respuesta; no autentica."""
    r = cliente.get("/v1/orders/me", headers={"Origin": ORIGEN_PERMITIDO})
    assert r.status_code == 401
    assert r.headers["access-control-allow-origin"] == ORIGEN_PERMITIDO


@pytest.mark.parametrize("ruta", ["/health", "/v1/no-existe", "/v1/auth/me"])
def test_hsts_una_sola_vez_y_no_store_tambien_en_errores(cliente, ruta):
    r = cliente.get(ruta, headers={"X-Forwarded-Proto": "https"})
    assert len(r.headers.get_list("strict-transport-security")) == 1
    assert r.headers["cache-control"] == "no-store"
    assert r.headers["x-content-type-options"] == "nosniff"
