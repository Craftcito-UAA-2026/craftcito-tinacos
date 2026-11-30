"""Limpieza con pandas de un catálogo ficticio importado desde CSV."""
import argparse
import re
from pathlib import Path

import pandas as pd
from app.file_tools import read_csv, write_csv, write_json


def limpiar_precio(value: object) -> float | None:
    raw = re.sub(r"[^\d.,]", "", str(value))
    if not raw:
        return None
    # El formato académico de entrada es MXN: $2,899.00
    try:
        return float(raw.replace(",", ""))
    except ValueError:
        return None


def clean(source: Path, dest: Path) -> int:
    rows = read_csv(source)
    table = pd.DataFrame(rows)
    if not {"sku", "nombre", "precio", "existencias"}.issubset(table.columns):
        raise ValueError("Faltan columnas SKU, nombre, precio o existencias")
    table["sku"] = table["sku"].astype("string").str.strip().str.upper()
    table["nombre"] = table["nombre"].astype("string").str.strip()
    table["precio"] = table["precio"].map(limpiar_precio)
    table["existencias"] = pd.to_numeric(table["existencias"], errors="coerce")
    table = table.dropna(subset=["sku", "nombre", "precio", "existencias"])
    table = table[(table["precio"] >= 0) & (table["existencias"] >= 0)]
    table = table.drop_duplicates(subset=["sku"], keep="first")
    table["existencias"] = table["existencias"].astype(int)
    records = table.to_dict(orient="records")
    write_json(dest.with_suffix(".json"), {"productos": records, "sintetico": True})
    write_csv(dest.with_suffix(".csv"), ["sku","nombre","precio","existencias"],
              [{k: str(v) for k,v in record.items()} for record in records])
    return len(records)

if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--input", type=Path, default=Path("samples/catalogo_demo.csv"))
    parser.add_argument("--output", type=Path, default=Path("outputs/catalogo_limpio"))
    args = parser.parse_args()
    print(f"Productos limpios: {clean(args.input, args.output)}")
