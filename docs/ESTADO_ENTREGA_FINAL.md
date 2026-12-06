# Estado de la entrega final por materia

**Corte:** 2026-12-06. **Versión desplegada:** `3791bd4031e0a6fe92c26cf611d6a8a76f37dcb3` (`main`) en Azure y Vercel.
**PR #44** (`audit/cierre-final`) agrega documentación, evidencias y el botón de tema en la portada; ese botón
**no está publicado** hasta que se fusione el PR y se vuelva a publicar la web (§7). Los cambios de infraestructura
hechos después del despliegue (TLS interno y Postfix) se aplicaron en el servidor y no cambian el código desplegado.
Las evidencias están en `docs/evidencias/cierre/2026-12-06/` (fecha, comando y resultado, sin credenciales).

## Estados

| Código | Significado |
|---|---|
| **PROD** | Comprobado en producción (Azure o Vercel) |
| **MAIN** | En `main`, comprobado por CI y en local; sin comprobación específica en producción |
| **LAB** | Comprobado en laboratorio o local (no forma parte de producción) |
| **EVID** | Funciona; falta la captura o la salida en el repositorio |
| **PR44** | Está en el PR #44; no forma parte de la versión desplegada |
| **EQUIPO** | Redacción, decisión o firma reservada al equipo; la IA no la hace |

## 0. Situación general

| Pieza | Estado real (2026-12-06) | Evidencia |
|---|---|---|
| `main` | `3791bd4`: todos los PR fusionados; Python, Flutter (con APK) e Infra CI en verde | `ci_version_final.txt` |
| Azure | **`3791bd4` desplegado el 2026-12-06** con respaldo validado previo: 7 contenedores, `ready: true`, una sola HSTS, worker como `craftcito_worker`, 1,000 productos por zona, promociones alineadas; pedidos y usuarios conservados (602/753/349 y 0/7/0). Después: TLS interno `verify-full` (fases 1 y 2) y Postfix solo en loopback | `despliegue/verificacion.txt`, `despliegue/aplicar.log`, `despliegue/catalogo_*.txt`, `correcciones_pr44/seguridad/tls_postgres.txt` |
| Vercel | Web de `3791bd4` publicada el 2026-12-06 (`craftcito-ncyzqj8ov`; anterior para rollback: `craftcito-j26it5m4n`). Consulta la API de Azure (1,000 productos, 10 categorías); CORS y CSP correctos; promoción de bombas, tema y navegación comprobados en el navegador sin errores de consola | `despliegue/vercel.txt`, `correcciones_pr44/web_recursos.txt`, `correcciones_pr44/web/` |
| Versión final en local | Funciona completa con la configuración de producción: compra, promociones, idempotencia, RBAC | `flujo_compra_local.txt` |

El despliegue siguió `docs/infra/DESPLIEGUE_VERSION_FINAL.md`. Desviación registrada: `sudo -v` no funciona sin terminal en la VM, así que los scripts se ejecutaron con `CRAFTCITO_DOCKER="sudo docker"` (opción prevista en `lib_docker.sh`).

## 1. Ingeniería de Datos I

