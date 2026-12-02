"""Endurecimiento para publicar en internet: límite de intentos, TLS a PostgreSQL,
CORS de producción y cabeceras de seguridad de la API."""
import pytest
from fastapi.testclient import TestClient

from app import config, limite
from app.main import app


class Reloj:
    def __init__(self):
        self.t = 0.0

    def __call__(self):
        return self.t


def test_ventana_deslizante_bloquea_y_libera():
    reloj = Reloj()
    v = limite.Ventana(3, 60, reloj=reloj)
    for _ in range(3):
        assert v.excedido("1.2.3.4") is None
        v.registrar("1.2.3.4")
    espera = v.excedido("1.2.3.4")
    assert espera is not None and 1 <= espera <= 60
    assert v.excedido("5.6.7.8") is None          # otra IP no se ve afectada
    reloj.t = 61
    assert v.excedido("1.2.3.4") is None          # la ventana ya pasó
    v.registrar("x")
    v.limpiar("x")
    assert v.excedido("x") is None


def test_login_responde_429_con_retry_after(monkeypatch):
    ventana = limite.Ventana(1, 60)
    ventana.registrar("testclient")                # ya gastó su único intento
    monkeypatch.setattr(limite, "por_ip", ventana)
    r = TestClient(app).post("/v1/auth/login", json={"email": "a@b.mx", "password": "x"})
    assert r.status_code == 429 and int(r.headers["Retry-After"]) >= 1
    r = TestClient(app).post("/v1/auth/register",
                             json={"nombre": "Ana", "email": "a@b.mx", "password": "ClaveSegura123"})
    assert r.status_code == 429


def test_cuenta_bloqueada_tras_fallos(monkeypatch):
    fallos = limite.Ventana(2, 900)
    monkeypatch.setattr(limite, "fallos_por_cuenta", fallos)
    fallos.registrar("ana@b.mx")
    fallos.registrar("ana@b.mx")
    with pytest.raises(Exception) as err:
        limite.cuenta_bloqueada("ana@b.mx")
    assert getattr(err.value, "status_code", None) == 429
    limite.cuenta_bloqueada("otro@b.mx")           # otra cuenta sigue libre


def test_dsn_con_tls_y_url_completa(monkeypatch):
    monkeypatch.setenv("DB_SSLMODE", "require")
    monkeypatch.delenv("DB_CENTRO_URL", raising=False)
    assert config.dsn("centro").endswith("/tinacos_db?sslmode=require")
    monkeypatch.setenv("DB_NORTE_URL", "postgresql://u:p@db.interno:5432/tinacos_db")
    assert config.dsn("norte") == "postgresql://u:p@db.interno:5432/tinacos_db?sslmode=require"
    monkeypatch.setenv("DB_NORTE_URL", "postgresql://u:p@h/db?sslmode=verify-full")
    assert config.dsn("norte").count("sslmode=") == 1
    monkeypatch.setenv("MONGO_URL", "mongodb+srv://u:p@cluster/x")
    assert config.mongo_uri() == "mongodb+srv://u:p@cluster/x"


def test_cors_de_produccion_exige_https(monkeypatch):
    monkeypatch.setenv("ENTORNO", "produccion")
    monkeypatch.setenv("CORS_ORIGINS", "*")
    with pytest.raises(RuntimeError):
        config.cors_origins()
    monkeypatch.setenv("CORS_ORIGINS", "http://craftcito.vercel.app")
    with pytest.raises(RuntimeError):
        config.cors_origins()
    monkeypatch.setenv("CORS_ORIGINS", "https://craftcito.vercel.app")
    assert config.cors_origins() == ["https://craftcito.vercel.app"]
    monkeypatch.setenv("ENTORNO", "desarrollo")
    monkeypatch.setenv("CORS_ORIGINS", "http://localhost:8085")
    assert config.cors_origins() == ["http://localhost:8085"]


def test_cabeceras_de_seguridad_y_hsts_tras_proxy():
    c = TestClient(app)
    r = c.get("/v1/sim/estado")
    assert r.headers["X-Content-Type-Options"] == "nosniff"
    assert r.headers["X-Frame-Options"] == "DENY"
    assert r.headers["Cache-Control"] == "no-store"
    assert "Strict-Transport-Security" not in r.headers
    r = c.get("/v1/sim/estado", headers={"X-Forwarded-Proto": "https"})
    assert r.headers["Strict-Transport-Security"].startswith("max-age=")
