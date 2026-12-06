# Despliegue de la versión final (`3791bd4`) en Azure y Vercel

> **Ejecutado el 2026-12-06** con autorización de Luis: Azure y Vercel pasaron de `4aee330` a `3791bd4`
> (`DESPLIEGUE CORRECTO`, catálogo 1000/1000 por zona, pedidos y usuarios conservados). Evidencias y desviación
> registrada (`CRAFTCITO_DOCKER="sudo docker"`) en `docs/evidencias/cierre/2026-12-06/despliegue/`. El texto siguiente se conserva
> como registro histórico. **Desde el 2026-12-06 el TLS interno está activo (fases 1 y 2).** Los comandos de
> §1–§6 usan el `DC` **sin TLS** con el que se hizo el despliegue: no los copies para operar hoy. El comando
> vigente y las actualizaciones futuras están en **§8**.

Estado de partida (2026-12-06, en modo lectura): Azure en `4aee330` con dos archivos editados a mano y Vercel
con la web anterior. Este procedimiento llevó ambos a la versión final de `main`.

Reemplaza, para este despliegue, a `PROCEDIMIENTO_DESPLIEGUE.md` §1.1 (que exige el catálogo sin cambios) y
reúne lo de `CATALOGO_PROMOCIONES_CHECKOUT.md` §7. Las comprobaciones de `PROCEDIMIENTO_DESPLIEGUE.md` §1.2,
§1.3 y §3 siguen valiendo y se citan aquí.

## 0. Qué cambia

| Pieza | Antes (`4aee330`) | Después (`3791bd4`) |
|---|---|---|
| Worker del outbox | Cuenta administrativa y `root` de MongoDB | `craftcito_worker` en ambos motores |
| Secretos | Cada contenedor recibe el `.env` completo (`env_file`) | Cada contenedor recibe solo lo suyo |
| Migraciones | Al arrancar la API | Contenedor `migraciones` que termina y se elimina |
| Catálogo | 48 productos por zona | 1,000 (carga aparte, §4) |
| Pedidos | Sin vista previa | Vista previa obligatoria; las apps anteriores reciben 426 |
| Promociones | No existen | `bombas-10`, alineación entre zonas |
| Gateway | Dos cabeceras HSTS | Una |

**Ventana sin compras:** entre el paso 2 (API) y el 3 (web) las apps no pueden confirmar pedidos. Los pasos
van seguidos; quien tenga la web abierta debe recargarla.

## 1. Preparación (Azure, por WireGuard)

```bash
ssh craftcito@10.8.0.1
set -o pipefail; cd ~/craftcito
COMMIT=3791bd4031e0a6fe92c26cf611d6a8a76f37dcb3
ANTERIOR=4aee330e1a83bce57fe76e1cf116ddefcb71cb33
# HISTÓRICO (2026-12-06, antes del TLS interno). Para operar hoy usa el DC de §8.
DC="sudo docker compose -f compose.yaml -f compose.produccion.yaml --env-file .env"
D=~/despliegue_$(date +%Y%m%d_%H%M%S); mkdir -p "$D" && chmod 700 "$D"
git fetch origin && git cat-file -e "$COMMIT^{commit}" && echo "OK commit disponible"
[ "$(git rev-parse HEAD)" = "$ANTERIOR" ] && echo "OK Azure en 4aee330" || echo "DETENTE"
```

1. Validar y respaldar las dos ediciones manuales: `PROCEDIMIENTO_DESPLIEGUE.md` §1.2.
2. Fotografía del estado (conteos, volúmenes, servicios, UFW, SHA de SSH y Fail2ban): §1.3.
3. Scripts del commit fijo y respaldo validado (debe terminar en `Respaldo listo y validado`):

```bash
mkdir -p "$D/scripts"
for s in lib_docker.sh respaldo_produccion.sh probar_restauracion.sh actualizar_produccion.sh aplicar_seguridad_bd.sh; do
  git show "$COMMIT:scripts/$s" > "$D/scripts/$s" || echo "DETENTE: falta $s"
done
CRAFTCITO_DIR=~/craftcito RETENCION_DIAS="" bash "$D/scripts/respaldo_produccion.sh" | tee "$D/respaldo.log"
```

## 2. API, migraciones y cuentas

1. Agregar al final del `.env` las cuentas del worker, sin tocar las líneas existentes:
   `PROCEDIMIENTO_DESPLIEGUE.md` §2.1. Después, comprobar las reglas de cuentas (solo muestra nombres):

