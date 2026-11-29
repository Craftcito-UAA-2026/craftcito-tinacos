#!/usr/bin/env bash
# Aplica database/002_seguridad.sql en los tres fragmentos con la cuenta administrativa.
# Contraseñas y sal se leen de .env (DB_APP_USER, DB_APP_PASSWORD, DB_ANA_USER,
# DB_ANA_PASSWORD, SEUDONIMO_SAL); nunca se escriben en el SQL ni en Git.
set -euo pipefail
export MSYS_NO_PATHCONV=1  # Git Bash en Windows: no reescribir rutas tipo /api o /app
RAIZ="$(cd "$(dirname "$0")/.." && pwd)"
cd "$RAIZ"
set -a; . ./.env; set +a
: "${DB_APP_USER:?}" "${DB_APP_PASSWORD:?}" "${DB_ANA_USER:?}" "${DB_ANA_PASSWORD:?}" "${SEUDONIMO_SAL:?}"
for zona in norte centro sur; do
  echo "== pg_${zona}"
  docker compose exec -T "pg_${zona}" sh -c 'psql -v ON_ERROR_STOP=1 -q -U "$POSTGRES_USER" -d "$POSTGRES_DB" \
      -v app_user="$1" -v app_password="$2" -v ana_user="$3" -v ana_password="$4" -v sal="$5"' \
      _ "$DB_APP_USER" "$DB_APP_PASSWORD" "$DB_ANA_USER" "$DB_ANA_PASSWORD" "$SEUDONIMO_SAL" \
      < database/002_seguridad.sql
done
echo "Cuentas de servicio y analítica configuradas."
