"""Test de integración REAL con PostgreSQL; requiere un entorno de demo aislado.

Ejecutar solo después de Docker y semilla:
    CRAFTCITO_TEST_DB=1 pytest -q tests/test_postgres_concurrency.py

No ejecutar contra datos de una empresa o un entorno compartido.
"""
import os
from concurrent.futures import ThreadPoolExecutor

import pytest

pytestmark = pytest.mark.skipif(
    os.getenv("CRAFTCITO_TEST_DB") != "1",
    reason="Requiere PostgreSQL real y permiso explícito de prueba",
)


def test_dos_compradores_ultimo_tinaco():
    import psycopg
    from app.db import connect

    with connect("centro") as conn, conn.cursor() as cur:
        cur.execute("SELECT existencias FROM inventario_sucursal WHERE sucursal_id=1 AND producto_id=1")
        original = cur.fetchone()["existencias"]
        cur.execute("UPDATE inventario_sucursal SET existencias=1 WHERE sucursal_id=1 AND producto_id=1")

    def try_purchase() -> bool:
        try:
            with connect("centro") as conn, conn.cursor() as cur:
                cur.execute("""INSERT INTO pedidos(cliente_usuario_id,sucursal_id,zona,total)
                               VALUES (0,1,'centro',100) RETURNING id""")
                number = cur.fetchone()["id"]
                cur.execute("""INSERT INTO detalle_pedido(pedido_id,producto_id,cantidad,precio_unitario)
                               VALUES (%s,1,1,100)""", (number,))
            return True
        except psycopg.Error as exc:
            if exc.sqlstate == "P0001":
                return False
            raise

    try:
        with ThreadPoolExecutor(max_workers=2) as pool:
            results = list(pool.map(lambda _: try_purchase(), range(2)))
        assert sorted(results) == [False, True], "Solo uno debe comprar la última unidad"
        with connect("centro") as conn, conn.cursor() as cur:
            cur.execute("SELECT existencias FROM inventario_sucursal WHERE sucursal_id=1 AND producto_id=1")
            assert cur.fetchone()["existencias"] == 0
    finally:
        # Restaurar el stock y limpiar pedidos sintéticos de prueba.
        with connect("centro") as conn, conn.cursor() as cur:
            cur.execute("DELETE FROM movimientos_inventario WHERE pedido_id IN (SELECT id FROM pedidos WHERE cliente_usuario_id=0)")
            cur.execute("DELETE FROM pedidos WHERE cliente_usuario_id=0")
            cur.execute("UPDATE inventario_sucursal SET existencias=%s WHERE sucursal_id=1 AND producto_id=1", (original,))
