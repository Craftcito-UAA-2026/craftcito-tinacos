#!/usr/bin/env bash
# Prueba del TLS interno de PostgreSQL con contenedores desechables (no toca producción).
# Usa el MISMO comando de servidor que compose.tls-postgres.yaml (se extrae de
# `docker compose config`) y los certificados de infra/tls/generar_certificados_postgres.sh.
#
#   bash tests/infra/test_tls_postgres.sh
set -uo pipefail
RAIZ="$(cd "$(dirname "$0")/../.." && pwd)"
pasaron=0; fallaron=0
ok()  { echo "  OK    $*"; pasaron=$((pasaron+1)); }
mal() { echo "  FALLA $*"; fallaron=$((fallaron+1)); }
TMP="$(mktemp -d)"
RED="prueba_tls_$$"; PG1="pg_tls1_$$"; PG2="pg_tls2_$$"; PUERTO=55543
trap 'docker rm -f "$PG1" "$PG2" >/dev/null 2>&1; docker network rm "$RED" >/dev/null 2>&1; rm -rf "$TMP"' EXIT
command -v cygpath >/dev/null && win() { cygpath -m "$1"; } || win() { echo "$1"; }
PY="${PY:-}"
for c in "$RAIZ/backend/.venv/Scripts/python" "$RAIZ/backend/.venv/bin/python" python3 python; do
  [ -n "$PY" ] && break
  command -v "$c" >/dev/null 2>&1 && "$c" -c 'import psycopg' >/dev/null 2>&1 && PY="$c"
done

echo "== Certificados"
bash "$RAIZ/infra/tls/generar_certificados_postgres.sh" "$TMP/certs" >/dev/null 2>&1 && ok "CA interna y certificado generados" || { mal "no se generaron"; exit 1; }
bash "$RAIZ/infra/tls/generar_certificados_postgres.sh" "$TMP/otra_ca" >/dev/null 2>&1
CERTS="$(win "$TMP/certs")"; OTRA="$(win "$TMP/otra_ca")"; HBA="$(win "$RAIZ/infra/tls/pg_hba_tls.conf")"

echo "== Configuración de Compose"
# Con DB_SSLMODE y URL hostiles en .env: no deben llegar a ningún contenedor.
printf '%s\n' DB_USER=adm DB_PASSWORD=p MONGO_USER=m MONGO_PASSWORD=mp DB_APP_USER=api DB_APP_PASSWORD=a \
  DB_WORKER_USER=wk DB_WORKER_PASSWORD=w MONGO_WORKER_USER=mw MONGO_WORKER_PASSWORD=mwp JWT_SECRET=j \
  DB_SSLMODE=disable DB_CENTRO_URL=postgresql://adm:p@pg_centro/tinacos_db?sslmode=disable > "$TMP/env"
docker compose --env-file "$TMP/env" -f "$RAIZ/compose.yaml" -f "$RAIZ/compose.tls-postgres.yaml" config --format json > "$TMP/f1.json" \
  && ok "compose.tls-postgres.yaml válido" || mal "compose.tls-postgres.yaml inválido"
docker compose --env-file "$TMP/env" -f "$RAIZ/compose.yaml" -f "$RAIZ/compose.tls-postgres.yaml" -f "$RAIZ/compose.tls-postgres-estricto.yaml" config --format json > "$TMP/f2.json" \
  && ok "compose.tls-postgres-estricto.yaml válido" || mal "compose.tls-postgres-estricto.yaml inválido"
leer() { "$PY" -c 'import json,sys;d=json.load(open(sys.argv[1]));exec(sys.argv[2])' "$1" "$2"; }
SCRIPT=$(leer "$TMP/f1.json" 'print(d["services"]["pg_norte"]["command"][2].replace("$$","$"))')
for s in api mongo_worker migraciones; do
  modo=$(leer "$TMP/f1.json" "print(d['services']['$s']['environment'].get('DB_SSLMODE'), d['services']['$s']['environment'].get('DB_SSLROOTCERT'))")
  [ "$modo" = "verify-full /run/craftcito-tls/ca.crt" ] && ok "$s usa verify-full con la CA interna" || mal "$s: $modo"
done
grep -q 'sslmode=disable\|_URL"' "$TMP/f1.json" && mal "una URL del .env llegó a la configuración" || ok "DB_SSLMODE=disable y DB_CENTRO_URL del .env se ignoran"
extra=$(leer "$TMP/f2.json" 'print(d["services"]["pg_sur"]["environment"].get("PG_TLS_EXTRA"))')
[ "$extra" = "-c hba_file=/etc/craftcito-hba/pg_hba_tls.conf" ] && ok "fase 2 activa el pg_hba solo-TLS" || mal "fase 2: $extra"

