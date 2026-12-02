#!/bin/sh
# Hook "post" de Certbot: se ejecuta tras CADA intento de renovación (exitoso o no).
# Recrea SOLO el gateway para que nginx lea el certificado nuevo de
# /etc/letsencrypt/live/<dominio>/ (montado de solo lectura).
set -eu
PROYECTO="${CRAFTCITO_DIR:-/home/craftcito/craftcito}"
cd "$PROYECTO"
docker compose -f compose.yaml -f compose.produccion.yaml --env-file .env \
  up -d --no-deps --force-recreate gateway
logger -t craftcito-certbot "gateway recreado tras la renovación"