| Requisito | Estado | Evidencia | Pendiente |
|---|---|---|---|
| 1. Análisis de requerimientos | EQUIPO | `docs/entrega1/01–03` | Ratificar |
| 2. Esquema, PK/FK, índices, funciones, procedimientos, triggers y CHECK | PROD | `database/001_schema.sql`; en local: 31 índices, 27 CHECK, 14 FK y el trigger de inventario por nodo | — |
| 3. Arquitectura distribuida y CAP | LAB · EQUIPO | `docs/entrega1/*` | Ratificar la postura CAP |
| 4. Fragmentación horizontal (zona) y vertical (ficha, datos sensibles), directorio | PROD | 3 fragmentos en Azure; `config.py` | — |
| Catálogo replicado: 1,000 productos únicos, 10 categorías | PROD | Azure: 1000/1000 SKU por zona, 10 categorías; repetición +0 (`despliegue/catalogo_*.txt`) | — |
| 3,000 registros de inventario (1,000 por nodo), distintos por zona | PROD | Azure: 1,000 registros por nodo con distribución distinta por zona (`despliegue/catalogo_verify.txt`) | — |
| 5a. Replicación primario-secundario | LAB | `docs/data/REPLICACION_Y_FAILOVER.md`; réplica remota Azure→Windows con 100,000 pedidos (`docs/infra/REPLICACION_REMOTA.md`) | — |
| 5b. Pérdida de nodo, partición y elección de primario | LAB | Evidencia del 2026-11-29 | Ensayarlo para la defensa |
| 5c. Réplica en producción | No existe | Solo los laboratorios | No afirmarla |
| Consistencia y concurrencia del inventario | MAIN | Trigger por nodo; 4 confirmaciones simultáneas con la misma clave crean 1 pedido (local) | — |
| Promociones alineadas entre zonas | PROD | `PROMOCIONES ALINEADAS` en Azure tras el despliegue; detección y reconciliación (`test_alineacion_promociones.py`, 17) | — |
| 6a. Monitoreo de nodos, conexiones y almacenamiento | PROD | `/v1/admin/metrics` | — |
| 6b. Respaldo y restauración (PostgreSQL y MongoDB) | PROD · EVID | Respaldos validados en Azure antes de cada cambio del 2026-12-06 (`despliegue/respaldo.log`, `tls_postgres.txt`); restauraciones aisladas del equipo; scripts probados en CI | Agregar la salida de una restauración en Azure |
| 6c. Recuperación tras reinicio | PROD · EVID | Reinicio real de la VM | Captura |
| 7a. Roles y mínimo privilegio | PROD | Comprobado desde cada contenedor: API `craftcito_api`, worker `craftcito_worker` (solo 4 columnas del outbox), sin superusuario ni DDL; en MongoDB solo `craftcito_analytics.eventos` | `correcciones_pr44/cuentas_servicio.txt` |
| 7b. TLS interno PostgreSQL (`verify-full`) | PROD | Fases 1 y 2 en Azure: TLSv1.3 con `verify-full` para API y worker en las 3 zonas; conexión por IP rechazada (nombre de servidor); conexiones sin TLS rechazadas por `pg_hba` | `correcciones_pr44/seguridad/tls_postgres.txt` |
| 7c. Cifrado en reposo | PROD · EVID | Disco administrado de Azure (cifrado de plataforma, confirmado por el equipo); AES-256-GCM en evidencias | Captura del portal |
| 7d. Seudonimización | LAB | `v_usuarios_seudonimizados`, `v_pedidos_analitica` | — |
| 8. MongoDB, Outbox y analítica | PROD | `mongo` y `mongo_worker` en Azure; outbox sin pendientes en las tres zonas | — |
| Shard key | EQUIPO | Candidata `pedido_id` hashed | Justificarla |
| ~100,000 registros sintéticos | LAB | Local: 100,013 pedidos; remoto: 100,000 | — |
| Rendimiento de consultas | LAB | `CATALOGO_PROMOCIONES_CHECKOUT.md` §4: p95 ≤ 176 ms por HTTP local; 7.3 ms en PostgreSQL | No hay medición en producción |

## 2. Programación Python

