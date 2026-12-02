"""Catálogo hidráulico sintético para ampliar Craftcito sin modificar los datos existentes.

Uso desde la raíz del proyecto:
  docker compose run --rm migraciones python -m scripts.ampliar_catalogo
  docker compose run --rm migraciones python -m scripts.ampliar_catalogo --apply
  docker compose run --rm migraciones python -m scripts.ampliar_catalogo --verify

Esta carga es idempotente y utiliza precios/inventarios FICTICIOS para evaluación.
"""
from __future__ import annotations

import argparse
import csv
import sys
from collections import Counter
from dataclasses import dataclass
from decimal import Decimal

from app.config import ZONES
from app.db import connect


@dataclass(frozen=True)
class Articulo:
    sku: str
    categoria: str
    nombre: str
    precio: Decimal
    stock_inicial: int


def catalogo_hidraulico() -> list[Articulo]:
    """Construye variantes reproducibles; no consulta ni modifica bases de datos."""
    articulos: list[Articulo] = []

    def familia(
        categoria: str,
        codigo: str,
        tipos: list[str],
        medidas: list[str],
        versiones: list[str],
        precio_base: int,
        stock_base: int,
    ) -> None:
        numero = 0
        for i, tipo in enumerate(tipos):
            for j, medida in enumerate(medidas):
                for k, version in enumerate(versiones):
                    numero += 1
                    # Precios SIMULADOS; no son cotizaciones de proveedores.
                    multiplicador = (
                        Decimal("1")
                        + Decimal(i) * Decimal("0.11")
                        + Decimal(j) * Decimal("0.14")
                        + Decimal(k) * Decimal("0.18")
                    )
                    precio = (Decimal(precio_base) * multiplicador).quantize(Decimal("0.01"))
                    stock = stock_base + ((i * 3 + j * 5 + k * 7) % 11)
                    nombre = " ".join(parte for parte in (tipo, medida, version) if parte)
                    articulos.append(
                        Articulo(f"HID-{codigo}-{numero:04d}", categoria, nombre, precio, stock)
                    )

    pulgadas = ["1/2 pulg", "3/4 pulg", "1 pulg", "1 1/4 pulg", "1 1/2 pulg",
                "2 pulg", "2 1/2 pulg", "3 pulg", "4 pulg"]
    medidas_ppr = ["20 mm", "25 mm", "32 mm", "40 mm", "50 mm", "63 mm", "75 mm"]
    familia("Tinacos", "TIN", ["Tinaco bicapa", "Tinaco tricapa"],
            ["450 L", "600 L", "750 L", "1100 L", "1200 L", "1500 L",
             "2500 L", "5000 L", "10000 L"],
            ["sin accesorios", "equipado"], 2100, 3)
    familia("Cisternas", "CIS", ["Cisterna vertical", "Cisterna horizontal"],
            ["1100 L", "2500 L", "2800 L", "5000 L", "10000 L"],
            ["básica", "equipada"], 3600, 3)
    familia("Bombas de agua", "BOM",
            ["Bomba periférica", "Bomba centrífuga", "Bomba sumergible",
             "Bomba presurizadora"],
            ["1/2 HP", "3/4 HP", "1 HP", "1.5 HP", "2 HP", "3 HP"],
            ["monofásica"], 1450, 5)
    familia("Tubería PVC hidráulico", "PVC", ["Tubo PVC hidráulico"],
            pulgadas + ["6 pulg"], ["cédula 40, 3 m", "cédula 40, 6 m",
                                     "cédula 80, 6 m"], 90, 25)
    familia("Tubería CPVC", "CPV", ["Tubo CPVC"],
            pulgadas[:6], ["3 m", "6 m"], 130, 25)
    familia("Tubería PPR", "PPR", ["Tubo PPR"],
            medidas_ppr, ["PN16, 4 m", "PN20, 4 m"], 110, 25)
    familia("Tubería PEAD", "PEA", ["Tubo PEAD"],
            medidas_ppr + ["90 mm"], ["PN6, rollo 50 m", "PN10, rollo 50 m",
                                      "PN16, rollo 100 m"], 370, 10)
    familia("Tubería de cobre", "COB", ["Tubo de cobre"],
            pulgadas[:5], ["tipo M, 3 m", "tipo L, 3 m"], 490, 10)
    familia("Conexiones PVC", "CVP",
            ["Codo 90° PVC", "Codo 45° PVC", "Tee PVC", "Cople PVC",
             "Reducción PVC", "Tapón PVC", "Unión americana PVC",
             "Adaptador roscado PVC", "Niple PVC"],
            pulgadas, [""], 25, 40)
    familia("Conexiones CPVC", "CCP",
            ["Codo 90° CPVC", "Codo 45° CPVC", "Tee CPVC", "Cople CPVC",
             "Reducción CPVC", "Tapón CPVC", "Adaptador CPVC"],
            pulgadas[:6], [""], 30, 40)
    familia("Conexiones PPR", "CPP",
            ["Codo 90° PPR", "Codo 45° PPR", "Tee PPR", "Cople PPR",
             "Reducción PPR", "Tapón PPR", "Unión PPR", "Adaptador PPR"],
            medidas_ppr, ["termofusión"], 25, 40)
    familia("Conexiones de cobre", "CCO",
            ["Codo 90° de cobre", "Codo 45° de cobre", "Tee de cobre",
             "Cople de cobre", "Reducción de cobre"],
            pulgadas[:5], [""], 35, 30)
    familia("Válvulas", "VAL",
            ["Válvula de esfera", "Válvula check", "Válvula de compuerta",
             "Válvula de pie", "Válvula de alivio", "Válvula de flotador",
             "Válvula de paso", "Válvula reguladora",
             "Válvula de retención"],
            pulgadas[:7], [""], 170, 18)
    familia("Mangueras", "MAN",
            ["Manguera para jardín", "Manguera reforzada",
             "Manguera de succión", "Manguera de descarga"],
            ["1/2 pulg", "3/4 pulg", "1 pulg", "1 1/2 pulg"],
            ["rollo 10 m", "rollo 25 m", "rollo 50 m"], 150, 20)
    familia("Filtros y purificación", "FIL",
            ["Filtro de sedimentos", "Filtro de carbón activado",
             "Filtro de cartucho", "Portafiltro", "Filtro de malla",
             "Filtro de agua doméstico", "Filtro lavable",
             "Filtro antisarro"],
            ["1/2 pulg", "3/4 pulg", "1 pulg", "1 1/2 pulg"], [""], 190, 12)
    familia("Riego", "RIE",
            ["Aspersor", "Microaspersor", "Conector de riego",
             "Gotero", "Programador de riego", "Boquilla de riego",
             "Llave para riego", "Derivador para riego"],
            ["1/2 pulg", "3/4 pulg", "1 pulg", "2 salidas", "4 salidas"],
            [""], 85, 20)
    familia("Medición y control", "MED",
            ["Medidor de agua", "Manómetro", "Presostato", "Sensor de flujo",
             "Flujómetro", "Interruptor de nivel"],
            ["1/2 pulg", "3/4 pulg", "1 pulg", "1 1/2 pulg", "2 pulg"],
            [""], 430, 12)
    familia("Selladores y adhesivos", "SEL",
            ["Cemento solvente PVC", "Adhesivo CPVC",
             "Cinta teflón", "Sellador de roscas",
             "Silicón sanitario", "Lubricante para tubería",
             "Masilla epóxica"],
            ["50 g", "100 g", "250 g", "500 g"], [""], 65, 35)
    familia("Herramientas de instalación", "HER",
            ["Cortatubos", "Llave Stillson", "Llave ajustable",
             "Pinzas de presión", "Termofusora PPR",
             "Segueta", "Avellanador", "Desbarbador"],
            ["compacto", "mediano", "profesional"], [""], 250, 8)
    familia("Calentadores de agua", "CAL",
            ["Calentador de paso", "Calentador de depósito",
             "Calentador solar", "Calentador eléctrico"],
            ["6 L", "10 L", "12 L", "15 L", "20 L"], [""], 2300, 3)
    familia("Accesorios para tinacos", "ATI",
            ["Flotador", "Válvula de llenado", "Multiconector",
             "Brida", "Tapa", "Filtro de entrada",
             "Válvula de salida", "Empaque", "Conector flexible"],
            ["1/2 pulg", "3/4 pulg", "1 pulg", "1 1/2 pulg"], [""], 90, 25)
    familia("Sanitarios hidráulicos", "SAN",
            ["Llave mezcladora", "Regadera", "Céspol",
             "Sifón", "Llave angular"],
            ["básico", "estándar", "reforzado", "premium"], [""], 220, 15)

    skus = [item.sku for item in articulos]
    assert len(skus) == len(set(skus)), "SKU duplicado en el catálogo"
    return articulos


