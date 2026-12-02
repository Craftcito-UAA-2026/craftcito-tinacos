#!/usr/bin/env bash
# Prueba del gateway nginx SIN producción: levanta nginx con la configuración del
# repositorio, un certificado autofirmado y una API falsa que envía las mismas
# cabeceras de seguridad que FastAPI. Comprueba:
#   - nginx -t (local y producción)
#   - redirección 80 -> HTTPS correcta en cada entorno
#   - una sola cabecera HSTS, CORP same-origin y no-store en /api (también en 404)
#   - robots.txt / sitemap.xml -> 404 (no 500) cuando no hay build web
# Uso (Linux, Git Bash o CI):  bash scripts/validar_gateway.sh
set -euo pipefail
export MSYS_NO_PATHCONV=1
RAIZ="$(cd "$(dirname "$0")/.." && pwd)"
cd "$RAIZ"
command -v cygpath >/dev/null && R="$(cygpath -m "$RAIZ")" || R="$RAIZ"
TMP="$R/.validar_gateway_tmp"   # dentro del repo para que Docker Desktop lo monte
RED=craftcito-validar-gw
fallos=0
command -v cygpath >/dev/null && NULO=NUL || NULO=/dev/null   # Git Bash: curl no ve /dev/null
limpiar() { docker rm -f gw_validar api_validar >/dev/null 2>&1 || true; docker network rm "$RED" >/dev/null 2>&1 || true; rm -rf "$TMP"; }
trap limpiar EXIT
limpiar; mkdir -p "$TMP/vacio"

docker network create "$RED" >/dev/null
docker run --rm -v "$TMP:/c" alpine/openssl req -x509 -newkey rsa:2048 -nodes -days 1 \
  -subj /CN=localhost -keyout /c/servidor.key -out /c/servidor.crt >/dev/null 2>&1
cat > "$TMP/api.py" <<'PY'
import http.server
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200 if self.path == '/health' else 404)
        for k, v in [('Content-Type', 'application/json'),
                     ('Strict-Transport-Security', 'max-age=31536000; includeSubDomains'),
                     ('X-Frame-Options', 'DENY'), ('X-Content-Type-Options', 'nosniff'),
                     ('Referrer-Policy', 'no-referrer'), ('Cross-Origin-Resource-Policy', 'same-site'),
                     ('Cache-Control', 'no-store')]:
            self.send_header(k, v)
        self.end_headers(); self.wfile.write(b'{}')
    def log_message(self, *a): pass
http.server.ThreadingHTTPServer(('0.0.0.0', 8000), H).serve_forever()
PY
docker run -d --name api_validar --network "$RED" --network-alias api -v "$TMP/api.py:/api.py:ro" \
  python:3.12-alpine python /api.py >/dev/null

esperar() { local n=0; until curl -sk -o "$NULO" "$1"; do n=$((n+1)); [ $n -gt 30 ] && return 1; sleep 1; done; }
revisar() { if [ "$2" = "$3" ]; then echo "  OK   $1"; else echo "  FALLA $1: obtuve '$2', esperaba '$3'"; fallos=$((fallos+1)); fi; }

for entorno in local produccion; do
  echo "== Gateway ($entorno)"
  docker rm -f gw_validar >/dev/null 2>&1 || true
  docker run -d --name gw_validar --network "$RED" -p 127.0.0.1:18080:80 -p 127.0.0.1:18443:443 \
    -v "$R/infra/gateway/nginx.conf:/etc/nginx/conf.d/default.conf:ro" \
    -v "$R/infra/gateway/proxy_comun.conf:/etc/nginx/proxy_comun.conf:ro" \
    -v "$R/infra/gateway/redireccion_${entorno}.conf:/etc/nginx/redireccion_https.conf:ro" \
    -v "$TMP/servidor.crt:/etc/nginx/certs/servidor.crt:ro" \
    -v "$TMP/servidor.key:/etc/nginx/certs/servidor.key:ro" \
    -v "$TMP/vacio:/usr/share/nginx/html:ro" nginx:1.27-alpine >/dev/null
  esperar https://127.0.0.1:18443/api/health || { echo "  FALLA el gateway no arrancó"; docker logs gw_validar; exit 1; }
  revisar "nginx -t" "$(docker exec gw_validar nginx -t 2>&1 | grep -c 'test is successful')" 1
  destino=$(curl -s -o "$NULO" -w '%{redirect_url}' -H 'Host: atacante.example' http://127.0.0.1:18080/x?y=1)
  [ "$entorno" = local ] && esperado='https://atacante.example:8443/x?y=1' || esperado='https://craftcito.duckdns.org/x?y=1'
  revisar "redirección 80 -> HTTPS" "$destino" "$esperado"
  for ruta in /api/health /api/v1/no-existe; do
    h=$(curl -sk -D - -o "$NULO" "https://127.0.0.1:18443$ruta" | tr -d '\r')
    revisar "$ruta HSTS única" "$(grep -ci '^strict-transport-security:' <<<"$h")" 1
    revisar "$ruta CORP" "$(grep -i '^cross-origin-resource-policy:' <<<"$h" | cut -d' ' -f2 | paste -sd,)" same-origin
    revisar "$ruta X-Frame-Options única" "$(grep -ci '^x-frame-options:' <<<"$h")" 1
    revisar "$ruta Cache-Control" "$(grep -i '^cache-control:' <<<"$h" | cut -d' ' -f2-)" no-store
  done
  for ruta in /robots.txt /sitemap.xml; do
    revisar "$ruta sin build web" "$(curl -sk -o "$NULO" -w '%{http_code}' "https://127.0.0.1:18443$ruta")" 404
  done
done
[ "$fallos" = 0 ] && echo "Gateway: todas las comprobaciones pasaron" || { echo "Gateway: $fallos fallos"; exit 1; }