| Requisito | Estado | Evidencia | Pendiente |
|---|---|---|---|
| 1. Módulos, venv, PEP 8 y Git | MAIN | ruff en CI | — |
| 2. Excepciones y pytest | MAIN | 218 de 218 y 94 % de cobertura (local, 2026-12-06) | — |
| 3. JSON/CSV con *context managers* y pandas | MAIN | `file_tools.py`, `clean_catalog.py`, `analyze_system.py` | — |
| 4. POO, SOLID y type hints | MAIN · EQUIPO | Simulador, repositorios, `precios.py` | Señalarlo en el reporte |
| 5. DB-API 2.0 con transacciones y pymongo | PROD | psycopg3 y pymongo | — |
| 6. Tres o más gráficas Matplotlib | LAB | 4 PNG en `docs/evidencias/analisis/` | — |
| 7. Proceso de análisis | LAB | `analyze_system.py`, `conclusion.txt` | — |
| API REST: autenticación, roles, CORS | PROD | Versión final en Azure; CORS solo para `craftcito.vercel.app`; 401/403 comprobados en local con la misma versión | — |
| Catálogo: búsqueda, filtros, orden y paginación | PROD | 1,000 productos por zona en la API; filtro «Con descuento» en la web publicada | — |
| Promociones y cálculos con `Decimal` | PROD | `test_precios.py` (14); producción: 1,599.00 → 1,439.10 (API y web) | — |
| Vista previa, confirmación, idempotencia y concurrencia | PROD (desplegado) · LAB (flujo) | Desplegado en Azure (`/v1/orders/quote` responde 401 sin sesión). Flujo completo comprobado en local con la misma versión: 426, 422, 409, 4 confirmaciones → 1 pedido. En producción no se crearon cuentas ni pedidos | Prueba con cuenta de cliente [EQUIPO] |
| CI: pruebas, ruff, bandit y pip-audit | MAIN | Python CI de `3791bd4` en verde | — |
| OpenAPI | MAIN | `docs/api/openapi.json` (34 rutas) | — |
| Conclusiones y bibliografía | EQUIPO | — | Redactar |

## 3. Programación de Dispositivos Móviles

