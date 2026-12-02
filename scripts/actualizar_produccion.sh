#!/usr/bin/env bash
# Actualización CONTROLADA del backend en Azure a un COMMIT EXACTO. La ejecuta una
# persona por SSH (WireGuard); no hay despliegue automático.
#
#   bash scripts/actualizar_produccion.sh --revisar  <sha-completo>
#   bash scripts/actualizar_produccion.sh --aplicar  <sha-completo>
#   bash scripts/actualizar_produccion.sh --revertir <sha-completo-anterior>
#
# Solo acepta el SHA completo (40 caracteres hexadecimales), nunca un nombre de rama:
# lo que se despliega es exactamente lo que se revisó.
#
# --aplicar / --revertir:
#   1. Se detiene si hay cambios locales en archivos versionados (los muestra).
#   2. Respaldo previo validado (scripts/respaldo_produccion.sh, retención desactivada).
#   3. git switch --detach <sha>  (Git corre con el usuario normal, nunca con sudo).
#   4. docker compose config: 7 servicios con restart y solo el gateway publica puertos.
#   5. nginx -t con la configuración nueva y up -d --build solo de api, mongo_worker y gateway.
#   6. Health check (ready=true) y una sola cabecera HSTS.
#
# --revertir solo sirve para commits que ya incluyen este script y la configuración
# reproducible (los 7 restart en el repositorio). Para volver a 4aee330 (anterior al PR #37)
# usa el rollback manual de docs/infra/PROCEDIMIENTO_DESPLIEGUE_PR37.md §5.
#
# Nunca: docker compose down, borrar volúmenes, modificar el .env, recargar el catálogo
# ni recrear las bases de datos.
set -euo pipefail
RAIZ_SCRIPTS="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=scripts/lib_docker.sh
source "$RAIZ_SCRIPTS/lib_docker.sh"
PROYECTO="${CRAFTCITO_DIR:-/home/craftcito/craftcito}"
URL_SALUD="${URL_SALUD:-https://craftcito.duckdns.org/api/health}"
SERVICIOS_APP=(api mongo_worker gateway)
cd "$PROYECTO"

accion="${1:-}"; sha="${2:-}"
uso() { echo "Uso: $0 --revisar|--aplicar|--revertir <sha-completo-de-40-caracteres>" >&2; exit 2; }
[[ "$sha" =~ ^[0-9a-f]{40}$ ]] || uso
[ "$(id -u)" != 0 ] || { echo "No ejecutes este script como root: Git debe correr con tu usuario" >&2; exit 2; }

git fetch --quiet origin
git cat-file -e "${sha}^{commit}" 2>/dev/null || { echo "El commit $sha no existe en origin" >&2; exit 1; }

elegir_docker
DC=("${DOCKER[@]}" compose -f compose.yaml -f compose.produccion.yaml --env-file .env)

salud() {
  local n=0 cuerpo=""
  until cuerpo=$(curl -fsS --max-time 5 "$URL_SALUD" 2>/dev/null) && grep -q '"ready": *true' <<<"$cuerpo"; do
    n=$((n+1)); [ $n -ge 30 ] && { echo "Health check FALLÓ: ${cuerpo:-sin respuesta}" >&2; return 1; }
    sleep 4
  done
  echo "Health check OK: $cuerpo"
  local hsts; hsts=$(curl -sI "$URL_SALUD" | grep -ci '^strict-transport-security' || true)
  [ "$hsts" = 1 ] || { echo "Se esperaba 1 cabecera HSTS y hay $hsts" >&2; return 1; }
  echo "Una sola cabecera HSTS"
}

validar_compose() {
  local efectivo n publicados
  efectivo=$("${DC[@]}" config)
  n=$(grep -c 'restart: unless-stopped' <<<"$efectivo")
  [ "$n" = 7 ] || { echo "Se esperaban 7 políticas restart y hay $n" >&2; return 1; }
  publicados=$("${DC[@]}" config --format json | python3 -c "import json,sys;d=json.load(sys.stdin);print(sorted(n for n,s in d['services'].items() if s.get('ports')))")
  [ "$publicados" = "['gateway']" ] || { echo "Solo el gateway debe publicar puertos: $publicados" >&2; return 1; }
  "${DC[@]}" run --rm --no-deps -T gateway nginx -t
  echo "Compose válido: 7 servicios con restart, solo el gateway publicado, nginx -t correcto"
}

case "$accion" in
  --revisar)
    echo "Actual:   $(git rev-parse HEAD)"
    echo "Objetivo: $sha"
    echo "-- cambios locales en archivos versionados:"; git status --short --untracked-files=no
    echo "-- archivos que cambiarían:"; git diff --stat HEAD "$sha"
    ;;
  --aplicar|--revertir)
    if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
      echo "Hay cambios locales en archivos versionados:" >&2; git status --short --untracked-files=no >&2
      echo "Respáldalos y compáralos con el repositorio (docs/infra/PROCEDIMIENTO_DESPLIEGUE_PR37.md §1)." >&2
      exit 1
    fi
    anterior=$(git rev-parse HEAD)
    echo "Commit actual (para rollback): $anterior"
    RETENCION_DIAS="" bash "$RAIZ_SCRIPTS/respaldo_produccion.sh"
    git switch --quiet --detach "$sha"
    echo "Ahora en $(git rev-parse HEAD)"
    if ! validar_compose; then
      git switch --quiet --detach "$anterior"
      echo "Validación fallida: se regresó el código a $anterior sin tocar los contenedores" >&2
      exit 1
    fi
    "${DC[@]}" up -d --build --no-deps "${SERVICIOS_APP[@]}"
    if ! salud; then
      echo "ROLLBACK: bash scripts/actualizar_produccion.sh --revertir $anterior" >&2
      exit 1
    fi
    "${DC[@]}" ps
    ;;
  *) uso ;;
esac
