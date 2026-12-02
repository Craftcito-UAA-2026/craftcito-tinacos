#!/usr/bin/env bash
# Pruebas positivas y negativas de autorización del worker del outbox, con PostgreSQL 16
# y MongoDB 7 REALES en contenedores desechables (puertos solo en 127.0.0.1).
#
#   bash tests/infra/test_minimo_privilegio.sh
#
# Comprueba:
#   1. database/002_seguridad.sql y database/003_mongo_worker.js son idempotentes (se aplican 2 veces).
#   2. PostgreSQL: el worker lee id/tipo/payload/enviado_en, bloquea con FOR UPDATE SKIP LOCKED
#      y actualiza enviado_en; NO lee usuarios/pedidos ni otras columnas, NO inserta, borra,
#      actualiza otras columnas ni crea tablas; no es superusuario.
#   3. MongoDB: el worker inserta/actualiza y crea índices en <base>.eventos; NO lee, NO borra
#      la colección, NO escribe en otras colecciones o bases, NO lista bases.
#   4. dispatch_outbox.once() con las cuentas restringidas: envía, no duplica al repetir y
#      reenviar un evento no crea copias ($setOnInsert + índice único).
#   5. El arranque de la API y del worker (compose.yaml) descarta las credenciales ajenas.
set -uo pipefail
RAIZ="$(cd "$(dirname "$0")/../.." && pwd)"
pasaron=0; fallaron=0
ok()  { echo "  OK    $*"; pasaron=$((pasaron+1)); }
mal() { echo "  FALLA $*"; fallaron=$((fallaron+1)); }

PG="prueba_priv_pg_$$"; MG="prueba_priv_mongo_$$"
PUERTO_PG=55533; PUERTO_MG=55517
clave() { head -c 18 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 20; }
ADMIN_PG=admin_prueba; ADMIN_PG_PASS=$(clave)
ROOT_MG=root_prueba; ROOT_MG_PASS=$(clave)
APP_PASS=$(clave); ANA_PASS=$(clave); WORKER_PASS=$(clave); MWORKER_PASS="$(clave)'\"\$x"  # comillas a propósito
WORKER=craftcito_worker; MWORKER=craftcito_worker; BASE=craftcito_analytics
trap 'docker rm -f "$PG" "$MG" >/dev/null 2>&1' EXIT

docker run -d --name "$PG" -p "127.0.0.1:$PUERTO_PG:5432" -e POSTGRES_USER=$ADMIN_PG \
  -e POSTGRES_PASSWORD="$ADMIN_PG_PASS" -e POSTGRES_DB=tinacos_db postgres:16-alpine >/dev/null
docker run -d --name "$MG" -p "127.0.0.1:$PUERTO_MG:27017" -e MONGO_INITDB_ROOT_USERNAME=$ROOT_MG \
  -e MONGO_INITDB_ROOT_PASSWORD="$ROOT_MG_PASS" mongo:7 >/dev/null
until docker exec "$PG" psql -U $ADMIN_PG -d tinacos_db -Atc 'SELECT 1' >/dev/null 2>&1; do sleep 1; done
until docker exec "$MG" mongosh --quiet -u $ROOT_MG -p "$ROOT_MG_PASS" --authenticationDatabase admin --eval 'db.runCommand({ping:1})' >/dev/null 2>&1; do sleep 1; done
sleep 2   # el entrypoint de postgres reinicia el servidor tras initdb

admin_sql() { docker exec -i "$PG" psql -v ON_ERROR_STOP=1 -q -U $ADMIN_PG -d tinacos_db "$@"; }
admin_sql < "$RAIZ/database/001_schema.sql" >/dev/null

aplicar_pg() {
  docker exec -i "$PG" sh -c 'psql -v ON_ERROR_STOP=1 -q -U "$POSTGRES_USER" -d "$POSTGRES_DB" \
      -v app_user="$1" -v app_password="$2" -v ana_user="$3" -v ana_password="$4" -v sal="$5" \
      -v worker_user="$6" -v worker_password="$7"' \
      _ craftcito_api "$APP_PASS" craftcito_analitica "$ANA_PASS" "sal-de-prueba" "$WORKER" "$WORKER_PASS" \
      < "$RAIZ/database/002_seguridad.sql"
}
b64() { printf '%s' "$1" | base64 | tr -d '\n'; }
aplicar_mongo() {
  { printf 'const B64_USUARIO = "%s", B64_CLAVE = "%s", B64_BASE = "%s";\n' "$(b64 "$MWORKER")" "$(b64 "$MWORKER_PASS")" "$(b64 "$BASE")"
    cat "$RAIZ/database/003_mongo_worker.js"; } \
  | docker exec -i "$MG" mongosh --quiet --norc -u $ROOT_MG -p "$ROOT_MG_PASS" --authenticationDatabase admin --file /dev/stdin
}

