# TLS interno de PostgreSQL (ACTIVO en producción desde el 2026-12-06, fase 2)

**Estado:**

- Implementado y probado **en local** con contenedores desechables (`tests/infra/test_tls_postgres.sh`,
  18 pruebas, también en Infra CI).
- **Activo en Azure** desde el 2026-12-06 (autorizado por Luis): fases 1 y 2. La API y el worker usan
  TLSv1.3 con `verify-full` en las tres zonas; la conexión por IP (nombre fuera del certificado) y las
  conexiones sin TLS se rechazan. Evidencia: `docs/evidencias/cierre/2026-12-06/correcciones_pr44/seguridad/tls_postgres.txt`.
- `ca.key` no está en el servidor (copia fuera del servidor, comprobada con SHA-256).
- **Todo comando de Compose en producción debe incluir** `-f compose.tls-postgres.yaml -f compose.tls-postgres-estricto.yaml`;
  sin ellos PostgreSQL vuelve a `ssl=off`. En la VM, `~/LEEME_TLS_POSTGRES.txt` lo recuerda.
- Desviación: `sudo -v` exige terminal en la VM; se usó `CRAFTCITO_DOCKER="sudo docker"`.

## 1. Situación actual (comprobada por el equipo en Azure)

| Tramo | Cifrado |
|---|---|
| Internet → gateway (HTTPS) | TLS 1.3, `TLS_AES_256_GCM_SHA384`, certificado ECDSA, X25519 y `Verification OK` (OpenSSL) |
| Administración | SSH dentro de WireGuard |
| Disco de la VM | Disco administrado de Azure cifrado con claves de la plataforma |
| API y worker → PostgreSQL (red interna de Docker) | **Sin TLS** (`ssl=off`) |
| Worker → MongoDB (red interna de Docker) | Sin TLS (fuera del alcance de este documento) |

El tráfico interno no sale de la VM (red *bridge* de Docker, sin puertos publicados). Aun así, alguien
con acceso al host o a la red de Docker podría leer consultas y resultados.

## 2. Diseño

| Pieza | Archivo |
|---|---|
| CA interna ECDSA P-256 y certificado de servidor con SAN `pg_norte`, `pg_centro`, `pg_sur`, `localhost` y `127.0.0.1` | `infra/tls/generar_certificados_postgres.sh` → `infra/tls/certs/postgres/` (ignorado por Git) |
| **Fase 1:** `ssl=on`, TLS ≥ 1.2. La API, el worker y la tarea `migraciones` usan `sslmode=verify-full` con `DB_SSLROOTCERT`. El servidor **todavía acepta** conexiones sin TLS | `compose.tls-postgres.yaml` |
| **Fase 2:** `pg_hba` solo con `hostssl`; las conexiones de red sin TLS se rechazan | `compose.tls-postgres-estricto.yaml` + `infra/tls/pg_hba_tls.conf` |
| Validación de parámetros (`verify-*` exige CA; valores inválidos se rechazan; en producción solo `verify-full`) | `backend/app/config.py` (`_parametros_tls`) |
| Sin atajos: `DB_SSLMODE`, `DB_<ZONA>_URL` y `MONGO_URL` del `.env` no llegan a los contenedores, y la aplicación rechaza las URL en producción | `compose.yaml`, `config.py` (`_url_completa`) |

`verify-full` hace tres cosas:

1. cifra la conexión;
2. valida el certificado contra la CA interna;
3. comprueba que el nombre del servicio (`pg_norte`…) esté en el certificado.

`require` solo cifra, sin comprobar la identidad del servidor.

**Lo que no cambia:** respaldos (`pg_dump`), `aplicar_seguridad_bd.sh`, `psql` administrativo y el
*healthcheck* usan el socket local del contenedor (`docker compose exec`), no la red. La prueba de
fase 2 lo verifica.

## 3. Pruebas locales (ejecutadas)

`bash tests/infra/test_tls_postgres.sh` dio 18 de 18. Resultados:

- `ssl=on` en el servidor.
- `verify-full` por nombre de servicio: `TLSv1.3 TLS_AES_256_GCM_SHA384`.
- Se rechaza un certificado de otra CA (`certificate verify failed`).
- Se rechaza conectarse por IP: no está en el certificado (`does not match host name`).
- Fase 1 todavía acepta conexiones sin TLS; fase 2 las rechaza.
- `config.dsn()` con psycopg (el mismo código de la API, el worker y las migraciones):
  `{'ssl': True, 'version': 'TLSv1.3'}`.
- El socket local y `pg_dump` funcionan con TLS estricto.
- Compose: `api`, `mongo_worker` y `migraciones` reciben `verify-full` y la CA, aunque el `.env` diga
  `DB_SSLMODE=disable` o traiga `DB_CENTRO_URL`; la fase 2 activa el `pg_hba` solo-TLS.

## 4. Procedimiento en Azure (ejecutado el 2026-12-06)

Requisito: `docs/infra/PROCEDIMIENTO_DESPLIEGUE.md` aplicado y estable. Ventana de mantenimiento corta:
los tres nodos PostgreSQL se reinician.

