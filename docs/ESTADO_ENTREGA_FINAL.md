# Estado de la entrega final por materia

**Corte:** 2026-12-06, versión final de `main` `3791bd4031e0a6fe92c26cf611d6a8a76f37dcb3`. Las evidencias de este
corte están en `docs/evidencias/cierre/2026-12-06/` (fecha, comando y resultado, sin credenciales).

## Estados

| Código | Significado |
|---|---|
| **PROD** | Comprobado en producción (Azure o Vercel) |
| **MAIN** | En `main`, comprobado por CI y en local; **todavía no desplegado** |
| **LAB** | Comprobado en laboratorio o local (no forma parte de producción) |
| **EVID** | Funciona; falta la captura o la salida en el repositorio |
| **DESPL** | Requiere desplegar la versión final (`docs/infra/DESPLIEGUE_VERSION_FINAL.md`) |
| **EQUIPO** | Redacción, decisión o firma reservada al equipo; la IA no la hace |

## 0. Situación general

| Pieza | Estado real (2026-12-06) | Evidencia |
|---|---|---|
| `main` | `3791bd4`: todos los PR fusionados; Python, Flutter (con APK) e Infra CI en verde | `ci_version_final.txt` |
| Azure | **`3791bd4` desplegado el 2026-12-06** con respaldo validado previo: 7 contenedores, `ready: true`, una sola HSTS, worker como `craftcito_worker`, 1,000 productos por zona, promociones alineadas; pedidos y usuarios conservados (602/753/349 y 0/7/0). Pendiente: `ssl=off` interno | `despliegue/verificacion.txt`, `despliegue/aplicar.log`, `despliegue/catalogo_*.txt` |
| Vercel | Web de `3791bd4` publicada el 2026-12-06 (`craftcito-ncyzqj8ov`; anterior para rollback: `craftcito-j26it5m4n`). Consulta la API de Azure (1,000 productos, 10 categorías); CORS y CSP correctos | `despliegue/vercel.txt` |
| Versión final en local | Funciona completa con la configuración de producción: compra, promociones, idempotencia, RBAC | `flujo_compra_local.txt` |

El despliegue siguió `docs/infra/DESPLIEGUE_VERSION_FINAL.md`. Desviación registrada: `sudo -v` no funciona sin terminal en la VM, así que los scripts se ejecutaron con `CRAFTCITO_DOCKER="sudo docker"` (opción prevista en `lib_docker.sh`).

## 1. Ingeniería de Datos I

| Requisito | Estado | Evidencia | Pendiente |
|---|---|---|---|
| 1. Análisis de requerimientos | EQUIPO | `docs/entrega1/01–03` | Ratificar |
| 2. Esquema, PK/FK, índices, funciones, procedimientos, triggers y CHECK | PROD | `database/001_schema.sql`; en local: 31 índices, 27 CHECK, 14 FK y el trigger de inventario por nodo | — |
| 3. Arquitectura distribuida y CAP | LAB · EQUIPO | `docs/entrega1/*` | Ratificar la postura CAP |
| 4. Fragmentación horizontal (zona) y vertical (ficha, datos sensibles), directorio | PROD | 3 fragmentos en Azure; `config.py` | — |
| Catálogo replicado: 1,000 productos únicos, 10 categorías | MAIN · DESPL | Código y local: 1,000 SKU únicos, 10 categorías, 1,000 imágenes | Paso 4 del despliegue |
| 3,000 registros de inventario (1,000 por nodo), distintos por zona | MAIN · DESPL | Local: 1,000 por nodo | Paso 4 del despliegue |
| 5a. Replicación primario-secundario | LAB | `docs/data/REPLICACION_Y_FAILOVER.md`; réplica remota Azure→Windows con 100,000 pedidos (`docs/infra/REPLICACION_REMOTA.md`) | — |
| 5b. Pérdida de nodo, partición y elección de primario | LAB | Evidencia del 2026-11-29 | Ensayarlo para la defensa |
| 5c. Réplica en producción | No existe | Solo los laboratorios | No afirmarla |
| Consistencia y concurrencia del inventario | MAIN | Trigger por nodo; 4 confirmaciones simultáneas con la misma clave crean 1 pedido (local) | — |
| Promociones alineadas entre zonas | MAIN · DESPL | Detección y reconciliación (`test_alineacion_promociones.py`, 17) | Desplegar |
| 6a. Monitoreo de nodos, conexiones y almacenamiento | PROD | `/v1/admin/metrics` | — |
| 6b. Respaldo y restauración (PostgreSQL y MongoDB) | PROD · EVID | Respaldos en Azure (`~/respaldos`, 5 carpetas); restauraciones aisladas del equipo; scripts probados en CI | Agregar la salida de la restauración |
| 6c. Recuperación tras reinicio | PROD · EVID | Reinicio real de la VM | Captura |
| 7a. Roles y mínimo privilegio | PROD | Azure: API `craftcito_api` y worker `craftcito_worker`, sin superusuario; ambos registran «Cuentas de servicio verificadas» al arrancar | — |
| 7b. TLS interno PostgreSQL (`verify-full`) | LAB | 18/18 en CI. Azure: `ssl=off` en los tres nodos | Aplicar `TLS_POSTGRES.md` tras el despliegue. **No cumplido en producción** |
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
| Catálogo: búsqueda, filtros, orden y paginación | MAIN · DESPL | Local: búsqueda + disponibles + orden por precio | Desplegar |
| Promociones y cálculos con `Decimal` | MAIN · DESPL | `test_precios.py` (14); local: 1,599.00 → 1,439.10 | Desplegar |
| Vista previa, confirmación, idempotencia y concurrencia | MAIN · DESPL | Local: 426 sin vista previa, 422 con precio del cliente, 409 si cambia el total, 4 confirmaciones simultáneas → 1 pedido | Desplegar |
| CI: pruebas, ruff, bandit y pip-audit | MAIN | Python CI de `3791bd4` en verde | — |
| OpenAPI | MAIN | `docs/api/openapi.json` (34 rutas) | — |
| Conclusiones y bibliografía | EQUIPO | — | Redactar |

