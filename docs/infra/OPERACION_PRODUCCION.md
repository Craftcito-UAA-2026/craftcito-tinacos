# Operación de producción: arquitectura, recuperación, certificado, respaldos y actualización

Complementa `docs/DESPLIEGUE.md` (instalación inicial) y `docs/CATALOGO_INVENTARIO.md` (catálogo).
Lo marcado ✅ **se comprobó en producción** el 2026-12-01 y lo reportó el equipo; lo marcado 🧪 se
comprobó en laboratorio o local; lo marcado ⏳ está preparado pero falta ejecutarlo.

## 1. Arquitectura actual

```
Internet ──HTTPS──► Vercel  craftcito.vercel.app        (Flutter web estático, CSP/HSTS en vercel.json)
   │
   └──80/443──► Azure vm-craftcito (rg-craftcito, North Central US, Ubuntu 24.04, B2as_v2 2 vCPU/8 GiB, 64 GiB SSD)
                 NSG + UFW: solo 80/tcp, 443/tcp y 51820/udp (WireGuard)
                 └─ Docker Compose "craftcito" (~/craftcito)
                      gateway (nginx, Let's Encrypt) ─► api (FastAPI, cuenta de servicio sin DDL)
                      pg_norte · pg_centro · pg_sur (PostgreSQL 16, sin puertos publicados)
                      mongo + mongo_worker (outbox → analítica)
                 Administración: WireGuard 10.8.0.1 → SSH con llave Ed25519 (22/tcp filtrado en internet)
                 Monitoreo/endurecimiento: Fail2ban (maxretry=4, findtime=600, bantime=3600), AIDE, auditd, unattended-upgrades, bitácoras JSON del gateway
                 Laboratorio aparte: proyecto "craftcito-replica-remota" (pg_primario en 127.0.0.1:56432)
```

| Dato | Valor |
|---|---|
| Commit desplegado | `main` @ `3791bd4` (2026-12-06; antes `4aee330`) |
| Proyecto en Azure | `/home/craftcito/craftcito` |
| Copia para compilar la web (Windows) | `$HOME\craftcito-vercel` |
| Datos verificados | 1,000 productos × 3 zonas, 10 categorías; pedidos 602/753/349 y usuarios 0/7/0 conservados (2026-12-06) |
| Comando de Compose | `sudo docker compose -f compose.yaml -f compose.produccion.yaml -f compose.tls-postgres.yaml -f compose.tls-postgres-estricto.yaml --env-file .env` (TLS interno activo) |
| Postfix | Solo loopback (`inet_interfaces = loopback-only`) desde el 2026-12-06 |

## 2. Recuperación automática ✅

- Antes solo el gateway tenía política de reinicio. Ahora los **siete** servicios usan
  `restart: unless-stopped` en `compose.produccion.yaml`. Es la versión reproducible del cambio hecho a
  mano en Azure, sin claves YAML duplicadas.
- Docker y WireGuard arrancan con systemd (`systemctl is-enabled docker wg-quick@wg0`).
- **Prueba real (equipo):** reinicio de la VM.
  - Volvieron WireGuard y el SSH por la VPN.
  - Los 7 contenedores arrancaron solos.
  - Las 3 bases quedaron *healthy* y `/api/health` respondió `ready: true`.
  - Los datos se conservaron.
- **Comprobación sin servidor 🧪** (también en la CI): la configuración efectiva tiene 7 políticas y
  solo el gateway publica puertos.

```bash
docker compose -f compose.yaml -f compose.produccion.yaml -f compose.tls-postgres.yaml -f compose.tls-postgres-estricto.yaml --env-file .env config | grep -c "restart: unless-stopped"   # 7
```

`unless-stopped` no reinicia un servicio detenido a mano con `docker compose stop`. Hay que tenerlo en
cuenta durante el mantenimiento.

## 3. Certificado HTTPS (Let's Encrypt) ✅ simulado

