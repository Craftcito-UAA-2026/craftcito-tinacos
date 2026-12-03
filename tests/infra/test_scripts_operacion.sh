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

d="$TMP/r_mismo"; respaldar "$d"; c1=$?; respaldar "$d"; c2=$?
n_dirs=$(find "$d" -mindepth 1 -maxdepth 1 -type d | wc -l)
[ "$c1$c2" = 00 ] && [ "$n_dirs" = 2 ] && ok "A1b dos respaldos seguidos (mismo segundo) usan carpetas distintas y ambos validan"   || mal "A1b respaldos seguidos: salidas $c1/$c2, carpetas $n_dirs"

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
echo "== D. actualizar_produccion.sh (historial divergente, nginx -t, .env y worker)"
origen="$TMP/origen.git"; servidor="$TMP/servidor"
git init -q --bare "$origen"
git clone -q "$origen" "$servidor" 2>/dev/null
mkdir -p "$servidor/scripts" "$servidor/infra/gateway" "$servidor/database"
cp "$RAIZ/compose.yaml" "$RAIZ/compose.produccion.yaml" "$servidor/"
cp "$RAIZ"/infra/gateway/*.conf "$servidor/infra/gateway/"
cp "$RAIZ"/scripts/{lib_docker,respaldo_produccion,actualizar_produccion,aplicar_seguridad_bd}.sh "$servidor/scripts/"
cp "$RAIZ"/database/002_seguridad.sql "$RAIZ"/database/003_mongo_worker.js "$servidor/database/"
printf '.env
' > "$servidor/.gitignore"
gitc() { git -C "$servidor" -c user.name=prueba -c user.email=prueba@example.invalid "$@"; }
gitc add -A && gitc commit -qm desplegado && gitc push -q origin HEAD:refs/heads/main 2>/dev/null
desplegado=$(git -C "$servidor" rev-parse HEAD)
# Historia reescrita: el commit nuevo NO desciende del desplegado (rama huérfana).
gitc checkout -q --orphan reescrita && gitc add -A && echo "# nuevo" >> "$servidor/compose.yaml"   && gitc commit -qam reescrito && gitc push -q origin reescrita 2>/dev/null
nuevo_sha=$(git -C "$servidor" rev-parse HEAD)
gitc checkout -q --detach "$desplegado"
cat > "$servidor/.env" <<'ENV'
DB_USER=adm
DB_PASSWORD=p
MONGO_USER=root
MONGO_PASSWORD=r
DB_APP_USER=craftcito_api
DB_APP_PASSWORD=a
DB_ANA_USER=craftcito_analitica
DB_ANA_PASSWORD=b
SEUDONIMO_SAL=s
DB_WORKER_USER=craftcito_worker
DB_WORKER_PASSWORD=w
MONGO_WORKER_USER=craftcito_worker
MONGO_WORKER_PASSWORD=mw
JWT_SECRET=j
CORS_ORIGINS=https://a.vercel.app
DOMINIO=x.test
ENV
curl_falso="$TMP/curlbin"; mkdir -p "$curl_falso"
cat > "$curl_falso/curl" <<'CURL'
#!/bin/sh
case "$*" in *-sI*) echo "strict-transport-security: max-age=31536000" ;; *) echo '{"ready":true}' ;; esac
CURL
chmod +x "$curl_falso/curl"
actualizar() {  # actualizar [VAR=valor...] -> salida en $TMP/salida.txt
  : > "$TMP/docker.log"
  env PATH="$curl_falso:$PATH" CRAFTCITO_DOCKER="bash $FALSO" CRAFTCITO_DIR="$servidor" DESTINO_RESPALDOS="$TMP/r_act"       DOCKER_FALSO_LOG="$TMP/docker.log" ESPERA_WORKER=5 "$@"       bash "$servidor/scripts/actualizar_produccion.sh" --aplicar "$nuevo_sha" > "$TMP/salida.txt" 2>&1
}
actualizar FALLA_NGINX=1; espera_codigo "D1 nginx -t fallido detiene el despliegue" no0 $?
contiene "D1 muestra el error de nginx" "nginx -t FALLÓ" "$TMP/salida.txt"
no_contiene "D1 no declara éxito" "DESPLIEGUE CORRECTO" "$TMP/salida.txt"
no_contiene "D1 no recrea contenedores" " up " "$TMP/docker.log"
[ "$(git -C "$servidor" rev-parse HEAD)" = "$desplegado" ] && ok "D1 el código regresó al commit desplegado" || mal "D1 el código quedó en otro commit"

sed -i '/^DB_WORKER_PASSWORD=/d' "$servidor/.env"
actualizar; espera_codigo "D2 falta DB_WORKER_PASSWORD en .env" no0 $?
contiene "D2 nombra la variable faltante" "DB_WORKER_PASSWORD" "$TMP/salida.txt"
[ "$(git -C "$servidor" rev-parse HEAD)" = "$desplegado" ] && ok "D2 no cambió el código" || mal "D2 cambió el código"
echo "DB_WORKER_PASSWORD=w" >> "$servidor/.env"

# Cuentas: distintas entre sí y de la administrativa, con contraseña y sin valores de ejemplo.
cp "$servidor/.env" "$TMP/env.bueno"
cuenta_mala() {  # cuenta_mala <nombre> <VARIABLE> <valor> <texto esperado>
  sed -i "s|^$2=.*|$2=$3|" "$servidor/.env"
  actualizar; espera_codigo "D2b $1" no0 $?
  contiene "D2b $1: explica el motivo" "$4" "$TMP/salida.txt"
  no_contiene "D2b $1: no toca Docker" "." "$TMP/docker.log"
  cp "$TMP/env.bueno" "$servidor/.env"
}
cuenta_mala "la API usa la cuenta administrativa" DB_APP_USER adm "DB_USER y DB_APP_USER deben ser cuentas distintas"
cuenta_mala "la API y el worker comparten cuenta" DB_WORKER_USER craftcito_api "DB_APP_USER y DB_WORKER_USER deben ser cuentas distintas"
cuenta_mala "el worker usa root de MongoDB" MONGO_WORKER_USER root "MONGO_USER y MONGO_WORKER_USER deben ser cuentas distintas"
cuenta_mala "contraseña administrativa reutilizada" DB_APP_PASSWORD p "DB_PASSWORD y DB_APP_PASSWORD deben ser contraseñas distintas"
cuenta_mala "contraseña vacía entre comillas" MONGO_WORKER_PASSWORD '""' "MONGO_WORKER_PASSWORD falta o está vacía"
cuenta_mala "contraseña de ejemplo" DB_WORKER_PASSWORD CAMBIAR_PASSWORD_WORKER "DB_WORKER_PASSWORD conserva el valor de ejemplo"

actualizar FALLA_MIGRACIONES=1; espera_codigo "D2c migraciones fallidas detienen el despliegue" no0 $?
no_contiene "D2c no recrea contenedores" " up " "$TMP/docker.log"
no_contiene "D2c no declara éxito" "DESPLIEGUE CORRECTO" "$TMP/salida.txt"
[ "$(git -C "$servidor" rev-parse HEAD)" = "$desplegado" ] && ok "D2c el código regresó al commit desplegado" || mal "D2c el código quedó en otro commit"

actualizar WORKER_SIN_PERMISO=1; espera_codigo "D3 worker sin permisos se detecta" no0 $?
no_contiene "D3 no declara éxito" "DESPLIEGUE CORRECTO" "$TMP/salida.txt"
gitc checkout -q --detach "$desplegado"

actualizar FALLA_UP=1; espera_codigo "D4 docker compose up fallido" no0 $?
no_contiene "D4 no declara éxito" "DESPLIEGUE CORRECTO" "$TMP/salida.txt"
gitc checkout -q --detach "$desplegado"

actualizar; espera_codigo "D5 despliegue correcto con historial divergente" 0 $?
contiene "D5 declara éxito solo al final" "DESPLIEGUE CORRECTO" "$TMP/salida.txt"
[ "$(git -C "$servidor" rev-parse HEAD)" = "$nuevo_sha" ] && ok "D5 quedó en el SHA exacto" || mal "D5 SHA distinto"
contiene "D5 recrea solo api, mongo_worker y gateway" "up -d --build --no-deps api mongo_worker gateway" "$TMP/docker.log"
no_contiene "D5 nunca usa down ni volúmenes" "compose.* down\|volume " "$TMP/docker.log"
contiene "D5 migra en un contenedor aparte" "run --rm --no-deps -T migraciones" "$TMP/docker.log"
orden=$(grep -nE 'run --rm --no-deps -T migraciones| up -d ' "$TMP/docker.log" | sed -n '1s/.*migraciones$/primero/p')
[ "$orden" = primero ] && ok "D5 migra antes de recrear los servicios" || mal "D5 orden de migraciones incorrecto"

gitc checkout -q --detach "$desplegado"
actualizar SIN_MIGRACIONES=1; espera_codigo "D6 commit sin servicio de migraciones (rollback) se despliega" 0 $?
no_contiene "D6 no intenta ejecutar migraciones" " run --rm --no-deps -T migraciones" "$TMP/docker.log"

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
