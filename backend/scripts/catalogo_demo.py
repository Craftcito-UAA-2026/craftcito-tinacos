"""Carga segura e idempotente del catálogo de demostración en los tres fragmentos.

Uso: en el contenedor desechable `migraciones`, el único con la cuenta administrativa. La
cuenta de la API (craftcito_api) no tiene permisos de DDL y no se usa para esta carga:
  docker compose run --rm migraciones python -m scripts.catalogo_demo            # simulacro: no guarda nada
  docker compose run --rm migraciones python -m scripts.catalogo_demo --apply    # aplica los cambios
  docker compose run --rm migraciones python -m scripts.catalogo_demo --verify   # solo consulta totales

Garantías:
- Solo agrega: nunca borra usuarios, pedidos, entregas, movimientos ni productos.
- Productos por SKU con ON CONFLICT: repetirla no duplica nada.
- Existencias: solo se insertan las que faltan; las que ya existen (y las que
  cambiaron por pedidos o ajustes) no se tocan.
- Precio y nombre de un SKU existente no se sobrescriben; la ficha (descripción,
  marca, imagen, especificaciones) solo se completa si está vacía.
- Cada zona es una transacción: si algo falla, esa zona queda como estaba.
"""
from __future__ import annotations

import argparse
import sys

from psycopg.types.json import Jsonb

from app import promociones
from app.catalogo_demo import CATEGORIAS, CATEGORIAS_ANTERIORES, PRODUCTOS, SKU_ORIGINALES
from app.config import ZONES
from app.db import connect

# Columnas de la ficha de producto. También están en database/001_schema.sql para
# volúmenes nuevos; aquí se agregan a bases que ya existen (solo ADD, nunca DROP).
DDL_FICHA = (
    "ALTER TABLE productos ADD COLUMN IF NOT EXISTS descripcion TEXT",
    "ALTER TABLE productos ADD COLUMN IF NOT EXISTS marca TEXT",
    "ALTER TABLE productos ADD COLUMN IF NOT EXISTS imagen TEXT",
    # Lista de pares [nombre, valor] para conservar el orden de lectura.
    "ALTER TABLE productos ADD COLUMN IF NOT EXISTS especificaciones JSONB NOT NULL DEFAULT '[]'::jsonb",
    "ALTER TABLE productos ALTER COLUMN especificaciones SET DEFAULT '[]'::jsonb",
    """DO $$ BEGIN
         ALTER TABLE productos ADD CONSTRAINT productos_imagen_asset
           CHECK (imagen IS NULL OR imagen ~ '^assets/productos/[a-z0-9-]+\\.svg$');
       EXCEPTION WHEN duplicate_object THEN NULL; END $$""",
    "CREATE INDEX IF NOT EXISTS idx_productos_categoria ON productos(categoria_id)",
)


def migrar_ficha(cur) -> None:
    for sentencia in DDL_FICHA:
        cur.execute(sentencia)


def _sucursal(cur, zona: str) -> int:
    cur.execute("SELECT id FROM sucursales WHERE zona=%s ORDER BY id LIMIT 1", (zona,))
    fila = cur.fetchone()
    if not fila:
        raise RuntimeError(f"No hay sucursal en {zona}: inicia la API una vez para crear la semilla")
    return fila["id"]


def _categorias(cur) -> dict[str, int]:
    ids = {}
    for nombre in CATEGORIAS:
        cur.execute("INSERT INTO categorias(nombre) VALUES (%s) ON CONFLICT (nombre) DO NOTHING", (nombre,))
        cur.execute("SELECT id FROM categorias WHERE nombre=%s", (nombre,))
        ids[nombre] = cur.fetchone()["id"]
    return ids


