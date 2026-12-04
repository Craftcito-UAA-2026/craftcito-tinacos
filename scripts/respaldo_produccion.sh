#!/usr/bin/env bash
# Respaldo lógico de PRODUCCIÓN (Azure): los tres fragmentos PostgreSQL, MongoDB
# analítico y la configuración no secreta. Solo LEE las bases; no detiene servicios,
# no toca volúmenes ni el .env.
#
#   bash scripts/respaldo_produccion.sh                  # respaldar y validar
#   bash scripts/respaldo_produccion.sh --verificar DIR  # revalidar un respaldo existente
#   RETENCION_DIAS=14 bash scripts/respaldo_produccion.sh  # además borra respaldos viejos
#
# Docker se usa con sudo si el usuario no tiene acceso al socket (ver lib_docker.sh);
# Git y los archivos del respaldo quedan a nombre del usuario normal.
#
# Resultado: $DESTINO/AAAA-MM-DD_HHMMSS/ con
#   norte.dump centro.dump sur.dump   pg_dump -Fc
#   mongo.archive.gz                  mongodump --archive --gzip
#   config/                           compose, nginx y commit desplegado (sin .env)
#   VERIFICACION.txt                  conteos de PostgreSQL y de MongoDB (docs e índices)
#   SHA256SUMS                        sumas de todos los archivos anteriores
#   LECTURA.txt                       resultado de la validación (fuera de SHA256SUMS)
#
# Código de salida distinto de cero si falla cualquier paso o validación: PostgreSQL
# (pg_restore --list), MongoDB (mongorestore --dryRun) o SHA-256. Un respaldo que no pasa
# la validación se renombra a <carpeta>.INVALIDO y NUNCA se declara listo.
#
# Retención: DESACTIVADA por omisión. Solo borra si se define RETENCION_DIAS (entero > 0),
# y solo después de un respaldo válido, y solo carpetas con forma de fecha dentro de $DESTINO.
#
# Los respaldos contienen datos personales: carpeta 700, archivos 600, fuera de Git.
set -euo pipefail
umask 077

RAIZ_SCRIPTS="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=scripts/lib_docker.sh
source "$RAIZ_SCRIPTS/lib_docker.sh"

PROYECTO="${CRAFTCITO_DIR:-/home/craftcito/craftcito}"
DESTINO="${DESTINO_RESPALDOS:-/home/craftcito/respaldos}"
RETENCION_DIAS="${RETENCION_DIAS:-}"
ZONAS=(norte centro sur)

elegir_docker
# Para ensayar en la laptop contra la base de desarrollo: COMPOSE_LOCAL=1
if [ "${COMPOSE_LOCAL:-0}" = 1 ]; then
  COMPOSE=("${DOCKER[@]}" compose -f compose.yaml)
else
  COMPOSE=("${DOCKER[@]}" compose -f compose.yaml -f compose.produccion.yaml --env-file .env)
fi

cd "$PROYECTO"

# Devuelve 1 ante cualquier fallo. Con "estricto", SHA256SUMS y mongo.archive.gz son
# obligatorios (respaldo recién creado); sin él se aceptan respaldos antiguos sin ellos.
verificar() {
  local dir="$1" modo="${2:-}" fallos=0 lista objetos zona
  if [ -f "$dir/SHA256SUMS" ]; then
    if (cd "$dir" && sha256sum -c --quiet --strict SHA256SUMS); then
      echo "SHA-256: todos los archivos coinciden"
    else
      echo "ERROR SHA-256: el contenido no coincide con SHA256SUMS" >&2; fallos=1
    fi
  elif [ "$modo" = estricto ]; then
    echo "ERROR: falta SHA256SUMS" >&2; fallos=1
  else
    echo "AVISO: respaldo antiguo sin SHA256SUMS; no se puede comprobar su integridad" >&2
  fi
  for zona in "${ZONAS[@]}"; do
    if [ ! -s "$dir/${zona}.dump" ]; then
      echo "ERROR: falta o está vacío ${zona}.dump" >&2; fallos=1; continue
    fi
    # pg_restore --list lee el índice del archivo con la misma versión de PostgreSQL,
    # dentro del contenedor y sin conectarse a la base.
    if lista=$("${COMPOSE[@]}" exec -T "pg_${zona}" pg_restore --list < "$dir/${zona}.dump" 2>&1); then
      objetos=$(grep -c ';' <<<"$lista" || true)
      if [ "${objetos:-0}" -gt 0 ]; then
        echo "${zona}.dump legible: ${objetos} entradas en el índice"
      else
        echo "ERROR: ${zona}.dump no tiene entradas en el índice" >&2; fallos=1
      fi
    else
      echo "ERROR: pg_restore --list falló en ${zona}.dump: ${lista:0:200}" >&2; fallos=1
    fi
  done
  if [ -s "$dir/mongo.archive.gz" ]; then
    if "${COMPOSE[@]}" exec -T mongo sh -c 'mongorestore --gzip --archive --dryRun --quiet \
        -u "$MONGO_INITDB_ROOT_USERNAME" -p "$MONGO_INITDB_ROOT_PASSWORD" --authenticationDatabase admin' \
        < "$dir/mongo.archive.gz" >/dev/null 2>&1; then
      echo "mongo.archive.gz legible (mongorestore --dryRun)"
    else
      echo "ERROR: mongorestore --dryRun no pudo leer mongo.archive.gz" >&2; fallos=1
    fi
  elif [ "$modo" = estricto ]; then
    echo "ERROR: falta o está vacío mongo.archive.gz" >&2; fallos=1
  else
    echo "AVISO: respaldo antiguo sin MongoDB" >&2
  fi
  return "$fallos"
}

