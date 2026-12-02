#!/usr/bin/env bash
# Instala (o compara) los hooks de renovación de Certbot del servidor de producción.
#
#   sudo bash infra/certbot/instalar_hooks.sh --comparar   # solo muestra diferencias
#   sudo bash infra/certbot/instalar_hooks.sh --instalar   # respalda los actuales y copia
#   sudo certbot renew --cert-name craftcito.duckdns.org --dry-run   # comprobar
#
# No cambia el método de renovación (sigue siendo standalone).
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "Ejecuta con sudo" >&2; exit 1; }
ORIGEN="$(cd "$(dirname "$0")" && pwd)"
PRE=/etc/letsencrypt/renewal-hooks/pre/craftcito-stop.sh
POST=/etc/letsencrypt/renewal-hooks/post/craftcito-start.sh

case "${1:---comparar}" in
  --comparar)
    for par in "$ORIGEN/craftcito-stop.sh:$PRE" "$ORIGEN/craftcito-start.sh:$POST"; do
      repo="${par%%:*}"; destino="${par##*:}"
      echo "== $destino"
      if [ -f "$destino" ]; then diff -u "$destino" "$repo" && echo "(igual al repositorio)"; else echo "(no existe)"; fi
      [ -f "$destino" ] && stat -c '%a %U:%G' "$destino"
    done ;;
  --instalar)
    sello="$(date +%Y%m%d_%H%M%S)"
    install -d -m 755 "$(dirname "$PRE")" "$(dirname "$POST")"
    for par in "$ORIGEN/craftcito-stop.sh:$PRE" "$ORIGEN/craftcito-start.sh:$POST"; do
      repo="${par%%:*}"; destino="${par##*:}"
      [ -f "$destino" ] && cp -p "$destino" "$destino.respaldo_$sello"
      install -m 700 -o root -g root "$repo" "$destino"
      echo "Instalado $destino (700 root:root)"
    done
    echo "Comprueba con: certbot renew --cert-name craftcito.duckdns.org --dry-run" ;;
  *) echo "Uso: $0 --comparar|--instalar" >&2; exit 2 ;;
esac
