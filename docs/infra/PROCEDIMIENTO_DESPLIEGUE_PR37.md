# Procedimiento de despliegue y rollback — PR #36 + PR #37

> **Reemplazado por [`PROCEDIMIENTO_DESPLIEGUE.md`](PROCEDIMIENTO_DESPLIEGUE.md).** Este documento suponía que
> `4aee330` era ancestro del commit nuevo; tras las fusiones el historial de `main` diverge. No lo uses.

El equipo lo ejecuta y lo valida paso a paso. Claude no desplegó nada.

## 0. Qué cambia y qué no

| Componente | Cambia | Efecto |
|---|---|---|
| `infra/gateway/nginx.conf`, `proxy_comun.conf` y `redireccion_produccion.conf` | Sí | Una sola HSTS, CORP coherente, `robots.txt` → 404 y redirección 80 → `https://craftcito.duckdns.org` |
| `compose.produccion.yaml` | Sí | `restart: unless-stopped` en los 7 servicios (igual que la edición manual del servidor) y montaje del archivo de redirección |
| `backend/.dockerignore` | Sí | La imagen de la API se reconstruye sin `.venv`, `runtime/` ni `.env` |
| Código de la API, esquema SQL y migraciones | **No** | `git diff 4aee330 <COMMIT> -- backend/app database backend/scripts` vacío |
| Usuarios, pedidos, inventario y catálogo | **No** | No se carga el catálogo ni se reinicia el inventario |
| Volúmenes, `.env`, certificados, UFW, Fail2ban, AIDE, auditd, WireGuard y SSH | **No** | El procedimiento los fotografía antes y los compara después |
| Web en Vercel (`vercel.json`, `index.html` y `splash.css`) | Sí | CSP con teselas del mapa, caché sin `immutable` en recursos sin hash y estilos del splash en una hoja externa |

Solo se recrean `api`, `mongo_worker` y `gateway` (`--no-deps`). Las bases y MongoDB **no** se recrean.

### Reglas de este despliegue

- **Commit fijo.** Se despliega un SHA completo de 40 caracteres, nunca una rama. Es el *head* del PR #37
  que aprobó Salvador. En §1 se comprueba que el SHA de `origin` coincide.
- **Docker con `sudo`, Git sin `sudo`.** El usuario `craftcito` no está en el grupo docker y no se agrega.
  Los scripts usan `sudo docker` (`scripts/lib_docker.sh`) y piden la contraseña una vez. Git, los
  respaldos y los archivos de trabajo quedan a nombre de `craftcito`.
- **Retención desactivada.** Ningún paso borra respaldos: la retención solo actúa si se define
  `RETENCION_DIAS` y aquí se deja vacía de forma explícita.
- **Nunca** se ejecuta `docker compose down`, `docker volume rm`, ni se edita o reemplaza el `.env`.

---

## 1. Azure — preparación (solo lectura)

Desde la laptop, con WireGuard conectado:

```bash
ssh craftcito@10.8.0.1
```

En el servidor. Sustituye `<COMMIT>` por el SHA completo del *head* aprobado del PR #37:

```bash
cd ~/craftcito
COMMIT=<COMMIT>                              # 40 caracteres, el head aprobado del PR #37
ANTERIOR=4aee330e1a83bce57fe76e1cf116ddefcb71cb33
export RETENCION_DIAS=""                     # retención desactivada en todo el despliegue
sudo -v                                      # pide la contraseña una vez (solo para Docker)
DC="sudo docker compose -f compose.yaml -f compose.produccion.yaml --env-file .env"
D=~/despliegue_$(date +%Y%m%d_%H%M%S); mkdir -p "$D" && chmod 700 "$D"; echo "$D"
```

### 1.1 Comprobar el commit a desplegar

```bash
git fetch origin
[[ "$COMMIT" =~ ^[0-9a-f]{40}$ ]] && echo "SHA con formato correcto" || echo "DETENTE: SHA inválido"
[ "$(git rev-parse origin/feature/auditoria-produccion-entrega-final)" = "$COMMIT" ] \
  && echo "COMMIT = head de la rama del PR" || echo "DETENTE: la rama cambió después de la aprobación"
git merge-base --is-ancestor "$ANTERIOR" "$COMMIT" && echo "El commit contiene lo desplegado hoy (4aee330)"
git diff --quiet "$ANTERIOR" "$COMMIT" -- backend/app database backend/scripts && echo "Sin cambios de API, esquema ni migraciones"
git rev-parse HEAD                           # esperado: 4aee330e1a83...
```

### 1.2 Validar los cambios locales del servidor antes de reemplazarlos

