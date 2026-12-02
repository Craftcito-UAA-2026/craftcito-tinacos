#!/bin/sh
# Hook "pre" de Certbot (renovación standalone): libera el puerto 80 deteniendo
# SOLO el gateway. API, bases de datos y MongoDB siguen corriendo.
# Instalar con infra/certbot/instalar_hooks.sh (queda con permisos 700, root).
set -eu
PROYECTO="${CRAFTCITO_DIR:-/home/craftcito/craftcito}"
cd "$PROYECTO"
docker compose -f compose.yaml -f compose.produccion.yaml --env-file .env stop gateway
logger -t craftcito-certbot "gateway detenido para renovar el certificado"
