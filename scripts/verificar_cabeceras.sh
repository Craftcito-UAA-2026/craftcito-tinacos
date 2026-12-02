#!/usr/bin/env bash
# Verificación NO destructiva de cabeceras HTTP y CORS de los dominios propios.
# Solo hace GET, HEAD y OPTIONS (preflight); no inicia sesión ni escribe datos.
#
#   bash scripts/verificar_cabeceras.sh > docs/evidencias/seguridad/produccion/<fecha>/cabeceras.txt
#
# Variables: API (por defecto https://craftcito.duckdns.org/api) y WEB (https://craftcito.vercel.app).
set -uo pipefail
export MSYS_NO_PATHCONV=1
API="${API:-https://craftcito.duckdns.org/api}"
WEB="${WEB:-https://craftcito.vercel.app}"
ORIGEN_WEB="$WEB"
ORIGEN_AJENO="https://atacante.example"
command -v cygpath >/dev/null && NULO=NUL || NULO=/dev/null
fallos=0
ok()    { echo "  OK    $*"; }
falla() { echo "  FALLA $*"; fallos=$((fallos+1)); }
cab()   { curl -s -D - -o "$NULO" "$@" | tr -d '\r'; }
contar(){ grep -ci "^$1:" <<<"$2"; }
valor() { grep -i "^$1:" <<<"$2" | head -1 | cut -d' ' -f2-; }

echo "Fecha (UTC): $(date -u +%FT%TZ)"
echo "API: $API   WEB: $WEB"

echo "== 1. Cabeceras de la API (respuestas 200, 404 y 401)"
for ruta in /health /v1/categories "/v1/products?zona=norte&page=1&page_size=1" /v1/no-existe /v1/auth/me; do
  h=$(cab "$API$ruta")
  estado=$(head -1 <<<"$h" | cut -d' ' -f2)
  echo "-- $ruta -> $estado"
  n=$(contar strict-transport-security "$h"); [ "$n" = 1 ] && ok "HSTS única: $(valor strict-transport-security "$h")" || falla "HSTS aparece $n veces"
  n=$(contar x-frame-options "$h");            [ "$n" = 1 ] && ok "X-Frame-Options única" || falla "X-Frame-Options aparece $n veces"
  n=$(contar x-content-type-options "$h");     [ "$n" = 1 ] && ok "X-Content-Type-Options única" || falla "X-Content-Type-Options aparece $n veces"
  corp=$(grep -i '^cross-origin-resource-policy:' <<<"$h" | cut -d' ' -f2 | paste -sd,)
  [ "$corp" = same-origin ] && ok "CORP same-origin" || falla "CORP = '$corp'"
  [ "$(valor cache-control "$h")" = no-store ] && ok "Cache-Control no-store" || falla "Cache-Control = '$(valor cache-control "$h")'"
  [ "$(valor server "$h")" = nginx ] && ok "Server sin versión" || falla "Server = '$(valor server "$h")'"
done

echo "== 2. CORS de la API"
h=$(cab -H "Origin: $ORIGEN_WEB" "$API/v1/categories")
[ "$(valor access-control-allow-origin "$h")" = "$ORIGEN_WEB" ] && ok "GET desde $ORIGEN_WEB permitido" || falla "GET desde la web: ACAO='$(valor access-control-allow-origin "$h")'"
h=$(cab -H "Origin: $ORIGEN_AJENO" "$API/v1/categories")
[ -z "$(valor access-control-allow-origin "$h")" ] && ok "GET desde origen ajeno sin Access-Control-Allow-Origin" || falla "origen ajeno recibió ACAO"
h=$(cab -X OPTIONS -H "Origin: $ORIGEN_AJENO" -H 'Access-Control-Request-Method: POST' -H 'Access-Control-Request-Headers: authorization,content-type' "$API/v1/orders")
[ "$(head -1 <<<"$h" | cut -d' ' -f2)" = 400 ] && [ -z "$(valor access-control-allow-origin "$h")" ] && ok "preflight de origen ajeno rechazado (400)" || falla "preflight ajeno: $(head -1 <<<"$h")"
h=$(cab -X OPTIONS -H "Origin: $ORIGEN_WEB" -H 'Access-Control-Request-Method: POST' -H 'Access-Control-Request-Headers: authorization,content-type' "$API/v1/orders")
[ "$(valor access-control-allow-origin "$h")" = "$ORIGEN_WEB" ] && ok "preflight desde la web permitido" || falla "preflight web: $(head -1 <<<"$h")"
[ -z "$(valor access-control-allow-credentials "$h")" ] && ok "sin Access-Control-Allow-Credentials (token en cabecera, no cookies)" || falla "permite credenciales"

echo "== 3. Autenticación independiente de CORS (sin token, origen permitido)"
for ruta in /v1/auth/me /v1/orders/me /v1/admin/overview /v1/driver/orders; do
  c=$(curl -s -o "$NULO" -w '%{http_code}' -H "Origin: $ORIGEN_WEB" "$API$ruta")
  [ "$c" = 401 ] && ok "$ruta -> 401" || falla "$ruta -> $c"
done
c=$(curl -s -o "$NULO" -w '%{http_code}' -H 'Authorization: Bearer token.falso.x' "$API/v1/auth/me")
[ "$c" = 401 ] && ok "token falsificado -> 401" || falla "token falsificado -> $c"

echo "== 4. Gateway sin build web"
for ruta in /robots.txt /sitemap.xml; do
  c=$(curl -s -o "$NULO" -w '%{http_code}' "${API%/api}$ruta")
  [ "$c" = 404 ] && ok "$ruta -> 404" || falla "$ruta -> $c (esperado 404)"
done
destino=$(curl -s -o "$NULO" -w '%{redirect_url}' "http://${API#https://}" | sed 's#/api.*##')
[[ "$destino" == https://* && "$destino" != *:8443* ]] && ok "80 -> $destino" || falla "redirección 80 -> '$destino'"

echo "== 5. Web en Vercel"
h=$(cab "$WEB/")
csp=$(valor content-security-policy "$h")
grep -q "tile.openstreetmap.org" <<<"${csp#*connect-src}" && ok "CSP connect-src incluye las teselas del mapa" || falla "CSP connect-src sin tile.openstreetmap.org (el mapa no carga en web)"
grep -q "script-src[^;]*'unsafe-inline'" <<<"$csp" && falla "script-src permite inline" || ok "script-src sin 'unsafe-inline'"
grep -q "style-src[^;]*'unsafe-inline'" <<<"$csp" && echo "  INFO  style-src mantiene 'unsafe-inline' (riesgo aceptado, ver auditoría)"
for k in strict-transport-security x-content-type-options x-frame-options referrer-policy permissions-policy; do
  n=$(contar "$k" "$h"); [ "$n" = 1 ] && ok "$k única" || falla "$k aparece $n veces"
done
echo "  INFO  Access-Control-Allow-Origin en estáticos: '$(valor access-control-allow-origin "$h")' (Vercel)"
for ruta in / /main.dart.js /assets/AssetManifest.bin.json /assets/FontManifest.json /manifest.json /canvaskit/canvaskit.wasm; do
  echo "  INFO  Cache-Control $ruta: $(valor cache-control "$(cab -I "$WEB$ruta")")"
done
cc=$(valor cache-control "$(cab -I "$WEB/assets/AssetManifest.bin.json")")
[[ "$cc" != *immutable* ]] && ok "AssetManifest sin 'immutable'" || falla "AssetManifest con 'immutable' (nombre sin hash: puede quedar viejo 7 días)"

echo "== Resultado: $fallos fallos"
[ "$fallos" = 0 ]
