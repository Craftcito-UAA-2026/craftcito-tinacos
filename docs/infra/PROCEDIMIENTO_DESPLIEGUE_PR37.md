# Procedimiento de despliegue y rollback — PR #36 + PR #37

El equipo lo ejecuta y lo valida paso a paso. Claude no desplegó nada.

## 0. Qué cambia y qué no

| Componente | Cambia | Efecto |
|---|---|---|
| `infra/gateway/nginx.conf`, `proxy_comun.conf` y `redireccion_produccion.conf` | Sí | Una sola HSTS, CORP coherente, `robots.txt` → 404 y redirección 80 → `https://craftcito.duckdns.org` |
| `compose.produccion.yaml` | Sí | `restart: unless-stopped` en los 7 servicios (igual que la edición manual del servidor) y montaje del archivo de redirección |
| `backend/.dockerignore` | Sí | La imagen de la API se reconstruye sin `.venv`, `runtime/` ni `.env` |
| Código de la API, esquema SQL y migraciones | **No** | `git diff 4aee330 HEAD -- backend/app database backend/scripts` está vacío |
| Datos (usuarios, pedidos, inventario y catálogo) | **No** | No se carga el catálogo ni se reinicia el inventario |
| Volúmenes, `.env`, certificados, UFW, Fail2ban, AIDE, auditd, WireGuard y SSH | **No** | Este procedimiento no los toca y verifica que sigan iguales |
| Web en Vercel (`vercel.json`, `index.html` y `splash.css`) | Sí | CSP con teselas del mapa, caché sin `immutable` en recursos sin hash y estilos del splash en una hoja externa |

**Interrupción esperada:**

- El gateway se recrea (unos segundos sin servicio).
- La API se reconstruye y reinicia.
- Las bases y MongoDB **no** deberían recrearse si su configuración efectiva no cambió. El paso 4.4 lo
  muestra antes de aplicar.

**Requisito:** los PR #36 y #37 deben estar aprobados por Salvador. Este procedimiento despliega la rama
`feature/auditoria-produccion-entrega-final`, que ya contiene `4aee330` (lo desplegado hoy) y el PR #36.

---

## 1. Azure — preparación (solo lectura)

Desde la laptop, con WireGuard conectado:

```bash
ssh craftcito@10.8.0.1
```

En el servidor:

```bash
cd ~/craftcito
export DC="docker compose -f compose.yaml -f compose.produccion.yaml --env-file .env"
D=~/despliegue_$(date +%Y%m%d_%H%M%S); mkdir -p "$D" && chmod 700 "$D"; echo "$D"
```

### 1.1 Estado de Git y cambios locales

```bash
git rev-parse --abbrev-ref HEAD; git rev-parse --short HEAD     # esperado: feature/ampliacion-catalogo-inventario 4aee330
git status --short --untracked-files=no                         # esperado: solo compose.produccion.yaml e infra/gateway/nginx.conf
git diff > "$D/cambios_servidor.diff"
cp -p compose.produccion.yaml infra/gateway/nginx.conf "$D/"
git rev-parse HEAD > "$D/commit_anterior.txt"
```

**Detente** si `git status` muestra otros archivos modificados. Hay que revisarlos antes de seguir.

### 1.2 Fotografía del estado (para comparar al final)

```bash
$DC ps --format 'table {{.Service}}\t{{.Status}}' | tee "$D/ps_antes.txt"
docker volume ls --format '{{.Name}}' | sort | tee "$D/volumenes_antes.txt"
sha256sum .env | tee "$D/env_sha_antes.txt"          # solo la suma; el .env no se copia ni se muestra
for z in norte centro sur; do
  printf '%s ' "$z"
  $DC exec -T "pg_$z" sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -At -F " " -c "SELECT (SELECT count(*) FROM usuarios),(SELECT count(*) FROM pedidos),(SELECT count(*) FROM productos),(SELECT count(*) FROM inventario_sucursal),(SELECT coalesce(sum(existencias),0) FROM inventario_sucursal)"'
done | tee "$D/conteos_antes.txt"     # columnas: usuarios pedidos productos inventario existencias_totales
sudo ufw status verbose > "$D/ufw_antes.txt"
systemctl is-active docker wg-quick@wg0 fail2ban auditd unattended-upgrades | paste -sd' ' | tee "$D/servicios_antes.txt"
sudo sha256sum /etc/ssh/sshd_config /etc/fail2ban/jail.local 2>/dev/null | tee "$D/seguridad_sha_antes.txt"
curl -s https://craftcito.duckdns.org/api/health; echo
```

`/api/health` debe responder `"ready":true`. Si `jail.local` tiene otro nombre en el servidor, ajusta la
ruta; solo se usa para comparar.

### 1.3 Respaldo previo

