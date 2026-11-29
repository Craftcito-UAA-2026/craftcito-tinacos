"""Proceso de análisis con datos de los tres fragmentos PostgreSQL de Craftcito.

Pregunta de negocio: ¿qué productos y zonas venden más, cuándo, y qué
productos están cerca de agotarse?

Pasos: extracción (DB-API) -> limpieza (pandas) -> indicadores -> tres gráficas
(Matplotlib) -> conclusión con cifras -> resumen JSON -> MongoDB (opcional).
No confundir con `analyze_csv.py`, que trabaja solo con un CSV sintético.
"""
import argparse
import json
from datetime import datetime, timezone
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402
import pandas as pd  # noqa: E402

from app.config import ZONES  # noqa: E402
from app.db import connect  # noqa: E402

UMBRAL_ESCASEZ = 5


def get_data() -> tuple[pd.DataFrame, pd.DataFrame, pd.DataFrame]:
    ventas, stock, entregas = [], [], []
    for zone in ZONES:
        with connect(zone) as conn, conn.cursor() as cur:
            cur.execute("""SELECT p.nombre AS producto, d.cantidad, d.precio_unitario,
                                  pe.creado_en, pe.estado
                           FROM detalle_pedido d
                           JOIN pedidos pe ON pe.id = d.pedido_id
                           JOIN productos p ON p.id = d.producto_id""")
            ventas.extend({"zona": zone, **row} for row in cur.fetchall())
            cur.execute("""SELECT p.nombre AS producto, i.existencias
                           FROM inventario_sucursal i JOIN productos p ON p.id = i.producto_id""")
            stock.extend({"zona": zone, **row} for row in cur.fetchall())
            cur.execute("""SELECT pe.creado_en, e.actualizado_en AS entregado_en
                           FROM entregas e JOIN pedidos pe ON pe.id = e.pedido_id
                           WHERE e.estado = 'entregado'""")
            entregas.extend({"zona": zone, **row} for row in cur.fetchall())
    columnas = ["zona", "producto", "cantidad", "precio_unitario", "creado_en", "estado"]
    return (pd.DataFrame(ventas, columns=columnas),
            pd.DataFrame(stock, columns=["zona", "producto", "existencias"]),
            pd.DataFrame(entregas, columns=["zona", "creado_en", "entregado_en"]))


def minutos_entrega(entregas: pd.DataFrame) -> pd.Series:
    """Tiempo medio (min) de compra a entrega simulada por zona; descarta tiempos <= 0."""
    if entregas.empty:
        return pd.Series(dtype=float)
    minutos = (pd.to_datetime(entregas["entregado_en"], utc=True)
               - pd.to_datetime(entregas["creado_en"], utc=True)).dt.total_seconds() / 60
    validos = entregas.assign(minutos=minutos)[minutos > 0]
    return validos.groupby("zona")["minutos"].mean().round(1)


def limpiar(ventas: pd.DataFrame) -> pd.DataFrame:
    """Quita cancelados y filas inválidas; agrega importe y mes."""
    if ventas.empty:
        return ventas.assign(importe=pd.Series(dtype=float), mes=pd.Series(dtype=str))
    datos = ventas[ventas["estado"] != "cancelado"].dropna(subset=["cantidad", "precio_unitario"])
    datos = datos[datos["cantidad"] > 0].copy()
    datos["precio_unitario"] = datos["precio_unitario"].astype(float)
    datos["importe"] = datos["cantidad"] * datos["precio_unitario"]
    datos["mes"] = pd.to_datetime(datos["creado_en"], utc=True).dt.strftime("%Y-%m")
    return datos


def indicadores(ventas: pd.DataFrame, stock: pd.DataFrame,
                entregas: pd.DataFrame | None = None) -> dict:
    escasez = stock[stock["existencias"] <= UMBRAL_ESCASEZ] if not stock.empty else stock
    tiempos = minutos_entrega(entregas if entregas is not None else pd.DataFrame()).to_dict()
    if ventas.empty:
        return {"lineas_vendidas": 0, "importe_total": 0.0, "top_productos": {},
                "ventas_por_zona": {}, "ventas_por_mes": {},
                "productos_en_escasez": int(len(escasez)),
                "minutos_entrega_por_zona": tiempos}
    return {
        "lineas_vendidas": int(len(ventas)),
        "importe_total": round(float(ventas["importe"].sum()), 2),
        "top_productos": ventas.groupby("producto")["cantidad"].sum()
                               .nlargest(5).astype(int).to_dict(),
        "ventas_por_zona": ventas.groupby("zona")["importe"].sum().round(2).to_dict(),
        "ventas_por_mes": ventas.groupby("mes")["importe"].sum().round(2).to_dict(),
        "productos_en_escasez": int(len(escasez)),
        "minutos_entrega_por_zona": tiempos,
    }


