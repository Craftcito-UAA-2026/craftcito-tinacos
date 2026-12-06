#!/usr/bin/env bash
# Actualización CONTROLADA del backend en Azure a un COMMIT EXACTO. La ejecuta una
# persona por SSH (WireGuard); no hay despliegue automático.
#
#   bash scripts/actualizar_produccion.sh --revisar  <sha-completo>
#   bash scripts/actualizar_produccion.sh --aplicar  <sha-completo>
#   bash scripts/actualizar_produccion.sh --revertir <sha-completo-anterior>
#
# Solo acepta el SHA completo (40 caracteres hexadecimales), nunca un nombre de rama.
# No supone que el commit nuevo descienda del actual (el historial puede haberse
# reescrito): compara el CONTENIDO de ambos commits con git diff.
#
# --aplicar / --revertir, en orden; cualquier fallo detiene el proceso con salida 1 y
# NUNCA se imprime "DESPLIEGUE CORRECTO":
#   1. Comprueba el .env (variables obligatorias, sin mostrar valores) y que no haya
#      cambios locales en archivos versionados.
#   2. Respaldo previo validado (scripts/respaldo_produccion.sh, retención desactivada).
#   3. git switch --detach <sha>   (Git con el usuario normal, nunca con sudo).
#   4. Validación: 7 políticas restart, solo el gateway publica puertos y `nginx -t`
#      correcto. Si algo falla, regresa al commit anterior SIN tocar contenedores.
#   5. Cuentas de servicio (scripts/aplicar_seguridad_bd.sh, idempotente). Si falla,
#      regresa al commit anterior SIN tocar contenedores.
#   6. Migraciones y semilla en un contenedor aparte (servicio `migraciones`, el único con
#      la cuenta administrativa; se elimina al terminar). Si falla, regresa al commit
#      anterior SIN tocar los contenedores en ejecución. Los commits anteriores a este
#      servicio migran al arrancar la API: se detecta y se omite el paso (--revertir).
#   7. up -d --build --no-deps api mongo_worker gateway (las bases NO se recrean).
#   8. Verificación: servicios en ejecución, /api/health con ready=true, una sola HSTS
#      y el worker enviando eventos con su cuenta restringida.
#
# ARCHIVOS_EXTRA agrega archivos de Compose. Producción usa TLS interno (fases 1 y 2) desde el 2026-12-06:
#   ARCHIVOS_EXTRA="-f compose.tls-postgres.yaml -f compose.tls-postgres-estricto.yaml"
# --revertir solo sirve para commits que ya incluyen este script; para volver a un commit
# anterior al PR #37 usa el rollback manual del procedimiento de despliegue.
#
# Nunca: docker compose down, borrar volúmenes, modificar el .env, recargar el catálogo
# ni recrear las bases de datos.
set -euo pipefail
RAIZ_SCRIPTS="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=scripts/lib_docker.sh
source "$RAIZ_SCRIPTS/lib_docker.sh"
PROYECTO="${CRAFTCITO_DIR:-/home/craftcito/craftcito}"
URL_SALUD="${URL_SALUD:-https://craftcito.duckdns.org/api/health}"
ESPERA_WORKER="${ESPERA_WORKER:-90}"
SERVICIOS_APP=(api mongo_worker gateway)
VARIABLES_ENV=(DB_USER DB_PASSWORD MONGO_USER MONGO_PASSWORD DB_APP_USER DB_APP_PASSWORD
               DB_ANA_USER DB_ANA_PASSWORD SEUDONIMO_SAL DB_WORKER_USER DB_WORKER_PASSWORD
               MONGO_WORKER_USER MONGO_WORKER_PASSWORD JWT_SECRET CORS_ORIGINS DOMINIO)
cd "$PROYECTO"

accion="${1:-}"; sha="${2:-}"
uso() { echo "Uso: $0 --revisar|--aplicar|--revertir <sha-completo-de-40-caracteres>" >&2; exit 2; }
error() { echo "ERROR: $*" >&2; echo "DESPLIEGUE DETENIDO" >&2; exit 1; }
[[ "$sha" =~ ^[0-9a-f]{40}$ ]] || uso
[ "$(id -u)" != 0 ] || { echo "No ejecutes este script como root: Git debe correr con tu usuario" >&2; exit 2; }

git fetch --quiet origin || error "git fetch falló"
git cat-file -e "${sha}^{commit}" 2>/dev/null || error "el commit $sha no existe en origin"

elegir_docker
read -r -a EXTRA <<< "${ARCHIVOS_EXTRA:-}"
DC=("${DOCKER[@]}" compose -f compose.yaml -f compose.produccion.yaml "${EXTRA[@]}" --env-file .env)

