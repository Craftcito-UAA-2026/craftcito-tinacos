"""Genera hasta 100 mil registros sintéticos SIN introducirlos en producción."""
import argparse
import csv
import random
from datetime import date, timedelta
from pathlib import Path

from scripts.ampliar_catalogo import catalogo_hidraulico


def generate(n: int, output: Path, seed: int = 2026) -> None:
    rng = random.Random(seed)
    articulos = catalogo_hidraulico()
    output.parent.mkdir(parents=True, exist_ok=True)
    with output.open("w", newline="", encoding="utf-8") as handle:
        writer = csv.writer(handle)
        writer.writerow(["pedido_sintetico", "fecha", "zona", "sku", "cantidad", "precio", "minutos_entrega"])
        for i in range(1, n + 1):
            articulo = rng.choice(articulos)
            writer.writerow([f"S-{i:06d}", date(2026, 1, 1) + timedelta(days=rng.randrange(300)),
                             rng.choice(["norte", "centro", "sur"]),
                             articulo.sku,
                             rng.randrange(1, 4), str(articulo.precio),
                             rng.randrange(15, 120)])
    print(f"Generados {n} datos sintéticos en {output}")

if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--count", type=int, default=100000)
    parser.add_argument("--output", type=Path, default=Path("outputs/pedidos_sinteticos.csv"))
    args = parser.parse_args()
    generate(args.count, args.output)