| Dato | Valor |
|---|---|
| Dominio | `craftcito.duckdns.org` |
| Vencimiento actual | 2027-03-01 |
| Método | `certbot certonly --standalone` |
| Renovación | `certbot.timer` (dos veces al día; renueva cuando faltan menos de 30 días) |
| Hooks | `pre/craftcito-stop.sh` detiene **solo** el gateway (libera el puerto 80); `post/craftcito-start.sh` lo recrea para que lea el certificado nuevo. Ambos con permisos 700 |
| Prueba | `sudo certbot renew --cert-name craftcito.duckdns.org --dry-run` → «all simulated renewals succeeded»; después, 7 contenedores arriba y `ready: true` |

Versión reproducible de los hooks: `infra/certbot/`. **Antes de instalar, compararla** con la del servidor:

```bash
sudo bash infra/certbot/instalar_hooks.sh --comparar     # solo muestra diferencias
sudo bash infra/certbot/instalar_hooks.sh --instalar     # respalda los actuales y copia (700 root)
sudo certbot renew --cert-name craftcito.duckdns.org --dry-run
```

La **renovación real aún no ocurre** (será hacia el 30 de enero de 2027). Los hooks de directorio solo
corren cuando Certbot intenta renovar de verdad, no en cada revisión del temporizador.

**Evaluación de webroot (no aplicada):**

| | standalone + hooks (actual) | webroot |
|---|---|---|
| Interrupción | El gateway se detiene ~10–30 s en cada renovación (cada ~60 días) | Ninguna |
| Cambios | Ninguno | `location /.well-known/acme-challenge/` en el server 80 de nginx, montar `/var/www/certbot` en el gateway, cambiar `authenticator = webroot` en `/etc/letsencrypt/renewal/craftcito.duckdns.org.conf` y un hook `deploy` con `nginx -s reload` |
| Riesgo | Bajo y probado | Mal configurado, la renovación falla en silencio hasta que falte poco para el vencimiento |

Recomendación: mantener standalone hasta después de la entrega. Migrar a webroot solo con autorización y
probándolo con `--dry-run`.

## 4. Respaldos y recuperación

### 4.1 Lo que se hizo en producción ✅

- **Ubicación:** `/home/craftcito/respaldos/2026-12-01_203100/`, con `norte.dump`, `centro.dump` y
  `sur.dump` (`pg_dump -Fc`), más la configuración de nginx, las evidencias y el commit anterior.
- Los tres `.dump` se leyeron con `pg_restore` **sin restaurarlos sobre producción**.

**Alcance honesto:** es un **respaldo lógico de PostgreSQL con comprobación de legibilidad**. No es una
prueba integral de restauración ni un respaldo de MongoDB, de los volúmenes, del `.env`, de los
certificados o de la VM.

**MongoDB ✅ (prueba del equipo, 2026-12-01):** `mongodump` comprimido con verificación SHA-256 y
restauración **aislada** con `mongorestore`: 10 documentos recuperados, 0 errores e índices
restaurados. La salida aún no está en el repositorio.

### 4.2 Estrategia reproducible

| Pieza | Script | Qué hace | Estado |
|---|---|---|---|
| Respaldo | `scripts/respaldo_produccion.sh` | `pg_dump -Fc` de las 3 zonas, `mongodump --archive --gzip`, config no secreta y commit, conteos de PostgreSQL y de MongoDB (documentos e índices), `SHA256SUMS`, `pg_restore --list` y `mongorestore --dryRun`. **Sale con error y marca la carpeta `.INVALIDO`** si falla cualquier validación. Docker con `sudo` si hace falta; Git y archivos sin `sudo`. Carpeta 700, archivos 600 | 🧪 local con datos reales y pruebas de éxito/fallo (`tests/infra/test_scripts_operacion.sh`) |
| Restauración | `scripts/probar_restauracion.sh <carpeta>` | **Rechaza** el respaldo si la comprobación SHA-256 falla (si no hay manifiesto, solo avisa). Restaura las 3 zonas en PostgreSQL 16 y MongoDB en `mongo:7`, ambos **desechables y sin red**, y **sale con error** si algún conteo (tablas, documentos o índices) difiere del respaldo | 🧪 local: 3/3 zonas y 56 documentos / 4 índices OK; casos de fallo probados |
| Retención | `RETENCION_DIAS` (**desactivada por omisión**) | Solo si se define un entero > 0, solo después de un respaldo válido y solo carpetas con nombre de fecha dentro del destino | 🧪 |
| Copia fuera de la VM | `scp -r` por WireGuard a una carpeta cifrada (BitLocker) en la laptop | Protege ante la pérdida de la VM | ⏳ |
| Programación | `cron` diario, p. ej. `30 3 * * * bash ~/craftcito/scripts/respaldo_produccion.sh >> ~/respaldos/cron.log 2>&1` | | ⏳ requiere autorización |