validar_env() {
  local faltan=() v
  for v in "${VARIABLES_ENV[@]}"; do
    grep -qE "^${v}=.+" .env || faltan+=("$v")
  done
  [ ${#faltan[@]} -eq 0 ] || { echo "Faltan en .env (o están vacías): ${faltan[*]}" >&2; return 1; }
  validar_cuentas_env .env || return 1
  echo "OK .env completo, con cuentas y contraseñas distintas (valores no mostrados)"
}

validar_compose() {
  local efectivo n publicados salida
  if ! efectivo=$("${DC[@]}" config 2>&1); then echo "docker compose config falló: $efectivo" >&2; return 1; fi
  n=$(grep -c 'restart: unless-stopped' <<<"$efectivo" || true)
  [ "$n" = 7 ] || { echo "Se esperaban 7 políticas restart y hay $n" >&2; return 1; }
  if ! publicados=$("${DC[@]}" config --format json | python3 -c "import json,sys;d=json.load(sys.stdin);print(sorted(n for n,s in d['services'].items() if s.get('ports')))"); then
    echo "No se pudo leer la configuración en JSON" >&2; return 1
  fi
  [ "$publicados" = "['gateway']" ] || { echo "Solo el gateway debe publicar puertos: $publicados" >&2; return 1; }
  if ! salida=$("${DC[@]}" run --rm --no-deps -T gateway nginx -t 2>&1); then
    echo "nginx -t FALLÓ:" >&2; echo "$salida" >&2; return 1
  fi
  grep -q 'test is successful' <<<"$salida" || { echo "nginx -t no confirmó la configuración:" >&2; echo "$salida" >&2; return 1; }
  echo "OK Compose: 7 servicios con restart, solo el gateway publicado, nginx -t correcto"
}

salud() {
  local n=0 cuerpo="" hsts
  until cuerpo=$(curl -fsS --max-time 5 "$URL_SALUD" 2>/dev/null) && grep -q '"ready": *true' <<<"$cuerpo"; do
    n=$((n+1)); [ $n -ge 30 ] && { echo "Health check FALLÓ: ${cuerpo:-sin respuesta}" >&2; return 1; }
    sleep 4
  done
  echo "OK health: $cuerpo"
  hsts=$(curl -sI --max-time 5 "$URL_SALUD" | grep -ci '^strict-transport-security' || true)
  [ "$hsts" = 1 ] || { echo "Se esperaba 1 cabecera HSTS y hay $hsts" >&2; return 1; }
  echo "OK una sola cabecera HSTS"
}

servicios_activos() {
  local activos s
  activos=$("${DC[@]}" ps --status running --services 2>/dev/null || true)
  for s in "${SERVICIOS_APP[@]}" pg_norte pg_centro pg_sur mongo; do
    grep -qx "$s" <<<"$activos" || { echo "El servicio $s no está en ejecución" >&2; return 1; }
  done
  echo "OK los 7 servicios están en ejecución"
}

migrar() {
  local servicios
  servicios=$("${DC[@]}" config --services) || return 1
  if ! grep -qx migraciones <<<"$servicios"; then
    echo "Este commit no tiene el servicio migraciones: la API migra al arrancar"; return 0
  fi
  "${DC[@]}" build migraciones || return 1
  "${DC[@]}" run --rm --no-deps -T migraciones || return 1
  echo "OK migraciones y semilla aplicadas en un contenedor aparte"
}

worker_ok() {
  local n=0 log
  while [ $n -lt "$ESPERA_WORKER" ]; do
    log=$("${DC[@]}" logs --since 3m --no-log-prefix mongo_worker 2>&1 | tail -20 || true)
    if grep -qE 'permission denied|not authorized|authentication failed|no disponible|CUENTA RECHAZADA' <<<"$log"; then
      echo "El worker reporta errores de acceso:" >&2; echo "$log" >&2; return 1
    fi
    grep -q 'Eventos enviados:' <<<"$log" && { echo "OK worker: $(grep 'Eventos enviados:' <<<"$log" | tail -1)"; return 0; }
    sleep 5; n=$((n+5))
  done
  echo "El worker no confirmó ningún ciclo en ${ESPERA_WORKER}s" >&2; return 1
}

case "$accion" in
  --revisar)
    echo "Actual:   $(git rev-parse HEAD)"
    echo "Objetivo: $sha"
    if git merge-base --is-ancestor HEAD "$sha" 2>/dev/null; then
      echo "El objetivo desciende del commit actual"
    else
      echo "AVISO: historiales divergentes; se compara el contenido, no la ascendencia"
    fi
    echo "-- cambios locales en archivos versionados:"; git status --short --untracked-files=no
    echo "-- diferencias de contenido (actual -> objetivo):"; git diff --stat HEAD "$sha"
    echo "-- cambios en código, esquema y migraciones:"; git diff --stat HEAD "$sha" -- backend/app backend/scripts database
    ;;
  --aplicar|--revertir)
    validar_env || error "revisa el .env"
    if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
      git status --short --untracked-files=no >&2
      error "hay cambios locales en archivos versionados; respáldalos y compáralos antes"
    fi
    anterior=$(git rev-parse HEAD)
    echo "Commit actual (para rollback): $anterior"
    RETENCION_DIAS="" bash "$RAIZ_SCRIPTS/respaldo_produccion.sh" || error "el respaldo previo no es válido"
    git switch --quiet --detach "$sha" || error "no se pudo cambiar a $sha"
    echo "Código en $(git rev-parse HEAD)"
    regresar() {
      git switch --quiet --detach "$anterior" && echo "Se regresó el código a $anterior sin tocar los contenedores" >&2
      error "$1"
    }
    validar_compose || regresar "la validación de Compose o de nginx falló"
    PRODUCCION=1 bash scripts/aplicar_seguridad_bd.sh || regresar "no se pudieron aplicar las cuentas de servicio"
    migrar || regresar "las migraciones fallaron"
    "${DC[@]}" up -d --build --no-deps "${SERVICIOS_APP[@]}" \
      || error "docker compose up falló. Rollback: bash $0 --revertir $anterior"
    sleep 10
    servicios_activos || error "servicios detenidos. Rollback: bash $0 --revertir $anterior"
    salud || error "health check fallido. Rollback: bash $0 --revertir $anterior"
    worker_ok || error "el worker no funciona con su cuenta. Rollback: bash $0 --revertir $anterior"
    "${DC[@]}" ps
    echo "DESPLIEGUE CORRECTO en $(git rev-parse HEAD) (anterior: $anterior)"
    ;;
  *) uso ;;
esac