```bash
( source "$D/scripts/lib_docker.sh" && validar_cuentas_env .env ) && echo "OK cuentas separadas"
```

   Comprobado el 2026-12-06: el `.env` actual cumple todas las reglas salvo esas cuatro variables.

2. Quitar las dos ediciones manuales ya respaldadas: `git restore compose.produccion.yaml infra/gateway/nginx.conf`.
3. Aplicar:

```bash
CRAFTCITO_DIR=~/craftcito RETENCION_DIAS="" bash "$D/scripts/actualizar_produccion.sh" --aplicar "$COMMIT" 2>&1 | tee "$D/aplicar.log"
```

   Hace un segundo respaldo, cambia al commit, valida Compose y `nginx -t`, crea las cuentas de servicio,
   ejecuta `migraciones` (tabla `promociones`, columnas de precio histórico y `bombas-10`), recrea `api`,
   `mongo_worker` y `gateway`, y verifica salud, una sola HSTS y el worker. Ante cualquier fallo se detiene
   y no imprime `DESPLIEGUE CORRECTO`.

## 3. Web en Vercel (laptop, PowerShell), enseguida

```powershell
git fetch origin; git switch --detach 3791bd4031e0a6fe92c26cf611d6a8a76f37dcb3
```

```powershell
& "C:\Program Files\Git\bin\bash.exe" -c "export MSYS_NO_PATHCONV=1; bash scripts/preparar_vercel.sh https://craftcito.duckdns.org/api"
```

```powershell
npx.cmd vercel ls craftcito
```

```powershell
npx.cmd vercel deploy mobile\craftcito_app\build\web --prod
```

Anota la URL del despliegue anterior que muestra `vercel ls`, para el rollback. Después, el APK firmado y
el ejecutable de Windows de la misma versión.

## 4. Catálogo de 1,000 productos (Azure)

La credencial administrativa solo existe dentro de este contenedor, que se elimina al terminar:

```bash
$DC run --rm --no-deps -T migraciones python -m scripts.catalogo_demo | tee "$D/catalogo_simulacro.txt"
$DC run --rm --no-deps -T migraciones python -m scripts.catalogo_demo --apply | tee "$D/catalogo_apply.txt"
$DC run --rm --no-deps -T migraciones python -m scripts.catalogo_demo --verify | tee "$D/catalogo_verify.txt"
$DC run --rm --no-deps -T migraciones python -m scripts.catalogo_demo | tee "$D/catalogo_repeticion.txt"   # +0
```

Esperado: +952 productos y +952 existencias por zona, `1000/1000 fichas completas`, pedidos y usuarios
conservados; la repetición, +0.

## 5. Verificación

```bash
curl -s https://craftcito.duckdns.org/api/health; echo                                   # ready: true
curl -sI https://craftcito.duckdns.org/api/health | grep -ci '^strict-transport-security' # 1
curl -s "https://craftcito.duckdns.org/api/v1/promotions?zona=centro" | grep -c bombas-10 # 1
$DC exec -T api python -m scripts.promociones_alineacion | tail -1                        # PROMOCIONES ALINEADAS
$DC ps -a --format '{{.Service}}' | grep migraciones || echo "OK sin contenedor administrativo"
$DC logs --no-log-prefix api mongo_worker | grep 'Cuentas de servicio verificadas'
```

Separación de secretos y roles: `PROCEDIMIENTO_DESPLIEGUE.md` §3 (`docker inspect`, `/proc/1/environ`,
roles sin superusuario, conexiones TCP solo de cuentas de servicio, privilegios de MongoDB). En la web:
tienda con -10 %, vista previa, pedido confirmado y panel de promociones sin aviso de zonas desalineadas.

## 6. Rollback

> **Con el TLS interno activo**, volver a `4aee330` exige quitar antes el TLS: ese commit no tiene
> `compose.tls-postgres*.yaml` ni `infra/tls/pg_hba_tls.conf`, y en la fase 2 PostgreSQL rechaza cualquier
> conexión sin TLS. Orden: (1) `TLS_POSTGRES.md` §6 hasta «Sin TLS», todavía en `3791bd4`; (2) los pasos
> siguientes. Un rollback entre commits que **sí** incluyen los archivos TLS se hace con §8.2.

- **Antes del paso 4:** `PROCEDIMIENTO_DESPLIEGUE.md` §5.1 (volver a `4aee330` con sus ediciones manuales) y
  §5.2 (Vercel). Las columnas y la tabla nuevas no estorban al código anterior. **Hay que revertir las dos
  partes**: la web nueva no puede comprar con la API anterior.
