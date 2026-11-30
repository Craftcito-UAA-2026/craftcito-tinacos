#!/bin/sh
# Arranque de un nodo PostgreSQL del laboratorio de replicación.
#   NODO_ROL=primario   -> inicializa la base (esquema + datos sintéticos).
#   NODO_ROL=secundario -> clona al primario indicado en FUENTE con pg_basebackup
#                          y arranca en modo standby (réplica en streaming).
# Un nodo que ya tiene datos arranca tal cual: su rol lo decide su propio
# estado (standby.signal) y, tras una conmutación, el árbitro.
set -eu

PGDATA="${PGDATA:-/var/lib/postgresql/data}"
COMUNES="-c wal_level=replica -c max_wal_senders=10 -c max_replication_slots=10
 -c wal_keep_size=512MB -c hot_standby=on -c wal_log_hints=on
 -c log_connections=on -c log_disconnections=on"

if [ "${NODO_ROL:-primario}" = "secundario" ] && [ ! -s "$PGDATA/PG_VERSION" ]; then
  echo "[nodo] Clonando desde ${FUENTE} como ${NOMBRE_NODO}"
  mkdir -p "$PGDATA" && chown -R postgres:postgres "$PGDATA" && chmod 700 "$PGDATA"
  export PGPASSWORD="$REPL_PASSWORD"
  until su-exec postgres pg_isready -h "$FUENTE" -U "$REPL_USER" -d postgres >/dev/null 2>&1; do
    echo "[nodo] Esperando a ${FUENTE}..."; sleep 2
  done
  # -R escribe standby.signal y primary_conninfo; -C -S crea el slot que evita
  # que el primario recicle WAL que esta réplica aún no ha recibido.
  su-exec postgres pg_basebackup -h "$FUENTE" -U "$REPL_USER" -D "$PGDATA" \
    -X stream -R -C -S "$NOMBRE_NODO" --checkpoint=fast
  # application_name permite listar la réplica en synchronous_standby_names.
  echo "primary_conninfo = 'host=$FUENTE port=5432 user=$REPL_USER password=$REPL_PASSWORD application_name=$NOMBRE_NODO'" \
    >> "$PGDATA/postgresql.auto.conf"
fi

# shellcheck disable=SC2086
exec docker-entrypoint.sh postgres $COMUNES -c cluster_name="$NOMBRE_NODO"
