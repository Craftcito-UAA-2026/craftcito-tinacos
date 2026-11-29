"""Generador de pedidos sintéticos: reparto por zona y pedidos coherentes."""
import random
from datetime import datetime, timezone

from scripts.cargar_pedidos_sinteticos import PESO_ZONA, generar_pedidos, repartir


def test_reparto_exacto_y_proporcional():
    cuotas = repartir(100_000)
    assert sum(cuotas.values()) == 100_000
    assert cuotas["centro"] > cuotas["norte"] > cuotas["sur"]
    assert abs(cuotas["norte"] - 100_000 * PESO_ZONA["norte"]) <= 1


def test_pedidos_coherentes_y_reproducibles():
    productos = [(1, 100.0), (2, 250.5), (3, 80.0)]
    inicio = datetime(2026, 1, 1, tzinfo=timezone.utc)
    uno = generar_pedidos(50, productos, random.Random(7), inicio)
    dos = generar_pedidos(50, productos, random.Random(7), inicio)
    assert uno == dos
    for pedido in uno:
        assert pedido["total"] == round(sum(c * p for _, c, p in pedido["detalle"]), 2)
        assert len({pid for pid, _, _ in pedido["detalle"]}) == len(pedido["detalle"])
        assert pedido["creado_en"] >= inicio