```bash
git status --short --untracked-files=no | tee "$D/git_status_antes.txt"
git diff > "$D/cambios_servidor.diff"
cp -p compose.produccion.yaml infra/gateway/nginx.conf "$D/"
```

Comprobaciones automáticas. **Las cuatro** deben decir OK:

```bash
[ "$(git diff --name-only | sort | paste -sd' ')" = "compose.produccion.yaml infra/gateway/nginx.conf" ] \
  && echo "OK solo hay 2 archivos editados a mano" || echo "DETENTE: hay otros archivos modificados"
[ "$(grep -c 'restart: unless-stopped' compose.produccion.yaml)" = 7 ] \
  && echo "OK la edición manual tiene los 7 restart" || echo "DETENTE: revisar restart"
grep -E '^\s*return 301' infra/gateway/nginx.conf | grep -q '8443' \
  && echo "DETENTE: la redirección del servidor sigue con :8443" || echo "OK la redirección del servidor no usa :8443"
otras=$(git diff -U0 | grep -E '^[+-][^+-]' | grep -vE 'restart: unless-stopped|return 301|^[+-][[:space:]]*(#.*)?$' || true)
[ -z "$otras" ] && echo "OK no hay otras líneas cambiadas" || { echo "DETENTE: líneas adicionales:"; echo "$otras"; }
```

Si alguna dice **DETENTE**, no sigas y avísame: hay que integrar ese cambio al repositorio primero.
Revisa también a ojo la diferencia contra lo que se va a desplegar:

```bash
git diff HEAD "$COMMIT" -- compose.produccion.yaml infra/gateway/ | less
```

### 1.3 Fotografía del estado (para comparar al final)

```bash
$DC ps --format 'table {{.Service}}\t{{.Status}}' | tee "$D/ps_antes.txt"
sudo docker volume ls --format '{{.Name}}' | sort | tee "$D/volumenes_antes.txt"
sha256sum .env | tee "$D/env_sha_antes.txt"          # solo la suma; el .env no se copia ni se muestra
for z in norte centro sur; do
  printf '%s ' "$z"
  $DC exec -T "pg_$z" sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -At -F " " -c "SELECT (SELECT count(*) FROM usuarios),(SELECT count(*) FROM pedidos),(SELECT count(*) FROM productos),(SELECT count(*) FROM inventario_sucursal),(SELECT coalesce(sum(existencias),0) FROM inventario_sucursal)"'
done | tee "$D/conteos_antes.txt"     # usuarios pedidos productos inventario existencias_totales
sudo ufw status verbose > "$D/ufw_antes.txt"
systemctl is-active docker wg-quick@wg0 fail2ban auditd unattended-upgrades | paste -sd' ' | tee "$D/servicios_antes.txt"
sudo sha256sum /etc/ssh/sshd_config /etc/fail2ban/jail.local 2>/dev/null | tee "$D/seguridad_sha_antes.txt"
curl -s https://craftcito.duckdns.org/api/health; echo
```

`/api/health` debe responder `"ready":true`. Si `jail.local` tiene otro nombre, ajusta la ruta (solo
sirve para comparar).

### 1.4 Tomar los scripts del commit fijo (sin cambiar todavía el código)

```bash
mkdir -p "$D/scripts"
for s in lib_docker.sh respaldo_produccion.sh probar_restauracion.sh actualizar_produccion.sh; do
  git show "$COMMIT:scripts/$s" > "$D/scripts/$s"
done
ls -l "$D/scripts"
```

### 1.5 Respaldo validado

```bash
CRAFTCITO_DIR=~/craftcito RETENCION_DIAS="" bash "$D/scripts/respaldo_produccion.sh" | tee "$D/respaldo.log"
echo "código de salida: ${PIPESTATUS[0]}"     # debe ser 0
```

Debe terminar con `Retención desactivada: no se borró ningún respaldo` y `Respaldo listo y validado en
/home/craftcito/respaldos/<fecha>`. Si sale distinto de 0, el respaldo queda como `<fecha>.INVALIDO` y
**no se sigue**. Anota la carpeta:

```bash
R=/home/craftcito/respaldos/<fecha>
```

Opcional (recomendado, unos minutos): restaurarlo en contenedores aislados, sin red:

```bash
bash "$D/scripts/probar_restauracion.sh" "$R"   # debe terminar en RESTAURACIÓN VERIFICADA (salida 0)
```

---

## 2. Azure — aplicar

### 2.1 Quitar solo las dos ediciones manuales (ya validadas y respaldadas en `$D`)

```bash
git restore compose.produccion.yaml infra/gateway/nginx.conf
git status --short --untracked-files=no      # debe quedar vacío
```

