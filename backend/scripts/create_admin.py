"""Crear UNA cuenta admin local desde la terminal del servidor.

Uso: docker compose exec api python -m scripts.create_admin
No imprime contraseñas, ni crea usuarios privilegiados desde registro público.
"""
from getpass import getpass
import re

from app.auth import hash_password
from app.db import connect


def main() -> None:
    email = input("Correo del administrador: ").strip().lower()
    if not re.fullmatch(r"[^@\s]+@[^@\s]+\.[^@\s]+", email):
        raise SystemExit("Correo inválido; no se realizaron cambios")
    nombre = input("Nombre del administrador: ").strip()
    if len(nombre) < 2:
        raise SystemExit("Nombre demasiado corto; no se realizaron cambios")
    with connect("centro") as conn, conn.cursor() as cur:
        cur.execute("SELECT rol FROM usuarios WHERE email=%s", (email,))
        if cur.fetchone():
            raise SystemExit(
                "El correo ya existe. No se elevan privilegios automáticamente."
            )
    password = getpass("Nueva contraseña (mín. 12 caracteres): ")
    confirm = getpass("Confirmar contraseña: ")
    if len(password) < 12 or password != confirm:
        raise SystemExit("Contraseñas inválidas o diferentes; no se guardó nada")
    hashed = hash_password(password)
    with connect("centro") as conn, conn.cursor() as cur:
        cur.execute(
            """INSERT INTO usuarios(nombre,email,password_hash,rol)
               VALUES (%s,%s,%s,'admin')""",
            (nombre, email, hashed),
        )
    print("Administrador registrado. Inicia sesión desde Flutter.")


if __name__ == "__main__":
    main()