echo "== Servidor fase 1 (TLS disponible)"
docker network create "$RED" >/dev/null
iniciar() {  # iniciar <nombre> <puerto> [extra]
  docker run -d --name "$1" --network "$RED" --network-alias pg_norte -p "127.0.0.1:$2:5432" \
    -e POSTGRES_USER=adm -e POSTGRES_PASSWORD=clave_prueba -e POSTGRES_DB=tinacos_db -e PG_TLS_EXTRA="${3:-}" \
    -v "$CERTS:/etc/craftcito-tls:ro" -v "$HBA:/etc/craftcito-hba/pg_hba_tls.conf:ro" \
    postgres:16-alpine sh -c "$SCRIPT" >/dev/null
  local n=0; until docker exec "$1" psql -U adm -d tinacos_db -Atc 'SELECT 1' >/dev/null 2>&1; do n=$((n+1)); [ $n -gt 60 ] && return 1; sleep 1; done; sleep 2
}
iniciar "$PG1" "$PUERTO" || { mal "el servidor con TLS no arrancó"; docker logs "$PG1" | tail -5; }
[ "$(docker exec "$PG1" psql -U adm -d tinacos_db -Atc 'SHOW ssl')" = on ] && ok "ssl=on" || mal "ssl no está activo"
cliente() {  # cliente <host> <sslmode> [dir_ca]
  docker run --rm --network "$RED" -v "${3:-$CERTS}:/certs:ro" -e PGPASSWORD=clave_prueba postgres:16-alpine \
    psql "host=$1 port=5432 dbname=tinacos_db user=adm sslmode=$2 sslrootcert=/certs/ca.crt connect_timeout=5" \
    -Atc "SELECT ssl||' '||coalesce(version,'-')||' '||coalesce(cipher,'-') FROM pg_stat_ssl WHERE pid=pg_backend_pid()" 2>&1
}
r=$(cliente pg_norte verify-full) && [[ "$r" == "true TLSv1."* ]] && ok "verify-full por nombre del servicio: $r" || mal "verify-full: $r"
r=$(cliente pg_norte verify-full "$OTRA") && mal "aceptó una CA distinta: $r" || { grep -qi "certificate verify failed" <<<"$r" && ok "rechaza un certificado de otra CA" || mal "CA distinta falló por otra causa: $r"; }
ip=$(docker inspect -f "{{(index .NetworkSettings.Networks \"$RED\").IPAddress}}" "$PG1")
r=$(cliente "$ip" verify-full) && mal "aceptó un nombre de host que no está en el certificado: $r" || { grep -qi "does not match host name" <<<"$r" && ok "rechaza un nombre de host fuera del certificado ($ip)" || mal "nombre de host: $r"; }
r=$(cliente pg_norte disable) && [[ "$r" == "false "* ]] && ok "fase 1 todavía acepta conexiones sin TLS (rollback sencillo)" || mal "fase 1 sin TLS: $r"

if [ -n "$PY" ]; then
  r=$(cd "$RAIZ/backend" && env DB_USER=adm DB_PASSWORD=clave_prueba DB_NORTE_HOST=localhost DB_NORTE_PORT=$PUERTO \
      DB_SSLMODE=verify-full DB_SSLROOTCERT="$(win "$TMP/certs/ca.crt")" "$PY" -c '
from app.db import connect
with connect("norte") as c, c.cursor() as cur:
    cur.execute("SELECT ssl, version FROM pg_stat_ssl WHERE pid=pg_backend_pid()")
    print(cur.fetchone())' 2>&1)
  grep -q "'ssl': True" <<<"$r" && ok "config.dsn()+psycopg (API, worker y migraciones) con verify-full: $r" || mal "config.dsn(): $r"
else
  mal "no hay Python con psycopg para probar config.dsn()"
fi

echo "== Servidor fase 2 (solo TLS por red)"
iniciar "$PG2" $((PUERTO+1)) "-c hba_file=/etc/craftcito-hba/pg_hba_tls.conf" || mal "el servidor estricto no arrancó"
docker network disconnect "$RED" "$PG1" >/dev/null 2>&1   # que el alias pg_norte apunte solo al estricto
r=$(cliente pg_norte verify-full) && [[ "$r" == "true TLSv1."* ]] && ok "verify-full aceptado: $r" || mal "verify-full en fase 2: $r"
r=$(cliente pg_norte disable) && mal "aceptó una conexión sin TLS: $r" || { grep -qiE "no encryption|rejects connection" <<<"$r" && ok "rechaza conexiones sin TLS" || mal "sin TLS falló por otra causa: $r"; }
[ "$(docker exec "$PG2" psql -U adm -d tinacos_db -Atc 'SELECT 1')" = 1 ] && ok "socket local (respaldos, psql administrativo) sigue funcionando" || mal "socket local"
docker exec "$PG2" sh -c 'pg_dump -U adm -d tinacos_db -Fc | wc -c' | grep -qE '^[1-9]' && ok "pg_dump por socket funciona con TLS estricto" || mal "pg_dump"

echo "== Resultado: $pasaron OK, $fallaron FALLA"
[ "$fallaron" = 0 ]
