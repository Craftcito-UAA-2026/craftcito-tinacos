#!/usr/bin/env bash
# Compila la web de Flutter apuntando a la API pública y deja listo build/web para Vercel.
#
#   bash scripts/preparar_vercel.sh https://api.tu-dominio.com
#   npx vercel deploy mobile/craftcito_app/build/web --prod
#
# Vercel no tiene Flutter: se sube la carpeta ya compilada (sitio estático).
set -euo pipefail
export MSYS_NO_PATHCONV=1   # Git Bash: que no convierta rutas como /api

API_URL="${1:?Uso: preparar_vercel.sh https://api.tu-dominio.com}"
case "$API_URL" in
  https://*) ;;
  *) echo "La API pública debe usar HTTPS (recibí: $API_URL)" >&2; exit 1 ;;
esac
API_ORIGIN="$(printf '%s' "$API_URL" | sed -E 's#^(https://[^/]+).*#\1#')"

RAIZ="$(cd "$(dirname "$0")/.." && pwd)"
APP="$RAIZ/mobile/craftcito_app"

(cd "$APP" && flutter build web --release --dart-define=API_BASE_URL="$API_URL")
sed "s#__API_ORIGIN__#$API_ORIGIN#" "$RAIZ/infra/vercel/vercel.template.json" > "$APP/build/web/vercel.json"
grep -q "__API_ORIGIN__" "$APP/build/web/vercel.json" && { echo "No se reemplazó el origen de la API" >&2; exit 1; }

echo "Listo: $APP/build/web (CSP connect-src incluye $API_ORIGIN)"
echo "Siguiente: npx vercel deploy \"$APP/build/web\" --prod"
