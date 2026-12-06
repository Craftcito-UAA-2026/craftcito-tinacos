# Procedimiento de despliegue y rollback — `main` + mínimo privilegio del worker

> **Histórico.** Producción ya está en `3791bd4` (2026-12-06) mediante `DESPLIEGUE_VERSION_FINAL.md`, con TLS
> interno activo. Las secciones de rollback hacia `4aee330` siguen siendo válidas.

Sustituye a `PROCEDIMIENTO_DESPLIEGUE_PR37.md`, que suponía que el commit desplegado era ancestro del
nuevo. El equipo lo ejecuta y valida paso a paso. Claude no desplegó nada.

## 0. Situación de partida y reglas

| Dato | Valor |
|---|---|
| Desplegado hoy en Azure | `4aee330e1a83bce57fe76e1cf116ddefcb71cb33` + 2 archivos editados a mano |
| `main` revisado | `a4a5e1799968ce225b47681c8175f0214a25aa87` |
| Relación | **Historiales divergentes:** `4aee330` NO es ancestro de `main` (las fusiones reescribieron commits). Por eso se compara el **contenido**, nunca la ascendencia |
| Contenido | El backend, el catálogo y el esquema de `main` son idénticos a `4aee330`. Este PR cambia `config.py`, los scripts de §1.1, `002_seguridad.sql` y `003_mongo_worker.js` |

**Reglas:**

- **SHA exacto.** Se despliega un SHA completo de 40 caracteres (`<COMMIT>`): el de `main` después de
  fusionar este PR, o el *head* aprobado del PR. Nunca un nombre de rama.
- **Historial.** Nunca `git reset --hard` ni `force push`. En Azure se usa `git switch --detach <COMMIT>`;
  el código anterior queda intacto en `4aee330`.
- **Docker con `sudo`, Git sin `sudo`** (`scripts/lib_docker.sh`). El usuario `craftcito` no entra al
  grupo docker.
- **Lo que no se toca:** nunca `docker compose down`, ni se borran volúmenes, bases o colecciones. El
  `.env` solo **recibe líneas nuevas al final**; las existentes no cambian y se comprueba con SHA-256.
- **Solo se recrean `api`, `mongo_worker` y `gateway`.** Las bases y MongoDB siguen corriendo. Las
  migraciones corren antes, en un contenedor `migraciones` que se elimina al terminar.
- **Retención de respaldos desactivada** durante todo el despliegue.
- **TLS interno de PostgreSQL:** **no** forma parte de este despliegue. Tiene su propio procedimiento
  (`docs/infra/TLS_POSTGRES.md`).

**Qué cambia en producción:**