- **Después del paso 4:** igual. Los 952 productos nuevos se quedan (el código anterior los muestra sin
  imagen propia); para ocultarlos, `UPDATE productos SET activo=false` en sus SKU, decisión del equipo.
- **Datos:** el respaldo del paso 1 se verifica con `probar_restauracion.sh`. Restaurar sobre producción
  requiere aprobación explícita.

## 7. Aparte (cada uno con su propia autorización)

| Tema | Estado | Qué hacer |
|---|---|---|
| Postfix escucha en `0.0.0.0:25` | **Hecho el 2026-12-06**: solo `127.0.0.1:25` y `[::1]:25`; correo local funciona; UFW sin cambios (`docs/evidencias/cierre/2026-12-06/correcciones_pr44/seguridad/postfix_loopback.txt`) | Rollback: restaurar `main.cf` respaldado y reiniciar Postfix |
| TLS interno de PostgreSQL | **Hecho el 2026-12-06**: fases 1 y 2, `verify-full` (`docs/evidencias/cierre/2026-12-06/correcciones_pr44/seguridad/tls_postgres.txt`) | Mantener los archivos TLS en cada comando de Compose |
| APK firmado definitivo | Firma en CI (`docs/mobile/APK_FIRMADO.md`) | Instalar la versión `3791bd4` en el Android físico y repetir solo las pruebas de §8 de `ESTADO_ENTREGA_FINAL.md` |

## 8. Operación vigente en Azure (desde el 2026-12-06, TLS interno fases 1 y 2)

### 8.1 Comando de Compose

```bash
cd ~/craftcito
DC="sudo docker compose -f compose.yaml -f compose.produccion.yaml -f compose.tls-postgres.yaml -f compose.tls-postgres-estricto.yaml --env-file .env"
$DC ps
$DC config -q && echo "OK" && $DC config | grep -c 'restart: unless-stopped'   # 7
for z in norte centro sur; do $DC exec -T "pg_$z" sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -Atc "SHOW ssl; SHOW hba_file"'; done
# on y /etc/craftcito-hba/pg_hba_tls.conf en las tres zonas
```

Si un comando omite los dos archivos TLS y **recrea** PostgreSQL (`up`), los nodos vuelven a `ssl=off`; si
recrea la API, el worker o `migraciones` sin ellos, esos servicios pierden `verify-full` y la fase 2 los
rechaza. `exec`, `logs` y `ps` no recrean contenedores. Los scripts `respaldo_produccion.sh`,
`probar_restauracion.sh` y `aplicar_seguridad_bd.sh` solo usan `exec` (socket local), así que funcionan igual
con TLS activo.

### 8.2 Actualizaciones futuras (siempre con ambas fases)

```bash
export CRAFTCITO_DOCKER="sudo docker"          # en la VM, sudo -v exige terminal
ARCHIVOS_EXTRA="-f compose.tls-postgres.yaml -f compose.tls-postgres-estricto.yaml"
export ARCHIVOS_EXTRA
bash scripts/actualizar_produccion.sh --revisar  <sha-completo>
bash scripts/actualizar_produccion.sh --aplicar  <sha-completo>
bash scripts/actualizar_produccion.sh --revertir <sha-anterior>   # solo commits con estos scripts y archivos TLS
```

`actualizar_produccion.sh` agrega `ARCHIVOS_EXTRA` a todos sus comandos de Compose (validación, `nginx -t`,
`migraciones` y `up` de `api`, `mongo_worker` y `gateway`); no recrea PostgreSQL. Después de cada actualización:

```bash
DC="sudo docker compose -f compose.yaml -f compose.produccion.yaml -f compose.tls-postgres.yaml -f compose.tls-postgres-estricto.yaml --env-file .env"
curl -s https://craftcito.duckdns.org/api/health; echo                                   # "ready":true
$DC logs --since 5m --no-log-prefix api mongo_worker | grep 'Cuentas de servicio verificadas'   # api y worker
```

y la comprobación de `pg_stat_ssl` desde cada contenedor de
`docs/evidencias/cierre/2026-12-06/correcciones_pr44/seguridad/prueba_tls.py` (TLSv1.3, `verify-full`).

### 8.3 Catálogo y verificación con el comando vigente

Los comandos de §4 y §5 valen con el `DC` de §8.1 (por ejemplo,
`$DC run --rm --no-deps -T migraciones python -m scripts.catalogo_demo --verify`): la tarea `migraciones`
recibe `verify-full` y la CA interna.

