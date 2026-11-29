"""Carga de pedidos históricos sintéticos en los tres fragmentos (DB-API 2.0).

    python -m scripts.cargar_pedidos_sinteticos --total 100000
    python -m scripts.cargar_pedidos_sinteticos --borrar

Cada pedido se escribe en el fragmento de su zona (fragmentación horizontal por
`zona`). Las filas usan `cliente_usuario_id = 0` (cliente sintético inexistente)
para poder identificarlas y borrarlas. Es una carga HISTÓRICA: se ejecuta con la
cuenta administrativa y `session_replication_role = replica`, técnica estándar de
ETL que omite el trigger de descuento para no vaciar el inventario vigente.
"""
from __future__ import annotations

import argparse
import random
from datetime import datetime, timedelta, timezone

from app.config import ZONES
from app.db import connect

CLIENTE_SINTETICO = 0
# Demanda relativa por zona: el centro concentra más pedidos (patrón de acceso).
PESO_ZONA = {"norte": 0.30, "centro": 0.45, "sur": 0.25}
ESTADOS = ["entregado"] * 6 + ["confirmado"] * 3 + ["cancelado"]
# Minutos simulados entre compra y entrega (mín., máx.) por zona: rutas ficticias
# más largas en la periferia. No proviene de GPS ni de entregas reales.
MINUTOS_ENTREGA = {"norte": (35, 120), "centro": (25, 90), "sur": (40, 150)}


class CargaError(Exception):
    """La carga de un fragmento falló y se revirtió completa."""


def repartir(total: int) -> dict[str, int]:
    """Reparte el total entre zonas según PESO_ZONA; la suma es exacta."""
    cuotas = {z: int(total * PESO_ZONA[z]) for z in ZONES}
    cuotas["centro"] += total - sum(cuotas.values())
    return cuotas


def generar_pedidos(n: int, productos: list[tuple[int, float]], rng: random.Random,
                    inicio: datetime, minutos: tuple[int, int] = (30, 120)) -> list[dict]:
    pedidos = []
    for _ in range(n):
        lineas = rng.sample(productos, k=min(len(productos), rng.choice([1, 1, 2, 3])))
        detalle = [(pid, rng.randint(1, 4), precio) for pid, precio in lineas]
        creado = inicio + timedelta(minutes=rng.randrange(330 * 24 * 60))
        estado = rng.choice(ESTADOS)
        pedidos.append({
            "creado_en": creado,
            "estado": estado,
            "detalle": detalle,
            "total": round(sum(c * p for _, c, p in detalle), 2),
            # Solo los pedidos entregados tienen hora de entrega (simulada).
            "entregado_en": (creado + timedelta(minutes=rng.randint(*minutos))
                             if estado == "entregado" else None),
        })
    return pedidos


def cargar_zona(zona: str, n: int, semilla: int, lote: int = 2000) -> int:
    rng = random.Random(f"{semilla}-{zona}")  # nosec B311: datos sintéticos, no criptografía
    inicio = datetime(2026, 1, 1, tzinfo=timezone.utc)
    try:
        with connect(zona) as conn, conn.cursor() as cur:
            cur.execute("SET session_replication_role = replica")
            cur.execute("SELECT id FROM sucursales WHERE zona=%s ORDER BY id LIMIT 1", (zona,))
            sucursal = cur.fetchone()["id"]
            cur.execute("SELECT id, precio FROM productos WHERE activo ORDER BY id")
            productos = [(r["id"], float(r["precio"])) for r in cur.fetchall()]
            if not productos:
                raise CargaError(f"{zona}: sin productos activos")
            for desde in range(0, n, lote):
                pedidos = generar_pedidos(min(lote, n - desde), productos, rng, inicio,
                                          MINUTOS_ENTREGA[zona])
                for p in pedidos:
                    cur.execute("""INSERT INTO pedidos(cliente_usuario_id,sucursal_id,zona,estado,total,creado_en)
                                   VALUES (%s,%s,%s,%s,%s,%s) RETURNING id""",
                                (CLIENTE_SINTETICO, sucursal, zona, p["estado"], p["total"], p["creado_en"]))
                    p["id"] = cur.fetchone()["id"]
                cur.executemany("""INSERT INTO detalle_pedido(pedido_id,producto_id,cantidad,precio_unitario)
                                   VALUES (%s,%s,%s,%s)""",
                                [(p["id"], pid, c, pr) for p in pedidos for pid, c, pr in p["detalle"]])
                cur.executemany("""INSERT INTO entregas(pedido_id,estado,actualizado_en)
                                   VALUES (%s,%s,%s)""",
                                [(p["id"], "entregado" if p["entregado_en"] else "sin_asignar",
                                  p["entregado_en"] or p["creado_en"]) for p in pedidos])
    except Exception as exc:  # la transacción de la zona ya se revirtió
        raise CargaError(f"{zona}: {exc}") from exc
    return n


def borrar() -> dict[str, int]:
    borrados = {}
    for zona in ZONES:
        with connect(zona) as conn, conn.cursor() as cur:
            cur.execute("DELETE FROM pedidos WHERE cliente_usuario_id=%s", (CLIENTE_SINTETICO,))
            borrados[zona] = cur.rowcount
    return borrados


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--total", type=int, default=100_000)
    parser.add_argument("--semilla", type=int, default=2026)
    parser.add_argument("--borrar", action="store_true")
    args = parser.parse_args()
    if args.borrar:
        print("Pedidos sintéticos borrados:", borrar())
        return
    for zona, n in repartir(args.total).items():
        print(f"{zona}: {cargar_zona(zona, n, args.semilla)} pedidos", flush=True)


if __name__ == "__main__":
    main()
