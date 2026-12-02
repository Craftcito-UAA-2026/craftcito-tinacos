"""Cuentas de servicio: configuración de producción y reglas de verificación al arrancar.

El comportamiento contra PostgreSQL y MongoDB reales se prueba en
tests/infra/test_separacion_credenciales.sh.
"""
import pytest

from app import config
from scripts import verificar_cuentas as v


@pytest.fixture
def produccion(monkeypatch):
    for var in ("DB_SSLMODE", "DB_SSLROOTCERT", "MONGO_URL", "DB_NORTE_URL", "DB_CENTRO_URL", "DB_SUR_URL"):
        monkeypatch.delenv(var, raising=False)
    monkeypatch.setenv("ENTORNO", "produccion")
    for prefijo in ("DB", "MONGO"):
        monkeypatch.setenv(f"{prefijo}_USER", "servicio")
        monkeypatch.setenv(f"{prefijo}_PASSWORD", "clave")
    return monkeypatch


@pytest.mark.parametrize("zona", config.ZONES)
def test_url_por_zona_rechazada_en_produccion(produccion, zona):
    assert "servicio:clave@" in config.dsn(zona)
    # Incluso si la URL pide verify-full: traería su propia cuenta.
    produccion.setenv(f"DB_{zona.upper()}_URL", "postgresql://adm:secreta@h/db?sslmode=verify-full")
    with pytest.raises(RuntimeError, match="no se permite en producción") as error:
        config.dsn(zona)
    assert "secreta" not in str(error.value)


def test_url_de_mongo_rechazada_en_produccion(produccion):
    assert "servicio:clave@" in config.mongo_uri()
    produccion.setenv("MONGO_URL", "mongodb://root:secreta@h/")
    with pytest.raises(RuntimeError, match="no se permite en producción"):
        config.mongo_uri()


@pytest.mark.parametrize("variable", ["USER", "PASSWORD"])
@pytest.mark.parametrize("valor", [None, "", "   "])
def test_credenciales_obligatorias_en_produccion(produccion, variable, valor):
    for prefijo, conectar in (("DB", lambda: config.dsn("norte")), ("MONGO", config.mongo_uri)):
        if valor is None:
            produccion.delenv(f"{prefijo}_{variable}")
        else:
            produccion.setenv(f"{prefijo}_{variable}", valor)
        with pytest.raises(RuntimeError, match="obligatorias"):
            conectar()


@pytest.mark.parametrize("modo", ["disable", "allow", "prefer", "require", "verify-ca", ""])
def test_en_produccion_solo_verify_full(produccion, modo):
    produccion.setenv("DB_SSLROOTCERT", "/ca.crt")
    produccion.setenv("DB_SSLMODE", modo)
    with pytest.raises(RuntimeError, match="verify-full"):
        config.dsn("norte")
    produccion.setenv("DB_SSLMODE", "verify-full")
    assert "sslmode=verify-full" in config.dsn("norte")


API = {"usuario": "x", "administrativa": False, "ddl": False, "lee_usuarios": True, "crea_pedidos": True, "marca_outbox": True}
WORKER = {**API, "lee_usuarios": False, "crea_pedidos": False}


@pytest.mark.parametrize("servicio, fila, esperado", [
    ("api", API, None),
    ("worker", WORKER, None),
    ("api", {**API, "administrativa": True}, "administrativa"),
    ("worker", {**WORKER, "administrativa": True}, "administrativa"),
    ("api", {**API, "ddl": True}, "DDL"),
    ("api", WORKER, "no es la cuenta de la API"),
    ("worker", API, "ajenos al outbox"),
    ("worker", {**WORKER, "marca_outbox": False}, "no puede marcar"),
])
def test_reglas_de_postgres(servicio, fila, esperado):
    problemas = v.problemas_postgres(servicio, fila)
    assert (problemas == []) if esperado is None else any(esperado in p for p in problemas)


def test_reglas_de_mongo():
    propio = {"resource": {"db": "base", "collection": "eventos"}, "actions": ["insert"]}
    assert v.problemas_mongo([propio], "base") == []
    assert v.problemas_mongo([propio, {"resource": {"cluster": True}, "actions": ["shutdown"]}], "base")
    assert v.problemas_mongo([{"resource": {"db": "", "collection": ""}, "actions": ["find"]}], "base")
    assert v.problemas_mongo([], "base")


def test_main_rechaza_configuracion_invalida_sin_mostrar_secretos(produccion, capsys):
    produccion.setenv("DB_NORTE_URL", "postgresql://adm:secreta@h/db")
    assert v.main(["api"]) == 1
    salida = capsys.readouterr()
    assert "CUENTA RECHAZADA (api)" in salida.err and "secreta" not in salida.err + salida.out
    assert v.main([]) == 2
