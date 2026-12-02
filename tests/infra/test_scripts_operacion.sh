#!/usr/bin/env bash
# Pruebas de éxito y fallo de los scripts de operación (respaldo, restauración,
# actualización y selección de Docker con sudo).
#
#   bash tests/infra/test_scripts_operacion.sh               # todo (requiere Docker)
#   bash tests/infra/test_scripts_operacion.sh --sin-docker  # solo las pruebas simuladas
#
# A. respaldo_produccion.sh con un Docker simulado (tests/infra/docker_falso.sh).
# B. probar_restauracion.sh con PostgreSQL 16 y MongoDB 7 REALES en contenedores
#    desechables sin red, a partir de un respaldo de prueba generado aquí.
# C. Reglas estáticas: ningún script de operación borra volúmenes ni toca el .env.
set -uo pipefail
RAIZ="$(cd "$(dirname "$0")/../.." && pwd)"
FALSO="$RAIZ/tests/infra/docker_falso.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
pasaron=0; fallaron=0
ok()  { echo "  OK    $*"; pasaron=$((pasaron+1)); }
mal() { echo "  FALLA $*"; fallaron=$((fallaron+1)); }
espera_codigo() {  # espera_codigo <nombre> <0|no0> <código obtenido>
  if { [ "$2" = 0 ] && [ "$3" = 0 ]; } || { [ "$2" = no0 ] && [ "$3" != 0 ]; }; then ok "$1 (salida $3)"; else mal "$1: salida $3, se esperaba $2"; fi
}
contiene() { if grep -q -- "$2" "$3"; then ok "$1"; else mal "$1: no aparece '$2'"; sed 's/^/        /' "$3" | tail -15; fi; }
no_contiene() { if grep -q -- "$2" "$3"; then mal "$1: aparece '$2'"; else ok "$1"; fi; }

# ---------------------------------------------------------------------------
echo "== A. respaldo_produccion.sh (Docker simulado)"
proyecto="$TMP/proyecto"
mkdir -p "$proyecto/infra/gateway"
cp "$RAIZ/compose.yaml" "$RAIZ/compose.produccion.yaml" "$proyecto/"
cp "$RAIZ"/infra/gateway/*.conf "$proyecto/infra/gateway/"
git -C "$proyecto" init -q && git -C "$proyecto" add -A \
  && git -C "$proyecto" -c user.name=prueba -c user.email=prueba@example.invalid commit -qm inicial

respaldar() {  # respaldar <destino> [VAR=valor...] -> código de salida; salida en $TMP/salida.txt
  local destino="$1"; shift
  env CRAFTCITO_DOCKER="bash $FALSO" CRAFTCITO_DIR="$proyecto" DESTINO_RESPALDOS="$destino" \
      DOCKER_FALSO_LOG="$TMP/docker.log" "$@" bash "$RAIZ/scripts/respaldo_produccion.sh" > "$TMP/salida.txt" 2>&1
}

d="$TMP/r_exito"; mkdir -p "$d/2026-11-01_000000"; touch -d "30 days ago" "$d/2026-11-01_000000"
respaldar "$d"; espera_codigo "A1 respaldo válido" 0 $?
contiene "A1 declara el respaldo listo y validado" "Respaldo listo y validado" "$TMP/salida.txt"
contiene "A1 retención desactivada por omisión" "Retención desactivada" "$TMP/salida.txt"
[ -d "$d/2026-11-01_000000" ] && ok "A1 no borró un respaldo de hace 30 días" || mal "A1 borró un respaldo antiguo"
nuevo=""
for x in "$d"/20*_*; do [ "${x##*/}" != 2026-11-01_000000 ] && nuevo="$x"; done
faltan=""
for f in norte.dump centro.dump sur.dump mongo.archive.gz SHA256SUMS VERIFICACION.txt LECTURA.txt; do
  [ -s "$nuevo/$f" ] || faltan="$faltan $f"
done
[ -z "$faltan" ] && ok "A1 contiene dumps, MongoDB, SHA256SUMS, VERIFICACION y LECTURA" || mal "A1 faltan:$faltan"
contiene "A1 VERIFICACION incluye conteos de MongoDB" "== mongo" "$nuevo/VERIFICACION.txt"

