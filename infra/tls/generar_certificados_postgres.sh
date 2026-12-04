#!/usr/bin/env bash
# CA interna y certificado de servidor para el TLS de PostgreSQL (red interna de Docker).
#
#   bash infra/tls/generar_certificados_postgres.sh [DIRECTORIO]
#
# Por omisión escribe en infra/tls/certs/postgres/ (ignorado por Git):
#   ca.crt         CA interna (se monta en la API y el worker para verify-full)
#   ca.key         llave de la CA: 600; guardarla FUERA del servidor tras generar
#   servidor.crt   certificado de los tres nodos (SAN: pg_norte, pg_centro, pg_sur, localhost)
#   servidor.key   llave del servidor: 600
# Llaves ECDSA P-256, firma SHA-256, servidor válido 825 días. No sobrescribe una CA
# existente: para renovar solo el servidor, vuelve a ejecutar el script.
set -euo pipefail
RAIZ="$(cd "$(dirname "$0")/../.." && pwd)"
# shellcheck source=scripts/lib_docker.sh
source "$RAIZ/scripts/lib_docker.sh"
DIR="${1:-$RAIZ/infra/tls/certs/postgres}"
mkdir -p "$DIR" && chmod 700 "$DIR"
DIR="$(cd "$DIR" && pwd)"
command -v cygpath >/dev/null && MONTAJE="$(cygpath -m "$DIR")" || MONTAJE="$DIR"
elegir_docker

MSYS_NO_PATHCONV=1 "${DOCKER[@]}" run --rm --user "$(id -u):$(id -g)" -v "$MONTAJE:/certs" \
  --entrypoint sh alpine/openssl -euc '
  cd /certs
  umask 077
  if [ ! -f ca.key ]; then
    openssl ecparam -name prime256v1 -genkey -noout -out ca.key
    openssl req -x509 -new -key ca.key -sha256 -days 1825 -out ca.crt \
      -subj "/CN=Craftcito CA interna PostgreSQL" \
      -addext "basicConstraints=critical,CA:TRUE" -addext "keyUsage=critical,keyCertSign,cRLSign"
  fi
  openssl ecparam -name prime256v1 -genkey -noout -out servidor.key
  openssl req -new -key servidor.key -out servidor.csr -subj "/CN=pg_centro"
  printf "basicConstraints=CA:FALSE\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=serverAuth\nsubjectAltName=DNS:pg_norte,DNS:pg_centro,DNS:pg_sur,DNS:localhost,IP:127.0.0.1\n" > servidor.ext
  openssl x509 -req -in servidor.csr -CA ca.crt -CAkey ca.key -CAcreateserial \
    -out servidor.crt -days 825 -sha256 -extfile servidor.ext
  rm -f servidor.csr servidor.ext ca.srl
  chmod 600 ca.key servidor.key
  chmod 644 ca.crt servidor.crt
  openssl verify -CAfile ca.crt servidor.crt
  openssl x509 -in servidor.crt -noout -subject -enddate -ext subjectAltName
' 2>&1 | sed 's/^/  /'
MSYS_NO_PATHCONV=1 "${DOCKER[@]}" run --rm -v "$MONTAJE:/certs:ro" alpine/openssl verify -CAfile /certs/ca.crt /certs/servidor.crt >/dev/null \
  || { echo "El certificado generado no verifica contra la CA" >&2; exit 1; }
echo "Certificados en $DIR (no se versionan). Guarda ca.key fuera del servidor."
