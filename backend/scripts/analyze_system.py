"""Tres gráficas obtenidas directamente de las tres BD reales de Craftcito.

Correr después de crear pedidos y con DSNs accesibles; no confundir con
`analyze_csv.py`, que trabaja exclusivamente con datos sintéticos.
"""
import argparse
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import pandas as pd

from app.config import ZONES
from app.db import connect


def get_data():
    ventas = []
    stock = []
    for zone in ZONES:
        with connect(zone) as conn, conn.cursor() as cur:
            cur.execute("""SELECT p.nombre, SUM(d.cantidad) AS unidades
                           FROM detalle_pedido d JOIN productos p ON p.id=d.producto_id
                           GROUP BY p.nombre""")
            for row in cur.fetchall():
                ventas.append({"zona": zone, "producto": row["nombre"],
                               "unidades": int(row["unidades"])})
            cur.execute("""SELECT p.nombre, i.existencias
                           FROM inventario_sucursal i JOIN productos p ON p.id=i.producto_id""")
            for row in cur.fetchall():
                stock.append({"zona": zone, "producto": row["nombre"],
                              "stock": int(row["existencias"])})
    return pd.DataFrame(ventas, columns=["zona","producto","unidades"]), pd.DataFrame(stock)


def chart(values, title: str, path: Path):
    fig, ax = plt.subplots(figsize=(9,4.5))
    if values.empty:
        ax.text(0.5, 0.5, "Sin pedidos registrados todavía", ha="center", va="center")
    else:
        values.sort_values().plot.barh(ax=ax)
    ax.set_title(title)
    fig.tight_layout()
    fig.savefig(path, dpi=150)
    plt.close(fig)


def report(output: Path):
    output.mkdir(parents=True, exist_ok=True)
    sales, stock = get_data()
    chart(sales.groupby("producto")["unidades"].sum() if not sales.empty else pd.Series(dtype=int),
          "Unidades vendidas por producto (BD real)", output / "ventas_por_producto.png")
    chart(sales.groupby("zona")["unidades"].sum() if not sales.empty else pd.Series(dtype=int),
          "Unidades vendidas por zona (BD real)", output / "ventas_por_zona.png")
    chart(stock.groupby("producto")["stock"].min() if not stock.empty else pd.Series(dtype=int),
          "Existencia mínima por producto y sucursal (BD real)", output / "stock_minimo.png")
    (output / "conclusion.txt").write_text(
        f"Pregunta: ¿qué productos y zonas se venden más y cuáles presentan escasez?\n"
        f"Origen: datos de los nodos PostgreSQL del sistema; {len(sales)} grupos de ventas.\n"
        "Verificar las gráficas. Sin pedidos, la conclusión sobre ventas no es válida.\n",
        encoding="utf-8")
    print("Tres gráficas con datos del sistema guardadas en", output)

if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, default=Path("outputs/reporte_sistema"))
    args = parser.parse_args()
    report(args.output)