### 2.2 Aplicar con el script (commit fijo, Docker con sudo, Git sin sudo)

```bash
CRAFTCITO_DIR=~/craftcito RETENCION_DIAS="" bash "$D/scripts/actualizar_produccion.sh" --aplicar "$COMMIT" | tee "$D/aplicar.log"
echo "código de salida: ${PIPESTATUS[0]}"     # debe ser 0
```

El script:

1. se niega si hay cambios locales;
2. hace otro respaldo validado (retención desactivada);
3. ejecuta `git switch --detach $COMMIT`;
4. comprueba las 7 políticas `restart`, que solo el gateway publica puertos y `nginx -t` (si algo falla,
   regresa al commit anterior **sin tocar los contenedores**);
5. ejecuta `up -d --build --no-deps api mongo_worker gateway`;
6. comprueba `/api/health` (`ready: true`) y que haya una sola HSTS.

```bash
git rev-parse HEAD                            # debe ser $COMMIT (HEAD desacoplado: es lo esperado)
```

---

## 3. Azure — validación (todo debe coincidir)

```bash
curl -s https://craftcito.duckdns.org/api/health; echo                                       # "ready":true
curl -sI https://craftcito.duckdns.org/api/health | grep -ci '^strict-transport-security'   # 1
curl -s -o /dev/null -w '%{http_code}\n' https://craftcito.duckdns.org/robots.txt           # 404
curl -s -o /dev/null -w '%{redirect_url}\n' http://craftcito.duckdns.org/api/health          # https://craftcito.duckdns.org/api/health
$DC config | grep -c 'restart: unless-stopped'                                               # 7
for z in norte centro sur; do
  printf '%s ' "$z"
  $DC exec -T "pg_$z" sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -At -F " " -c "SELECT (SELECT count(*) FROM usuarios),(SELECT count(*) FROM pedidos),(SELECT count(*) FROM productos),(SELECT count(*) FROM inventario_sucursal),(SELECT coalesce(sum(existencias),0) FROM inventario_sucursal)"'
done > "$D/conteos_despues.txt"
diff "$D/conteos_antes.txt" "$D/conteos_despues.txt" && echo "DATOS IGUALES"
sudo docker volume ls --format '{{.Name}}' | sort | diff "$D/volumenes_antes.txt" - && echo "VOLUMENES IGUALES"
sha256sum .env | diff "$D/env_sha_antes.txt" - && echo "ENV IGUAL"
systemctl is-active docker wg-quick@wg0 fail2ban auditd unattended-upgrades | paste -sd' ' | diff "$D/servicios_antes.txt" - && echo "SERVICIOS IGUALES"
sudo sha256sum /etc/ssh/sshd_config /etc/fail2ban/jail.local 2>/dev/null | diff "$D/seguridad_sha_antes.txt" - && echo "SSH/FAIL2BAN IGUALES"
sudo ufw status verbose | diff "$D/ufw_antes.txt" - && echo "UFW IGUAL"
ls /home/craftcito/respaldos/            # 2026-12-01_203100 y los respaldos nuevos siguen ahí
```

Si alguien hace un pedido real entre §1.3 y este paso, `pedidos` y `existencias` cambian
legítimamente.

Desde la laptop (Git Bash):

```bash
bash scripts/verificar_cabeceras.sh > docs/evidencias/seguridad/produccion/2026-12-02/cabeceras_despues_azure.txt
```

Las secciones 1 a 4 deben quedar sin `FALLA`. La sección 5 (Vercel) se corrige en §4.

### 3.1 Hooks de Certbot (solo comparar)

```bash
sudo bash infra/certbot/instalar_hooks.sh --comparar
```

Si dice «igual al repositorio» o solo difieren comentarios, **no instales nada**. El procedimiento
actual ya pasó el `--dry-run`.

---

## 4. Vercel (Windows PowerShell)

En PowerShell se usa `npx.cmd`: `npx` a secas puede resolverse a `npx.ps1`, que la política de
ejecución de scripts suele bloquear.

```powershell
Set-Location $HOME\craftcito-vercel
```

```powershell
git status --short
```

Si hay cambios locales, guárdalos antes de seguir:

```powershell
git stash push -m "antes-pr37"
```

Sustituye `<COMMIT>` por el mismo SHA completo que se desplegó en Azure:

```powershell
$COMMIT = "<COMMIT>"
```

```powershell
git fetch origin; if ((git rev-parse origin/feature/auditoria-produccion-entrega-final) -ne $COMMIT) { Write-Error "DETENTE: la rama no coincide con el commit aprobado" } else { git switch --detach $COMMIT; git rev-parse HEAD }
```

