# Se ejecuta DENTRO de cada contenedor con sus propias variables. Solo lectura: las
# pruebas de escritura se hacen dentro de una transacción que siempre se revierte.
import sys, psycopg
from app.config import ZONES
from app.db import connect
servicio = sys.argv[1]
SQL = """SELECT current_user, session_user, inet_server_addr()::text AS servidor,
 (SELECT rolsuper FROM pg_roles WHERE rolname=current_user) AS super,
 has_table_privilege('usuarios','SELECT') AS lee_usuarios,
 has_table_privilege('pedidos','INSERT') AS crea_pedidos,
 has_table_privilege('eventos_outbox','SELECT') AS lee_outbox,
 has_column_privilege('eventos_outbox','enviado_en','UPDATE') AS marca_outbox,
 has_table_privilege('eventos_outbox','DELETE') AS borra_outbox,
 has_schema_privilege('public','CREATE') AS ddl,
 (SELECT setting FROM pg_settings WHERE name='ssl') AS ssl"""
for z in ZONES:
    with connect(z) as c:
        f = c.execute(SQL).fetchone()
        print(f"{servicio} {z}: " + " ".join(f"{k}={v}" for k, v in f.items()))
        for nombre, sql in [("CREATE TABLE", "CREATE TABLE prueba_priv(x int)"),
                            ("CREATE ROLE", "CREATE ROLE prueba_priv"),
                            ("DELETE outbox", "DELETE FROM eventos_outbox WHERE false")]:
            try:
                with c.transaction():
                    c.execute(sql)
                    raise RuntimeError("revertir")
            except psycopg.errors.InsufficientPrivilege:
                print(f"   {nombre}: DENEGADO")
            except RuntimeError:
                print(f"   {nombre}: permitido (revertido)")
if servicio == "worker":
    from pymongo import MongoClient
    from app.config import mongo_uri, mongo_db
    m = MongoClient(mongo_uri(), serverSelectionTimeoutMS=5000)
    st = m[mongo_db()].command("connectionStatus", showPrivileges=True)["authInfo"]
    print("mongo usuario:", [u["user"] + "@" + u["db"] for u in st["authenticatedUsers"]])
    print("mongo roles:", [r["role"] for r in st["authenticatedUserRoles"]])
    print("mongo privilegios:", sorted({p["resource"].get("db","") + "." + p["resource"].get("collection","*") + ":" + ",".join(sorted(p["actions"])) for p in st["authenticatedUserPrivileges"]}))
    for nombre, fn in [("leer otra colección", lambda: m[mongo_db()]["otra"].find_one()),
                       ("listar bases", lambda: m.list_database_names()),
                       ("borrar eventos", lambda: m[mongo_db()]["eventos"].delete_many({"event_id": "__no_existe__"}))]:
        try:
            fn(); print(f"   {nombre}: permitido")
        except Exception as e:
            print(f"   {nombre}: DENEGADO ({type(e).__name__})")
