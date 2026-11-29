"""Cifrado simétrico de archivos sensibles en reposo (fotos de evidencia).

AES-256-GCM: confidencialidad + integridad (la etiqueta GCM detecta cualquier
alteración). Formato en disco: b"CRF1" | nonce (12 bytes) | texto cifrado+etiqueta.
La llave se entrega por la variable EVIDENCE_KEY (32 bytes en base64 URL-safe);
nunca se escribe en el código ni en el repositorio.
"""
import base64
import os

from cryptography.exceptions import InvalidTag
from cryptography.hazmat.primitives.ciphers.aead import AESGCM

CABECERA = b"CRF1"


class CifradoError(Exception):
    """Llave ausente, archivo con formato desconocido o contenido alterado."""


def _llave() -> bytes:
    valor = os.environ.get("EVIDENCE_KEY", "")
    try:
        llave = base64.urlsafe_b64decode(valor.encode())
    except (ValueError, TypeError) as exc:
        raise CifradoError("EVIDENCE_KEY no es base64 válido") from exc
    if len(llave) != 32:
        raise CifradoError("Configura EVIDENCE_KEY con 32 bytes aleatorios en base64")
    return llave


def cifrar(datos: bytes, contexto: bytes = b"evidencia") -> bytes:
    nonce = os.urandom(12)
    return CABECERA + nonce + AESGCM(_llave()).encrypt(nonce, datos, contexto)


def descifrar(blob: bytes, contexto: bytes = b"evidencia") -> bytes:
    if not blob.startswith(CABECERA) or len(blob) < len(CABECERA) + 12 + 16:
        raise CifradoError("Formato de archivo cifrado desconocido")
    nonce = blob[4:16]
    try:
        return AESGCM(_llave()).decrypt(nonce, blob[16:], contexto)
    except InvalidTag as exc:
        raise CifradoError("El archivo fue alterado o la llave no corresponde") from exc


def generar_llave() -> str:
    """Llave nueva para EVIDENCE_KEY: python -c 'from app.cifrado import generar_llave as g; print(g())'"""
    return base64.urlsafe_b64encode(AESGCM.generate_key(bit_length=256)).decode()
