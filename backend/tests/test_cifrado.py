"""Cifrado AES-256-GCM de evidencias en reposo."""
import pytest

from app import cifrado


@pytest.fixture
def llave(monkeypatch):
    monkeypatch.setenv("EVIDENCE_KEY", cifrado.generar_llave())


def test_ida_y_vuelta_y_nonce_distinto(llave):
    foto = b"\x89PNG\r\n\x1a\n" + b"pixeles" * 50
    uno, dos = cifrado.cifrar(foto, b"centro:7"), cifrado.cifrar(foto, b"centro:7")
    assert uno != dos and foto not in uno
    assert cifrado.descifrar(uno, b"centro:7") == foto


def test_detecta_alteracion_y_contexto_distinto(llave):
    blob = bytearray(cifrado.cifrar(b"evidencia", b"sur:1"))
    with pytest.raises(cifrado.CifradoError):
        cifrado.descifrar(bytes(blob), b"sur:2")
    blob[-1] ^= 0x01
    with pytest.raises(cifrado.CifradoError):
        cifrado.descifrar(bytes(blob), b"sur:1")


def test_formato_y_llave_invalidos(monkeypatch):
    monkeypatch.setenv("EVIDENCE_KEY", "corta")
    with pytest.raises(cifrado.CifradoError):
        cifrado.cifrar(b"x")
    monkeypatch.setenv("EVIDENCE_KEY", cifrado.generar_llave())
    with pytest.raises(cifrado.CifradoError):
        cifrado.descifrar(b"no-cifrado")
