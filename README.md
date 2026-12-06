# Craftcito — Proyecto integrador (4 materias)

**Equipo 05 · UAA · Noviembre 2026**

**Integrantes:** Luis Noé Carreto Gómez, Salvador Amézquita Aguiñaga, Omar Ali Hernández Montes y Uriel Octavio Rodea Esquivel. **Luis y Salvador supervisan todas las áreas y son los responsables de Seguridad**. Las contribuciones técnicas individuales se documentan con commits y Pull Requests; no asumir que los demás integrantes ya aceptaron tareas.

> **ESTADO (6-dic-2026), versión final `3791bd4`:** todos los PR están en `main` y su CI (Python, Flutter
> con APK e Infra) está en verde. Catálogo de 1,000 productos en 10 categorías, promociones con `Decimal`,
> vista previa y confirmación idempotente, modo oscuro AA en todas las áreas, secretos separados por servicio y
> worker con mínimo privilegio. **Producción (Azure y Vercel) corre la versión final `3791bd4` desde el
> 2026-12-06**, con TLS interno `verify-full` hacia PostgreSQL y Postfix solo en loopback (`docs/infra/DESPLIEGUE_VERSION_FINAL.md`; evidencias en `docs/evidencias/cierre/2026-12-06/despliegue/`). Estado por materia y evidencias:
> [`docs/ESTADO_ENTREGA_FINAL.md`](docs/ESTADO_ENTREGA_FINAL.md).

## 1. Qué contiene

```text
CRAFTCITO_tinacos/
├── compose.yaml                   # 3 PostgreSQL + Mongo + migraciones + API + worker de eventos
├── .env.example                   # secretos: copiar a .env, nunca subir .env
├── database/001_schema.sql        # 12 tablas, FK, CHECK, índices, función, procedimiento, trigger
├── backend/
│   ├── app/{main,auth,config,db,domain,schemas,seed,tracking}.py
│   ├── scripts/{synthetic_csv,analyze_csv,dispatch_outbox}.py
│   ├── tests/                      # pruebas iniciales de dominio y simulador
│   ├── Dockerfile
│   └── requirements*.txt
├── mobile/craftcito_app/
│   ├── lib/{models,services,state,screens}/ # cliente Flutter con Provider
│   ├── test/product_test.dart
│   └── pubspec.yaml                # carpetas nativas por generar con Flutter SDK
├── docs/                         # matriz de cumplimiento, decisiones, seguridad y móvil
├── scripts/backup.sh             # respaldos por nodo
└── .github/workflows/             # checks de Python y Flutter
```

### Arquitectura implementada como código de partida

```text
                   Flutter (Android / web / escritorio)
                                     |
             HTTPS (TLS 1.2/1.3) · gateway nginx :8443  ── sirve la app web
             CSP, HSTS, límite de intentos, bitácora JSON de accesos
                                     |  red Docker privada
                             FastAPI :8000 (cuenta de servicio sin DDL)
                         /         |          \
                PostgreSQL N  PostgreSQL C  PostgreSQL S
                 (fragmento)  (usuarios)   (fragmento)
                         \         |          /
                           Outbox SQL por zona
                                     |
                           mongo_worker (reintenta)
                                     |
                             MongoDB analítico
```

La API valida la identidad del usuario en el nodo central y dirige el pedido a la zona. El trigger SQL de **cada nodo** hace el descuento de inventario dentro de la transacción. MongoDB recibe eventos de forma eventual desde una outbox idempotente.

**Replicación y conmutación:** `infra/replicacion` levanta un primario con dos réplicas en streaming (quórum síncrono `ANY 1`) y un árbitro que elige al nuevo primario y aísla al anterior. Ver [REPLICACION_Y_FAILOVER.md](docs/data/REPLICACION_Y_FAILOVER.md). La pila principal (`compose.yaml`) todavía usa un nodo por fragmento sin réplica.

### Puesta en marcha rápida (Windows, PowerShell)

```powershell
Copy-Item .env.example .env        # y reemplaza todos los valores CAMBIAR_*
bash infra/tls/generar_certificados.sh
docker compose up -d pg_norte pg_centro pg_sur mongo --wait
bash scripts/aplicar_seguridad_bd.sh
cd mobile/craftcito_app; $env:MSYS_NO_PATHCONV=1; flutter build web --release --dart-define=API_BASE_URL=/api; cd ../..
docker compose up -d --build
```

Abrir `https://localhost:8443` (instalar `infra/tls/certs/ca.crt` como CA de confianza para evitar la advertencia).

## 2. Requisitos

- Docker Desktop + Docker Compose V2 para backend, tres bases y MongoDB.
- Flutter SDK y Dart, además de dependencias para Android, Windows/Linux y web (para clientes).
- Git/GitHub. Recomendado Windows 11 con WSL2 si se usará Docker Desktop.

## 3. Preparar y levantar el backend (PowerShell)

En la carpeta donde se encuentre `compose.yaml`:

```powershell
Copy-Item .env.example .env
notepad .env
```