def insertar_en_zona(zona: str, articulos: list[Articulo]) -> tuple[int, int]:
    """Añade SKU y stocks faltantes; jamás actualiza existencias ni precios existentes."""
    nuevos_productos = 0
    nuevos_inventarios = 0
    categorias = sorted({art.categoria for art in articulos})
    with connect(zona) as conn, conn.cursor() as cur:
        cur.execute("SELECT id FROM sucursales WHERE zona=%s ORDER BY id LIMIT 1", (zona,))
        sucursal = cur.fetchone()
        if not sucursal:
            raise RuntimeError(f"No hay sucursal en {zona}; inicia primero la API y su semilla")
        sucursal_id = sucursal["id"]
        ids_categoria: dict[str, int] = {}
        for nombre in categorias:
            cur.execute(
                "INSERT INTO categorias(nombre) VALUES (%s) ON CONFLICT (nombre) DO NOTHING",
                (nombre,),
            )
            cur.execute("SELECT id FROM categorias WHERE nombre=%s", (nombre,))
            ids_categoria[nombre] = cur.fetchone()["id"]
        for art in articulos:
            cur.execute(
                """INSERT INTO productos(sku,categoria_id,nombre,precio)
                   VALUES (%s,%s,%s,%s)
                   ON CONFLICT (sku) DO NOTHING RETURNING id""",
                (art.sku, ids_categoria[art.categoria], art.nombre, art.precio),
            )
            row = cur.fetchone()
            if row:
                producto_id = row["id"]
                nuevos_productos += 1
            else:
                cur.execute("SELECT id FROM productos WHERE sku=%s", (art.sku,))
                producto_id = cur.fetchone()["id"]
            # Cada zona tiene stock sintético diferente; no se toca stock existente.
            stock = art.stock_inicial + {"norte": 0, "centro": 3, "sur": 2}[zona]
            cur.execute(
                """INSERT INTO inventario_sucursal(sucursal_id,producto_id,existencias)
                   VALUES (%s,%s,%s)
                   ON CONFLICT (sucursal_id,producto_id) DO NOTHING
                   RETURNING producto_id""",
                (sucursal_id, producto_id, stock),
            )
            if cur.fetchone():
                nuevos_inventarios += 1
    return nuevos_productos, nuevos_inventarios


