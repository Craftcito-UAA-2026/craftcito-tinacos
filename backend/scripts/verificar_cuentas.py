"""Comprueba con qué cuenta REAL se conecta un servicio antes de que empiece a atender.

    python -m scripts.verificar_cuentas api      # lo ejecuta el arranque de la API
    python -m scripts.verificar_cuentas worker   # lo ejecuta el arranque del worker

Pregunta a PostgreSQL (y a MongoDB en el worker) qué privilegios tiene la cuenta, así que
detecta una cuenta administrativa aunque tenga otro nombre y detecta cuentas cruzadas
entre servicios. Si algo no corresponde sale con código 1 y el servicio no arranca.

Si una zona no responde solo avisa: el resto de zonas debe seguir atendiendo (la cuenta
es la misma en las tres). Nunca imprime contraseñas.
"""
from __future__ import annotations

import sys
import time

import psycopg

from app.config import ZONES, mongo_db, mongo_uri
from app.db import connect

ESPERA_SEG = 30

# pg_has_role(..., 'MEMBER') incluye la pertenencia heredada: una cuenta «normal» a la que
# le otorgaron el rol administrativo también se detecta.
SQL_PRIVILEGIOS = """
SELECT current_user AS usuario,
       EXISTS (SELECT 1 FROM pg_roles r
               WHERE (r.rolsuper OR r.rolcreatedb OR r.rolcreaterole OR r.rolreplication OR r.rolbypassrls)
                 AND pg_has_role(current_user, r.oid, 'MEMBER')) AS administrativa,
       has_schema_privilege(current_user, 'public', 'CREATE')
         OR EXISTS (SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
                    WHERE n.nspname = 'public' AND pg_has_role(current_user, c.relowner, 'MEMBER')) AS ddl,
       has_table_privilege(current_user, 'usuarios', 'SELECT') AS lee_usuarios,
       has_table_privilege(current_user, 'pedidos', 'INSERT') AS crea_pedidos,
       has_column_privilege(current_user, 'eventos_outbox', 'enviado_en', 'UPDATE') AS marca_outbox
"""


def problemas_postgres(servicio: str, fila: dict) -> list[str]:
    """Reglas sobre los privilegios leídos; lista vacía = cuenta correcta."""
    problemas = []
    if fila["administrativa"]:
        problemas.append("es administrativa (superusuario, CREATEDB, CREATEROLE, REPLICATION o BYPASSRLS)")
    if fila["ddl"]:
        problemas.append("puede modificar el esquema (DDL)")
    if servicio == "api" and not (fila["lee_usuarios"] and fila["crea_pedidos"]):
        problemas.append("no es la cuenta de la API (¿se usó la del worker o la de analítica?)")
    if servicio == "worker":
        if fila["lee_usuarios"] or fila["crea_pedidos"]:
            problemas.append("tiene permisos ajenos al outbox (¿se usó la cuenta de la API?)")
        if not fila["marca_outbox"]:
            problemas.append("no puede marcar eventos del outbox")
    return problemas


def problemas_mongo(privilegios: list[dict], base: str) -> list[str]:
    """El worker solo puede tener privilegios sobre <base>.eventos."""
    ajenos = [p for p in privilegios
              if (p["resource"].get("db"), p["resource"].get("collection")) != (base, "eventos")]
    if ajenos:
        return [f"tiene privilegios fuera de {base}.eventos (¿root u otra cuenta?)"]
    return [] if privilegios else ["no tiene privilegios sobre el outbox"]


def _revisar_postgres(servicio: str, limite: float) -> list[str]:
    problemas = []
    for zona in ZONES:
        while True:
            try:
                with connect(zona) as conn, conn.cursor() as cur:
                    cur.execute(SQL_PRIVILEGIOS)
                    fila = cur.fetchone()
            except psycopg.OperationalError:
                if time.monotonic() < limite:
                    time.sleep(2)
                    continue
                print(f"AVISO {zona}: sin conexión; no se pudo comprobar la cuenta", flush=True)
                break
            problemas += [f"{zona}: la cuenta {fila['usuario']} {p}" for p in problemas_postgres(servicio, fila)]
            break
    return problemas


def _revisar_mongo(limite: float) -> list[str]:
    from pymongo import MongoClient
    from pymongo.errors import PyMongoError

    while True:
        cliente = MongoClient(mongo_uri(), serverSelectionTimeoutMS=3000)
        try:
            estado = cliente.admin.command({"connectionStatus": 1, "showPrivileges": True})
        except PyMongoError:
            if time.monotonic() < limite:
                time.sleep(2)
                continue
            print("AVISO MongoDB: sin conexión; no se pudo comprobar la cuenta", flush=True)
            return []
        finally:
            cliente.close()
        info = estado["authInfo"]
        nombre = ", ".join(u["user"] for u in info["authenticatedUsers"])
        return [f"MongoDB: la cuenta {nombre} {p}"
                for p in problemas_mongo(info["authenticatedUserPrivileges"], mongo_db())]


def main(argv: list[str]) -> int:
    if len(argv) != 1 or argv[0] not in ("api", "worker"):
        print("Uso: python -m scripts.verificar_cuentas api|worker", file=sys.stderr)
        return 2
    servicio = argv[0]
    limite = time.monotonic() + ESPERA_SEG
    try:
        problemas = _revisar_postgres(servicio, limite)
        if servicio == "worker":
            problemas += _revisar_mongo(limite)
    except RuntimeError as exc:  # configuración rechazada por app.config
        problemas = [str(exc)]
    for problema in problemas:
        print(f"CUENTA RECHAZADA ({servicio}): {problema}", file=sys.stderr, flush=True)
    if problemas:
        return 1
    print(f"Cuentas de servicio verificadas ({servicio})", flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