El script aún no está en el servidor: se toma de la rama sin cambiarla.

```bash
git fetch origin
git show origin/feature/auditoria-produccion-entrega-final:scripts/respaldo_produccion.sh > "$D/respaldo_produccion.sh"
CRAFTCITO_DIR=~/craftcito RETENCION_DIAS=36500 bash "$D/respaldo_produccion.sh" | tee "$D/respaldo.log"
```

`RETENCION_DIAS=36500` desactiva el borrado automático en esta corrida. Con el valor por omisión (7
días), la carpeta `2026-12-01_203100` también entraría en la retención a partir del 8 de diciembre.

Al final debe decir:

- `norte|centro|sur.dump legible`;
- `mongo.archive.gz legible (dry-run)`;
- `Respaldo listo en /home/craftcito/respaldos/<fecha>`.

Anota esa carpeta. Es la del rollback de datos (§5.3).

### 1.4 Comparar los cambios manuales con el repositorio

```bash
git diff HEAD origin/feature/auditoria-produccion-entrega-final -- compose.produccion.yaml infra/gateway/ | less
cat "$D/cambios_servidor.diff"
```

Comprueba que el repositorio hace lo mismo que la edición manual:

- la redirección va a `https://craftcito.duckdns.org$request_uri`;
- los 7 servicios tienen `restart: unless-stopped`.

Si el servidor tiene **algo más** (otra línea en nginx, otro servicio), detente y avísame: hay que
integrarlo antes.

---

## 2. Azure — aplicar

### 2.1 Quitar solo las dos ediciones manuales (ya respaldadas en `$D`)

```bash
git restore compose.produccion.yaml infra/gateway/nginx.conf
git status --short --untracked-files=no          # debe quedar vacío
```

### 2.2 Cambiar a la rama del PR

```bash
git switch -c feature/auditoria-produccion-entrega-final --track origin/feature/auditoria-produccion-entrega-final
git log --oneline -1                              # debe coincidir con el último commit del PR #37
```

### 2.3 Validar antes de recrear

```bash
$DC config | grep -c 'restart: unless-stopped'                  # esperado: 7
$DC config --format json | python3 -c "import json,sys;d=json.load(sys.stdin);print({n:[p.get('published') for p in s.get('ports',[])] for n,s in d['services'].items() if s.get('ports')})"
# esperado: {'gateway': ['80', '443']}
$DC run --rm --no-deps -T gateway nginx -t                      # esperado: test is successful
```

`run` no publica puertos (sin `--service-ports`), así que no choca con el gateway que está corriendo.

### 2.4 Ver qué se va a recrear

```bash
$DC up -d --build --dry-run 2>&1 | grep -Ei 'recreate|create|start' || true
```

Lo esperado es que se recreen `api` (imagen nueva) y `gateway` (montaje nuevo), y quizá `mongo_worker`
porque comparte la imagen. Si aparecen `pg_*` o `mongo`, no pierden datos: sus volúmenes con nombre se
conservan. Aun así, si prefieres no reiniciarlos, aplica solo esos tres servicios:

```bash
$DC up -d --build --no-deps api mongo_worker gateway
```

Si `--dry-run` no está disponible en esta versión de Compose, usa directamente el comando de arriba.

### 2.5 Aplicar

```bash
$DC up -d --build --no-deps api mongo_worker gateway
sleep 15; $DC ps --format 'table {{.Service}}\t{{.Status}}'
```

---

## 3. Azure — validación (todo debe coincidir)

```bash
curl -s https://craftcito.duckdns.org/api/health; echo                         # "ready":true
curl -sI https://craftcito.duckdns.org/api/health | grep -ci '^strict-transport-security'   # 1
curl -s -o /dev/null -w '%{http_code}\n' https://craftcito.duckdns.org/robots.txt           # 404
curl -s -o /dev/null -w '%{redirect_url}\n' http://craftcito.duckdns.org/api/health          # https://craftcito.duckdns.org/api/health
$DC config | grep -c 'restart: unless-stopped'                                               # 7
for z in norte centro sur; do
  printf '%s ' "$z"
  $DC exec -T "pg_$z" sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -At -F " " -c "SELECT (SELECT count(*) FROM usuarios),(SELECT count(*) FROM pedidos),(SELECT count(*) FROM productos),(SELECT count(*) FROM inventario_sucursal),(SELECT coalesce(sum(existencias),0) FROM inventario_sucursal)"'
done > "$D/conteos_despues.txt"
diff "$D/conteos_antes.txt" "$D/conteos_despues.txt" && echo "DATOS IGUALES"
docker volume ls --format '{{.Name}}' | sort | diff "$D/volumenes_antes.txt" - && echo "VOLUMENES IGUALES"
sha256sum .env | diff "$D/env_sha_antes.txt" - && echo "ENV IGUAL"
systemctl is-active docker wg-quick@wg0 fail2ban auditd unattended-upgrades | paste -sd' ' | diff "$D/servicios_antes.txt" - && echo "SERVICIOS IGUALES"
sudo sha256sum /etc/ssh/sshd_config /etc/fail2ban/jail.local 2>/dev/null | diff "$D/seguridad_sha_antes.txt" - && echo "SSH/FAIL2BAN IGUALES"
sudo ufw status verbose | diff "$D/ufw_antes.txt" - && echo "UFW IGUAL"
```