**Antes de continuar**, en `.env` reemplaza todos los valores `CAMBIAR_*` por secretos propios y **distintos entre sí** (las cuentas de la API, la analítica y el worker son obligatorias). Para JWT utiliza al menos 32 caracteres aleatorios. No compartas estos valores ni los subas a GitHub. Si tu `.env` es anterior, agrega las cuatro variables `DB_WORKER_*` y `MONGO_WORKER_*` de `.env.example`.

```powershell
docker compose up -d pg_norte pg_centro pg_sur mongo --wait
bash scripts/aplicar_seguridad_bd.sh
docker compose up --build -d
docker compose ps
docker compose logs --tail=70 api
```

Abre **http://localhost:8000/docs** (OpenAPI) y **http://localhost:8000/health**.

Resultado esperado: 3 contenedores PostgreSQL `healthy`, API + Mongo + worker en ejecución y `migraciones` terminado con código 0. El backend crea cuatro productos demo y un almacén en cada zona la primera vez. Si cambias SQL tras inicializar volúmenes, **no** se vuelve a ejecutar automáticamente; necesitas migraciones, no borrar los datos indiscriminadamente.

### Probar desde la documentación interactiva

1. `GET /v1/products?zona=centro` → catálogo y existencias.
2. `POST /v1/auth/register`: `{"nombre":"Cliente Demo","email":"cliente@example.test","password":"CAMBIA_ESTA_PASSWORD_2026"}`.
3. En el botón **Authorize** introduce el valor de `token` como Bearer.
4. `POST /v1/orders` con `{"zona":"centro","sucursal_id":1,"items":[{"producto_id":1,"cantidad":1}]}`.
5. `GET /v1/orders/centro/1/tracking` para ver la posición ficticia.
6. Repetir órdenes hasta agotar existencias y comprobar respuesta HTTP **409**. La prueba de concurrencia genuina con clientes simultáneos todavía requiere ejecutarse.
7. `GET /v1/orders/me` para consultar historial personal.
8. `POST /v1/orders/centro/1/evidence` para adjuntar una foto simulada autenticada (máx. 2 MB). Esta es una demostración, no un comprobante real.

**Nota de Swagger:** en HTTP Bearer pega solo el token, sin `Bearer` cuando el formulario ya muestra el esquema Bearer.

### Limpiar catálogo de prueba

```bash
cd backend
python -m scripts.clean_catalog --input samples/catalogo_demo.csv --output outputs/catalogo_limpio
```

Genera CSV y JSON de un catálogo sintético con precios y existencias depurados mediante pandas.

### Revisar MongoDB

```powershell
docker compose logs --tail=50 mongo_worker
```

Cuando hay un pedido confirmado, `eventos_outbox` almacena el evento en la misma transacción y el worker lo copia a MongoDB. Si Mongo está caído, el registro permanece pendiente en PostgreSQL para reintento. Aún no existe sharding MongoDB.

### Respaldo

Desde un shell Bash con Docker activo:

```bash
bash scripts/backup.sh
```

Genera tres volcados `pg_dump` en `backups/` (ignorado por Git). En producción se usan
`scripts/respaldo_produccion.sh` (PostgreSQL y MongoDB, validado con SHA-256) y `scripts/probar_restauracion.sh`
(restauración aislada): ver [`docs/infra/OPERACION_PRODUCCION.md`](docs/infra/OPERACION_PRODUCCION.md).

## 4. Iniciar Flutter en una computadora con Flutter SDK

Las carpetas `android/`, `web/` y `windows/` ya están en el repositorio.

```powershell
cd mobile/craftcito_app
flutter doctor
flutter pub get
flutter run -d chrome --web-port=8085 --dart-define=API_BASE_URL=http://localhost:8000
```

**Android emulador:**

```powershell
flutter run -d <ID_DEL_EMULADOR> --dart-define=API_BASE_URL=http://10.0.2.2:8000
```

**Android físico:** contra la API publicada (`https://craftcito.duckdns.org/api`) o, en local, por USB con
`adb reverse tcp:8000 tcp:8000`. Firma del APK: [`docs/mobile/APK_FIRMADO.md`](docs/mobile/APK_FIRMADO.md).

**Windows:** `flutter run -d windows`; **Linux:** `flutter create --platforms=linux .` y `flutter run -d linux`.

**Pruebas Flutter y builds:**

```powershell
flutter analyze
flutter test
flutter build apk --dart-define=API_BASE_URL=https://TU_SERVIDOR_SEGURO
flutter build windows --dart-define=API_BASE_URL=https://TU_SERVIDOR_SEGURO
flutter build web --dart-define=API_BASE_URL=https://TU_SERVIDOR_SEGURO
```

Los tres builds de la versión final compilan (APK en Flutter CI; web y Windows en local el 2026-12-06).

La app demuestra como base: catálogo, login/registro, carrito, POST real, historial, posiciones simuladas y cámara/galería con evidencia. El catálogo guardado usa **SQLite en Android/Windows/Linux**, y preferencias compatibles en web. Las órdenes siempre requieren conexión real: no se crean offline para evitar duplicados.

