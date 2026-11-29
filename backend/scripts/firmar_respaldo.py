"""Firma y verificación de integridad de respaldos con Ed25519 (llave pública/privada).

    python -m scripts.firmar_respaldo generar --dir runtime/llaves
    python -m scripts.firmar_respaldo firmar  --llave runtime/llaves/respaldo.key archivo.sql.gz
    python -m scripts.firmar_respaldo verificar --publica runtime/llaves/respaldo.pub archivo.sql.gz

La firma (archivo.sql.gz.sig) prueba que el respaldo no cambió desde que lo firmó
quien posee la llave privada. La llave privada se guarda fuera de Git (runtime/).
"""
from __future__ import annotations

import argparse
import hashlib
import sys
from pathlib import Path

from cryptography.exceptions import InvalidSignature
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey, Ed25519PublicKey


class FirmaInvalidaError(Exception):
    """El archivo fue modificado o la firma no corresponde a la llave pública."""


def _resumen(archivo: Path) -> bytes:
    """SHA-256 por bloques: permite firmar respaldos grandes sin cargarlos en memoria."""
    sha = hashlib.sha256()
    with archivo.open("rb") as handle:
        for bloque in iter(lambda: handle.read(1 << 20), b""):
            sha.update(bloque)
    return sha.digest()


def generar(directorio: Path) -> tuple[Path, Path]:
    directorio.mkdir(parents=True, exist_ok=True)
    privada = Ed25519PrivateKey.generate()
    ruta_priv, ruta_pub = directorio / "respaldo.key", directorio / "respaldo.pub"
    ruta_priv.write_bytes(privada.private_bytes(
        serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8,
        serialization.NoEncryption()))
    ruta_priv.chmod(0o600)
    ruta_pub.write_bytes(privada.public_key().public_bytes(
        serialization.Encoding.PEM, serialization.PublicFormat.SubjectPublicKeyInfo))
    return ruta_priv, ruta_pub


def firmar(archivo: Path, llave: Path) -> Path:
    privada = serialization.load_pem_private_key(llave.read_bytes(), password=None)
    if not isinstance(privada, Ed25519PrivateKey):
        raise TypeError("Se esperaba una llave Ed25519")
    firma = archivo.with_name(archivo.name + ".sig")
    firma.write_bytes(privada.sign(_resumen(archivo)))
    return firma


def verificar(archivo: Path, publica: Path) -> None:
    llave = serialization.load_pem_public_key(publica.read_bytes())
    if not isinstance(llave, Ed25519PublicKey):
        raise TypeError("Se esperaba una llave Ed25519")
    try:
        llave.verify(archivo.with_name(archivo.name + ".sig").read_bytes(), _resumen(archivo))
    except (InvalidSignature, FileNotFoundError) as exc:
        raise FirmaInvalidaError(f"{archivo.name}: firma inválida o ausente") from exc


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="accion", required=True)
    sub.add_parser("generar").add_argument("--dir", type=Path, default=Path("runtime/llaves"))
    f = sub.add_parser("firmar")
    f.add_argument("--llave", type=Path, required=True)
    f.add_argument("archivo", type=Path)
    v = sub.add_parser("verificar")
    v.add_argument("--publica", type=Path, required=True)
    v.add_argument("archivo", type=Path)
    args = parser.parse_args(argv)
    if args.accion == "generar":
        print("Llaves creadas:", *generar(args.dir))
    elif args.accion == "firmar":
        print("Firma:", firmar(args.archivo, args.llave))
    else:
        try:
            verificar(args.archivo, args.publica)
        except FirmaInvalidaError as exc:
            print("NO VÁLIDO:", exc)
            return 1
        print("Íntegro: la firma corresponde al respaldo")
    return 0


if __name__ == "__main__":
    sys.exit(main())
