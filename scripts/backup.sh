#!/usr/bin/env bash
# Respaldo lógico de los tres fragmentos, firmado con Ed25519, y prueba de
# recuperación en un contenedor desechable. Ejecutar desde la raíz con Docker:
#
#   bash scripts/backup.sh            # respalda y firma
#   bash scripts/backup.sh --probar   # además restaura cada respaldo y compara conteos
#
# Esquema propuesto: diario completo (pg_dump -Fc) + WAL continuo de las réplicas;
# retención 7 diarios. Los respaldos quedan en backups/ (ignorado por Git).
set -euo pipefail
export MSYS_NO_PATHCONV=1  # Git Bash en Windows: no reescribir rutas tipo /api o /app

RAIZ="$(cd "$(dirname "$0")/.." && pwd)"
cd "$RAIZ"
PY="backend/.venv/Scripts/python"; [ -x "$PY" ] || PY="backend/.venv/bin/python"; [ -x "$PY" ] || PY=python
LLAVES="runtime/llaves"
mkdir -p backups
now=$(date +%Y%m%d_%H%M%S)

if [ ! -f "$LLAVES/respaldo.key" ]; then
  (cd backend && "../$PY" -m scripts.firmar_respaldo generar --dir "../$LLAVES")
fi

for zona in norte centro sur; do
  archivo="backups/${zona}_${now}.dump"
  docker compose exec -T "pg_${zona}" sh -c 'pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB" -Fc' > "$archivo"
  (cd backend && "../$PY" -m scripts.firmar_respaldo firmar --llave "../$LLAVES/respaldo.key" "../$archivo" >/dev/null)
  (cd backend && "../$PY" -m scripts.firmar_respaldo verificar --publica "../$LLAVES/respaldo.pub" "../$archivo")
  echo "  $archivo ($(wc -c < "$archivo") bytes)"
done

# Retención: conservar los 7 respaldos más recientes por zona.
for zona in norte centro sur; do
  ls -1t backups/${zona}_*.dump 2>/dev/null | tail -n +8 | while read -r viejo; do
    rm -f "$viejo" "$viejo.sig"
  done
done

if [ "${1:-}" = "--probar" ]; then
  echo "Prueba de recuperación en contenedor desechable:"
  for zona in norte centro sur; do
    archivo="backups/${zona}_${now}.dump"
    original=$(docker compose exec -T "pg_${zona}" sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -Atc "SELECT count(*) FROM pedidos"')
    cid=$(docker run -d --rm -e POSTGRES_PASSWORD=restauracion -e POSTGRES_DB=restaurada postgres:16-alpine)
    until docker exec "$cid" pg_isready -U postgres -d restaurada >/dev/null 2>&1; do sleep 1; done
    sleep 2
    docker exec -i "$cid" pg_restore -U postgres -d restaurada --no-owner < "$archivo" 2>/dev/null || true
    restaurado=$(docker exec "$cid" psql -U postgres -d restaurada -Atc "SELECT count(*) FROM pedidos")
    docker stop "$cid" >/dev/null
    [ "$original" = "$restaurado" ] && estado=OK || estado=DIFERENTE
    echo "  $zona: pedidos original=$original restaurado=$restaurado [$estado]"
  done
fi
printf 'Respaldos firmados en backups/. Llave privada en %s (fuera de Git).\n' "$LLAVES"
