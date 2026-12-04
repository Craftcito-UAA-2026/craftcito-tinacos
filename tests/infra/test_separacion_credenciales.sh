#!/usr/bin/env bash
# Separación de credenciales en la configuración EFECTIVA de los contenedores, con la pila
# de producción real (compose.yaml + compose.produccion.yaml, sin el gateway) en un proyecto
# de Compose desechable: red, volúmenes y nombres propios, sin puertos publicados. No toca
# la pila de desarrollo ni producción.
#
#   bash tests/infra/test_separacion_credenciales.sh
#
#   A. docker compose config: variables exactas por servicio, cada secreto solo donde toca y
#      rechazo si falta o está vacía una credencial.
#   B. Arranque real desde volúmenes vacíos: cuentas, migraciones, semilla, API y worker.
#   C. docker inspect de los contenedores creados (lo que Docker guarda), su comando,
#      `exec env` y /proc/1/environ: sin secretos ajenos.
#   D. Cuentas o URL incorrectas: el servicio se niega a arrancar.
#   E. Operación: outbox, migraciones repetidas, catálogo, análisis y respaldo.
#   F. Rollback a la versión anterior a este cambio (a4a5e17) y regreso, con los mismos datos.
set -uo pipefail
export MSYS_NO_PATHCONV=1
RAIZ="$(cd "$(dirname "$0")/../.." && pwd)"
ANTERIOR="${COMMIT_ANTERIOR:-a4a5e1799968ce225b47681c8175f0214a25aa87}"
pasaron=0; fallaron=0
ok()  { echo "  OK    $*"; pasaron=$((pasaron+1)); }
mal() { echo "  FALLA $*"; fallaron=$((fallaron+1)); }
PY="${PY:-}"
for c in python3 python; do
  [ -n "$PY" ] && break
  "$c" -c 'import json' >/dev/null 2>&1 && PY="$c"
done

PROY="craftcito-prueba-sep-$$"
export COMPOSE_PROJECT_NAME="$PROY"      # también para los scripts de operación
TMP="$(mktemp -d)"; P="$TMP/proyecto"; V="$TMP/anterior"
dc() { (cd "$P" && docker compose -p "$PROY" -f compose.yaml -f compose.produccion.yaml --env-file .env "$@"); }
limpiar() {
  # -p explícito: solo el proyecto desechable de esta prueba.
  [ -f "$P/.env" ] && dc down -v --rmi local --remove-orphans >/dev/null 2>&1
  rm -rf "$TMP"
}
trap limpiar EXIT

mkdir -p "$P" "$V"
(cd "$RAIZ" && tar cf - --exclude=.venv --exclude=__pycache__ --exclude=outputs --exclude=runtime \
  compose*.yaml backend database scripts infra/gateway) | tar xf - -C "$P"
(cd "$RAIZ" && git archive "$ANTERIOR" compose.yaml compose.produccion.yaml backend database infra/gateway) \
  | tar xf - -C "$V" || mal "no está el commit $ANTERIOR (clona con historial completo)"

s() { printf '%s' "$1-$(head -c 24 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 20)"; }
ADMIN_WEB="admin@example.com"
{
  # Cada secreto lleva un prefijo propio: así se sabe de quién es el que aparece donde no debe.
  echo "DB_USER=adm_prueba";              echo "DB_PASSWORD=$(s sec-dbadmin)"
  echo "MONGO_USER=root_prueba";          echo "MONGO_PASSWORD=$(s sec-mongoroot)"
  echo "DB_APP_USER=craftcito_api";       echo "DB_APP_PASSWORD=$(s sec-api)"
  echo "DB_ANA_USER=craftcito_analitica"; echo "DB_ANA_PASSWORD=$(s sec-ana)"
  echo "DB_WORKER_USER=craftcito_worker"; echo "DB_WORKER_PASSWORD=$(s sec-worker)"
  echo "MONGO_WORKER_USER=craftcito_worker"; echo "MONGO_WORKER_PASSWORD=$(s sec-mongoworker)"
  echo "JWT_SECRET=$(s sec-jwt)-$(s x)";  echo "SEUDONIMO_SAL=$(s sec-sal)"
  echo "EVIDENCE_KEY=$(head -c 32 /dev/urandom | base64)"
  echo "REPL_USER=replicador";            echo "REPL_PASSWORD=$(s sec-repl)"
  echo "ADMIN_EMAIL=$ADMIN_WEB";          echo "ADMIN_PASSWORD=$(s sec-adminweb)"
  echo "CORS_ORIGINS=https://prueba.example.com"; echo "DOMINIO=prueba.example.com"
  # Variables hostiles que antes llegaban por env_file: no deben pasar a ningún contenedor.
  echo "DB_SSLMODE=disable"
  echo "DB_NORTE_URL=postgresql://adm_prueba:sec-url-hostil@pg_norte/tinacos_db?sslmode=disable"
  echo "MONGO_URL=mongodb://root_prueba:sec-url-hostil@mongo/?authSource=admin"
} > "$P/.env"
chmod 600 "$P/.env"
# La versión anterior SÍ obedece esas variables (env_file): para el rollback se usa el .env
# que tendría producción, sin ellas.
grep -vE '^(DB_SSLMODE|DB_NORTE_URL|MONGO_URL)=' "$P/.env" > "$V/.env"
valor() { sed -n "s/^$1=//p" "$P/.env"; }
(cd "$P" && printf '.env\n' > .gitignore && git init -q && git add -A \
  && git -c user.name=prueba -c user.email=prueba@example.invalid commit -qm prueba) >/dev/null 2>&1