echo "== 1. Migraciones idempotentes"
aplicar_pg >/dev/null 2>&1 && aplicar_pg >/dev/null 2>&1 && ok "002_seguridad.sql aplicada dos veces" || mal "002_seguridad.sql falló"
aplicar_mongo >/dev/null 2>&1 && salida=$(aplicar_mongo 2>&1) && ok "003_mongo_worker.js aplicada dos veces: ${salida##*$'\n'}" || mal "003_mongo_worker.js falló: $salida"

echo "== 2. PostgreSQL"
worker_sql() { docker exec -e PGPASSWORD="$WORKER_PASS" "$PG" psql -h 127.0.0.1 -U "$WORKER" -d tinacos_db -v ON_ERROR_STOP=1 -Atc "$1" 2>&1; }
permitido() { if r=$(worker_sql "$2"); then ok "$1"; else mal "$1: $r"; fi; }
denegado()  { if r=$(worker_sql "$2"); then mal "$1: se permitió ($r)"; elif grep -qi "permission denied" <<<"$r"; then ok "$1"; else mal "$1: falló por otra causa: $r"; fi; }
admin_sql -c "INSERT INTO eventos_outbox(tipo,payload) SELECT 'pedido_creado', jsonb_build_object('event_id','evt-'||g,'zone','norte','created_at',now()::text) FROM generate_series(1,3) g" >/dev/null
attrs=$(admin_sql -Atc "SELECT rolsuper||','||rolcreatedb||','||rolcreaterole||','||rolreplication||','||rolbypassrls FROM pg_roles WHERE rolname='$WORKER'")
[ "$attrs" = "false,false,false,false,false" ] && ok "worker sin superusuario, CREATEDB, CREATEROLE, REPLICATION ni BYPASSRLS" || mal "atributos del worker: $attrs"
permitido "lee id, tipo, payload y enviado_en" "SELECT count(*) FROM (SELECT id,tipo,payload FROM eventos_outbox WHERE enviado_en IS NULL) t"
permitido "bloquea con FOR UPDATE SKIP LOCKED" "BEGIN; SELECT id FROM eventos_outbox WHERE enviado_en IS NULL ORDER BY id LIMIT 100 FOR UPDATE SKIP LOCKED; ROLLBACK;"
permitido "actualiza enviado_en" "BEGIN; UPDATE eventos_outbox SET enviado_en=now() WHERE id=1; ROLLBACK;"
denegado "no lee usuarios" "SELECT count(*) FROM usuarios"
denegado "no lee pedidos" "SELECT count(*) FROM pedidos"
denegado "no lee inventario" "SELECT count(*) FROM inventario_sucursal"
denegado "no lee creado_en del outbox (columna no otorgada)" "SELECT creado_en FROM eventos_outbox"
denegado "no modifica tipo ni payload" "UPDATE eventos_outbox SET tipo='x' WHERE id=1"
denegado "no inserta eventos" "INSERT INTO eventos_outbox(tipo,payload) VALUES ('x','{}')"
denegado "no borra eventos" "DELETE FROM eventos_outbox"
denegado "no crea tablas" "CREATE TABLE intruso(id int)"
denegado "no ejecuta el procedimiento de inventario" "CALL sp_ajustar_inventario(1,1,1)"
if r=$(worker_sql "CREATE DATABASE intrusa"); then mal "crea bases: $r"; else ok "no crea bases"; fi
r=$(docker exec -e PGPASSWORD="$APP_PASS" "$PG" psql -h 127.0.0.1 -U craftcito_api -d tinacos_db -Atc "SELECT count(*) FROM usuarios" 2>&1) \
  && ok "la API conserva sus permisos (lee usuarios)" || mal "la API perdió permisos: $r"

