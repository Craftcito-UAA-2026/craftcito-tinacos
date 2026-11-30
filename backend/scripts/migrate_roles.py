"""Migración idempotente de roles y asignación de repartidores.

Se ejecuta al iniciar el contenedor API. No elimina datos ni pedidos.
"""
from app.config import ZONES
from app.db import connect


def migrate() -> None:
    for zone in ZONES:
        with connect(zone) as conn, conn.cursor() as cur:
            # El esquema original solo permitía cliente, operador y admin.
            cur.execute(
                "ALTER TABLE usuarios DROP CONSTRAINT IF EXISTS usuarios_rol_check"
            )
            cur.execute(
                """ALTER TABLE usuarios ADD CONSTRAINT usuarios_rol_check
                   CHECK (rol IN ('cliente', 'repartidor', 'operador', 'admin'))"""
            )
            cur.execute(
                """ALTER TABLE entregas ADD COLUMN IF NOT EXISTS
                   repartidor_usuario_id BIGINT"""
            )
            cur.execute(
                """CREATE INDEX IF NOT EXISTS idx_entregas_repartidor_usuario
                   ON entregas(repartidor_usuario_id)
                   WHERE repartidor_usuario_id IS NOT NULL"""
            )
        print(f"Migración de roles terminada: {zone}")


if __name__ == "__main__":
    migrate()
