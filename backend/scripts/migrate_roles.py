"""Migración idempotente de roles y asignación de repartidores.

La ejecuta el servicio `migraciones` de Compose (una sola vez por despliegue, con la cuenta
administrativa). No elimina datos ni pedidos.
"""
from app.config import ZONES
from app.db import connect
from app import promociones
from scripts.catalogo_demo import migrar_ficha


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
            # Simulador de entregas: esquina destino del mapa y código para entregar.
            cur.execute(
                """ALTER TABLE entregas ADD COLUMN IF NOT EXISTS destino_nodo SMALLINT
                   CHECK (destino_nodo BETWEEN 0 AND 48)"""
            )
            cur.execute(
                """ALTER TABLE entregas ADD COLUMN IF NOT EXISTS codigo_entrega TEXT
                   CHECK (codigo_entrega ~ '^[0-9]{4}$')"""
            )
            cur.execute(
                """CREATE INDEX IF NOT EXISTS idx_entregas_activas
                   ON entregas(estado) WHERE estado IN ('sin_asignar','aceptado','recogido','en_ruta')"""
            )
            # Ficha de producto (descripción, marca, imagen, especificaciones): solo ADD COLUMN.
            migrar_ficha(cur)
            # Promociones, precios históricos por línea e idempotencia de pedidos (solo ADD).
            promociones.migrar(cur)
        print(f"Migración de roles terminada: {zone}")


if __name__ == "__main__":
    migrate()
