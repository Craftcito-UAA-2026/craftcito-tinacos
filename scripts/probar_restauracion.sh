#!/usr/bin/env bash
# Prueba de RESTAURACIÓN completa de un respaldo, en contenedores desechables.
# Nunca toca las bases de producción: crea un PostgreSQL 16 temporal por zona,
# restaura el .dump, compara conteos con VERIFICACION.txt y lo destruye.
#
#   bash scripts/probar_restauracion.sh /home/craftcito/respaldos/2026-12-01_203100
#
# Úsese en la VM (fuera de horario) o en la laptop tras copiar el respaldo.
set -euo pipefail
dir="${1:?Indica la carpeta del respaldo}"
(cd "$dir" && sha256sum -c --quiet SHA256SUMS 2>/dev/null) || echo "Aviso: sin SHA256SUMS válido; se continúa" >&2

for zona in norte centro sur; do
  archivo="$dir/${zona}.dump"
  [ -f "$archivo" ] || { echo "Falta $archivo" >&2; exit 1; }
  clave="$(head -c 24 /dev/urandom | base64 | tr -dc 'A-Za-z0-9')"
  cid=$(docker run -d --rm --network none -e POSTGRES_PASSWORD="$clave" -e POSTGRES_DB=restaurada postgres:16-alpine)
  trap 'docker stop "$cid" >/dev/null 2>&1 || true' EXIT
  until docker exec "$cid" pg_isready -U postgres -d restaurada >/dev/null 2>&1; do sleep 1; done
  sleep 2
  # --no-owner/--no-acl: los roles de producción no existen en el contenedor temporal.
  docker exec -i "$cid" pg_restore -U postgres -d restaurada --no-owner --no-acl --exit-on-error < "$archivo"
  conteo=$(docker exec "$cid" psql -U postgres -d restaurada -Atc \
    "SELECT 'productos='||(SELECT count(*) FROM productos)||' inventario='||(SELECT count(*) FROM inventario_sucursal)||' pedidos='||(SELECT count(*) FROM pedidos)||' usuarios='||(SELECT count(*) FROM usuarios)")
  esperado=$(awk -v z="== $zona" '$0==z{getline; print; exit}' "$dir/VERIFICACION.txt" 2>/dev/null || true)
  if [ -z "$esperado" ]; then estado="SIN REFERENCIA"; elif [ "$conteo" = "$esperado" ]; then estado=OK; else estado="DIFERENTE (esperado $esperado)"; fi
  echo "$zona: $conteo [$estado]"
  docker stop "$cid" >/dev/null; trap - EXIT
done
