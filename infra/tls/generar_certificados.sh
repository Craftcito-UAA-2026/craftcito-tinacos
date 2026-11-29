#!/usr/bin/env bash
# Genera una autoridad certificadora (CA) local y el certificado TLS del gateway.
# Las llaves privadas se quedan en infra/tls/certs/ (ignorado por Git) y NUNCA
# se suben al repositorio ni se comparten con herramientas de IA.
#
#   bash infra/tls/generar_certificados.sh [IP_LAN]
#
# Para que un teléfono confíe en el servidor, instala certs/ca.crt en el
# dispositivo (Ajustes > Seguridad > Cifrado > Instalar certificado CA).
set -euo pipefail
export MSYS_NO_PATHCONV=1  # Git Bash en Windows: no reescribir rutas tipo /api o /app
DIR="$(cd "$(dirname "$0")" && pwd)/certs"
IP_LAN="${1:-127.0.0.1}"
mkdir -p "$DIR"

docker run --rm -v "$DIR:/certs" -e IP_LAN="$IP_LAN" alpine:3.20 sh -euc '
  apk add --no-cache openssl >/dev/null
  cd /certs
  if [ ! -f ca.key ]; then
    openssl req -x509 -newkey rsa:4096 -sha256 -days 365 -nodes \
      -keyout ca.key -out ca.crt -subj "/CN=Craftcito CA de laboratorio"
  fi
  cat > servidor.ext <<EOF
basicConstraints=CA:FALSE
keyUsage=digitalSignature,keyEncipherment
extendedKeyUsage=serverAuth
subjectAltName=DNS:localhost,DNS:craftcito.test,IP:127.0.0.1,IP:${IP_LAN}
EOF
  openssl req -newkey rsa:2048 -nodes -keyout servidor.key -out servidor.csr \
    -subj "/CN=craftcito.test"
  openssl x509 -req -in servidor.csr -CA ca.crt -CAkey ca.key -CAcreateserial \
    -out servidor.crt -days 180 -sha256 -extfile servidor.ext
  rm -f servidor.csr servidor.ext
  chmod 600 ca.key servidor.key
  openssl x509 -in servidor.crt -noout -subject -ext subjectAltName -enddate
'
echo "Certificados en $DIR (no se versionan)."