if [ "${1:-}" = "--verificar" ]; then
  if verificar "${2:?Indica la carpeta del respaldo}"; then
    echo "RESPALDO VÁLIDO"
  else
    echo "RESPALDO INVÁLIDO" >&2; exit 1
  fi
  exit 0
fi

sello="$(date +%Y-%m-%d_%H%M%S)"
mkdir -p "$DESTINO" && chmod 700 "$DESTINO"
# Carpeta NUEVA siempre (mkdir sin -p es atómico): dos respaldos en el mismo segundo no
# comparten carpeta ni mezclan archivos de otro respaldo.
dir="$DESTINO/$sello"; n=1
until mkdir "$dir" 2>/dev/null; do
  n=$((n+1)); [ "$n" -le 50 ] || { echo "No se pudo crear una carpeta nueva en $DESTINO" >&2; exit 1; }
  dir="$DESTINO/${sello}-$n"
done
mkdir "$dir/config" && chmod 700 "$dir" "$dir/config"

invalidar() {
  echo "ERROR: $1" >&2
  [ -d "$dir" ] && mv "$dir" "$dir.INVALIDO" && echo "El respaldo incompleto quedó en $dir.INVALIDO (no usar)" >&2
  exit 1
}
trap 'invalidar "falló un comando (línea $LINENO)"' ERR

for zona in "${ZONAS[@]}"; do
  "${COMPOSE[@]}" exec -T "pg_${zona}" sh -c 'pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB" -Fc' > "$dir/${zona}.dump"
  [ -s "$dir/${zona}.dump" ] || invalidar "${zona}.dump quedó vacío"
  echo "  ${zona}.dump $(stat -c %s "$dir/${zona}.dump") bytes"
done

"${COMPOSE[@]}" exec -T mongo sh -c 'mongodump --archive --gzip --quiet \
  -u "$MONGO_INITDB_ROOT_USERNAME" -p "$MONGO_INITDB_ROOT_PASSWORD" --authenticationDatabase admin' \
  > "$dir/mongo.archive.gz"
[ -s "$dir/mongo.archive.gz" ] || invalidar "mongo.archive.gz quedó vacío"
echo "  mongo.archive.gz $(stat -c %s "$dir/mongo.archive.gz") bytes"

# Configuración no secreta: permite comparar y revertir el despliegue.
cp compose.yaml compose.produccion.yaml "$dir/config/"
cp infra/gateway/*.conf "$dir/config/"
git rev-parse HEAD > "$dir/config/commit.txt"
git status --porcelain > "$dir/config/git_status.txt"
git diff > "$dir/config/cambios_locales.diff"

# Conteos de referencia (los usa probar_restauracion.sh). Si hay escrituras durante el
# respaldo, pueden diferir de lo volcado: en ese caso repetir el respaldo.
{
  echo "Respaldo $sello (commit $(cat "$dir/config/commit.txt"))"
  for zona in "${ZONAS[@]}"; do
    echo "== $zona"
    "${COMPOSE[@]}" exec -T "pg_${zona}" sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -Atc "$1"' _ "$PG_CONTEO_SQL"
  done
  echo "== mongo"
  "${COMPOSE[@]}" exec -T mongo sh -c 'mongosh --quiet -u "$MONGO_INITDB_ROOT_USERNAME" -p "$MONGO_INITDB_ROOT_PASSWORD" --authenticationDatabase admin --eval "$1"' _ "$MONGO_CONTEO_JS"
} > "$dir/VERIFICACION.txt"
trap - ERR

(cd "$dir" && find . -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS)
chmod -R go-rwx "$dir"
if ! verificar "$dir" estricto > "$dir/LECTURA.txt" 2>&1; then
  cat "$dir/LECTURA.txt" >&2
  invalidar "la validación del respaldo falló"
fi
cat "$dir/LECTURA.txt"

if [[ "$RETENCION_DIAS" =~ ^[1-9][0-9]*$ ]]; then
  echo "Retención: se borran respaldos con más de $RETENCION_DIAS días en $DESTINO"
  find "$DESTINO" -mindepth 1 -maxdepth 1 -type d -name '20??-??-??_*' -mtime +"$RETENCION_DIAS" -print -exec rm -rf {} +
else
  echo "Retención desactivada: no se borró ningún respaldo"
fi

echo "Respaldo listo y validado en $dir"