# Revisor común: recibe {servicio: {"env": {...}, "texto": "..."}} y el .env de la prueba.
cat > "$TMP/revisar.py" <<'PY'
import json, sys
servicios = json.load(open(sys.argv[1], encoding="utf-8"))
secretos = dict(l.rstrip("\n").split("=", 1) for l in open(sys.argv[2], encoding="utf-8") if "=" in l)
modo = sys.argv[3]  # exacto: nombres de variables exactos | secretos: solo valores
PG = {"DB_NORTE_HOST", "DB_CENTRO_HOST", "DB_SUR_HOST", "DB_PORT", "DB_USER", "DB_PASSWORD", "ENTORNO"}
NOMBRES = {
    "api": PG | {"JWT_SECRET", "EVIDENCE_KEY", "CORS_ORIGINS", "LIMITE_LOGIN_POR_MINUTO",
                 "LIMITE_FALLOS_CUENTA", "SIM_ACTIVO", "SIM_FACTOR", "PROMOCIONES_REVISION_SEG", "TZ"},
    "mongo_worker": PG | {"MONGO_HOST", "MONGO_USER", "MONGO_PASSWORD", "MONGO_DB"},
    "migraciones": PG | {"ADMIN_EMAIL", "ADMIN_PASSWORD", "DB_APP_USER"},   # DB_APP_USER: solo el nombre
}
PERMITIDOS = {
    "api": {"DB_APP_PASSWORD", "JWT_SECRET", "EVIDENCE_KEY"},
    "mongo_worker": {"DB_WORKER_PASSWORD", "MONGO_WORKER_PASSWORD"},
    "migraciones": {"DB_PASSWORD", "ADMIN_PASSWORD"},
    "pg_norte": {"DB_PASSWORD"}, "pg_centro": {"DB_PASSWORD"}, "pg_sur": {"DB_PASSWORD"},
    "mongo": {"MONGO_PASSWORD"}, "gateway": set(),
}
CUENTA = {"api": "DB_APP_USER", "mongo_worker": "DB_WORKER_USER", "migraciones": "DB_USER"}
fallos = []
for nombre, datos in servicios.items():
    if nombre not in PERMITIDOS:
        fallos.append(f"{nombre}: servicio sin reglas en esta prueba")
        continue
    for var, valor in secretos.items():
        es_secreto = valor.startswith("sec-") or var == "EVIDENCE_KEY"
        if es_secreto and var not in PERMITIDOS[nombre] and valor in datos["texto"]:
            fallos.append(f"{nombre}: contiene el secreto {var}")
    if "sec-url-hostil" in datos["texto"]:
        fallos.append(f"{nombre}: contiene una URL de conexión del .env")
    for var in PERMITIDOS[nombre] & set(secretos):
        if secretos[var] not in datos["env"].values():
            fallos.append(f"{nombre}: le falta {var}")
    if nombre in CUENTA:
        if datos["env"].get("DB_USER") != secretos[CUENTA[nombre]]:
            fallos.append(f"{nombre}: DB_USER={datos['env'].get('DB_USER')}")
        if modo == "exacto" and set(datos["env"]) != NOMBRES[nombre]:
            fallos.append(f"{nombre}: variables distintas a las esperadas: {sorted(set(datos['env']) ^ NOMBRES[nombre])}")
