#!/usr/bin/env bash
set -euo pipefail
# Ejecutar desde la raíz del proyecto (con Docker activo).
mkdir -p backups
now=$(date +%Y%m%d_%H%M%S)
for zona in norte centro sur; do
  docker compose exec -T "pg_${zona}" sh -c 'pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB" -Fc' > "backups/${zona}_${now}.dump"
done
printf 'Respaldos generados. Cifrarlos y guardarlos fuera del repositorio.\n'