**Protección de archivos sensibles.** Los respaldos contienen datos personales de usuarios y pedidos:

- nunca se suben a GitHub (`backups/` y `*.dump` están fuera del repositorio);
- no se comparten por chat;
- el `.env` **no** se respalda junto con los datos: se guarda aparte, en el gestor de contraseñas del
  equipo.

Opcional: firmarlos con `scripts/backup.sh` (Ed25519, ya existente) o cifrarlos con
`age`/`gpg` antes de copiarlos.

### 4.3 Prueba integral

**Hecha por el equipo en Azure ✅ (2026-12-01):** Norte, Centro y Sur restaurados en un contenedor
aislado y los dos pedidos existentes recuperados de los respaldos. Falta agregar la salida al
repositorio. Para repetirla de forma reproducible:

En la VM y fuera de horario (o en la laptop, tras copiar el respaldo):

```bash
bash scripts/respaldo_produccion.sh
bash scripts/probar_restauracion.sh /home/craftcito/respaldos/<carpeta nueva>
```

Guardar la salida como evidencia de Ingeniería de Datos IV.a.6.

## 5. Actualizar producción

> **Para el próximo despliegue sigue [`PROCEDIMIENTO_DESPLIEGUE.md`](PROCEDIMIENTO_DESPLIEGUE.md)**
> (compara contenido porque el historial de `main` diverge de `4aee330`; agrega las cuentas del worker).
> El TLS interno de PostgreSQL tiene su propio procedimiento: [`TLS_POSTGRES.md`](TLS_POSTGRES.md).
> Ese procedimiento incluye la fotografía previa de datos, volúmenes, `.env` y servicios de seguridad,
> la comparación final y el rollback. El anterior `PROCEDIMIENTO_DESPLIEGUE_PR37.md` queda reemplazado.
> Las subsecciones siguientes describen el procedimiento general.

### 5.1 Antes de la primera actualización desde este repositorio

En Azure hay **cambios locales** hechos a mano: redirección a 443 y `restart` en
`compose.produccion.yaml`. Este PR los integra al repositorio de otra forma (archivos separados), así que
`git pull` chocaría con ellos. Hay que guardarlos y compararlos antes de actualizar:

```bash
ssh craftcito@10.8.0.1           # con WireGuard conectado
cd ~/craftcito
git status --short
git diff > ~/cambios_servidor_$(date +%F).diff        # copia de lo editado a mano
cp infra/gateway/nginx.conf ~/nginx.conf.servidor_$(date +%F)
```

Comprobar que lo editado a mano coincide con lo del repositorio. La redirección debe ir a
`https://craftcito.duckdns.org$request_uri` y los 7 servicios deben tener `restart`. Si coincide,
descartar **solo esos dos archivos**:

```bash
git checkout -- compose.produccion.yaml infra/gateway/nginx.conf
```

### 5.2 Backend en Azure (cuando el PR esté aprobado)

Para el próximo despliegue, el procedimiento completo está en
[`PROCEDIMIENTO_DESPLIEGUE.md`](PROCEDIMIENTO_DESPLIEGUE.md). En actualizaciones posteriores
(cuando el servidor ya tenga estos scripts), se usa siempre un **SHA completo**, nunca una rama:

```bash
cd ~/craftcito
# TLS interno activo (fases 1 y 2): ambos archivos en cada actualización. Ver DESPLIEGUE_VERSION_FINAL.md §8.
export ARCHIVOS_EXTRA="-f compose.tls-postgres.yaml -f compose.tls-postgres-estricto.yaml"
bash scripts/actualizar_produccion.sh --revisar <sha-completo>
bash scripts/actualizar_produccion.sh --aplicar <sha-completo>
```