print("; ".join(fallos) if fallos else "OK " + " ".join(sorted(servicios)))
sys.exit(bool(fallos))
PY
revisar() { "$PY" "$(ruta "$TMP/revisar.py")" "$(ruta "$1")" "$(ruta "$P/.env")" "$2" 2>&1 | tr -d '\r'; }
ruta() { if command -v cygpath >/dev/null; then cygpath -m "$1"; else echo "$1"; fi; }

echo "== A. Configuración efectiva de Compose"
grep -nE '^\s*env_file' "$P"/compose*.yaml && mal "algún servicio usa env_file" || ok "ningún servicio usa env_file"
for extra in "" "-f compose.tls-postgres.yaml"; do
  # shellcheck disable=SC2086
  dc $extra config --format json > "$TMP/config.json" 2>"$TMP/err" || { mal "config: $(cat "$TMP/err")"; continue; }
  "$PY" - "$(ruta "$TMP/config.json")" "$(ruta "$TMP/servicios.json")" <<'PY'
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))["services"]
json.dump({n: {"env": s.get("environment") or {}, "texto": json.dumps(s, ensure_ascii=False)} for n, s in d.items()},
          open(sys.argv[2], "w", encoding="utf-8"))
PY
  modo=exacto; [ -n "$extra" ] && modo=secretos
  r=$(revisar "$TMP/servicios.json" $modo)
  [[ "$r" == OK* ]] && ok "producción ${extra:-sin TLS}: cada servicio solo con lo suyo" || mal "producción ${extra:-sin TLS}: $r"
done
for v in DB_PASSWORD DB_APP_USER DB_APP_PASSWORD DB_WORKER_USER DB_WORKER_PASSWORD MONGO_WORKER_USER MONGO_WORKER_PASSWORD JWT_SECRET; do
  sed "s|^$v=.*|$v=|" "$P/.env" > "$P/.env.vacio"; grep -v "^$v=" "$P/.env" > "$P/.env.falta"
  resultado=""
  for f in .env.vacio .env.falta; do
    (cd "$P" && docker compose -p "$PROY" -f compose.yaml --env-file "$f" config -q 2>/dev/null) && resultado="$resultado $f"
  done
  [ -z "$resultado" ] && ok "$v vacía o ausente: Compose se detiene" || mal "$v: se aceptó con$resultado"
done
rm -f "$P"/.env.vacio "$P"/.env.falta

echo "== B. Arranque real desde volúmenes vacíos"
dc up -d --wait pg_norte pg_centro pg_sur mongo >"$TMP/up.log" 2>&1 || { mal "las bases no arrancaron"; tail -20 "$TMP/up.log"; }
sleep 3   # mongo reinicia tras crear la cuenta root
seguridad() { (cd "$P" && PRODUCCION=1 CRAFTCITO_DOCKER=docker bash scripts/aplicar_seguridad_bd.sh > "$TMP/seg.log" 2>&1); }
seguridad && ok "aplicar_seguridad_bd.sh crea las cuentas" || { mal "aplicar_seguridad_bd.sh"; tail -5 "$TMP/seg.log"; }
dc up -d --build api mongo_worker >"$TMP/up.log" 2>&1 && ok "up: migraciones termina y después arrancan api y mongo_worker" || { mal "up de la aplicación"; tail -20 "$TMP/up.log"; }
estado=$(docker inspect -f '{{.State.Status}} {{.State.ExitCode}} {{.HostConfig.RestartPolicy.Name}}' "$(dc ps -aq migraciones)")
[ "$estado" = "exited 0 no" ] && ok "migraciones terminó con 0 y no queda en ejecución" || mal "migraciones: $estado"
salud() {
  local n=0
  until dc exec -T api python -c 'import urllib.request as u;r=u.urlopen("http://127.0.0.1:8000/health").read().decode().replace(" ","");print(r);raise SystemExit("\"ready\":true" not in r)' 2>/dev/null; do
    n=$((n+1)); [ $n -ge 30 ] && return 1; sleep 2
  done
}
salud >/dev/null && ok "/health responde ready=true con la cuenta de servicio" || { mal "la API no está lista"; dc logs api | tail -15; }
for x in api mongo_worker; do
  dc logs --no-log-prefix "$x" | grep -q "Cuentas de servicio verificadas" && ok "$x verificó su cuenta antes de atender" || mal "$x no verificó su cuenta"
