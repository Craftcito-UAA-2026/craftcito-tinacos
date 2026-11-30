"""Ejemplo aislado de AES-GCM y firma Ed25519 con claves EFÍMERAS.

No almacenar llaves, tokens ni texto sensible en el repositorio. Para producción
las claves se administrarán mediante un servicio de secretos/almacén seguro.
"""
from cryptography.hazmat.primitives.ciphers.aead import AESGCM
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
import os


def demonstrate():
    original = b"Entrega simulada de tinaco, prueba de integridad"
    key = AESGCM.generate_key(bit_length=256)
    nonce = os.urandom(12)
    ciphertext = AESGCM(key).encrypt(nonce, original, b"craftcito-v1")
    assert AESGCM(key).decrypt(nonce, ciphertext, b"craftcito-v1") == original

    private_key = Ed25519PrivateKey.generate()
    signature = private_key.sign(ciphertext)
    private_key.public_key().verify(signature, ciphertext)
    print("AES-GCM y Ed25519: demostración de cifrado/integridad correcta")

if __name__ == "__main__":
    demonstrate()
