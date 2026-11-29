#!/bin/sh
# Solo corre en la primera inicialización del primario.
# Crea la cuenta de replicación (sin acceso a datos) y la regla de pg_hba.
set -eu
psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" \
  -v usuario="$REPL_USER" -v clave="$REPL_PASSWORD" <<'SQL'
CREATE ROLE :"usuario" WITH REPLICATION LOGIN PASSWORD :'clave';
SQL
echo "host replication ${REPL_USER} all scram-sha-256" >> "$PGDATA/pg_hba.conf"