def verificar(zonas: list[str]) -> None:
    for zona in zonas:
        with connect(zona) as conn, conn.cursor() as cur:
            cur.execute("SELECT COUNT(*) AS total FROM productos")
            productos = cur.fetchone()["total"]
            cur.execute("SELECT COUNT(*) AS total FROM categorias")
            categorias = cur.fetchone()["total"]
            cur.execute("SELECT COUNT(*) AS total FROM inventario_sucursal")
            inventarios = cur.fetchone()["total"]
            cur.execute(
                """SELECT i.existencias AS stock FROM inventario_sucursal i
                   JOIN productos p ON p.id=i.producto_id
                   WHERE p.sku='TIN-1100' LIMIT 1"""
            )
            anterior = cur.fetchone()
        print(f"{zona}: {productos} productos, {categorias} categorías, "
              f"{inventarios} inventarios; stock TIN-1100="
              f"{anterior['stock'] if anterior else 'no disponible'}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    modo = parser.add_mutually_exclusive_group()
    modo.add_argument("--apply", action="store_true", help="Insertar novedades en BD")
    modo.add_argument("--verify", action="store_true", help="Consultar totales de BD")
    modo.add_argument("--csv", action="store_true", help="Escribir catálogo CSV a stdout")
    parser.add_argument("--zone", choices=["todos", *ZONES], default="todos")
    args = parser.parse_args()
    zonas = list(ZONES) if args.zone == "todos" else [args.zone]
    articulos = catalogo_hidraulico()

    if args.csv:
        writer = csv.writer(sys.stdout)
        writer.writerow(["sku", "categoria", "nombre", "precio_mxn_simulado", "stock_base_simulado"])
        for art in articulos:
            writer.writerow([art.sku, art.categoria, art.nombre, str(art.precio),
                             art.stock_inicial])
        return
    if args.verify:
        verificar(zonas)
        return
    cuenta = Counter(art.categoria for art in articulos)
    print(f"CATÁLOGO HIDRÁULICO FICTICIO: {len(articulos)} productos, "
          f"{len(cuenta)} categorías")
    for categoria, cantidad in sorted(cuenta.items()):
        print(f"  {categoria}: {cantidad}")
    if not args.apply:
        print("PREVISUALIZACIÓN: no se modificó ninguna base de datos.")
        print("Para insertar: python -m scripts.ampliar_catalogo --apply")
        return
    for zona in zonas:
        nuevos_productos, nuevos_inventarios = insertar_en_zona(zona, articulos)
        print(f"{zona}: +{nuevos_productos} productos, +{nuevos_inventarios} inventarios")
    verificar(zonas)
    print("Carga terminada. Repetirla no duplica SKU ni reinicia stock.")


if __name__ == "__main__":
    main()