El script:

1. rechaza nombres de rama y SHA abreviados;
2. se detiene si hay cambios locales;
3. hace un respaldo validado (retención desactivada);
4. ejecuta `git switch --detach <sha>` (Git sin `sudo`);
5. valida Compose (7 políticas, solo el gateway publicado) y `nginx -t`;
6. aplica migraciones y semilla en un contenedor aparte (`migraciones`), que se elimina al terminar;
7. recrea solo `api`, `mongo_worker` y `gateway` (Docker con `sudo`);
8. comprueba `/api/health` (`ready: true`) y que solo haya una cabecera HSTS.

**No** ejecuta `down -v`, no toca el `.env` ni los volúmenes y no recarga el catálogo.

Verificación posterior, desde la laptop:

```bash
bash scripts/verificar_cabeceras.sh
```

Se espera 0 fallos de la API y del gateway (los de Vercel desaparecen al publicar §5.3).

### 5.3 Web en Vercel (Windows PowerShell)

```powershell
Set-Location $HOME\craftcito-vercel
```

```powershell
git fetch origin; git checkout feature/auditoria-produccion-entrega-final; git pull --ff-only
```

```powershell
& "C:\Program Files\Git\bin\bash.exe" -c "export MSYS_NO_PATHCONV=1; bash scripts/preparar_vercel.sh https://craftcito.duckdns.org/api"
```

```powershell
npx.cmd vercel deploy mobile\craftcito_app\build\web --prod
```

Comprobar:

```powershell
curl.exe -sI https://craftcito.vercel.app/ | Select-String "content-security-policy|cache-control"
```

```powershell
curl.exe -sI https://craftcito.vercel.app/assets/AssetManifest.bin.json | Select-String "cache-control"
```

Se espera:

- `connect-src` con `https://tile.openstreetmap.org`;
- `AssetManifest.bin.json` con `no-cache` (sin `immutable`);
- el archivo `splash.css` publicado.

### 5.4 Rollback

| Qué | Cómo |
|---|---|
| Backend (código) | `bash scripts/actualizar_produccion.sh --revertir <sha anterior>` para commits que ya incluyen estos scripts; para volver a `4aee330`, ver `PROCEDIMIENTO_DESPLIEGUE.md` §5.1 |
| Datos (solo si una migración dañó algo) | Restaurar el `.dump` de la carpeta creada justo antes: primero en un contenedor desechable con `probar_restauracion.sh` y, ya verificado, sobre la zona afectada con `pg_restore --clean --if-exists` **con el servicio `api` detenido**. Requiere aprobación del equipo: es destructivo |
| Web | Vercel → *Deployments* → despliegue anterior → **Promote to Production** (instantáneo) |
| Certificado | Los hooks anteriores quedan como `*.respaldo_<fecha>` junto a los nuevos |

## 6. Excepción SSH del laboratorio de réplica

`infra/replicacion_remota/sshd_excepcion_replica.conf` documenta el bloque `Match` que se agregó al final
de `/etc/ssh/sshd_config`:

- solo usuario `craftcito`;
- solo desde 10.8.0.50 hacia 10.8.0.1;
- solo reenvío local hacia `127.0.0.1:56432`.

El hardening global (`AllowTcpForwarding no`) no cambió y no se abrieron puertos. Cómo validarlo y
retirarlo está en el mismo archivo. Ver `docs/infra/REPLICACION_REMOTA.md`.

## 7. Qué NO hacer en producción

- `docker compose down -v`, `docker volume rm`, ni borrar las bases.
- Reemplazar el `.env` o publicar puertos de PostgreSQL o MongoDB.
- Desactivar UFW, Fail2ban, AIDE, auditd o WireGuard, o abrir 22/tcp a internet.
- Volver a cargar el catálogo o reiniciar el inventario (`catalogo_demo --apply` es idempotente, pero
  no hace falta).
- Instalar un runner de GitHub Actions en la VM (ver `docs/infra/CI_CD.md`).