def chart(values: pd.Series, title: str, path: Path, kind: str = "barh",
          xlabel: str | None = None) -> None:
    fig, ax = plt.subplots(figsize=(9, 4.5))
    if values.empty:
        ax.text(0.5, 0.5, "Sin pedidos registrados todavía", ha="center", va="center")
    elif kind == "line":
        values.sort_index().plot(ax=ax, marker="o")
        ax.set_ylabel("Importe (MXN)")
    else:
        values.sort_values().plot.barh(ax=ax)
        if xlabel:
            ax.set_xlabel(xlabel)
    ax.set_title(title)
    fig.tight_layout()
    fig.savefig(path, dpi=150)
    plt.close(fig)


def conclusion(datos: dict) -> str:
    if not datos["lineas_vendidas"]:
        return "Sin pedidos registrados: no es posible concluir sobre ventas.\n"
    zonas = sorted(datos["ventas_por_zona"].items(), key=lambda par: -par[1])
    top = next(iter(datos["top_productos"]))
    meses = datos["ventas_por_mes"]
    pico = max(meses, key=meses.get)
    return (
        "Pregunta: ¿qué productos y zonas venden más y qué productos escasean?\n"
        f"- Se analizaron {datos['lineas_vendidas']} líneas vendidas por "
        f"${datos['importe_total']:,.2f} MXN (pedidos cancelados excluidos).\n"
        f"- Zona con mayor venta: {zonas[0][0]} (${zonas[0][1]:,.2f}); "
        f"menor: {zonas[-1][0]} (${zonas[-1][1]:,.2f}).\n"
        f"- Producto más vendido en unidades: {top}.\n"
        f"- Mes con mayor importe: {pico}.\n"
        f"- Registros de inventario con {UMBRAL_ESCASEZ} unidades o menos: "
        f"{datos['productos_en_escasez']}.\n"
        + _linea_entregas(datos.get("minutos_entrega_por_zona", {})) +
        "Datos sintéticos: las cifras ilustran el proceso, no ventas reales.\n")


def _linea_entregas(tiempos: dict) -> str:
    if not tiempos:
        return "- Sin entregas registradas para medir tiempos.\n"
    lenta = max(tiempos, key=tiempos.get)
    rapida = min(tiempos, key=tiempos.get)
    return (f"- Tiempo medio de entrega simulado: más lento en {lenta} "
            f"({tiempos[lenta]:.0f} min), más rápido en {rapida} ({tiempos[rapida]:.0f} min).\n")


def guardar_en_mongo(resumen: dict) -> str | None:
    """Guarda el resumen en la base analítica; devuelve el id o None si no hay Mongo."""
    from pymongo import MongoClient
    from pymongo.errors import PyMongoError

    from app.config import mongo_uri

    client = MongoClient(mongo_uri(), serverSelectionTimeoutMS=3000)
    try:
        resultado = client["craftcito_analitica"]["reportes_ventas"].insert_one(dict(resumen))
    except PyMongoError as exc:
        print("MongoDB no disponible; el resumen queda solo en JSON:", exc)
        return None
    else:
        return str(resultado.inserted_id)
    finally:
        client.close()


def report(output: Path, mongo: bool = False) -> dict:
    output.mkdir(parents=True, exist_ok=True)
    crudas, stock, entregas = get_data()
    ventas = limpiar(crudas)
    datos = indicadores(ventas, stock, entregas)
    vacia = pd.Series(dtype=float)
    chart(ventas.groupby("producto")["cantidad"].sum().nlargest(15) if not ventas.empty else vacia,
          "Top 15 productos por unidades vendidas", output / "ventas_por_producto.png")
    chart(ventas.groupby("zona")["importe"].sum() if not ventas.empty else vacia,
          "Importe vendido por zona (MXN)", output / "ventas_por_zona.png")
    chart(ventas.groupby("mes")["importe"].sum() if not ventas.empty else vacia,
          "Importe vendido por mes", output / "ventas_por_mes.png", kind="line")
    chart(pd.Series(datos["minutos_entrega_por_zona"], dtype=float),
          "Tiempo medio de entrega simulado por zona", output / "tiempo_entrega_por_zona.png",
          xlabel="Minutos de la compra a la entrega simulada")
    with (output / "conclusion.txt").open("w", encoding="utf-8") as handle:
        handle.write(conclusion(datos))
    resumen = {"generado_en": datetime.now(timezone.utc).isoformat(), **datos}
    with (output / "resumen.json").open("w", encoding="utf-8") as handle:
        json.dump(resumen, handle, ensure_ascii=False, indent=2)
    if mongo:
        resumen["mongo_id"] = guardar_en_mongo(resumen)
    print("Cuatro gráficas, conclusión y resumen guardados en", output)
    return resumen


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, default=Path("outputs/reporte_sistema"))
    parser.add_argument("--mongo", action="store_true", help="guardar resumen en MongoDB")
    args = parser.parse_args()
    report(args.output, args.mongo)
