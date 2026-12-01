"""Configuración compartida de pruebas.

Con CRAFTCITO_TEST_DB=1 todas las pruebas de integración apuntan al entorno
efímero de compose.test.yaml (puertos 55433-55435), nunca a la base de desarrollo.
"""
import os

import pytest

# Las pruebas hacen muchos inicios de sesión desde la misma IP ("testclient"):
# el límite real se prueba aparte en test_seguridad_internet.py.
os.environ.setdefault("LIMITE_LOGIN_POR_MINUTO", "100000")
os.environ.setdefault("LIMITE_FALLOS_CUENTA", "100000")

TEST_ENV = {
    "DB_USER": os.getenv("TEST_DB_USER", "craftcito_test"),
    "DB_PASSWORD": os.getenv("TEST_DB_PASSWORD", "solo_pruebas_locales"),
    "DB_NORTE_HOST": "127.0.0.1", "DB_CENTRO_HOST": "127.0.0.1", "DB_SUR_HOST": "127.0.0.1",
    "DB_NORTE_PORT": "55433", "DB_CENTRO_PORT": "55434", "DB_SUR_PORT": "55435",
    "JWT_SECRET": "prueba-integracion-" + "x" * 40,
    # Llave de prueba fija (32 bytes en cero): solo para el entorno efímero.
    "EVIDENCE_KEY": "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=",
}


@pytest.fixture(scope="session", autouse=True)
def entorno_bd_pruebas():
    if os.getenv("CRAFTCITO_TEST_DB") != "1":
        yield
        return
    previous = {k: os.environ.get(k) for k in TEST_ENV}
    os.environ.update(TEST_ENV)
    yield
    for key, value in previous.items():
        if value is None:
            os.environ.pop(key, None)
        else:
            os.environ[key] = value
