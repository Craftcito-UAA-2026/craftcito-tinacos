#!/usr/bin/env bash
# Simulador de `docker compose exec` para probar respaldo_produccion.sh sin bases reales.
# Variables para provocar fallos:
#   FALLA_PG_DUMP=<zona>      pg_dump sale con error
#   FALLA_PG_RESTORE=<zona>   pg_restore --list sale con error
#   FALLA_MONGO_DRYRUN=1      mongorestore --dryRun sale con error
#   MONGODUMP_VACIO=1         mongodump no escribe nada
# Registra cada llamada en $DOCKER_FALSO_LOG (para comprobar que nunca se usa down/volume).
set -uo pipefail
echo "$*" >> "${DOCKER_FALSO_LOG:-/dev/null}"
servicio=""; prev=""
for a in "$@"; do
  [ "$prev" = "-T" ] && servicio="$a"
  prev="$a"
done
zona="${servicio#pg_}"
todo="$*"
case "$todo" in
  *pg_dump*)
    [ "${FALLA_PG_DUMP:-}" = "$zona" ] && { echo "pg_dump: error simulado" >&2; exit 1; }
    printf 'PGDMP-simulado-%s\n' "$zona" ;;
  *"pg_restore --list"*)
    cat >/dev/null
    [ "${FALLA_PG_RESTORE:-}" = "$zona" ] && { echo "pg_restore: input file does not appear to be a valid archive" >&2; exit 1; }
    printf ';\n; Archive created\n1; 2615 2200 SCHEMA - public\n2; 1259 16384 TABLE public productos\n' ;;
  *mongodump*)
    [ "${MONGODUMP_VACIO:-}" = 1 ] && exit 0
    printf 'mongo-archivo-simulado\n' ;;
  *mongorestore*)
    cat >/dev/null
    [ "${FALLA_MONGO_DRYRUN:-}" = 1 ] && { echo "mongorestore: error simulado" >&2; exit 1; }
    exit 0 ;;
  *psql*) echo "productos=48 inventario=48 pedidos=1 usuarios=2" ;;
  *mongosh*) printf 'craftcito_analytics.eventos docs=10 idx=2\n' ;;
  *) echo "docker_falso: llamada no esperada: $todo" >&2; exit 3 ;;
esac
