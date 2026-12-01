#!/usr/bin/env bash
# Actualización CONTROLADA del backend en Azure. La ejecuta una persona por SSH
# (WireGuard); no hay despliegue automático.
#
#   bash scripts/actualizar_produccion.sh --revisar  <rama|commit>   # solo muestra qué cambiaría
#   bash scripts/actualizar_produccion.sh --aplicar  <rama|commit>
#   bash scripts/actualizar_produccion.sh --revertir <commit>        # rollback de código
#
# Pasos de --aplicar:
#   1. Se detiene si hay cambios locales sin guardar en el servidor (los muestra).
#   2. Respaldo previo con scripts/respaldo_produccion.sh (también guarda el commit actual).
#   3. git fetch + checkout del commit pedido (sin borrar .env ni volúmenes).
#   4. docker compose config: valida YAML y que los 7 servicios tengan restart.
#   5. build + up -d (las migraciones idempotentes corren al arrancar la API).
#   6. Health check /api/health (ready=true) y cabeceras; si falla, indica el rollback.
#
# Nunca: docker compose down -v, borrar volúmenes, reemplazar .env, recargar el catálogo.
set -euo pipefail
PROYECTO="${CRAFTCITO_DIR:-/home/craftcito/craftcito}"
URL_SALUD="${URL_SALUD:-https://craftcito.duckdns.org/api/health}"
cd "$PROYECTO"
DC=(docker compose -f compose.yaml -f compose.produccion.yaml --env-file .env)
accion="${1:-}"; objetivo="${2:-}"
[ -n "$objetivo" ] || { echo "Uso: $0 --revisar|--aplicar|--revertir <rama|commit>" >&2; exit 2; }

salud() {
  local n=0 cuerpo
  until cuerpo=$(curl -fsS --max-time 5 "$URL_SALUD" 2>/dev/null) && grep -q '"ready": *true' <<<"$cuerpo"; do
    n=$((n+1)); [ $n -ge 30 ] && { echo "Health check FALLÓ: ${cuerpo:-sin respuesta}" >&2; return 1; }
    sleep 4
  done
  echo "Health check OK: $cuerpo"
  echo "Cabeceras HSTS en /api/health: $(curl -sI "$URL_SALUD" | grep -ci '^strict-transport-security')"
}

validar_compose() {
  local efectivo; efectivo=$("${DC[@]}" config)
  local n; n=$(grep -c 'restart: unless-stopped' <<<"$efectivo")
  [ "$n" = 7 ] || { echo "Se esperaban 7 políticas restart, hay $n" >&2; return 1; }
  echo "Compose válido; 7 servicios con restart: unless-stopped"
}

case "$accion" in
  --revisar)
    git fetch --quiet origin
    echo "Actual:   $(git rev-parse --short HEAD) ($(git rev-parse --abbrev-ref HEAD))"
    echo "Objetivo: $(git rev-parse --short "origin/$objetivo" 2>/dev/null || git rev-parse --short "$objetivo")"
    echo "-- cambios locales en el servidor:"; git status --short
    echo "-- archivos que cambiarían:"
    git diff --stat HEAD "origin/$objetivo" 2>/dev/null || git diff --stat HEAD "$objetivo"
    ;;
  --aplicar|--revertir)
    if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
      echo "Hay cambios locales sin guardar en el servidor:" >&2; git status --short >&2
      echo "Guárdalos (git diff > ~/cambios_servidor_\$(date +%F).diff) y compáralos con el repositorio antes de continuar." >&2
      exit 1
    fi
    anterior=$(git rev-parse HEAD)
    echo "Commit actual (para rollback): $anterior"
    bash scripts/respaldo_produccion.sh
    git fetch --quiet origin
    if [ "$accion" = --aplicar ] && git rev-parse --verify --quiet "origin/$objetivo" >/dev/null; then
      git checkout --quiet "$objetivo" && git merge --ff-only --quiet "origin/$objetivo"
    else
      git checkout --quiet "$objetivo"
    fi
    echo "Ahora en $(git rev-parse --short HEAD)"
    validar_compose
    "${DC[@]}" up -d --build
    if ! salud; then
      echo "ROLLBACK sugerido: bash scripts/actualizar_produccion.sh --revertir $anterior" >&2
      echo "(las migraciones son aditivas; si una falló, restaurar con el respaldo recién creado)" >&2
      exit 1
    fi
    "${DC[@]}" ps
    ;;
  *) echo "Uso: $0 --revisar|--aplicar|--revertir <rama|commit>" >&2; exit 2 ;;
esac