echo "== 3. MongoDB"
worker_mongo() { docker exec "$MG" mongosh --quiet --norc -u "$MWORKER" -p "$MWORKER_PASS" --authenticationDatabase admin "$BASE" --eval "$1" 2>&1; }
mpermitido() { if r=$(worker_mongo "$2"); then ok "$1"; else mal "$1: $r"; fi; }
mdenegado()  { if r=$(worker_mongo "$2"); then mal "$1: se permitió ($r)"; elif grep -qiE "not authorized|unauthorized|requires authentication" <<<"$r"; then ok "$1"; else mal "$1: falló por otra causa: $r"; fi; }
mpermitido "crea el índice único event_id" 'db.eventos.createIndex({event_id:1},{unique:true})'
mpermitido "upsert con \$setOnInsert en eventos" 'db.eventos.updateOne({event_id:"manual"},{$setOnInsert:{event_id:"manual",x:1}},{upsert:true})'
mdenegado "no lee eventos" 'db.eventos.findOne()'
mdenegado "no cuenta eventos" 'db.eventos.countDocuments({})'
mdenegado "no borra documentos" 'db.eventos.deleteMany({})'
mdenegado "no elimina la colección" 'db.eventos.drop()'
mdenegado "no escribe en reportes_ventas" 'db.reportes_ventas.insertOne({x:1})'
mdenegado "no escribe en otra base" 'db.getSiblingDB("craftcito_analitica").reportes_ventas.insertOne({x:1})'
# listDatabases se permite a todo usuario autenticado, pero MongoDB filtra la lista a las
# bases donde tiene privilegios (authorizedDatabases): no debe ver admin, config ni otras.
visibles=$(worker_mongo 'db.adminCommand({listDatabases:1, nameOnly:true}).databases.map(d=>d.name).join(",")')
[ "$visibles" = "$BASE" ] && ok "solo ve su propia base al listar ($visibles)" || mal "bases visibles: $visibles"
mdenegado "no crea usuarios" 'db.getSiblingDB("admin").createUser({user:"x",pwd:"x",roles:[]})'

echo "== 4. dispatch_outbox con cuentas restringidas"
PY="${PY:-}"
for c in "$RAIZ/backend/.venv/Scripts/python" "$RAIZ/backend/.venv/bin/python" python3 python; do
  [ -n "$PY" ] && break
  if command -v "$c" >/dev/null 2>&1 && "$c" -c 'import pymongo, psycopg' >/dev/null 2>&1; then PY="$c"; fi
done
if [ -z "$PY" ]; then
  mal "no hay Python con pymongo y psycopg (pip install -r backend/requirements.txt)"
else
  uri="mongodb://${MWORKER}:$("$PY" -c 'import sys,urllib.parse;print(urllib.parse.quote_plus(sys.argv[1]))' "$MWORKER_PASS")@127.0.0.1:${PUERTO_MG}/?authSource=admin"
  despachar() {
    (cd "$RAIZ/backend" && env -u DB_SSLMODE DB_USER="$WORKER" DB_PASSWORD="$WORKER_PASS" \
      DB_NORTE_HOST=127.0.0.1 DB_CENTRO_HOST=127.0.0.1 DB_SUR_HOST=127.0.0.1 \
      DB_NORTE_PORT=$PUERTO_PG DB_CENTRO_PORT=$PUERTO_PG DB_SUR_PORT=$PUERTO_PG \
      MONGO_URL="$uri" MONGO_DB="$BASE" "$PY" -c 'from scripts.dispatch_outbox import once; print(once())' 2>&1)
  }
  contar() { docker exec "$MG" mongosh --quiet -u $ROOT_MG -p "$ROOT_MG_PASS" --authenticationDatabase admin "$BASE" --eval "$1"; }
  n=$(despachar); [ "$n" = 3 ] && ok "primer envío: 3 eventos" || mal "primer envío: $n"
  n=$(despachar); [ "$n" = 0 ] && ok "segundo envío: 0 (no reenvía lo ya enviado)" || mal "segundo envío: $n"
  pendientes=$(admin_sql -Atc "SELECT count(*) FROM eventos_outbox WHERE enviado_en IS NULL")
  [ "$pendientes" = 0 ] && ok "outbox sin pendientes" || mal "pendientes: $pendientes"
  admin_sql -c "UPDATE eventos_outbox SET enviado_en=NULL WHERE id=2" >/dev/null
  n=$(despachar); [ "$n" = 1 ] && ok "reenvío forzado de un evento: 1" || mal "reenvío: $n"
  total=$(contar 'db.eventos.countDocuments({event_id:/^evt-/})')
  [ "$total" = 3 ] && ok "MongoDB conserva 3 eventos únicos (sin duplicados)" || mal "MongoDB tiene $total eventos"
  idx=$(contar 'db.eventos.getIndexes().length')
  [ "$idx" = 3 ] && ok "índices _id, event_id (único) y zone+created_at" || mal "índices: $idx"
fi

