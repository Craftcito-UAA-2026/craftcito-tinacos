#!/usr/bin/env bash
# Laboratorio de replicación REMOTA — nodo primario en Azure (NO es producción).
#
# Reutiliza el nodo pg_primario de infra/replicacion/compose.yaml con otro nombre
# de proyecto: volumen, red y credenciales propios, puerto solo en 127.0.0.1:56432.
# El secundario (laptop Windows) llega por WireGuard + túnel SSH; no se abre
# ningún puerto en Azure. Ver docs/infra/REPLICACION_REMOTA.md.
#
#   bash infra/replicacion_remota/primario.sh iniciar
#   bash infra/replicacion_remota/primario.sh comprobar
#   bash infra/replicacion_remota/primario.sh escribir "mensaje de prueba"
#   bash infra/replicacion_remota/primario.sh detener     # conserva el volumen
#
# Credenciales en .env.replica-remota (chmod 600, ignorado por Git):
#   DB_USER, DB_PASSWORD, REPL_USER, REPL_PASSWORD — distintas de las de producción.
set -euo pipefail
RAIZ="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$RAIZ"
ENV_FILE="${ENV_REPLICA:-.env.replica-remota}"
[ -f "$ENV_FILE" ] || { echo "Falta $ENV_FILE (ver docs/infra/REPLICACION_REMOTA.md)" >&2; exit 1; }
if [ "$(stat -c %a "$ENV_FILE" 2>/dev/null || echo 600)" != 600 ]; then
  echo "Aviso: $ENV_FILE debería tener permisos 600 (chmod 600 $ENV_FILE)" >&2
fi
# Docker con sudo si el usuario no tiene acceso al socket (Git y archivos siguen sin sudo).
# shellcheck source=scripts/lib_docker.sh
source "$RAIZ/scripts/lib_docker.sh"
elegir_docker
DC=("${DOCKER[@]}" compose -p craftcito-replica-remota -f infra/replicacion/compose.yaml --env-file "$ENV_FILE")

psql_primario() {
  "${DC[@]}" exec -T pg_primario sh -c 'psql -U "$POSTGRES_USER" -d tinacos_db -v ON_ERROR_STOP=1 "$@"' _ "$@"
}

case "${1:-comprobar}" in
  iniciar)
    "${DC[@]}" up -d pg_primario
    "${DC[@]}" ps pg_primario
    "${DOCKER[@]}" port craftcito-replica-remota-pg_primario-1 5432 || true   # debe ser 127.0.0.1:56432
    ;;
  comprobar)
    psql_primario -Atc "SELECT 'en_recuperacion='||pg_is_in_recovery()"
    psql_primario -Atc "SELECT 'pedidos='||count(*) FROM pedidos"
    echo "-- réplicas conectadas (pg_stat_replication)"
    psql_primario -c "SELECT application_name, client_addr, state, sync_state, sent_lsn, replay_lsn,
                             pg_wal_lsn_diff(sent_lsn, replay_lsn) AS bytes_pendientes, reply_time
                      FROM pg_stat_replication"
    ;;
  escribir)
    msg="${2:-Replicacion remota Craftcito Azure a Windows}"
    psql_primario -c "CREATE TABLE IF NOT EXISTS prueba_replicacion (
                        id serial PRIMARY KEY, mensaje text NOT NULL,
                        creado timestamptz NOT NULL DEFAULT now())"
    psql_primario -v msg="$msg" -c "INSERT INTO prueba_replicacion (mensaje) VALUES (:'msg') RETURNING *"
    ;;
  detener)
    "${DC[@]}" stop pg_primario
    ;;
  *) echo "Uso: $0 iniciar|comprobar|escribir [mensaje]|detener" >&2; exit 2 ;;
esac