Compilar y generar `vercel.json`:

```powershell
& "C:\Program Files\Git\bin\bash.exe" -c "export MSYS_NO_PATHCONV=1; bash scripts/preparar_vercel.sh https://craftcito.duckdns.org/api"
```

Comprobar antes de publicar (ambos deben dar `True`):

```powershell
Select-String -Path mobile\craftcito_app\build\web\vercel.json -Pattern "tile.openstreetmap.org" -Quiet
```

```powershell
Test-Path mobile\craftcito_app\build\web\splash.css
```

Antes de publicar, anota la URL del despliegue que hoy está en producción (para el rollback). Es el más
reciente con entorno *Production* en esta lista o en el panel de Vercel:

```powershell
npx.cmd vercel ls craftcito
```

Publicar:

```powershell
npx.cmd vercel deploy mobile\craftcito_app\build\web --prod
```

Si pregunta por el proyecto, elige el existente (`craftcito`); no crees uno nuevo. Validar:

```powershell
curl.exe -sI https://craftcito.vercel.app/ | Select-String "content-security-policy|cache-control"
```

```powershell
curl.exe -sI https://craftcito.vercel.app/assets/AssetManifest.bin.json | Select-String "cache-control"
```

Se espera `tile.openstreetmap.org` en la CSP y `no-cache` en `AssetManifest.bin.json`. Después:

```powershell
& "C:\Program Files\Git\bin\bash.exe" -c "bash scripts/verificar_cabeceras.sh"
```

Debe terminar con `Resultado: 0 fallos`. Prueba funcional manual:

1. La portada carga.
2. La búsqueda funciona.
3. Cambiar de zona funciona.
4. La ficha técnica abre.
5. Iniciar sesión con la cuenta de prueba funciona.
6. El seguimiento de un pedido **muestra el mapa con teselas** (captura `mapa_web_vercel.png`).
7. El modo oscuro funciona.
8. El simulador de repartidores funciona.

---

## 5. Rollback

### 5.1 Azure: volver a 4aee330 con las ediciones manuales (los datos no cambian en este despliegue)

```bash
cd ~/craftcito
D=~/despliegue_<fecha>                        # la carpeta creada en §1
ANTERIOR=4aee330e1a83bce57fe76e1cf116ddefcb71cb33
DC="sudo docker compose -f compose.yaml -f compose.produccion.yaml --env-file .env"
git switch --detach "$ANTERIOR"
cp "$D/compose.produccion.yaml" compose.produccion.yaml
cp "$D/nginx.conf" infra/gateway/nginx.conf
git diff --stat                               # deben verse otra vez los 2 archivos editados a mano
$DC run --rm --no-deps -T gateway nginx -t
$DC up -d --build --no-deps api mongo_worker gateway
curl -s https://craftcito.duckdns.org/api/health; echo
```

Para regresar a la rama original en vez de dejar el HEAD desacoplado:
`git switch feature/ampliacion-catalogo-inventario`. Está en el mismo commit; hazlo antes de copiar los
dos archivos.

### 5.2 Vercel

En el panel de Vercel: **Deployments** → el despliegue anterior → **⋯** → **Promote to Production**.
También desde PowerShell, con la URL anotada en §4:

```powershell
npx.cmd vercel rollback <url-del-despliegue-anterior>
```

### 5.3 Datos (no debería hacer falta: este despliegue no migra)

Solo si §3 muestra conteos distintos **sin** que haya habido pedidos reales. Primero se verifica el
respaldo en contenedores aislados:

```bash
bash "$D/scripts/probar_restauracion.sh" /home/craftcito/respaldos/<carpeta de §1.5>
```

Restaurar sobre producción es destructivo: requiere aprobación explícita del equipo y se hace zona por
zona, con la API detenida.

---

## 6. Evidencias a guardar de este despliegue

En `docs/evidencias/seguridad/produccion/2026-12-02/` (sin IP completas de usuarios ni valores del `.env`):

- `conteos_antes.txt` y `conteos_despues.txt`;
- el resultado de las comparaciones de §3 (`DATOS IGUALES`, `VOLUMENES IGUALES`…);
- `respaldo.log` y, si se ejecutó, la salida de `probar_restauracion.sh`;
- `cabeceras_despues_azure.txt` y la salida de `verificar_cabeceras.sh` tras publicar en Vercel;
- un ZAP *baseline* nuevo contra la API y la web (`docs/security/AUDITORIA_PRODUCCION_2026-12-01.md` §6);
- `mapa_web_vercel.png`.
