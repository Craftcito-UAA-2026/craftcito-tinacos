#!/usr/bin/env bash
# Aplica las cuentas de servicio con las cuentas ADMINISTRATIVAS (idempotente):
#   - database/002_seguridad.sql en los tres fragmentos PostgreSQL
#     (API craftcito_api, analítica, worker del outbox);
#   - database/003_mongo_worker.js en MongoDB (usuario restringido del worker).
#
#   bash scripts/aplicar_seguridad_bd.sh                 # desarrollo (compose.yaml)
#   PRODUCCION=1 bash scripts/aplicar_seguridad_bd.sh    # Azure (compose.yaml + compose.produccion.yaml)
#
# Contraseñas y sal se leen de .env (DB_APP_*, DB_ANA_*, DB_WORKER_*, MONGO_WORKER_*,
# SEUDONIMO_SAL); nunca se escriben en el SQL, en Git ni en la línea de comandos de
# MongoDB. Docker con sudo si el usuario no tiene acceso al socket (scripts/lib_docker.sh).
# No borra datos, tablas, bases, colecciones ni volúmenes.
set -euo pipefail
export MSYS_NO_PATHCONV=1  # Git Bash en Windows: no reescribir rutas tipo /api o /app
RAIZ="$(cd "$(dirname "$0")/.." && pwd)"
cd "$RAIZ"
# shellcheck source=scripts/lib_docker.sh
source "$RAIZ/scripts/lib_docker.sh"
elegir_docker
if [ "${PRODUCCION:-0}" = 1 ]; then
  COMPOSE=("${DOCKER[@]}" compose -f compose.yaml -f compose.produccion.yaml --env-file .env)
else
  COMPOSE=("${DOCKER[@]}" compose -f compose.yaml)
fi

set -a; . ./.env; set +a
faltan=()
for v in DB_APP_USER DB_APP_PASSWORD DB_ANA_USER DB_ANA_PASSWORD SEUDONIMO_SAL \
         DB_WORKER_USER DB_WORKER_PASSWORD MONGO_WORKER_USER MONGO_WORKER_PASSWORD; do
  [ -n "${!v:-}" ] || faltan+=("$v")
done
[ ${#faltan[@]} -eq 0 ] || { echo "Faltan en .env: ${faltan[*]}" >&2; exit 1; }
for v in DB_APP_PASSWORD DB_ANA_PASSWORD DB_WORKER_PASSWORD MONGO_WORKER_PASSWORD; do
  case "${!v}" in CAMBIAR_*) echo "$v conserva el valor de ejemplo" >&2; exit 1 ;; esac
done
[ "$DB_WORKER_USER" != "$DB_USER" ] || { echo "DB_WORKER_USER no puede ser la cuenta administrativa" >&2; exit 1; }
[ "$MONGO_WORKER_USER" != "$MONGO_USER" ] || { echo "MONGO_WORKER_USER no puede ser la cuenta root" >&2; exit 1; }

for zona in norte centro sur; do
  echo "== pg_${zona}"
  "${COMPOSE[@]}" exec -T "pg_${zona}" sh -c 'psql -v ON_ERROR_STOP=1 -q -U "$POSTGRES_USER" -d "$POSTGRES_DB" \
      -v app_user="$1" -v app_password="$2" -v ana_user="$3" -v ana_password="$4" -v sal="$5" \
      -v worker_user="$6" -v worker_password="$7"' \
      _ "$DB_APP_USER" "$DB_APP_PASSWORD" "$DB_ANA_USER" "$DB_ANA_PASSWORD" "$SEUDONIMO_SAL" \
      "$DB_WORKER_USER" "$DB_WORKER_PASSWORD" \
      < database/002_seguridad.sql
  # Comprobación: el worker no es superusuario ni puede crear bases o roles.
  "${COMPOSE[@]}" exec -T "pg_${zona}" sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -Atc \
      "SELECT rolname||'"'"' superusuario='"'"'||rolsuper||'"'"' crea_bd='"'"'||rolcreatedb||'"'"' crea_roles='"'"'||rolcreaterole FROM pg_roles WHERE rolname = '"'"'$1'"'"'"' \
      _ "$DB_WORKER_USER"
done

echo "== mongo"
b64() { printf '%s' "$1" | base64 | tr -d '\n'; }
{
  printf 'const B64_USUARIO = "%s", B64_CLAVE = "%s", B64_BASE = "%s";\n' \
    "$(b64 "$MONGO_WORKER_USER")" "$(b64 "$MONGO_WORKER_PASSWORD")" "$(b64 "${MONGO_DB:-craftcito_analytics}")"
  cat database/003_mongo_worker.js
} | "${COMPOSE[@]}" exec -T mongo sh -c 'mongosh --quiet --norc -u "$MONGO_INITDB_ROOT_USERNAME" \
      -p "$MONGO_INITDB_ROOT_PASSWORD" --authenticationDatabase admin --file /dev/stdin'

echo "Cuentas de servicio configuradas (API, analítica y worker)."