respaldar "$TMP/r_pg" FALLA_PG_RESTORE=centro; espera_codigo "A2 pg_restore --list falla en centro" no0 $?
no_contiene "A2 no declara el respaldo listo" "Respaldo listo" "$TMP/salida.txt"
ls -d "$TMP"/r_pg/*.INVALIDO >/dev/null 2>&1 && ok "A2 el respaldo quedó marcado .INVALIDO" || mal "A2 no se marcó .INVALIDO"

respaldar "$TMP/r_mongo" FALLA_MONGO_DRYRUN=1; espera_codigo "A3 mongorestore --dryRun falla" no0 $?
no_contiene "A3 no declara el respaldo listo" "Respaldo listo" "$TMP/salida.txt"

respaldar "$TMP/r_mongovacio" MONGODUMP_VACIO=1; espera_codigo "A4 mongodump vacío" no0 $?

respaldar "$TMP/r_dump" FALLA_PG_DUMP=sur; espera_codigo "A5 pg_dump falla en sur" no0 $?
ls -d "$TMP"/r_dump/*.INVALIDO >/dev/null 2>&1 && ok "A5 el respaldo quedó marcado .INVALIDO" || mal "A5 no se marcó .INVALIDO"

env CRAFTCITO_DOCKER="bash $FALSO" CRAFTCITO_DIR="$proyecto" bash "$RAIZ/scripts/respaldo_produccion.sh" --verificar "$nuevo" > "$TMP/salida.txt" 2>&1
espera_codigo "A6 --verificar de un respaldo íntegro" 0 $?
echo "alterado" >> "$nuevo/norte.dump"
env CRAFTCITO_DOCKER="bash $FALSO" CRAFTCITO_DIR="$proyecto" bash "$RAIZ/scripts/respaldo_produccion.sh" --verificar "$nuevo" > "$TMP/salida.txt" 2>&1
espera_codigo "A6 --verificar rechaza un dump alterado" no0 $?
contiene "A6 informa el error de SHA-256" "ERROR SHA-256" "$TMP/salida.txt"

d="$TMP/r_ret"; mkdir -p "$d/2026-11-01_000000"; touch -d "30 days ago" "$d/2026-11-01_000000"
respaldar "$d" RETENCION_DIAS=7; espera_codigo "A7 respaldo con retención explícita" 0 $?
[ ! -d "$d/2026-11-01_000000" ] && ok "A7 la retención solo actúa cuando se pide" || mal "A7 no aplicó la retención pedida"

no_contiene "A8 el respaldo nunca llama a down, volume ni rm en Docker" "compose.* down\|volume \|rm -f\|prune" "$TMP/docker.log"

# Selección de Docker: sin acceso al socket debe usar sudo docker (sin grupo docker).
falsos="$TMP/bin"; mkdir -p "$falsos"
printf '#!/bin/sh\nexit 1\n' > "$falsos/docker"
printf '#!/bin/sh\necho "$@" >> "%s/sudo.log"\nexit 0\n' "$TMP" > "$falsos/sudo"
chmod +x "$falsos/docker" "$falsos/sudo"
elegido=$(PATH="$falsos:$PATH" bash -c "unset CRAFTCITO_DOCKER; source '$RAIZ/scripts/lib_docker.sh'; elegir_docker; echo \"\${DOCKER[*]}\"")
if [ "$(id -u)" = 0 ]; then ok "A9 (omitida: se ejecuta como root)"
elif [ "$elegido" = "sudo docker" ] && grep -qx -- "-v" "$TMP/sudo.log"; then ok "A9 sin acceso al socket usa 'sudo docker' y pide sudo una vez"
else mal "A9 se eligió '$elegido'"; fi

env CRAFTCITO_DIR="$proyecto" bash "$RAIZ/scripts/actualizar_produccion.sh" --aplicar feature/auditoria > "$TMP/salida.txt" 2>&1
espera_codigo "A10 actualizar_produccion rechaza un nombre de rama (exige SHA completo)" no0 $?
env CRAFTCITO_DIR="$proyecto" bash "$RAIZ/scripts/actualizar_produccion.sh" --aplicar 87ac2e0 > "$TMP/salida.txt" 2>&1
espera_codigo "A10 actualizar_produccion rechaza un SHA abreviado" no0 $?

# ---------------------------------------------------------------------------
echo "== C. Reglas estáticas de seguridad"
scripts=("$RAIZ"/scripts/respaldo_produccion.sh "$RAIZ"/scripts/probar_restauracion.sh "$RAIZ"/scripts/actualizar_produccion.sh "$RAIZ"/scripts/lib_docker.sh)
if grep -nE 'compose[^#]* down|volume (rm|prune)|system prune|>[[:space:]]*\.env' "${scripts[@]}" | grep -v '^\S*:\s*#'; then
  mal "C1 hay comandos que borran volúmenes o escriben el .env"
else ok "C1 sin down, volume rm/prune ni escritura del .env"; fi
if grep -nE 'sudo[[:space:]]+git' "${scripts[@]}" "$RAIZ/docs/infra/PROCEDIMIENTO_DESPLIEGUE_PR37.md"; then mal "C2 Git ejecutado con sudo"; else ok "C2 Git nunca se ejecuta con sudo"; fi
if grep -nE '^[[:space:]]*docker[[:space:]]' "${scripts[@]}" | grep -v '^\S*:\s*#'; then mal "C3 llamadas directas a docker sin la selección con sudo"; else ok "C3 todas las llamadas a Docker pasan por elegir_docker"; fi

# ---------------------------------------------------------------------------
if [ "${1:-}" = "--sin-docker" ]; then
  echo "== B. omitida (--sin-docker)"
else
  echo "== B. probar_restauracion.sh (PostgreSQL y MongoDB reales, sin red)"
  fix="$TMP/fixture"; mkdir -p "$fix"
  pg="prueba_fix_pg_$$"; mg="prueba_fix_mongo_$$"
  docker run -d --name "$pg" --network none -e POSTGRES_HOST_AUTH_METHOD=trust -e POSTGRES_DB=tinacos_db postgres:16-alpine >/dev/null
  docker run -d --name "$mg" --network none mongo:7 >/dev/null
  trap 'docker rm -f "$pg" "$mg" >/dev/null 2>&1; rm -rf "$TMP"' EXIT
  until docker exec "$pg" psql -U postgres -d tinacos_db -Atc 'SELECT 1' >/dev/null 2>&1; do sleep 1; done
  docker exec "$pg" psql -U postgres -d tinacos_db -q -c "
    CREATE TABLE productos(id int primary key); INSERT INTO productos SELECT generate_series(1,3);
    CREATE TABLE inventario_sucursal(id int); INSERT INTO inventario_sucursal SELECT generate_series(1,3);
    CREATE TABLE pedidos(id int); INSERT INTO pedidos VALUES (1),(2);
    CREATE TABLE usuarios(id int); INSERT INTO usuarios VALUES (1);"
  docker exec "$pg" pg_dump -U postgres -d tinacos_db -Fc > "$fix/norte.dump"
  cp "$fix/norte.dump" "$fix/centro.dump"; cp "$fix/norte.dump" "$fix/sur.dump"
  until docker exec "$mg" mongosh --quiet --eval 'db.runCommand({ping:1})' >/dev/null 2>&1; do sleep 1; done
  docker exec "$mg" mongosh --quiet craftcito_analytics --eval \
    'db.eventos.insertMany([{t:1},{t:2},{t:3},{t:4},{t:5}]); db.eventos.createIndex({t:1})' >/dev/null
  docker exec "$mg" mongodump --archive --gzip --quiet > "$fix/mongo.archive.gz"
  docker rm -f "$pg" "$mg" >/dev/null
  { for z in norte centro sur; do printf '== %s\nproductos=3 inventario=3 pedidos=2 usuarios=1\n' "$z"; done
    printf '== mongo\ncraftcito_analytics.eventos docs=5 idx=2\n'; } > "$fix/VERIFICACION.txt"
  sumas() { (cd "$1" && find . -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS); }
  sumas "$fix"
  restaurar() { bash "$RAIZ/scripts/probar_restauracion.sh" "$1" > "$TMP/salida.txt" 2>&1; }

  c="$TMP/b1"; cp -r "$fix" "$c"; restaurar "$c"; espera_codigo "B1 respaldo íntegro se restaura" 0 $?
  contiene "B1 PostgreSQL coincide en las 3 zonas" "OK     sur: productos=3" "$TMP/salida.txt"
  contiene "B1 MongoDB restaurado con documentos e índices" "OK     mongo: 5 documentos y 2 índices" "$TMP/salida.txt"
  contiene "B1 declara la restauración verificada" "RESTAURACIÓN VERIFICADA" "$TMP/salida.txt"

  c="$TMP/b2"; cp -r "$fix" "$c"; rm "$c/SHA256SUMS"; restaurar "$c"; espera_codigo "B2 sin SHA256SUMS (respaldo antiguo) continúa" 0 $?
  contiene "B2 avisa que no hay manifiesto" "respaldo sin SHA256SUMS" "$TMP/salida.txt"

  c="$TMP/b3"; cp -r "$fix" "$c"; echo "x" >> "$c/centro.dump"; restaurar "$c"; espera_codigo "B3 SHA-256 fallida se rechaza" no0 $?
  contiene "B3 informa el rechazo" "RECHAZADO" "$TMP/salida.txt"

  c="$TMP/b4"; cp -r "$fix" "$c"; sed -i '0,/pedidos=2/s//pedidos=9/' "$c/VERIFICACION.txt"; sumas "$c"
  restaurar "$c"; espera_codigo "B4 conteo de PostgreSQL distinto falla" no0 $?
  contiene "B4 muestra la diferencia" "esperado 'productos=3 inventario=3 pedidos=9" "$TMP/salida.txt"

  c="$TMP/b5"; cp -r "$fix" "$c"; sed -i 's/docs=5 idx=2/docs=5 idx=3/' "$c/VERIFICACION.txt"; sumas "$c"
  restaurar "$c"; espera_codigo "B5 índices de MongoDB distintos fallan" no0 $?
  contiene "B5 muestra la diferencia de MongoDB" "mongo: los conteos no coinciden" "$TMP/salida.txt"

  c="$TMP/b6"; cp -r "$fix" "$c"; head -c 200 "$fix/norte.dump" > "$c/norte.dump"; sumas "$c"
  restaurar "$c"; espera_codigo "B6 dump truncado (con SHA válido) falla al restaurar" no0 $?
fi

echo "== Resultado: $pasaron OK, $fallaron FALLA"
[ "$fallaron" = 0 ]