## 5. Datos y tres gráficas sintéticas

Con Python de escritorio dentro de `backend/` y las dependencias instaladas:

```bash
python -m scripts.synthetic_csv --count 100000 --output outputs/pedidos_sinteticos.csv
python -m scripts.analyze_csv --input outputs/pedidos_sinteticos.csv --output outputs/reporte
```

Produce 3 PNG y un CSV depurado. **Son datos sintéticos de demostración**, no resultados reales del sistema de ventas.

Para generar otras **cuatro gráficas con ventas, entregas e inventario de los nodos PostgreSQL reales**, cuando Docker ya esté operativo:

```powershell
docker compose exec api python -m scripts.analyze_system --output outputs/reporte_sistema
```

Este reporte dependerá de haber creado pedidos reales en el sistema. Puede quedar sin datos de ventas al arrancar de cero.

## 6. Pruebas de Python y seguridad

```bash
cd backend
python -m venv .venv
# Activar entorno según SO
python -m pip install -r requirements-dev.txt
pytest --cov=app --cov-report=term-missing
ruff check app tests scripts
bandit -r app
pip-audit -r requirements.txt
```

Pruebas de integración contra tres nodos PostgreSQL efímeros (no tocan la base de desarrollo):

```powershell
docker compose -f compose.test.yaml up -d --wait
cd backend; $env:CRAFTCITO_TEST_DB="1"; .venv\Scripts\python -m pytest --cov=app --cov-fail-under=60
```

Cobertura medida el 6-dic-2026 sobre `3791bd4`: ver `docs/evidencias/cierre/2026-12-06/ci_version_final.txt` (CI exige ≥60 %).

## 7. Materias, evidencias y pendientes

- [Estado de la entrega por materia](docs/ESTADO_ENTREGA_FINAL.md) — estado real, evidencias y pendientes del equipo.
- [Despliegue de la versión final](docs/infra/DESPLIEGUE_VERSION_FINAL.md) — respaldo, aplicación, catálogo, verificación y rollback.
- [Catálogo, promociones y vista previa](docs/CATALOGO_PROMOCIONES_CHECKOUT.md) — reglas de precio, alineación entre zonas y rendimiento.
- [Separación de credenciales](docs/security/SEPARACION_CREDENCIALES.md) — qué recibe cada contenedor y cómo se prueba.

- [Simulador de entregas](docs/SIMULADOR_ENTREGAS.md) — repartidores ficticios sobre pedidos reales: motor, endpoints, datos y límites.
- [Entrega 1: documentos técnicos (Issues #1–#7)](docs/entrega1/README.md) — propuesta, modelo ER, fragmentación, CAP, MongoDB, bosquejos Flutter y riesgos CIA.
- [Ingeniería de Datos](docs/data/DECISIONES.md) — esquema, trigger, fragmentación, outbox, pendientes de réplicas, fallos y cifrado.
- [Python](backend/README.md) — FastAPI, POO, JSON/CSV, pytest, pandas, Matplotlib.
- [Móviles](docs/mobile/RUBRICA_Y_AVANCE.md) — 11 criterios/100 puntos, Flutter, API, SQLite y cámara.
- [Replicación y conmutación](docs/data/REPLICACION_Y_FAILOVER.md) — primario/secundarios, elección, partición de red y evidencia.
- [Seguridad](docs/security/PLAN.md) — CIA, activos, riesgos.
- [Controles y evidencias de seguridad](docs/security/CONTROLES_Y_EVIDENCIAS.md) — TLS, bitácoras, criptografía, nmap/ZAP, tcpdump, hardening.
- [Bitácora de IA](docs/BITACORA_IA.md) — usos registrados con verificación y commit.
- [Plan de entregas](docs/ENTREGAS.md) — 27 de noviembre y 4 de diciembre.

**Supervisión:** Luis Noé y Salvador en todos los puntos, responsables principales de Seguridad. Omar y Uriel deben conservar aportaciones técnicas verificables y poder defender al menos un componente, según lineamientos universitarios.

**Repositorio objetivo:** https://github.com/Craftcito-UAA-2026/craftcito-tinacos

## 8. Subir el proyecto a GitHub sin sobrescribir documentación

Se aconseja crear una rama nueva sobre `main` y copiar estas carpetas al clon limpio. Ejemplo:

```powershell
git clone https://github.com/Craftcito-UAA-2026/craftcito-tinacos.git
cd craftcito-tinacos
git checkout -b feature/base-inicial-4-materias
# Copiar aquí el contenido del ZIP DESCOMPRIMIDO sin borrar archivos previos.
git add .
git commit -m "feat: base FastAPI Flutter PostgreSQL Mongo (IA: asistido)"
git push -u origin feature/base-inicial-4-materias
```

Crear un Pull Request hacia `main` y solicitar revisión de **otro integrante**. Antes de subir, validar que `.env` no esté rastreado y que las pruebas se ejecuten en equipos con Docker/Flutter. Registrar este uso de ChatGPT en la bitácora de IA.
