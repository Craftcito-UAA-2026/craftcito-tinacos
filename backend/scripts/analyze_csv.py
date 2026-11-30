"""Pregunta -> limpieza -> cálculo -> conclusión + tres gráficas con Matplotlib."""
import argparse
from pathlib import Path
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import pandas as pd


def analyze(source: Path, dest: Path) -> None:
    dest.mkdir(parents=True, exist_ok=True)
    data = pd.read_csv(source, dtype={"sku": "string", "zona": "string"})
    data["cantidad"] = pd.to_numeric(data["cantidad"], errors="coerce")
    data["precio"] = pd.to_numeric(data["precio"], errors="coerce")
    data["minutos_entrega"] = pd.to_numeric(data["minutos_entrega"], errors="coerce")
    data = data.dropna(subset=["sku","zona","cantidad","precio","minutos_entrega"])
    data = data[(data.cantidad > 0) & (data.precio >= 0) & (data.minutos_entrega >= 0)]
    data["total"] = data.cantidad * data.precio
    data.to_csv(dest / "pedidos_limpios.csv", index=False)
    charts = [
        (data.groupby("sku")["total"].sum().sort_values(), "Ventas simuladas por producto", "ventas_producto.png"),
        (data.groupby("zona")["total"].sum().sort_values(), "Ventas simuladas por zona", "ventas_zona.png"),
        (data.groupby("zona")["minutos_entrega"].mean().sort_values(), "Minutos promedio de entrega simulada", "minutos_entrega.png"),
    ]
    for values, title, filename in charts:
        fig, ax = plt.subplots(figsize=(8,4.5))
        values.plot.barh(ax=ax)
        ax.set_title(title)
        ax.set_xlabel("Valor calculado con datos sintéticos")
        fig.tight_layout()
        fig.savefig(dest / filename, dpi=140)
        plt.close(fig)
    (dest / "conclusion.txt").write_text(
        "Pregunta: ¿qué productos y zonas presentan más ventas y cuánto tardan las entregas?\n"
        "Fuente: CSV sintético; se limpiaron faltantes, valores negativos e inválidos.\n"
        f"Se analizaron {len(data)} registros; son datos ficticios, no ventas reales.\n"
        "Conclusión: revisar las tres gráficas para comparar zonas, productos y tiempos; no inferir demanda real.\n",
        encoding="utf-8",
    )
    print(f"Limpieza + 3 gráficas generadas en {dest}")

if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("--input", type=Path, default=Path("outputs/pedidos_sinteticos.csv"))
    p.add_argument("--output", type=Path, default=Path("outputs/reporte"))
    a = p.parse_args()
    analyze(a.input, a.output)
