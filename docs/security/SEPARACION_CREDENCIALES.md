# Separación de credenciales por servicio

**Estado:** implementado y probado en local y en CI. **No** está desplegado en Azure: allí los contenedores
siguen recibiendo el `.env` completo hasta que el equipo aplique
[`PROCEDIMIENTO_DESPLIEGUE.md`](../infra/PROCEDIMIENTO_DESPLIEGUE.md).

## 1. Qué estaba mal

La primera versión de este PR quitaba las credenciales ajenas del **proceso** con `exec env -u ...`, pero la
API y el worker seguían usando `env_file: [.env]`. El `.env` completo quedaba en la configuración del
contenedor. Bastaba `docker inspect`, o `docker compose exec api env`, para ver la cuenta administrativa de
PostgreSQL y la root de MongoDB. Además, cualquier variable del `.env`, como `DB_NORTE_URL`, cambiaba la conexión.

## 2. Qué recibe cada contenedor

Ningún servicio usa `env_file`. Compose lee `.env` solo para sustituir variables.

| Contenedor | PostgreSQL | MongoDB | Otros secretos | Vida |
|---|---|---|---|---|
| `migraciones` | `DB_USER` (administrativa) | — | `ADMIN_*` (semilla) | Una ejecución por despliegue |
| `api` | `DB_APP_*` | — | `JWT_SECRET`, `EVIDENCE_KEY` | Permanente |
| `mongo_worker` | `DB_WORKER_*` | `MONGO_WORKER_*` | — | Permanente |
| `pg_norte`, `pg_centro`, `pg_sur` | `DB_USER` | — | — | Permanente |
| `mongo` | — | `MONGO_USER` (root) | — | Permanente |
| `gateway` | — | — | Llave TLS montada | Permanente |

- Los motores conservan su propia cuenta administrativa porque la imagen oficial la usa al crear el
  volumen. También la usan los respaldos y `aplicar_seguridad_bd.sh`, por el socket del contenedor.
- `DB_ANA_*`, `SEUDONIMO_SAL` y `REPL_*` no llegan a ningún contenedor de esta pila.

## 3. Controles

| Riesgo | Control | Dónde |
|---|---|---|
| Secretos ajenos en el contenedor | Variables explícitas por servicio | `compose.yaml` |
| Migraciones dentro de un proceso operativo | Servicio `migraciones`, `restart: "no"`. La API y el worker esperan a que termine con 0; en producción corre con `run --rm` y no queda nada | `compose.yaml`, `scripts/actualizar_produccion.sh` |
| Credencial ausente o vacía | `${VAR:?}`: Compose se detiene. En producción la aplicación también las exige, sin valores de respaldo | `compose.yaml`, `config.py` |
| `DB_<ZONA>_URL` o `MONGO_URL` con otra cuenta o sin `verify-full` | No se pasan a los contenedores; si alguien las agrega, la aplicación las **rechaza** en producción | `config.py` (`_url_completa`) |
| TLS debilitado | En producción, si se configura TLS, solo `verify-full`. `DB_SSLMODE` del `.env` se ignora | `config.py`, `compose.tls-postgres.yaml` |
| Cuentas o contraseñas repetidas, vacías o de ejemplo | Comparación por pares antes de tocar las bases o los contenedores | `scripts/lib_docker.sh` (`validar_cuentas_env`) |
| Cuenta administrativa o cruzada con otro nombre | Al arrancar, cada servicio pregunta a la base qué privilegios tiene **de verdad** (incluida la pertenencia heredada) y se niega a atender si no corresponden | `backend/scripts/verificar_cuentas.py` |

`migraciones` se separó como servicio de Compose, y no como script aparte, porque así usa la misma imagen y
la misma red, y `docker compose up` conserva el orden correcto en una instalación nueva.

## 4. Tareas administrativas

Lo que necesita DDL o la cuenta administrativa ya no se hace con `exec api`:

```bash
docker compose run --rm migraciones                                           # repetir migraciones y semilla
docker compose run --rm migraciones python -m scripts.catalogo_demo --apply   # carga de catálogo
```

El análisis normal sigue igual (`docker compose exec api python -m scripts.analyze_system`): la cuenta de la
API puede leer lo que necesita. Para guardar además el resumen en MongoDB, las credenciales se entregan solo
a ese contenedor desechable:

```bash
( set -a; . ./.env; set +a; docker compose run --rm -e MONGO_HOST=mongo -e MONGO_USER -e MONGO_PASSWORD \
    migraciones python -m scripts.analyze_system --mongo )
```

## 5. Pruebas

`tests/infra/test_separacion_credenciales.sh` levanta la pila de producción real (sin gateway) en un proyecto
desechable, con secretos distintos para cada cuenta, y comprueba:

- **Configuración:** nombres de variables exactos por servicio, y cada secreto solo donde corresponde, en
  `docker compose config` y en el `docker inspect` completo (variables, comando, etiquetas y montajes) de los
  siete contenedores creados. También `exec env` y `/proc/1/environ`.
- **Rechazos:** cuenta administrativa, cuentas cruzadas, root de MongoDB, un rol con otro nombre que hereda el
  administrativo, URL, TLS débil y contraseña vacía.
- **Operación:** arranque desde cero, migraciones repetidas, semilla, outbox hasta MongoDB, catálogo, análisis
  y respaldo validado.
- **Rollback** a la versión anterior (`a4a5e17`) y regreso, con los mismos datos.

Resultados locales (2026-12-02, Docker Desktop en Windows):

| Prueba | Resultado |
|---|---|
| `test_separacion_credenciales.sh` | 43 de 43 |
| `test_minimo_privilegio.sh` (permisos en PostgreSQL y MongoDB) | 33 de 33 |
| `test_tls_postgres.sh` | 18 de 18 |
| `test_scripts_operacion.sh --sin-docker` (despliegue, respaldo y rollback simulados) | 70 de 70 |
| pytest con tres PostgreSQL efímeros | 151 aprobadas, cobertura 92 % |
| ruff, bandit, pip-audit, ShellCheck | Sin hallazgos |

## 6. Límites conocidos

- Quien tenga acceso a Docker en el servidor (root o `sudo docker`) puede leer los secretos de **todos** los
  contenedores y el `.env`. La separación limita el daño si se compromete la API o el worker, no el host.
- Los secretos viajan como variables de entorno, no como archivos montados (`secrets:`).
- Si una zona no responde en 30 segundos al arrancar, el servicio avisa y sigue con las demás sin verificar
  su cuenta en esa zona, para no perder todo el sistema por un nodo caído.
- Durante el rollback a una versión anterior, los contenedores vuelven a recibir el `.env` completo.