1. Gateway: HSTS única, `robots.txt` → 404 y redirección por entorno (PR #36 y #37).
2. `restart: unless-stopped` en los 7 servicios: ya estaba aplicado a mano y ahora queda versionado.
3. Cuentas nuevas `craftcito_worker` en los tres PostgreSQL y en MongoDB. El worker deja de usar
   `craftcito` (superusuario) y `root`.
4. **Secretos por servicio** ([`SEPARACION_CREDENCIALES.md`](../security/SEPARACION_CREDENCIALES.md)):
   los contenedores ya no reciben el `.env` completo. La cuenta administrativa solo existe en el
   contenedor `migraciones` mientras dura la tarea (y en los propios motores de base de datos).
   La API y el worker comprueban su cuenta contra la base antes de atender.
5. La web en Vercel: CSP con las teselas del mapa, caché sin `immutable` y `splash.css` (PR #37,
   pendiente de publicar).

---

## 1. Azure — preparación (solo lectura salvo la carpeta de trabajo)

```bash
ssh craftcito@10.8.0.1          # desde la laptop, con WireGuard conectado
```

```bash
set -o pipefail
cd ~/craftcito
COMMIT=<COMMIT>                                   # SHA completo aprobado
ANTERIOR=4aee330e1a83bce57fe76e1cf116ddefcb71cb33
export RETENCION_DIAS=""                          # retención desactivada
sudo -v                                           # contraseña de sudo una vez (solo Docker)
DC="sudo docker compose -f compose.yaml -f compose.produccion.yaml --env-file .env"
D=~/despliegue_$(date +%Y%m%d_%H%M%S); mkdir -p "$D" && chmod 700 "$D"; echo "$D"
```

### 1.1 Comprobar el commit por contenido (no por ascendencia)

```bash
git fetch origin
[[ "$COMMIT" =~ ^[0-9a-f]{40}$ ]] && echo "OK SHA completo" || echo "DETENTE: SHA inválido"
git cat-file -e "$COMMIT^{commit}" && echo "OK el commit existe en origin" || echo "DETENTE: no existe"
git branch -r --contains "$COMMIT"                # debe aparecer origin/main (o la rama del PR aprobado)
[ "$(git rev-parse HEAD)" = "$ANTERIOR" ] && echo "OK Azure está en 4aee330" || echo "DETENTE: Azure no está en el commit esperado"
git merge-base --is-ancestor "$ANTERIOR" "$COMMIT" && echo "Desciende de 4aee330" || echo "AVISO esperado: historiales divergentes"
git diff --quiet "$ANTERIOR" "$COMMIT" -- backend/app/catalogo_demo.py backend/scripts/catalogo_demo.py database/001_schema.sql \
  && echo "OK catálogo y esquema idénticos a lo desplegado" || echo "DETENTE: el catálogo o el esquema cambiaron"
git diff --stat "$ANTERIOR" "$COMMIT" -- backend/app backend/scripts database | tee "$D/cambios_backend.txt"
```

En `cambios_backend.txt` deben aparecer **solo**:

- `backend/app/config.py`;
- `backend/scripts/analyze_system.py` y `backend/scripts/dispatch_outbox.py`;
- `backend/scripts/verificar_cuentas.py` (nuevo);
- `backend/scripts/migrate_roles.py`, `catalogo_demo.py` y `ampliar_catalogo.py` (solo el texto de ayuda);
- `database/002_seguridad.sql` y `database/003_mongo_worker.js`.

Si aparece otro archivo, detente y revísalo.

### 1.2 Validar las ediciones manuales del servidor antes de reemplazarlas

```bash
git status --short --untracked-files=no | tee "$D/git_status_antes.txt"
git diff > "$D/cambios_servidor.diff"
cp -p compose.produccion.yaml infra/gateway/nginx.conf "$D/"
[ "$(git diff --name-only | sort | paste -sd' ')" = "compose.produccion.yaml infra/gateway/nginx.conf" ] \
  && echo "OK solo hay 2 archivos editados a mano" || echo "DETENTE: hay otros archivos modificados"
[ "$(grep -c 'restart: unless-stopped' compose.produccion.yaml)" = 7 ] \
  && echo "OK la edición manual tiene los 7 restart" || echo "DETENTE: revisar restart"
grep -E '^\s*return 301' infra/gateway/nginx.conf | grep -q '8443' \
  && echo "DETENTE: la redirección del servidor sigue con :8443" || echo "OK la redirección del servidor no usa :8443"
otras=$(git diff -U0 | grep -E '^[+-][^+-]' | grep -vE 'restart: unless-stopped|return 301|^[+-][[:space:]]*(#.*)?$' || true)
[ -z "$otras" ] && echo "OK no hay otras líneas cambiadas" || { echo "DETENTE: líneas adicionales:"; echo "$otras"; }
git diff "$ANTERIOR" "$COMMIT" -- compose.produccion.yaml infra/gateway/ | less   # revisión visual
```

### 1.3 Fotografía del estado (para comparar al final)

```bash
$DC ps --format 'table {{.Service}}\t{{.Status}}' | tee "$D/ps_antes.txt"
sudo docker volume ls --format '{{.Name}}' | sort | tee "$D/volumenes_antes.txt"
for z in norte centro sur; do
  printf '%s ' "$z"
  $DC exec -T "pg_$z" sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -At -F " " -c "SELECT (SELECT count(*) FROM usuarios),(SELECT count(*) FROM pedidos),(SELECT count(*) FROM productos),(SELECT count(*) FROM inventario_sucursal),(SELECT coalesce(sum(existencias),0) FROM inventario_sucursal),(SELECT count(*) FROM eventos_outbox),(SELECT count(*) FROM eventos_outbox WHERE enviado_en IS NULL)"'
done | tee "$D/conteos_antes.txt"   # usuarios pedidos productos inventario existencias outbox outbox_pendiente
$DC exec -T mongo sh -c 'mongosh --quiet -u "$MONGO_INITDB_ROOT_USERNAME" -p "$MONGO_INITDB_ROOT_PASSWORD" --authenticationDatabase admin --eval "[\"craftcito_analytics\",\"craftcito_analitica\"].forEach(b=>db.getSiblingDB(b).getCollectionNames().forEach(c=>print(b+\".\"+c+\" \"+db.getSiblingDB(b).getCollection(c).countDocuments({}))))"' | tee "$D/mongo_antes.txt"
sudo ufw status verbose > "$D/ufw_antes.txt"
systemctl is-active docker wg-quick@wg0 fail2ban auditd unattended-upgrades | paste -sd' ' | tee "$D/servicios_antes.txt"
sudo sha256sum /etc/ssh/sshd_config /etc/fail2ban/jail.local 2>/dev/null | tee "$D/seguridad_sha_antes.txt"
curl -s https://craftcito.duckdns.org/api/health; echo
```

### 1.4 Scripts del commit fijo y respaldo validado

```bash
mkdir -p "$D/scripts"
for s in lib_docker.sh respaldo_produccion.sh probar_restauracion.sh actualizar_produccion.sh aplicar_seguridad_bd.sh; do
  git show "$COMMIT:scripts/$s" > "$D/scripts/$s" || echo "DETENTE: falta $s en $COMMIT"
done
CRAFTCITO_DIR=~/craftcito RETENCION_DIAS="" bash "$D/scripts/respaldo_produccion.sh" | tee "$D/respaldo.log"
echo "código de salida: ${PIPESTATUS[0]}"         # debe ser 0
```

Debe terminar con `Respaldo listo y validado en /home/craftcito/respaldos/<fecha>`. Con salida distinta
de 0 el respaldo queda como `.INVALIDO`: **no sigas**. Opcional (recomendado):

```bash
bash "$D/scripts/probar_restauracion.sh" /home/craftcito/respaldos/<fecha>   # RESTAURACIÓN VERIFICADA
```

---

## 2. Azure — aplicar

### 2.1 Agregar al final del `.env` las credenciales del worker (sin tocar las existentes)

```bash
grep -qE '^(DB_WORKER_USER|DB_WORKER_PASSWORD|MONGO_WORKER_USER|MONGO_WORKER_PASSWORD)=' .env \
  && echo "DETENTE: ya existen variables del worker; revisa antes de agregar" || echo "OK no existen todavía"
[ "$(tail -c1 .env | wc -l)" = 1 ] || printf '\n' >> .env     # asegura salto de línea final
N=$(wc -l < .env); sha256sum < .env > "$D/env_original.sha"
{
  echo "# Worker del outbox: cuentas de servicio con mínimo privilegio ($(date +%F))"
  echo "DB_WORKER_USER=craftcito_worker"
  echo "DB_WORKER_PASSWORD=$(openssl rand -hex 24)"
  echo "MONGO_WORKER_USER=craftcito_worker"
  echo "MONGO_WORKER_PASSWORD=$(openssl rand -hex 24)"
} >> .env
head -n "$N" .env | sha256sum | diff - "$D/env_original.sha" && echo "OK las líneas existentes del .env no cambiaron"
echo "$N" > "$D/env_lineas_originales.txt"
stat -c '%a %U' .env                                            # debe seguir 600 craftcito
```

Comprueba las cuentas. Solo lee el `.env` y muestra nombres de variables, nunca valores. Exige que las
cuentas administrativa, de la API, de analítica y del worker, **y sus contraseñas**, existan y sean
distintas entre sí:

```bash
( source "$D/scripts/lib_docker.sh" && validar_cuentas_env .env ) && echo "OK cuentas separadas" || echo "DETENTE: corrige las cuentas indicadas"
```

Si reporta contraseñas repetidas entre cuentas que **ya existían**, no edites solo el `.env`: hay que
cambiar también la contraseña en las bases. Las de `DB_APP_*` y `DB_ANA_*` las actualiza
`aplicar_seguridad_bd.sh` (paso 2.3). La administrativa no; consúltalo con el equipo antes de seguir.

Las contraseñas no se muestran ni se copian a otro lado. Guárdalas en el gestor de contraseñas del
equipo si hace falta, leyéndolas del `.env` en el servidor, nunca en un chat.

### 2.2 Quitar solo las dos ediciones manuales (ya validadas y respaldadas en `$D`)

```bash
git restore compose.produccion.yaml infra/gateway/nginx.conf
git status --short --untracked-files=no                         # debe quedar vacío
```

### 2.3 Aplicar con el script del commit fijo

```bash
CRAFTCITO_DIR=~/craftcito RETENCION_DIAS="" bash "$D/scripts/actualizar_produccion.sh" --aplicar "$COMMIT" 2>&1 | tee "$D/aplicar.log"
echo "código de salida: ${PIPESTATUS[0]}"         # debe ser 0
tail -1 "$D/aplicar.log"                          # debe decir: DESPLIEGUE CORRECTO en <COMMIT> ...
```

El script se detiene con salida 1 y **nunca** imprime `DESPLIEGUE CORRECTO` si:

- falta una variable del `.env`, o hay cuentas o contraseñas repetidas, vacías o de ejemplo;
- hay cambios locales;
- el respaldo no es válido;
- Compose no tiene las 7 políticas, publica puertos de más o **`nginx -t` falla** (en esos casos
  regresa el código a `4aee330` sin tocar contenedores);
- fallan las cuentas de servicio o las **migraciones** (también regresa el código sin tocar contenedores);
- falla `up`, algún servicio no corre, el health check no da `ready: true`, hay más de una HSTS o el
  worker reporta errores de acceso.

---

## 3. Azure — validación

```bash
git rev-parse HEAD                                              # = $COMMIT (HEAD desacoplado: es lo esperado)
curl -s https://craftcito.duckdns.org/api/health; echo          # "ready":true
curl -sI https://craftcito.duckdns.org/api/health | grep -ci '^strict-transport-security'   # 1
curl -s -o /dev/null -w '%{http_code}\n' https://craftcito.duckdns.org/robots.txt           # 404
$DC config | grep -c 'restart: unless-stopped'                  # 7
```

**Separación de secretos en la configuración del contenedor (`docker inspect`).** Se muestran solo
usuarios y nombres de variables, nunca valores:

```bash
for s in api mongo_worker; do
  echo "== $s"
  sudo docker inspect -f '{{range .Config.Env}}{{println .}}{{end}}' "$($DC ps -q "$s")" > "$D/.env_$s"; chmod 600 "$D/.env_$s"
  grep -E '^(DB_USER|MONGO_USER)=' "$D/.env_$s"; cut -d= -f1 "$D/.env_$s" | sort | paste -sd' '
  for v in DB_PASSWORD MONGO_PASSWORD DB_ANA_PASSWORD SEUDONIMO_SAL; do
    grep -qF -- "=$(sed -n "s/^$v=//p" .env | tail -1)" "$D/.env_$s" && echo "DETENTE: $s guarda $v del .env"
  done
  rm -f "$D/.env_$s"
done
$DC ps -a --format '{{.Service}} {{.State}}' | grep migraciones || echo "OK no queda ningún contenedor administrativo"
$DC logs --no-log-prefix api mongo_worker | grep 'Cuentas de servicio verificadas'      # una línea por servicio
```

Se espera `DB_USER=craftcito_api` en la API (sin variables `MONGO_*`), `craftcito_worker` en el worker y
ningún `DETENTE`.

**Entorno real del proceso (`/proc/1/environ`).**

```bash
for s in api mongo_worker; do
  echo "== $s"
  $DC exec -T "$s" sh -c 'tr "\0" "\n" < /proc/1/environ | grep -E "^(DB_USER|MONGO_USER)="; tr "\0" "\n" < /proc/1/environ | cut -d= -f1 | grep -E "MONGO_PASSWORD|DB_ANA_PASSWORD|DB_WORKER_PASSWORD|DB_APP_PASSWORD|SEUDONIMO_SAL|ADMIN_PASSWORD" | sed "s/^/   variable presente: /"'
done
```

Se espera:

- **api:** `DB_USER=craftcito_api`, sin `MONGO_USER` y sin ninguna «variable presente».
- **mongo_worker:** `DB_USER=craftcito_worker` y `MONGO_USER=craftcito_worker`. La única «variable
  presente» debe ser `MONGO_PASSWORD`, y su valor es la del worker.

```bash
for z in norte centro sur; do
  echo "== $z"
  $DC exec -T "pg_$z" sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -At' <<'SQL'
SELECT rolname||' super='||rolsuper||' createdb='||rolcreatedb||' createrole='||rolcreaterole
  FROM pg_roles WHERE rolname IN ('craftcito_worker','craftcito_api');
SELECT DISTINCT 'conexión TCP: '||usename FROM pg_stat_activity WHERE client_addr IS NOT NULL;
SQL
done
```

Se espera:

- `super=false createdb=false createrole=false` para los dos roles;
- conexiones TCP solo de `craftcito_api` y `craftcito_worker`. La cuenta administrativa ya no se
  conecta por red.

```bash
$DC exec -T mongo sh -c 'mongosh --quiet -u "$MONGO_INITDB_ROOT_USERNAME" -p "$MONGO_INITDB_ROOT_PASSWORD" --authenticationDatabase admin --eval "printjson(db.getSiblingDB(\"admin\").getUser(\"craftcito_worker\",{showPrivileges:true}).inheritedPrivileges)"'
```

Se espera un solo recurso, `craftcito_analytics.eventos`, con las acciones `insert`, `update`,
`createIndex` y `createCollection`.

**Datos y seguridad iguales.** Si hubo pedidos reales durante el despliegue, `pedidos`, `existencias`
y `outbox` crecen legítimamente; `outbox_pendiente` debe volver a 0 en menos de un minuto.

```bash
sleep 30
for z in norte centro sur; do
  printf '%s ' "$z"
  $DC exec -T "pg_$z" sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -At -F " " -c "SELECT (SELECT count(*) FROM usuarios),(SELECT count(*) FROM pedidos),(SELECT count(*) FROM productos),(SELECT count(*) FROM inventario_sucursal),(SELECT coalesce(sum(existencias),0) FROM inventario_sucursal),(SELECT count(*) FROM eventos_outbox),(SELECT count(*) FROM eventos_outbox WHERE enviado_en IS NULL)"'
done > "$D/conteos_despues.txt"
diff "$D/conteos_antes.txt" "$D/conteos_despues.txt" && echo "DATOS IGUALES"
$DC exec -T mongo sh -c 'mongosh --quiet -u "$MONGO_INITDB_ROOT_USERNAME" -p "$MONGO_INITDB_ROOT_PASSWORD" --authenticationDatabase admin --eval "[\"craftcito_analytics\",\"craftcito_analitica\"].forEach(b=>db.getSiblingDB(b).getCollectionNames().forEach(c=>print(b+\".\"+c+\" \"+db.getSiblingDB(b).getCollection(c).countDocuments({}))))"' > "$D/mongo_despues.txt"
diff "$D/mongo_antes.txt" "$D/mongo_despues.txt" && echo "MONGO IGUAL (sin eventos nuevos)"   # solo puede crecer craftcito_analytics.eventos
sudo docker volume ls --format '{{.Name}}' | sort | diff "$D/volumenes_antes.txt" - && echo "VOLUMENES IGUALES"
systemctl is-active docker wg-quick@wg0 fail2ban auditd unattended-upgrades | paste -sd' ' | diff "$D/servicios_antes.txt" - && echo "SERVICIOS IGUALES"
sudo sha256sum /etc/ssh/sshd_config /etc/fail2ban/jail.local 2>/dev/null | diff "$D/seguridad_sha_antes.txt" - && echo "SSH/FAIL2BAN IGUALES"
sudo ufw status verbose | diff "$D/ufw_antes.txt" - && echo "UFW IGUAL"
ls /home/craftcito/respaldos/
```

Desde la laptop (Git Bash):

```bash
bash scripts/verificar_cabeceras.sh > docs/evidencias/seguridad/produccion/2026-12-02/cabeceras_despues_azure.txt
```

---

## 4. Vercel (Windows PowerShell) — cambios web del PR #37

En PowerShell se usa `npx.cmd`. Sustituye `<COMMIT>` por el mismo SHA de Azure:

```powershell
Set-Location $HOME\craftcito-vercel
```

```powershell
git status --short
```

Si hay cambios locales, guárdalos antes de seguir:

```powershell
git stash push -m "antes-despliegue"
```

```powershell
$COMMIT = "<COMMIT>"
```

```powershell
git fetch origin; git cat-file -e "$COMMIT^{commit}"; if ($LASTEXITCODE -ne 0) { Write-Error "DETENTE: el commit no existe" } else { git switch --detach $COMMIT; git rev-parse HEAD }
```

```powershell
& "C:\Program Files\Git\bin\bash.exe" -c "export MSYS_NO_PATHCONV=1; bash scripts/preparar_vercel.sh https://craftcito.duckdns.org/api"
```

```powershell
Select-String -Path mobile\craftcito_app\build\web\vercel.json -Pattern "tile.openstreetmap.org" -Quiet
```

```powershell
Test-Path mobile\craftcito_app\build\web\splash.css
```

Los dos deben dar `True`. Anota el despliegue de producción actual (para el rollback):

```powershell
npx.cmd vercel ls craftcito
```

```powershell
npx.cmd vercel deploy mobile\craftcito_app\build\web --prod
```

Después de publicar, comprueba las cabeceras; debe terminar con `Resultado: 0 fallos`:

```powershell
& "C:\Program Files\Git\bin\bash.exe" -c "bash scripts/verificar_cabeceras.sh"
```

---

## 5. Rollback

### 5.1 Azure → `4aee330` con sus ediciones manuales

El worker vuelve a usar la cuenta administrativa y los contenedores vuelven a recibir el `.env`
completo: es el estado anterior, con el hallazgo abierto. Esa versión migra al arrancar la API, así que
no usa el servicio `migraciones`. El regreso se probó en local con datos (versión `a4a5e17`, mismo backend).

```bash
cd ~/craftcito
D=~/despliegue_<fecha>
ANTERIOR=4aee330e1a83bce57fe76e1cf116ddefcb71cb33
DC="sudo docker compose -f compose.yaml -f compose.produccion.yaml --env-file .env"
git switch --detach "$ANTERIOR"                 # o: git switch feature/ampliacion-catalogo-inventario
cp "$D/compose.produccion.yaml" compose.produccion.yaml
cp "$D/nginx.conf" infra/gateway/nginx.conf
git diff --name-only                            # los 2 archivos editados a mano
if ! out=$($DC run --rm --no-deps -T gateway nginx -t 2>&1) || ! grep -q 'test is successful' <<<"$out"; then
  echo "DETENTE: nginx -t falló"; echo "$out"
else
  $DC up -d --build --no-deps api mongo_worker gateway && curl -s https://craftcito.duckdns.org/api/health; echo
fi
```

- **`.env`:** las líneas nuevas del worker pueden quedarse, porque el código anterior las ignora. Para
  quitarlas: `head -n "$(cat "$D/env_lineas_originales.txt")" .env > "$D/.env.tmp" && cat "$D/.env.tmp" > .env && rm "$D/.env.tmp"`.
  Después comprueba la suma con `sha256sum < .env | diff - "$D/env_original.sha"`.
- **Roles y usuario de MongoDB:** se pueden quedar, porque no tienen privilegios de más. No se
  eliminan en el rollback.

### 5.2 Vercel

Panel de Vercel: **Deployments** → despliegue anterior → **Promote to Production**. Desde la CLI:

```powershell
npx.cmd vercel rollback <url-del-despliegue-anterior>
```

### 5.3 Datos

Este despliegue no migra datos: crea roles, otorga permisos y repite las migraciones idempotentes que ya
estaban aplicadas. A diferencia de antes, corren con la versión anterior de la API todavía atendiendo
(bloqueos de milisegundos); si fallan, el script se detiene sin tocar los contenedores. Si los conteos difieren **sin**
pedidos reales, primero se verifica el respaldo con
`bash "$D/scripts/probar_restauracion.sh" /home/craftcito/respaldos/<fecha>`. Restaurar sobre
producción requiere aprobación explícita del equipo.

---

## 6. Evidencias a guardar

En `docs/evidencias/seguridad/produccion/2026-12-02/`, sin contraseñas ni IP completas de usuarios:

- `aplicar.log` (sin el `.env`), `conteos_antes.txt` y `conteos_despues.txt`, `mongo_antes.txt` y
  `mongo_despues.txt`;
- la salida de §3:
  - usuarios de `/proc/1/environ`;
  - roles `super=false`;
  - conexiones TCP solo de cuentas de servicio;
  - privilegios del usuario de MongoDB;
- `cabeceras_despues_azure.txt` y la verificación tras publicar en Vercel.
