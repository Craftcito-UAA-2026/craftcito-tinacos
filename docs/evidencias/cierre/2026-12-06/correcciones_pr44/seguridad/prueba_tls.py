# Dentro de api / mongo_worker con su propia configuración (app.db.dsn). Solo lectura.
import sys, os, psycopg
from app.config import ZONES
from app.db import connect, dsn
servicio = sys.argv[1]
print(f"{servicio}: DB_SSLMODE={os.environ.get('DB_SSLMODE','')} DB_SSLROOTCERT={os.environ.get('DB_SSLROOTCERT','')}")
for z in ZONES:
    with connect(z) as c:
        f = c.execute("SELECT current_user u, s.ssl, s.version, s.cipher FROM pg_stat_ssl s WHERE s.pid = pg_backend_pid()").fetchone()
        info = c.info
        print(f"  {z}: usuario={f['u']} ssl={f['ssl']} {f['version']} {f['cipher']} host={info.host} sslmode={info.get_parameters().get('sslmode', '')}")
# Prueba negativa de identidad del servidor: mismo destino por IP (no está en el SAN) con verify-full
import socket
d = dsn(ZONES[0])
ip = socket.gethostbyname(f"pg_{ZONES[0]}")
try:
    psycopg.connect(d, host=ip, connect_timeout=5).close()
    print(f"  verify-full contra la IP {ip}: CONECTÓ (no esperado)")
except Exception as e:
    print(f"  verify-full contra la IP {ip}: RECHAZADO ({type(e).__name__}: {str(e).splitlines()[0][:110]})")