done
sql() { dc exec -T "pg_$1" sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -Atc "$1"' _ "$2"; }
mongo_root() { dc exec -T mongo sh -c 'mongosh --quiet -u "$MONGO_INITDB_ROOT_USERNAME" -p "$MONGO_INITDB_ROOT_PASSWORD" --authenticationDatabase admin craftcito_analytics --eval "$1"' _ "$1"; }
r=$(sql centro "SELECT rol FROM usuarios WHERE email='$ADMIN_WEB'")
[ "$r" = admin ] && ok "la semilla creó la cuenta administradora web (ADMIN_* solo llega a migraciones)" || mal "cuenta administradora: $r"
r=$(for z in norte centro sur; do sql $z "SELECT DISTINCT usename FROM pg_stat_activity WHERE client_addr IS NOT NULL"; done | sort -u | paste -sd' ')
grep -q adm_prueba <<<"$r" && mal "la cuenta administrativa sigue conectada por red: $r" || ok "sin conexiones de red administrativas (${r:-ninguna activa})"

echo "== C. Contenedores creados (docker inspect)"
mapfile -t contenedores < <(dc ps -aq | tr -d '')
"$PY" - "$(ruta "$TMP/inspect.json")" "${contenedores[@]}" <<'PY'
import json, subprocess, sys
salida = {}
for c in json.loads(subprocess.run(["docker", "inspect", *sys.argv[2:]], capture_output=True, text=True, encoding="utf-8").stdout):
    env = dict(v.split("=", 1) for v in c["Config"]["Env"])
    salida[c["Config"]["Labels"]["com.docker.compose.service"]] = {"env": env, "texto": json.dumps(c, ensure_ascii=False)}
json.dump(salida, open(sys.argv[1], "w", encoding="utf-8"))
PY
r=$(revisar "$TMP/inspect.json" secretos)
[ "$r" = "OK api migraciones mongo mongo_worker pg_centro pg_norte pg_sur" ] \
  && ok "Config.Env, Cmd, etiquetas y montajes de 7 contenedores: sin secretos ajenos" || mal "docker inspect: $r"
for x in api mongo_worker; do
  { dc exec -T "$x" env; dc exec -T "$x" sh -c 'tr "\0" "\n" < /proc/1/environ'; } > "$TMP/entorno"
  ajenos=""
  for v in DB_PASSWORD MONGO_PASSWORD DB_ANA_PASSWORD SEUDONIMO_SAL REPL_PASSWORD ADMIN_PASSWORD $([ $x = api ] && echo DB_WORKER_PASSWORD MONGO_WORKER_PASSWORD || echo DB_APP_PASSWORD JWT_SECRET EVIDENCE_KEY); do
    grep -qF -- "$(valor $v)" "$TMP/entorno" && ajenos="$ajenos $v"
  done
  [ -s "$TMP/entorno" ] && [ -z "$ajenos" ] && ok "$x: exec env y /proc/1/environ sin secretos ajenos" || mal "$x: ve$ajenos"
done
r=$(dc exec -T api python -c '
from app.db import connect
with connect("norte") as c, c.cursor() as cur: cur.execute("CREATE TABLE intruso(id int)")' 2>&1)
grep -qi "permission denied" <<<"$r" && ok "dentro del contenedor de la API no hay forma de ejecutar DDL" || mal "DDL desde la API: $r"

echo "== D. Cuentas y URL incorrectas: el servicio no arranca"
rechaza() {  # rechaza <nombre> <servicio> <texto> VAR=valor...
  local nombre="$1" servicio="$2" texto="$3" r codigo e=(); shift 3
  for v in "$@"; do e+=(-e "$v"); done
  r=$(cd "$P" && timeout 90 docker compose -p "$PROY" -f compose.yaml -f compose.produccion.yaml --env-file .env run --rm --no-deps -T "${e[@]}" "$servicio" 2>&1); codigo=$?
  if [ $codigo != 0 ] && [ $codigo != 124 ] && grep -q "CUENTA RECHAZADA" <<<"$r" && grep -q -- "$texto" <<<"$r"; then ok "$nombre"; else mal "$nombre: salida $codigo: $(tail -3 <<<"$r")"; fi
  grep -qF -- "sec-" <<<"$r" && mal "$nombre: el mensaje muestra una contraseña"
}
A="DB_USER=adm_prueba"; AP="DB_PASSWORD=$(valor DB_PASSWORD)"
rechaza "API con la cuenta administrativa" api "es administrativa" "$A" "$AP"
rechaza "worker con la cuenta administrativa" mongo_worker "es administrativa" "$A" "$AP"
rechaza "API con la cuenta del worker" api "no es la cuenta de la API" DB_USER=craftcito_worker "DB_PASSWORD=$(valor DB_WORKER_PASSWORD)"
rechaza "worker con la cuenta de la API" mongo_worker "ajenos al outbox" DB_USER=craftcito_api "DB_PASSWORD=$(valor DB_APP_PASSWORD)"
rechaza "worker con root de MongoDB" mongo_worker "fuera de craftcito_analytics.eventos" MONGO_USER=root_prueba "MONGO_PASSWORD=$(valor MONGO_PASSWORD)"
for z in norte centro sur; do
  sql $z "CREATE ROLE disfrazada LOGIN PASSWORD 'sec-disfraz' IN ROLE adm_prueba" >/dev/null
done
rechaza "cuenta con otro nombre que hereda el rol administrativo" api "es administrativa" DB_USER=disfrazada DB_PASSWORD=sec-disfraz
for z in norte centro sur; do sql $z "DROP ROLE disfrazada" >/dev/null; done
rechaza "DB_NORTE_URL en producción" api "DB_NORTE_URL no se permite" "DB_NORTE_URL=postgresql://adm_prueba:$(valor DB_PASSWORD)@pg_norte/tinacos_db?sslmode=disable"
rechaza "MONGO_URL en producción" mongo_worker "MONGO_URL no se permite" "MONGO_URL=mongodb://root_prueba:$(valor MONGO_PASSWORD)@mongo/?authSource=admin"
rechaza "TLS más débil que verify-full" api "verify-full" DB_SSLMODE=require
rechaza "contraseña vacía" api "no pueden estar vacías" DB_PASSWORD=

echo "== E. Operación con las cuentas separadas"
sql norte "INSERT INTO eventos_outbox(tipo,payload) VALUES ('prueba', jsonb_build_object('event_id','sep-1','zone','norte','created_at',now()::text))" >/dev/null
n=0; until [ "$(mongo_root 'db.eventos.countDocuments({event_id:"sep-1"})' | tr -d '\r')" = 1 ]; do n=$((n+1)); [ $n -ge 20 ] && break; sleep 2; done
[ $n -lt 20 ] && [ "$(sql norte 'SELECT count(*) FROM eventos_outbox WHERE enviado_en IS NULL')" = 0 ] && ok "outbox: el evento llegó a MongoDB y quedó marcado" || mal "outbox no entregó el evento"
conteos() { for z in norte centro sur; do sql $z "SELECT (SELECT count(*) FROM usuarios),(SELECT count(*) FROM productos),(SELECT sum(existencias) FROM inventario_sucursal)"; done | paste -sd' '; }
antes=$(conteos)
dc run --rm --no-deps -T migraciones >"$TMP/mig.log" 2>&1 && [ "$(conteos)" = "$antes" ] && ok "migraciones y semilla repetidas: salida 0 y mismos datos" || { mal "migraciones repetidas"; tail -5 "$TMP/mig.log"; }
dc run --rm --no-deps -T migraciones python -m scripts.catalogo_demo --apply >"$TMP/cat.log" 2>&1 && ok "carga del catálogo desde el contenedor administrativo" || { mal "catálogo"; tail -5 "$TMP/cat.log"; }
r=$(dc exec -T api python -c 'import urllib.request as u;print(u.urlopen("http://127.0.0.1:8000/v1/promotions?zona=sur").read().decode())' 2>&1)
grep -q '"bombas-10"' <<<"$r" && ok "la API lee las promociones que creó la tarea administrativa (permisos otorgados)" || mal "promociones desde la API: $r"
alinear() { dc exec -T api python -m scripts.promociones_alineacion "$@" >"$TMP/alin.log" 2>&1; }
alinear && ok "promociones alineadas en las tres zonas, con la cuenta de la API" || { mal "alineación"; tail -5 "$TMP/alin.log"; }
sql sur "UPDATE promociones SET porcentaje=5, actualizado_en='2020-01-01' WHERE codigo='bombas-10'" >/dev/null
alinear --apply; [ "$(sql sur "SELECT porcentaje FROM promociones WHERE codigo='bombas-10'")" = 10.00 ] && ok "una zona atrasada se corrige desde las demás" || { mal "reconciliación"; tail -5 "$TMP/alin.log"; }
dc exec -T api python -m scripts.analyze_system --output outputs/prueba >"$TMP/ana.log" 2>&1 && grep -q "Cuatro gráficas" "$TMP/ana.log" && ok "análisis de datos con la cuenta de la API (solo lectura)" || { mal "análisis"; tail -5 "$TMP/ana.log"; }
(export MONGO_USER MONGO_PASSWORD; MONGO_USER=$(valor MONGO_USER); MONGO_PASSWORD=$(valor MONGO_PASSWORD)
 dc run --rm --no-deps -T -e MONGO_HOST=mongo -e MONGO_USER -e MONGO_PASSWORD migraciones python -m scripts.analyze_system --mongo) >"$TMP/ana.log" 2>&1
[ "$(mongo_root 'db.reportes_ventas.countDocuments({})' | tr -d '')" = 1 ] && ok "análisis --mongo en un contenedor desechable guarda el resumen" || { mal "análisis --mongo"; tail -5 "$TMP/ana.log"; }
respaldo() { CRAFTCITO_DIR="$P" DESTINO_RESPALDOS="$TMP/respaldos" RETENCION_DIAS="" CRAFTCITO_DOCKER=docker bash "$P/scripts/respaldo_produccion.sh" > "$TMP/resp.log" 2>&1; }
respaldo && grep -q "Respaldo listo y validado" "$TMP/resp.log" && ok "respaldo de las tres zonas y MongoDB validado" || { mal "respaldo"; tail -5 "$TMP/resp.log"; }
seguridad && ok "aplicar_seguridad_bd.sh repetido (idempotente)" || { mal "segunda aplicación"; tail -5 "$TMP/seg.log"; }

echo "== F. Rollback a ${ANTERIOR:0:7} y regreso"
antes=$(conteos)
# El commit histórico no fijaba FastAPI y una reconstrucción hoy puede resolver
# una combinación incompatible con OpenTelemetry. Mantener el código y Compose
# históricos; solo reproducir la pareja de dependencias validada el 03/12/2026
# en el árbol temporal de a4a5e17. No alterar el rollback de otros commits.
if [ "$ANTERIOR" = a4a5e1799968ce225b47681c8175f0214a25aa87 ] || [ "$ANTERIOR" = a4a5e17 ]; then
  if ! "$PY" - "$(ruta "$V/backend/requirements.txt")" <<'PY_ROLLBACK'
from pathlib import Path
import sys

archivo = Path(sys.argv[1])
lineas = archivo.read_text(encoding="utf-8").splitlines()
original = "fastapi>=0.115,<1"
if lineas.count(original) != 1 or any(
    linea.lower().startswith("opentelemetry-api") for linea in lineas
):
    raise SystemExit("Manifiesto histórico inesperado: no se modifica")
i = lineas.index(original)
lineas[i:i + 1] = ["fastapi==0.165.0", "opentelemetry-api==1.45.3"]
archivo.write_text("\n".join(lineas) + "\n", encoding="utf-8")
print("Rollback histórico: FastAPI 0.165.0 / OpenTelemetry API 1.45.3")
PY_ROLLBACK
  then
    mal "no se pudieron reproducir las dependencias históricas"
    exit 1
  fi
fi
viejo() { (cd "$V" && docker compose -p "$PROY" -f compose.yaml -f compose.produccion.yaml --env-file .env "$@"); }
viejo up -d --build --no-deps api mongo_worker >"$TMP/rb.log" 2>&1 || { mal "rollback: up"; tail -10 "$TMP/rb.log"; }
salud >/dev/null && [ "$(conteos)" = "$antes" ] && ok "la versión anterior arranca con el mismo .env y los mismos datos" || { mal "rollback"; viejo logs api | tail -10; }
dc build migraciones >/dev/null 2>&1 && dc run --rm --no-deps -T migraciones >"$TMP/mig.log" 2>&1 && dc up -d --build --no-deps api mongo_worker >"$TMP/up.log" 2>&1 \
  && salud >/dev/null && [ "$(conteos)" = "$antes" ] && ok "regreso a esta versión: migra, arranca y conserva los datos" || { mal "regreso"; tail -10 "$TMP/up.log"; }
r=$(docker inspect -f '{{json .Config.Env}}' "$(dc ps -q api)")
grep -qF -- "$(valor DB_PASSWORD)" <<<"$r" && mal "tras el regreso la API conserva la credencial administrativa" || ok "tras el regreso el contenedor de la API ya no guarda la credencial administrativa"

echo "== Resultado: $pasaron OK, $fallaron FALLA"
[ "$fallaron" = 0 ]
