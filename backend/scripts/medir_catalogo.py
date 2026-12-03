"""Mide tiempos del catálogo masivo contra una API local (solo lectura).

Uso:
    python scripts/medir_catalogo.py --base http://127.0.0.1:8000 --repeticiones 30

Hace únicamente solicitudes GET públicas (catálogo, categorías, promociones): no crea
pedidos ni modifica datos. Reporta p50, p95 y máximo por escenario y zona.
No se debe apuntar a producción sin autorización del equipo.
"""
from __future__ import annotations

import argparse
import json
import statistics
import time
import urllib.parse
import urllib.request

ESCENARIOS = {
    "primera_pagina": {"page": "1"},
    "pagina_20": {"page": "20"},
    "busqueda_texto": {"q": "bomba"},
    "busqueda_sku": {"q": "TUB-PVC"},
    "categoria": {"categoria": "Conexiones hidráulicas"},
    "solo_promocion": {"promocion": "true"},
    "orden_precio_asc": {"orden": "precio_asc"},
    "orden_precio_desc_disponibles": {"orden": "precio_desc", "disponible": "true"},
    "combinado": {"q": "pvc", "categoria": "Tuberías PVC y CPVC", "orden": "nombre", "disponible": "true"},
}


def _get(url: str) -> tuple[float, dict]:
    inicio = time.perf_counter()
    # El esquema se valida en main() (solo http/https): no se abren file:// ni otros.
    with urllib.request.urlopen(url, timeout=15) as respuesta:  # nosec B310
        cuerpo = json.loads(respuesta.read())
    return (time.perf_counter() - inicio) * 1000, cuerpo


def medir(base: str, repeticiones: int) -> list[dict]:
    filas = []
    for zona in ("norte", "centro", "sur"):
        for nombre, extra in ESCENARIOS.items():
            query = urllib.parse.urlencode({"zona": zona, "page": "1", "page_size": "24", **extra})
            url = f"{base}/v1/products?{query}"
            _get(url)  # calentamiento
            tiempos = []
            total = 0
            for _ in range(repeticiones):
                ms, cuerpo = _get(url)
                tiempos.append(ms)
                total = cuerpo["pagination"]["total"]
            tiempos.sort()
            filas.append({
                "zona": zona, "escenario": nombre, "resultados": total,
                "p50_ms": round(statistics.median(tiempos), 1),
                "p95_ms": round(tiempos[max(0, int(len(tiempos) * 0.95) - 1)], 1),
                "max_ms": round(tiempos[-1], 1),
            })
    for ruta in ("/v1/categories?zona=centro", "/v1/promotions?zona=centro"):
        tiempos = sorted(_get(base + ruta)[0] for _ in range(repeticiones))
        filas.append({"zona": "centro", "escenario": ruta, "resultados": "-",
                      "p50_ms": round(statistics.median(tiempos), 1),
                      "p95_ms": round(tiempos[max(0, int(len(tiempos) * 0.95) - 1)], 1),
                      "max_ms": round(tiempos[-1], 1)})
    return filas


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base", default="http://127.0.0.1:8000")
    parser.add_argument("--repeticiones", type=int, default=30)
    args = parser.parse_args()
    if urllib.parse.urlsplit(args.base).scheme not in ("http", "https"):
        parser.error("--base debe empezar con http:// o https://")
    filas = medir(args.base.rstrip("/"), args.repeticiones)
    print("| Zona | Escenario | Resultados | p50 (ms) | p95 (ms) | Máx (ms) |")
    print("|---|---|---:|---:|---:|---:|")
    for f in filas:
        print(f"| {f['zona']} | {f['escenario']} | {f['resultados']} | {f['p50_ms']} | {f['p95_ms']} | {f['max_ms']} |")


if __name__ == "__main__":
    main()
