#!/usr/bin/env bash
# Simulador de `docker compose exec` para probar respaldo_produccion.sh sin bases reales.
# Variables para provocar fallos:
#   FALLA_PG_DUMP=<zona>      pg_dump sale con error
#   FALLA_PG_RESTORE=<zona>   pg_restore --list sale con error
#   FALLA_MONGO_DRYRUN=1      mongorestore --dryRun sale con error
#   MONGODUMP_VACIO=1         mongodump no escribe nada
#   FALLA_MIGRACIONES=1       el contenedor de migraciones sale con error
#   SIN_MIGRACIONES=1         commit anterior, sin el servicio migraciones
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
# Subcomandos de Compose que usa actualizar_produccion.sh
case "$todo" in
  *" config --services"*)
    printf '%s\n' api mongo_worker gateway pg_norte pg_centro pg_sur mongo
    [ "${SIN_MIGRACIONES:-}" = 1 ] || echo migraciones
    exit 0 ;;
  *" build migraciones"*) exit 0 ;;
  *" run "*" migraciones"*) [ "${FALLA_MIGRACIONES:-}" = 1 ] && { echo "migración simulada con error" >&2; exit 1; }; exit 0 ;;
  *" config --format json"*)
    echo '{"services":{"gateway":{"ports":[{"published":"80"},{"published":"443"}]},"api":{},"mongo_worker":{},"pg_norte":{},"pg_centro":{},"pg_sur":{},"mongo":{}}}'; exit 0 ;;
  *" config"*)
    for _ in 1 2 3 4 5 6 7; do echo "    restart: unless-stopped"; done; exit 0 ;;
  *" run "*"nginx -t"*)
    if [ "${FALLA_NGINX:-}" = 1 ]; then
      echo 'nginx: [emerg] unknown directive "returnn" in /etc/nginx/conf.d/default.conf:20' >&2
      echo 'nginx: configuration file /etc/nginx/nginx.conf test failed' >&2; exit 1
    fi
    echo "nginx: configuration file /etc/nginx/nginx.conf test is successful"; exit 0 ;;
  *" up "*) [ "${FALLA_UP:-}" = 1 ] && exit 1; exit 0 ;;
  *" ps --status running --services"*) printf '%s\n' api mongo_worker gateway pg_norte pg_centro pg_sur mongo; exit 0 ;;
  *" ps") echo "NAME STATUS"; exit 0 ;;
  *" logs "*)
    if [ "${WORKER_SIN_PERMISO:-}" = 1 ]; then echo "MongoDB no disponible; se reintentará: permission denied for table eventos_outbox"
    else echo "Eventos enviados: 0"; fi; exit 0 ;;
esac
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
  *mongosh*)
    case "$todo" in *"--file /dev/stdin"*) cat >/dev/null ;; esac   # script por stdin (aplicar_seguridad_bd.sh)
    printf 'craftcito_analytics.eventos docs=10 idx=2\n' ;;
  *) echo "docker_falso: llamada no esperada: $todo" >&2; exit 3 ;;
esac