```bash
cd ~/craftcito
D=~/tls_$(date +%Y%m%d_%H%M%S); mkdir -p "$D" && chmod 700 "$D"
sudo -v
BASE="sudo docker compose -f compose.yaml -f compose.produccion.yaml --env-file .env"
F1="$BASE -f compose.tls-postgres.yaml"
F2="$F1 -f compose.tls-postgres-estricto.yaml"
```

**4.1 Respaldo validado** (retención desactivada):

```bash
RETENCION_DIAS="" bash scripts/respaldo_produccion.sh | tee "$D/respaldo.log"; echo "salida ${PIPESTATUS[0]}"
```

**4.2 Certificados.** Copia `ca.key` a la laptop (carpeta cifrada) y bórrala del servidor solo después
de comprobar la copia.

```bash
bash infra/tls/generar_certificados_postgres.sh
ls -l infra/tls/certs/postgres/        # ca.key y servidor.key con 600
```

**4.3 Validar antes de aplicar:**

```bash
$F1 config -q && echo "OK fase 1 válida"
$F1 config | grep -c 'restart: unless-stopped'     # 7
```

**4.4 Fase 1.** Se reinician los PostgreSQL y luego la API y el worker con `verify-full`. **No** se
usa `down` y los volúmenes no se tocan.

```bash
$F1 up -d --no-deps pg_norte pg_centro pg_sur
for z in norte centro sur; do $F1 exec -T "pg_$z" sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -Atc "SHOW ssl"'; done   # on ×3
$F1 up -d --no-deps api mongo_worker
curl -s https://craftcito.duckdns.org/api/health; echo                                                     # "ready":true
for z in norte centro sur; do
  $F1 exec -T "pg_$z" sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -At' <<'SQL'
SELECT a.usename||' ssl='||s.ssl||' '||coalesce(s.version,'-')||' '||coalesce(s.cipher,'-')
  FROM pg_stat_ssl s JOIN pg_stat_activity a USING (pid) WHERE a.client_addr IS NOT NULL;
SQL
done
```

Se espera `craftcito_api ssl=true TLSv1.3 ...` y `craftcito_worker ssl=true TLSv1.3 ...` en las tres
zonas.

**Esta es la evidencia que permite marcar el requisito.** Guárdala en
`docs/evidencias/seguridad/produccion/<fecha>/tls_postgres.txt`.

**4.5 Fase 2** (opcional; solo si la fase 1 lleva un tiempo estable):

```bash
$F2 config -q && $F2 up -d --no-deps pg_norte pg_centro pg_sur && $F2 up -d --no-deps api mongo_worker
curl -s https://craftcito.duckdns.org/api/health; echo
```

Prueba negativa desde la red de Docker: una conexión sin TLS debe rechazarse. La red se llama
`craftcito_datos`; compruébalo con `sudo docker network ls`.

```bash
sudo docker run --rm --network craftcito_datos postgres:16-alpine \
  psql "host=pg_centro dbname=tinacos_db user=nadie sslmode=disable connect_timeout=3" -c 'select 1' 2>&1 | tail -1
```

Debe responder `no pg_hba.conf entry ... no encryption`.

**4.6 Para que los siguientes despliegues mantengan TLS:**

Producción está en la **fase 2** desde el 2026-12-06, así que cada actualización lleva **ambos** archivos:

```bash
ARCHIVOS_EXTRA="-f compose.tls-postgres.yaml -f compose.tls-postgres-estricto.yaml" \n  bash scripts/actualizar_produccion.sh --aplicar <sha>
```

Solo en la fase 1 bastaría `-f compose.tls-postgres.yaml`. Comando de Compose vigente y comprobaciones:
`DESPLIEGUE_VERSION_FINAL.md` §8.

## 5. Riesgos

| Riesgo | Mitigación |
|---|---|
| La API o el worker no conectan (CA o SAN incorrectos) | Probado en local; la fase 1 sigue aceptando conexiones sin TLS; rollback inmediato |
| Llave del servidor con permisos incorrectos (PostgreSQL no arranca) | El comando copia la llave con dueño `postgres` y permisos 600 antes de iniciar |
| Pérdida o robo de `ca.key` | Guardarla fuera del servidor; permite emitir certificados falsos para la red interna |
| Vencimiento | Servidor válido 825 días y CA 5 años. Para renovar: ejecutar el generador y reiniciar los nodos |
| Reinicio de los nodos | Ventana corta; el respaldo de 4.1 cubre la pérdida de datos (no esperada: no hay migración) |

## 6. Rollback

```bash
# Desde la fase 2 hacia la fase 1:
$F1 up -d --no-deps pg_norte pg_centro pg_sur && $F1 up -d --no-deps api mongo_worker
# Sin TLS (estado actual de producción):
$BASE up -d --no-deps pg_norte pg_centro pg_sur && $BASE up -d --no-deps api mongo_worker
curl -s https://craftcito.duckdns.org/api/health; echo
```

Los datos y volúmenes no cambian en ninguna fase. Para quitar TLS basta con dejar de pasar los
archivos de Compose de TLS.