echo "== 4b. Migración de promociones con la cuenta administrativa (catálogo masivo)"
if [ -n "$PY" ]; then
  if (cd "$RAIZ/backend" && env -u DB_SSLMODE DB_USER=$ADMIN_PG DB_PASSWORD="$ADMIN_PG_PASS" DB_APP_USER=craftcito_api         DB_NORTE_HOST=127.0.0.1 DB_CENTRO_HOST=127.0.0.1 DB_SUR_HOST=127.0.0.1         DB_NORTE_PORT=$PUERTO_PG DB_CENTRO_PORT=$PUERTO_PG DB_SUR_PORT=$PUERTO_PG         "$PY" -c 'from app import promociones
from app.db import connect
for _ in range(2):
    with connect("centro") as conn, conn.cursor() as cur:
        promociones.migrar(cur)' >/dev/null 2>&1); then
    ok "promociones.migrar idempotente con la cuenta administrativa"
  else
    mal "promociones.migrar falló"
  fi
  api_sql() { docker exec -e PGPASSWORD="$APP_PASS" "$PG" psql -h 127.0.0.1 -U craftcito_api -d tinacos_db -v ON_ERROR_STOP=1 -Atc "$1" 2>&1; }
  r=$(api_sql "BEGIN; INSERT INTO promociones(codigo,nombre,porcentaje,categoria_id,inicio,fin) SELECT 'prueba-api','Prueba API',10,id,now(),now()+interval '1 day' FROM categorias LIMIT 1; UPDATE promociones SET activa=false WHERE codigo='prueba-api'; SELECT count(*) FROM promociones; ROLLBACK;")     && ok "la API lee, crea y actualiza promociones (RBAC en la API)" || mal "la API no puede administrar promociones: $r"
  denegado "el worker no lee promociones" "SELECT count(*) FROM promociones"
  denegado "el worker no lee los precios históricos" "SELECT precio_original FROM detalle_pedido"
  r=$(api_sql "DELETE FROM promociones") && mal "la API puede borrar promociones: $r" || ok "la API no puede borrar promociones (sin DELETE)"
fi

echo "== 5. Entorno de arranque de la API y del worker (compose.yaml)"
cfg=$(mktemp)
printf 'DB_USER=adm\nDB_PASSWORD=p\nMONGO_USER=m\nMONGO_PASSWORD=mp\n' > "$cfg.env"
if docker compose --env-file "$cfg.env" -f "$RAIZ/compose.yaml" config --format json > "$cfg" 2>/dev/null; then
  for servicio in api mongo_worker; do
    cmd=$("${PY:-python3}" -c 'import json,sys;print(json.load(open(sys.argv[1]))["services"][sys.argv[2]]["command"][2])' "$cfg" "$servicio" \
      | sed -e 's/\$\$/$/g' -e 's/python -m scripts.migrate_roles && python -m app.seed &&//' \
            -e 's/uvicorn .*$/env/' -e 's/python -m scripts.dispatch_outbox/env/')
    entorno=$(docker run --rm -e DB_USER=adm -e DB_PASSWORD=admin-secreto -e MONGO_USER=root -e MONGO_PASSWORD=root-secreto \
      -e DB_APP_USER=craftcito_api -e DB_APP_PASSWORD=app-secreto -e DB_ANA_PASSWORD=ana-secreto \
      -e DB_WORKER_USER=craftcito_worker -e DB_WORKER_PASSWORD=worker-secreto \
      -e MONGO_WORKER_USER=craftcito_worker -e MONGO_WORKER_PASSWORD=mworker-secreto \
      -e SEUDONIMO_SAL=sal -e JWT_SECRET=jwt -e EVIDENCE_KEY=llave alpine:3.20 sh -c "$cmd")
    if [ "$servicio" = api ]; then
      grep -qx 'DB_USER=craftcito_api' <<<"$entorno" && grep -qx 'DB_PASSWORD=app-secreto' <<<"$entorno" \
        && ! grep -qE 'admin-secreto|root-secreto|mworker-secreto|worker-secreto|ana-secreto|^SEUDONIMO_SAL=|^MONGO_' <<<"$entorno" \
        && ok "API: atiende como craftcito_api, sin credenciales administrativas ni de MongoDB" \
        || mal "API: entorno inesperado: $(grep -E 'DB_|MONGO' <<<"$entorno" | tr '\n' ' ')"
    else
      grep -qx 'DB_USER=craftcito_worker' <<<"$entorno" && grep -qx 'MONGO_USER=craftcito_worker' <<<"$entorno" \
        && grep -qx 'MONGO_PASSWORD=mworker-secreto' <<<"$entorno" \
        && ! grep -qE 'admin-secreto|root-secreto|app-secreto|ana-secreto|^JWT_SECRET=|^EVIDENCE_KEY=' <<<"$entorno" \
        && ok "worker: cuentas restringidas, sin credenciales administrativas, root, JWT ni llave de evidencias" \
        || mal "worker: entorno inesperado: $(grep -E 'DB_|MONGO' <<<"$entorno" | tr '\n' ' ')"
    fi
  done
else
  mal "docker compose config falló"
fi
rm -f "$cfg" "$cfg.env"

echo "== Resultado: $pasaron OK, $fallaron FALLA"
[ "$fallaron" = 0 ]