Nota: si alguien hace un pedido real entre el paso 1.2 y este, `pedidos` y `existencias` cambian
legítimamente. Compara contra la hora del pedido.

Desde la laptop (Git Bash), con verificación completa de API y gateway:

```bash
bash scripts/verificar_cabeceras.sh > docs/evidencias/seguridad/produccion/2026-12-02/cabeceras_despues_azure.txt
```

Las secciones 1 a 4 deben quedar sin `FALLA`. La sección 5 (Vercel) se corrige con §4.

### 3.1 Hooks de Certbot (solo comparar; instalar solo si difieren y lo aprueban)

```bash
sudo bash infra/certbot/instalar_hooks.sh --comparar
```

Si dice «igual al repositorio» o las diferencias son solo comentarios, **no instales nada**. El
procedimiento actual ya pasó el `--dry-run`.

---

## 4. Vercel (Windows PowerShell)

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

```powershell
git fetch origin; git switch -c feature/auditoria-produccion-entrega-final --track origin/feature/auditoria-produccion-entrega-final
```

Si la rama ya existía en esa copia:

```powershell
git switch feature/auditoria-produccion-entrega-final; git pull --ff-only
```

Compilar y generar `vercel.json`:

```powershell
& "C:\Program Files\Git\bin\bash.exe" -c "export MSYS_NO_PATHCONV=1; bash scripts/preparar_vercel.sh https://craftcito.duckdns.org/api"
```

Comprobar antes de publicar:

```powershell
Select-String -Path mobile\craftcito_app\build\web\vercel.json -Pattern "tile.openstreetmap.org" -Quiet
```

```powershell
Test-Path mobile\craftcito_app\build\web\splash.css
```

Ambos deben dar `True`. Publicar:

```powershell
npx vercel deploy mobile\craftcito_app\build\web --prod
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

### 5.1 Azure: código y configuración (los datos no cambian en este despliegue)

```bash
cd ~/craftcito
export DC="docker compose -f compose.yaml -f compose.produccion.yaml --env-file .env"
D=~/despliegue_<fecha>                        # la carpeta creada en §1
git switch feature/ampliacion-catalogo-inventario
git log --oneline -1                          # 4aee330
git apply "$D/cambios_servidor.diff"          # restaura la redirección a 443 y los 7 restart
git status --short --untracked-files=no       # deben verse otra vez los 2 archivos modificados
$DC run --rm --no-deps -T gateway nginx -t
$DC up -d --build --no-deps api mongo_worker gateway
curl -s https://craftcito.duckdns.org/api/health; echo
```

Si `git apply` falla, copia los archivos guardados con
`cp "$D/compose.produccion.yaml" . && cp "$D/nginx.conf" infra/gateway/`.

### 5.2 Vercel

En el panel de Vercel: **Deployments** → el despliegue anterior → **⋯** → **Promote to Production**.
También desde la CLI, con la URL del despliegue anterior:

```powershell
npx vercel rollback <url-del-despliegue-anterior>
```

### 5.3 Datos (no debería hacer falta: este despliegue no migra)

Solo si §3 muestra conteos distintos **sin** que haya habido pedidos reales. Primero se verifica el
respaldo en un contenedor desechable:

```bash
git show origin/feature/auditoria-produccion-entrega-final:scripts/probar_restauracion.sh > "$D/probar_restauracion.sh"
bash "$D/probar_restauracion.sh" /home/craftcito/respaldos/<carpeta del paso 1.3>
```

Restaurar sobre producción es destructivo: requiere aprobación explícita del equipo y se hace zona por
zona, con la API detenida.

---

## 6. Evidencias a guardar de este despliegue

En `docs/evidencias/seguridad/produccion/2026-12-02/` (sin IP completas de usuarios ni valores del `.env`):

- `conteos_antes.txt` y `conteos_despues.txt`;
- el resultado de las comparaciones de §3 (`DATOS IGUALES`, `VOLUMENES IGUALES`…);
- `cabeceras_despues_azure.txt` y la salida de `verificar_cabeceras.sh` tras publicar en Vercel;
- un ZAP *baseline* nuevo contra la API y la web (`docs/security/AUDITORIA_PRODUCCION_2026-12-01.md` §6);
- `mapa_web_vercel.png`.
