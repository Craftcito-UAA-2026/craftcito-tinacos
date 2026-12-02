#!/usr/bin/env bash
# Prueba de RESTAURACIÓN completa de un respaldo, en contenedores desechables y SIN RED
# (--network none). Nunca toca las bases de producción, sus volúmenes ni el .env.
#
#   bash scripts/probar_restauracion.sh /home/craftcito/respaldos/<carpeta>
#
# Pasos:
#   1. Integridad: si existe SHA256SUMS y algún archivo no coincide -> RECHAZADO (salida 1).
#      Si no existe (respaldo antiguo) -> AVISO y continúa.
#   2. PostgreSQL: restaura norte, centro y sur en un PostgreSQL 16 temporal y compara los
#      conteos con VERIFICACION.txt. Cualquier diferencia -> salida 1.
#   3. MongoDB: si existe mongo.archive.gz, lo restaura en un mongo:7 temporal y compara
#      documentos e índices por colección con VERIFICACION.txt. Diferencia -> salida 1.
#   Sin referencia en VERIFICACION.txt (respaldo antiguo) -> AVISO, muestra los conteos.
#
# Docker con sudo cuando hace falta (ver lib_docker.sh). Úsese en la VM o en la laptop.
set -euo pipefail
RAIZ_SCRIPTS="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=scripts/lib_docker.sh
source "$RAIZ_SCRIPTS/lib_docker.sh"
dir="${1:?Indica la carpeta del respaldo}"
[ -d "$dir" ] || { echo "No existe $dir" >&2; exit 2; }
elegir_docker

fallos=0
CONTENEDORES=()
limpiar() { for c in "${CONTENEDORES[@]}"; do "${DOCKER[@]}" rm -f "$c" >/dev/null 2>&1 || true; done; }
trap limpiar EXIT
falla() { echo "FALLA  $*" >&2; fallos=$((fallos+1)); }

# 1. Integridad
if [ -f "$dir/SHA256SUMS" ]; then
  if (cd "$dir" && sha256sum -c --quiet --strict SHA256SUMS); then
    echo "OK     SHA-256: el respaldo no fue alterado"
  else
    echo "RECHAZADO: la comprobación SHA-256 falló; el respaldo está alterado o incompleto" >&2
    exit 1
  fi
else
  echo "AVISO  respaldo sin SHA256SUMS (formato antiguo): no se puede comprobar su integridad" >&2
fi

referencia() {  # referencia <sección> -> líneas de esa sección en VERIFICACION.txt
  [ -f "$dir/VERIFICACION.txt" ] || return 0
  awk -v s="== $1" '$0==s{f=1;next} /^== /{f=0} f' "$dir/VERIFICACION.txt"
}

esperar() {  # esperar <contenedor> <comando...>
  local c="$1"; shift; local n=0
  until "${DOCKER[@]}" exec "$c" "$@" >/dev/null 2>&1; do
    n=$((n+1)); [ "$n" -gt 60 ] && { echo "El contenedor $c no arrancó" >&2; return 1; }; sleep 1
  done
}

# 2. PostgreSQL
for zona in norte centro sur; do
  archivo="$dir/${zona}.dump"
  [ -s "$archivo" ] || { falla "$zona: falta ${zona}.dump"; continue; }
  c="restaura_pg_${zona}_$$"
  "${DOCKER[@]}" run -d --name "$c" --network none -e POSTGRES_HOST_AUTH_METHOD=trust \
    -e POSTGRES_DB=restaurada postgres:16-alpine >/dev/null
  CONTENEDORES+=("$c")
  esperar "$c" pg_isready -U postgres -d restaurada; sleep 2
  esperar "$c" psql -U postgres -d restaurada -Atc 'SELECT 1'
  # --no-owner/--no-acl: los roles de producción no existen en el contenedor temporal.
  if ! "${DOCKER[@]}" exec -i "$c" pg_restore -U postgres -d restaurada --no-owner --no-acl --exit-on-error < "$archivo"; then
    falla "$zona: pg_restore falló"; continue
  fi
  conteo=$("${DOCKER[@]}" exec "$c" psql -U postgres -d restaurada -Atc "$PG_CONTEO_SQL")
  esperado=$(referencia "$zona" | head -1)
  if [ -z "$esperado" ]; then
    echo "AVISO  $zona: $conteo (sin referencia en VERIFICACION.txt)" >&2
  elif [ "$conteo" = "$esperado" ]; then
    echo "OK     $zona: $conteo"
  else
    falla "$zona: restaurado '$conteo' / esperado '$esperado'"
  fi
done

# 3. MongoDB
if [ -s "$dir/mongo.archive.gz" ]; then
  c="restaura_mongo_$$"
  "${DOCKER[@]}" run -d --name "$c" --network none mongo:7 >/dev/null
  CONTENEDORES+=("$c")
  esperar "$c" mongosh --quiet --eval 'db.runCommand({ping:1})'
  # admin/config no se restauran: usuarios y metadatos del servidor de producción.
  if "${DOCKER[@]}" exec -i "$c" mongorestore --gzip --archive --quiet \
      --nsExclude='admin.*' --nsExclude='config.*' < "$dir/mongo.archive.gz"; then
    obtenido=$("${DOCKER[@]}" exec "$c" mongosh --quiet --eval "$MONGO_CONTEO_JS" | tr -d '\r' | sort)
    esperado=$(referencia mongo | tr -d '\r' | sort)
    total_docs=$(grep -o 'docs=[0-9]*' <<<"$obtenido" | cut -d= -f2 | awk '{s+=$1} END{print s+0}')
    total_idx=$(grep -o 'idx=[0-9]*' <<<"$obtenido" | cut -d= -f2 | awk '{s+=$1} END{print s+0}')
    if [ -z "$esperado" ]; then
      echo "AVISO  mongo: ${total_docs} documentos, ${total_idx} índices (sin referencia en VERIFICACION.txt)" >&2
      [ -n "$obtenido" ] && sed 's/^/       /' <<<"$obtenido" >&2
    elif [ "$obtenido" = "$esperado" ]; then
      echo "OK     mongo: ${total_docs} documentos y ${total_idx} índices, iguales al respaldo"
    else
      falla "mongo: los conteos no coinciden"
      diff <(echo "$esperado") <(echo "$obtenido") | sed 's/^/       /' >&2 || true
    fi
  else
    falla "mongo: mongorestore falló"
  fi
else
  echo "AVISO  respaldo sin mongo.archive.gz: no se prueba MongoDB" >&2
fi

if [ "$fallos" -gt 0 ]; then
  echo "RESTAURACIÓN FALLIDA: $fallos problema(s)" >&2
  exit 1
fi
echo "RESTAURACIÓN VERIFICADA"
