"""DSN de PostgreSQL con TLS: verify-full exige la CA interna y no se duplica en URLs completas."""
import pytest

from app import config


@pytest.fixture(autouse=True)
def entorno_limpio(monkeypatch):
    for v in ("DB_SSLMODE", "DB_SSLROOTCERT", "DB_NORTE_URL", "DB_CENTRO_URL", "DB_CENTRO_PORT", "DB_NORTE_PORT"):
        monkeypatch.delenv(v, raising=False)
    monkeypatch.setenv("DB_USER", "u")
    monkeypatch.setenv("DB_PASSWORD", "p")
    monkeypatch.setenv("DB_CENTRO_HOST", "pg_centro")
    monkeypatch.setenv("DB_PORT", "5432")


def test_sin_tls_no_agrega_parametros():
    assert config.dsn("centro") == "postgresql://u:p@pg_centro:5432/tinacos_db"


def test_verify_full_incluye_la_ca(monkeypatch):
    monkeypatch.setenv("DB_SSLMODE", "verify-full")
    monkeypatch.setenv("DB_SSLROOTCERT", "/run/craftcito-tls/ca.crt")
    assert config.dsn("centro") == (
        "postgresql://u:p@pg_centro:5432/tinacos_db"
        "?sslmode=verify-full&sslrootcert=%2Frun%2Fcraftcito-tls%2Fca.crt")


@pytest.mark.parametrize("modo", ["verify-full", "verify-ca"])
def test_verify_sin_ca_se_rechaza(monkeypatch, modo):
    monkeypatch.setenv("DB_SSLMODE", modo)
    with pytest.raises(RuntimeError, match="DB_SSLROOTCERT"):
        config.dsn("centro")


def test_sslmode_invalido_se_rechaza(monkeypatch):
    monkeypatch.setenv("DB_SSLMODE", "obligatorio")
    with pytest.raises(RuntimeError, match="inválido"):
        config.dsn("centro")


def test_url_completa_no_duplica_parametros(monkeypatch):
    monkeypatch.setenv("DB_SSLMODE", "verify-full")
    monkeypatch.setenv("DB_SSLROOTCERT", "/ca.crt")
    monkeypatch.setenv("DB_NORTE_URL", "postgresql://u:p@h/db?sslmode=verify-full")
    resultado = config.dsn("norte")
    assert resultado.count("sslmode=") == 1
    assert "sslrootcert=%2Fca.crt" in resultado


def test_una_sola_base_mongo_por_omision(monkeypatch):
    monkeypatch.delenv("MONGO_DB", raising=False)
    assert config.mongo_db() == "craftcito_analytics"