| Requisito (IV.c / cotejo) | Estado | Evidencia | Pendiente |
|---|---|---|---|
| Flutter, una base de código | MAIN | `mobile/craftcito_app` | — |
| Interfaces, navegación, Material, modo claro y oscuro | PROD · PR44 | Web publicada: tema claro/oscuro desde la tienda y navegación por pestañas sin errores de consola. 111 pruebas de widget y contraste AA. El botón de tema en la portada está en el PR #44 | Publicar la web tras fusionar el PR #44 |
| Formularios, eventos y validaciones | MAIN | Pruebas de widget | — |
| Estado, ciclo de vida y arquitectura | MAIN | Provider/AppState; reanudación con cámara (PR #39, `camera_resume_test.dart`) | — |
| Recursos del dispositivo y permisos | PROD (Android físico) | `docs/evidencias/movil/android/issue-19/` (8 capturas: solicitud, rechazo y prueba de cámara) | — |
| Persistencia local | LAB · EVID | sqflite y SharedPreferences; persistencia en Android confirmada por Salvador, sin captura antes/después | Captura antes/después en el APK final |
| API REST, JSON y asincronía | PROD | Web final en Vercel contra la API de Azure (`despliegue/vercel.txt`) | — |
| Android, web y escritorio | PROD (web final) · LAB (Windows) · PROD (Android físico, APK anterior) | 15 capturas de Android; build release de Windows compilado contra la API de producción (2026-12-06) | Capturas de Windows [EQUIPO] con `correcciones_pr44/windows/LEEME.md`; pruebas del APK final (§6) |
| Compilación y publicación | MAIN | APK en CI (`android-apk` en verde); firma documentada en `docs/mobile/APK_FIRMADO.md`; build web y Windows locales de `3791bd4` | Firmar el APK final con la llave de Salvador |
| Simulador de repartidores y seguimiento | PROD (Android) | `docs/evidencias/movil/android/simulador/` (7 capturas) | — |
| GitHub y trazabilidad | MAIN | PR, ramas y bitácora de IA | — |
| Contribución individual | EQUIPO | Commits y PR de Salvador (#25, #38, #39) | — |
| Bosquejos | EQUIPO | `docs/entrega1/06` | Aprobación |

## 4. Seguridad en Sistemas de Cómputo I

Comprobado directamente en Azure el 2026-12-06, en modo lectura (`azure_lectura.txt`).

| Requisito | Estado | Evidencia | Pendiente |
|---|---|---|---|
| 1. Riesgos CIA (incluida la IA) | EQUIPO | `docs/entrega1/07` | Ratificar |
| 2a. HTTPS y certificado | PROD | Let's Encrypt `YE2`, vence 2027-03-01; una sola cabecera HSTS tras el despliegue | — |
| 2b. SSH solo con llaves | PROD | `sshd -T`: sin contraseña, sin root, llave pública | — |
| 2c. VPN WireGuard | PROD | `wg0` activo en 51820/udp, un par permitido | — |
| 3. Firewall, UFW y NSG | PROD | UFW: deny de entrada; 80/443 públicos, 22 solo desde la VPN, 51820/udp; sin cambios tras Postfix. Postfix ahora solo en `127.0.0.1:25`/`[::1]:25`. NSG verificado antes por el equipo | — |
| Mínimo privilegio de FastAPI y worker | PROD | API como `craftcito_api` y worker como `craftcito_worker` (contraseñas nuevas, solo agregadas al `.env`) | — |
| Separación de credenciales | PROD | Azure: la API no recibe variables de MongoDB; el worker no recibe `JWT_SECRET` ni la llave de evidencias; ninguno recibe la cuenta administrativa (solo la tarea `migraciones`). 46/46 en CI | `correcciones_pr44/cuentas_servicio.txt` |
| TLS interno `verify-full` | PROD | Ver 7b de Datos | — |
| Cifrado en reposo | PROD · EVID | Ver 7c de Datos | Captura |
| RBAC, JWT, CORS, CSP y HSTS | PROD | Cabeceras de Vercel y del gateway; 401/403 | — |
| Seudonimización | LAB | Vistas seudonimizadas | — |
| AIDE, Fail2ban, auditd, actualizaciones | PROD | Servicios activos; base AIDE del 2026-12-01; reglas de auditd sobre SSH e identidades; Fail2ban sin bloqueos activos | — |
| Bitácoras de red y accesos | PROD · EVID | JSON del gateway, eventos de la API | Extracto sin IP completas |
| Hash, cifrado y firma | MAIN | Argon2, AES-GCM, Ed25519 | — |
| Nmap, OWASP ZAP y tráfico | PROD | Repetido el 2026-12-06 sobre la versión final: nmap solo 80/443 del servidor; ZAP API 0 FAIL/65 PASS y web 0 FAIL/60 PASS (solo advertencias bajas). Auditoría del 2026-12-01 y `tcpdump` | `correcciones_pr44/seguridad/` |
| Secretos fuera del código | MAIN | gitleaks en CI sin fugas; en Azure el `.env` tiene permisos 600 | — |
| Marco legal (LFPDPPP) | EQUIPO | — | Redactar sin IA |

## 5. Pendientes que solo puede hacer el equipo

1. Revisar y fusionar el PR #44; después, volver a publicar la web para incluir el botón de tema de la portada (§7).
2. Firmar el APK final con la llave de Salvador y probarlo en el Android físico (§6).
3. Redacción reservada: introducción, CAP, shard key, riesgos, marco legal, conclusiones y bibliografía.
4. Carta de uso de IA firmada y revisor humano en cada entrada de la bitácora.
5. Defensa individual.
6. Opcional: guardar `ca.key` de la CA interna en una carpeta cifrada (hoy está en la laptop de Luis, fuera del repositorio).

## 6. Pruebas pendientes en Android físico (APK final firmado)

Solo lo que cambió desde las 15 capturas existentes, contra la API ya desplegada:

| Caso | Captura |
|---|---|
| Catálogo de 1,000 con ilustraciones y filtro «Con descuento» | Tienda con -10 % y precio tachado |
| Vista previa y confirmación | Vista previa completa y pedido en el historial con «Ahorraste» |
| Modo oscuro y su persistencia | Tienda en oscuro, cerrar y reabrir |
| Botón Atrás del sistema | De una pestaña a Inicio sin salir de la app |
| Persistencia del carrito | Antes y después de forzar la detención |
| Administración y reparto en oscuro | Panel de promociones y panel del repartidor |