## 3. Programación de Dispositivos Móviles

| Requisito (IV.c / cotejo) | Estado | Evidencia | Pendiente |
|---|---|---|---|
| Flutter, una base de código | MAIN | `mobile/craftcito_app` | — |
| Interfaces, navegación, Material, modo claro y oscuro | MAIN · DESPL | 111 pruebas de widget, contraste AA en clientes, administración y reparto; botón de tema también en la portada (corregido el 2026-12-06) | Publicar la web final |
| Formularios, eventos y validaciones | MAIN | Pruebas de widget | — |
| Estado, ciclo de vida y arquitectura | MAIN | Provider/AppState; reanudación con cámara (PR #39, `camera_resume_test.dart`) | — |
| Recursos del dispositivo y permisos | PROD (Android físico) | `docs/evidencias/movil/android/issue-19/` (8 capturas: solicitud, rechazo y prueba de cámara) | — |
| Persistencia local | LAB · EVID | sqflite y SharedPreferences; persistencia en Android confirmada por Salvador, sin captura antes/después | Captura antes/después en el APK final |
| API REST, JSON y asincronía | PROD | Web final en Vercel contra la API de Azure (`despliegue/vercel.txt`) | — |
| Android, web y escritorio | PROD (web final) · LAB (Windows) · PROD (Android físico, APK anterior) | 15 capturas de Android; build release de Windows de `3791bd4` compilado y abierto contra la API local | Capturas de Windows de los flujos [EQUIPO]; pruebas del APK final (§6) |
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
| 3. Firewall, UFW y NSG | PROD | UFW: deny de entrada; 80/443 públicos, 22 solo desde la VPN, 51820/udp. NSG verificado antes por el equipo | Postfix escucha en `0.0.0.0:25` (bloqueado por UFW y NSG): limitarlo a loopback, con autorización |
| Mínimo privilegio de FastAPI y worker | PROD | API como `craftcito_api` y worker como `craftcito_worker` (contraseñas nuevas, solo agregadas al `.env`) | — |
| Separación de credenciales | MAIN · DESPL | 46/46 en CI. En Azure los contenedores aún reciben el `.env` completo | Desplegar |
| TLS interno `verify-full` | LAB | 18/18 | No cumplido en producción |
| Cifrado en reposo | PROD · EVID | Ver 7c de Datos | Captura |
| RBAC, JWT, CORS, CSP y HSTS | PROD | Cabeceras de Vercel y del gateway; 401/403 | — |
| Seudonimización | LAB | Vistas seudonimizadas | — |
| AIDE, Fail2ban, auditd, actualizaciones | PROD | Servicios activos; base AIDE del 2026-12-01; reglas de auditd sobre SSH e identidades; Fail2ban sin bloqueos activos | — |
| Bitácoras de red y accesos | PROD · EVID | JSON del gateway, eventos de la API | Extracto sin IP completas |
| Hash, cifrado y firma | MAIN | Argon2, AES-GCM, Ed25519 | — |
| Nmap, OWASP ZAP y tráfico | PROD · EVID | Auditoría del 2026-12-01 e informe ZAP del equipo; `tcpdump` | Repetir nmap y ZAP después del despliegue |
| Secretos fuera del código | MAIN | gitleaks en CI sin fugas; en Azure el `.env` tiene permisos 600 | — |
| Marco legal (LFPDPPP) | EQUIPO | — | Redactar sin IA |

## 5. Pendientes que solo puede hacer el equipo

1. ~~Despliegue de la versión final~~: hecho el 2026-12-06 (API, web y catálogo).
2. Repetir nmap y ZAP, capturas de la web final y de Windows, y aplicar el TLS interno si hay tiempo.
3. Firmar el APK final con la llave de Salvador y probarlo en el Android físico (§6).
4. Redacción reservada: introducción, CAP, shard key, riesgos, marco legal, conclusiones y bibliografía.
5. Carta de uso de IA firmada y revisor humano en cada entrada de la bitácora.
6. Defensa individual.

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
