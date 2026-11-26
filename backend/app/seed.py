"""Semillas reproducibles e idempotentes para un entorno nuevo."""
import os
from app.auth import hash_password
from app.config import ZONES
from app.db import connect

PRODUCTS = [
    ("TIN-1100", "Tinaco 1100 L", "Tinacos", 2899.00, 5),
    ("TIN-750", "Tinaco 750 L", "Tinacos", 2199.00, 7),
    ("BOM-05", "Bomba de agua 1/2 HP", "Bombas", 1599.00, 6),
    ("ACC-001", "Flotador universal", "Accesorios", 179.00, 12),
]

def seed():
    for zone in ZONES:
        with connect(zone) as conn, conn.cursor() as cur:
            cur.execute("INSERT INTO sucursales(id,nombre,zona) VALUES (1,%s,%s) ON CONFLICT (id) DO NOTHING", (f"Sucursal {zone.title()}", zone))
            for sku, nombre, categoria, precio, existencias in PRODUCTS:
                cur.execute("INSERT INTO categorias(nombre) VALUES (%s) ON CONFLICT (nombre) DO NOTHING", (categoria,))
                cur.execute("SELECT id FROM categorias WHERE nombre=%s", (categoria,))
                cat_id = cur.fetchone()["id"]
                cur.execute("""INSERT INTO productos(sku,nombre,categoria_id,precio)
                            VALUES (%s,%s,%s,%s) ON CONFLICT (sku) DO NOTHING
                            RETURNING id""", (sku,nombre,cat_id,precio))
                row=cur.fetchone()
                if row is None:
                    cur.execute("SELECT id FROM productos WHERE sku=%s", (sku,))
                    row=cur.fetchone()
                cur.execute("""INSERT INTO inventario_sucursal(sucursal_id,producto_id,existencias)
                            VALUES (1,%s,%s) ON CONFLICT DO NOTHING""", (row["id"],existencias))
            cur.execute("INSERT INTO repartidores(alias) VALUES ('SIM-001') ON CONFLICT DO NOTHING")
    email = os.environ.get("ADMIN_EMAIL", "").strip().lower()
    password = os.environ.get("ADMIN_PASSWORD", "")
    if email and len(password) >= 10:
        with connect("centro") as conn, conn.cursor() as cur:
            cur.execute("INSERT INTO usuarios(nombre,email,password_hash,rol) VALUES (%s,%s,%s,'admin') ON CONFLICT (email) DO NOTHING",
                        ("Administración demo", email, hash_password(password)))
    print("Semillas listas (zonas: norte, centro, sur)")

if __name__ == "__main__":
    seed()