def cargar_zona(zona: str, aplicar: bool) -> dict[str, int]:
    """Carga el catálogo en una zona. Sin ``aplicar`` todo se revierte al final."""
    cuenta = {"productos_nuevos": 0, "productos_existentes": 0, "fichas_completadas": 0,
              "inventarios_nuevos": 0, "inventarios_conservados": 0, "recategorizados": 0}
    with connect(zona) as conn, conn.cursor() as cur:
        # Dos ejecuciones simultáneas sobre la misma zona se esperan entre sí.
        cur.execute("SELECT pg_advisory_xact_lock(hashtext('craftcito_catalogo_demo'))")
        migrar_ficha(cur)
        sucursal_id = _sucursal(cur, zona)
        categorias = _categorias(cur)
        # Tablas de promociones y precios históricos (aditivas) y promoción inicial de bombas.
        promociones.migrar(cur)

        for anterior, nueva in CATEGORIAS_ANTERIORES.items():
            cur.execute("""UPDATE productos p SET categoria_id=%s
                           FROM categorias c
                           WHERE c.id=p.categoria_id AND c.nombre=%s AND p.sku = ANY(%s)""",
                        (categorias[nueva], anterior, sorted(SKU_ORIGINALES)))
            cuenta["recategorizados"] += cur.rowcount

        for prod in PRODUCTOS:
            cur.execute(
                """INSERT INTO productos(sku,categoria_id,nombre,precio,descripcion,marca,imagen,especificaciones)
                   VALUES (%s,%s,%s,%s,%s,%s,%s,%s)
                   ON CONFLICT (sku) DO UPDATE SET
                     descripcion = COALESCE(productos.descripcion, EXCLUDED.descripcion),
                     marca = COALESCE(productos.marca, EXCLUDED.marca),
                     imagen = COALESCE(productos.imagen, EXCLUDED.imagen),
                     especificaciones = CASE
                       WHEN productos.especificaciones IN ('[]'::jsonb, '{}'::jsonb)
                         THEN EXCLUDED.especificaciones
                       -- Ficha existente sin "Material": solo se agrega ese par al final.
                       WHEN jsonb_typeof(productos.especificaciones) = 'array'
                        AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(productos.especificaciones) e
                                        WHERE e->>0 = 'Material')
                        AND EXISTS (SELECT 1 FROM jsonb_array_elements(EXCLUDED.especificaciones) e
                                    WHERE e->>0 = 'Material')
                         THEN productos.especificaciones
                              || (SELECT jsonb_agg(e) FROM jsonb_array_elements(EXCLUDED.especificaciones) e
                                  WHERE e->>0 = 'Material')
                       ELSE productos.especificaciones END
                   RETURNING id, (xmax = 0) AS insertado""",
                (prod.sku, categorias[prod.categoria], prod.nombre, prod.precio, prod.descripcion,
                 prod.marca, prod.imagen, Jsonb(prod.especificaciones_json())),
            )
            fila = cur.fetchone()
            if fila["insertado"]:
                cuenta["productos_nuevos"] += 1
            else:
                cuenta["productos_existentes"] += 1
            cur.execute(
                """INSERT INTO inventario_sucursal(sucursal_id,producto_id,existencias)
                   VALUES (%s,%s,%s) ON CONFLICT (sucursal_id,producto_id) DO NOTHING
                   RETURNING producto_id""",
                (sucursal_id, fila["id"], prod.existencias_en(zona)),
            )
            if cur.fetchone():
                cuenta["inventarios_nuevos"] += 1
            else:
                cuenta["inventarios_conservados"] += 1   # existencias actuales intactas

        cur.execute("""SELECT COUNT(*) AS n FROM productos
                       WHERE sku = ANY(%s) AND descripcion IS NOT NULL AND marca IS NOT NULL
                         AND imagen IS NOT NULL""", ([p.sku for p in PRODUCTOS],))
        cuenta["fichas_completadas"] = cur.fetchone()["n"]
        if not aplicar:
            conn.rollback()
    return cuenta


def resumen_zona(zona: str) -> dict[str, int]:
    with connect(zona) as conn, conn.cursor() as cur:
        cur.execute("""SELECT COUNT(DISTINCT p.id) AS productos,
                              COUNT(*) FILTER (WHERE i.existencias = 0) AS agotados,
                              COUNT(*) FILTER (WHERE i.existencias BETWEEN 1 AND 5) AS pocas,
                              COUNT(*) FILTER (WHERE i.existencias > 20) AS abundantes
                       FROM productos p
                       JOIN inventario_sucursal i ON i.producto_id = p.id
                       JOIN sucursales s ON s.id = i.sucursal_id AND s.zona = %s
                       WHERE p.activo""", (zona,))
        fila = dict(cur.fetchone())
        cur.execute("""SELECT COUNT(*) AS n FROM inventario_sucursal i
                       JOIN sucursales s ON s.id=i.sucursal_id AND s.zona=%s""", (zona,))
        fila["inventario"] = cur.fetchone()["n"]
        cur.execute("""SELECT COUNT(*) AS n FROM productos WHERE sku = ANY(%s)""", ([p.sku for p in PRODUCTOS],))
        fila["catalogo_demo"] = cur.fetchone()["n"]
        cur.execute("SELECT COUNT(*) AS n FROM pedidos")
        fila["pedidos"] = cur.fetchone()["n"]
        cur.execute("SELECT COUNT(*) AS n FROM usuarios")
        fila["usuarios"] = cur.fetchone()["n"]
    return fila


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Catálogo de demostración de Craftcito")
    modo = parser.add_mutually_exclusive_group()
    modo.add_argument("--apply", action="store_true", help="Guardar los cambios")
    modo.add_argument("--verify", action="store_true", help="Solo mostrar totales por zona")
    parser.add_argument("--zone", choices=["todas", *ZONES], default="todas")
    args = parser.parse_args(argv)
    zonas = list(ZONES) if args.zone == "todas" else [args.zone]

    if not args.verify:
        print(f"Catálogo de demostración: {len(PRODUCTOS)} productos en {len(CATEGORIAS)} categorías "
              "(precios de referencia, no cotizaciones oficiales).")
        for zona in zonas:
            cuenta = cargar_zona(zona, args.apply)
            print(f"  {zona}: +{cuenta['productos_nuevos']} productos nuevos "
                  f"({cuenta['productos_existentes']} ya existían, sin cambiar precio ni nombre), "
                  f"+{cuenta['inventarios_nuevos']} existencias nuevas "
                  f"({cuenta['inventarios_conservados']} conservadas), "
                  f"{cuenta['recategorizados']} recategorizados, "
                  f"{cuenta['fichas_completadas']}/{len(PRODUCTOS)} fichas completas")
        if not args.apply:
            print("SIMULACRO: no se guardó nada. Para aplicar: python -m scripts.catalogo_demo --apply")
            return 0
    for zona in zonas:
        r = resumen_zona(zona)
        print(f"  {zona}: {r['productos']} productos activos, {r['catalogo_demo']}/{len(PRODUCTOS)} SKU del "
              f"catálogo, {r['inventario']} registros de inventario ({r['abundantes']} abundantes, {r['pocas']} con "
              f"pocas unidades, {r['agotados']} agotados); {r['pedidos']} pedidos y "
              f"{r['usuarios']} usuarios conservados")
    return 0


if __name__ == "__main__":
    sys.exit(main())
