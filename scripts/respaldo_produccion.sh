#!/usr/bin/env bash
# Respaldo lógico de PRODUCCIÓN (Azure): los tres fragmentos PostgreSQL, MongoDB
# analítico y la configuración no secreta. Solo lee; no detiene servicios.
#
#   bash scripts/respaldo_produccion.sh                 # respaldar
#   bash scripts/respaldo_produccion.sh --verificar DIR # releer un respaldo existente
#   RETENCION_DIAS=14 bash scripts/respaldo_produccion.sh
#
# Resultado: $DESTINO/AAAA-MM-DD_HHMMSS/ con
#   norte.dump centro.dump sur.dump   pg_dump -Fc (formato personalizado)
#   mongo.archive.gz                  mongodump --archive --gzip
#   config/                           compose, nginx y commit desplegado (sin .env)
#   SHA256SUMS                        sumas para detectar archivos alterados o truncados
#   VERIFICACION.txt                  conteos por tabla al momento del respaldo
#   LECTURA.txt                       resultado de pg_restore --list y mongorestore --dryRun
#
# Alcance honesto: es un respaldo LÓGICO con comprobación de legibilidad. No es
# una prueba de restauración completa (para eso: scripts/probar_restauracion.sh en
# un contenedor desechable) ni respalda volúmenes, certificados o el .env.
# Los respaldos contienen datos personales (usuarios, pedidos): carpeta 700,
# archivos 600, fuera del repositorio. Nunca subirlos a GitHub.
set -euo pipefail
umask 077

PROYECTO="${CRAFTCITO_DIR:-/home/craftcito/craftcito}"
DESTINO="${DESTINO_RESPALDOS:-/home/craftcito/respaldos}"
RETENCION_DIAS="${RETENCION_DIAS:-7}"
# Para ensayar en la laptop contra la base de desarrollo: COMPOSE_LOCAL=1
if [ "${COMPOSE_LOCAL:-0}" = 1 ]; then
  COMPOSE=(docker compose -f compose.yaml)
else
  COMPOSE=(docker compose -f compose.yaml -f compose.produccion.yaml --env-file .env)
fi
ZONAS=(norte centro sur)

cd "$PROYECTO"

verificar() {
  local dir="$1"
  (cd "$dir" && sha256sum -c --quiet SHA256SUMS) || { echo "SHA256 NO coincide en $dir" >&2; return 1; }
  for zona in "${ZONAS[@]}"; do
    # pg_restore --list lee el índice del archivo dentro del propio contenedor
    # (misma versión de PostgreSQL) sin tocar la base.
    objetos=$("${COMPOSE[@]}" exec -T "pg_${zona}" pg_restore --list < "$dir/${zona}.dump" | grep -c ';' || true)
    echo "${zona}.dump legible: ${objetos} entradas en el índice"
  done
  if [ -f "$dir/mongo.archive.gz" ]; then
    "${COMPOSE[@]}" exec -T mongo sh -c 'mongorestore --gzip --archive --dryRun \
      -u "$MONGO_INITDB_ROOT_USERNAME" -p "$MONGO_INITDB_ROOT_PASSWORD" --authenticationDatabase admin' \
      < "$dir/mongo.archive.gz" >/dev/null 2>&1 && echo "mongo.archive.gz legible (dry-run)" \
      || echo "mongo.archive.gz: no se pudo leer en dry-run" >&2
  fi
}

if [ "${1:-}" = "--verificar" ]; then
  verificar "${2:?Indica la carpeta del respaldo}"
  exit 0
fi

sello="$(date +%Y-%m-%d_%H%M%S)"
dir="$DESTINO/$sello"
mkdir -p "$DESTINO" "$dir/config" && chmod 700 "$DESTINO" "$dir" "$dir/config"

for zona in "${ZONAS[@]}"; do
  "${COMPOSE[@]}" exec -T "pg_${zona}" sh -c 'pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB" -Fc' > "$dir/${zona}.dump"
  echo "  ${zona}.dump $(stat -c %s "$dir/${zona}.dump") bytes"
done

"${COMPOSE[@]}" exec -T mongo sh -c 'mongodump --archive --gzip --quiet \
  -u "$MONGO_INITDB_ROOT_USERNAME" -p "$MONGO_INITDB_ROOT_PASSWORD" --authenticationDatabase admin' \
  > "$dir/mongo.archive.gz"
echo "  mongo.archive.gz $(stat -c %s "$dir/mongo.archive.gz") bytes"

# Configuración no secreta: permite comparar y revertir el despliegue.
cp compose.yaml compose.produccion.yaml "$dir/config/"
cp infra/gateway/*.conf "$dir/config/"
git rev-parse HEAD > "$dir/config/commit.txt"
git status --porcelain > "$dir/config/git_status.txt" || true
git diff > "$dir/config/cambios_locales.diff" || true

{
  echo "Respaldo $sello (commit $(cat "$dir/config/commit.txt"))"
  for zona in "${ZONAS[@]}"; do
    echo "== $zona"
    "${COMPOSE[@]}" exec -T "pg_${zona}" sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -Atc \
      "SELECT '\''productos='\''||(SELECT count(*) FROM productos)||'\'' inventario='\''||(SELECT count(*) FROM inventario_sucursal)||'\'' pedidos='\''||(SELECT count(*) FROM pedidos)||'\'' usuarios='\''||(SELECT count(*) FROM usuarios)"'
  done
} > "$dir/VERIFICACION.txt"

(cd "$dir" && find . -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS)
chmod -R go-rwx "$dir"
verificar "$dir" | tee "$dir/LECTURA.txt"   # fuera de SHA256SUMS (se crea después)

# Retención: borra carpetas de respaldo con más de RETENCION_DIAS días.
# Solo nombres con forma de fecha dentro de $DESTINO (nunca otra ruta).
find "$DESTINO" -mindepth 1 -maxdepth 1 -type d -name '20??-??-??_*' -mtime +"$RETENCION_DIAS" -print -exec rm -rf {} +

echo "Respaldo listo en $dir"
echo "Copia fuera de la VM (recomendado): scp -r craftcito@10.8.0.1:$dir <carpeta cifrada local>"
