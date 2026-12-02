# Estado de la entrega final por materia (corte: 2026-12-02; actualizado con pruebas del equipo en Azure)

Fecha límite interna: **jueves 3 de diciembre de 2026, 20:00**. El 4 de diciembre queda reservado para
la entrega oficial e imprevistos. Requisitos tomados de los lineamientos (§IV) y de la lista de cotejo de
Móviles. Complementa `docs/data/DECISIONES.md` (PR #34), que conserva las justificaciones.

## Estados

| Código | Significado |
|---|---|
| **PROD** | Implementado y comprobado en producción |
| **LAB** | Implementado y comprobado en laboratorio o local |
| **PRUEBA** | Implementado, pero falta probarlo |
| **EVID** | Pendiente de evidencia (captura, video o salida) |
| **DOC** | Pendiente de documentación o redacción [EQUIPO] |
| **IMPL** | Pendiente de implementación |

**Prioridad:**

- **P1:** indispensable para el 3 de diciembre;
- **P2:** importante;
- **P3:** mejora opcional.

**Responsables:** Luis (LuisNoeCarretoG1) y Salvador (SalvadorAmezquita). «Propuesto» significa que
falta confirmarlo con el equipo.

## 1. Ingeniería de Datos I

| Requisito | Estado | Evidencia / componente | Issue | Responsable | Pendiente | Prio | Depende de |
|---|---|---|---|---|---|---|---|
| 1. Análisis de requerimientos | DOC | `docs/entrega1/01–03` | #1 | Luis y Salvador | Ratificarlo [EQUIPO] | P2 | — |
| 2. Esquema normalizado, PK/FK, índices, SP, funciones y triggers | PROD | `database/001_schema.sql`; trigger de inventario en las 3 zonas | — | Luis | Explicarlo en la defensa | P3 | — |
| 3. Arquitectura distribuida y CAP | LAB · DOC | `docs/entrega1/*`, PR #24 | #4 | Luis | Ratificar CP por fragmento [EQUIPO] | P1 | PR #24 |
| 4. Fragmentación y directorio | PROD | 3 fragmentos y `config.py`; catálogo con inventario distinto por zona en Azure | — | Luis | — | P3 | — |
| 5a. Replicación primario-secundario | LAB | Local con 2 secundarios; remota Azure→Windows con 100 000 pedidos (`docs/infra/REPLICACION_REMOTA.md`) | #13 | Luis y Salvador | Capturas del laboratorio remoto | P1 | — |
| 5b. Pérdida de nodo, partición y elección de primario | LAB | `docs/data/REPLICACION_Y_FAILOVER.md`, evidencia del 2026-11-29 | #13 | Luis | Ensayar la prueba en vivo | P1 | — |
| 5c. Réplica de **producción** | IMPL | No existe; solo los laboratorios | #13 | — | Fuera del alcance de la entrega; no afirmarla | P3 | — |
| 6a. Monitoreo de nodos, conexiones y almacenamiento | PROD · EVID | `/v1/admin/metrics`; el equipo monitoreó los tres nodos en Azure | — | Luis | Agregar la salida | P2 | — |
| 6b. Respaldo y recuperación de PostgreSQL | PROD · EVID | Respaldo en Azure (2026-12-01_203100). El equipo restauró Norte, Centro y Sur en un contenedor aislado y recuperó los 2 pedidos existentes. Scripts reproducibles probados en local | — | Luis | Agregar la salida al repositorio | P2 | — |
| 6b'. Respaldo y recuperación de MongoDB | PROD · EVID | El equipo hizo en Azure un `mongodump` comprimido con SHA-256 y una restauración aislada (10 documentos, 0 errores, índices restaurados) | — | Luis | Agregar la salida al repositorio | P2 | — |
| 6c. Recuperación automática tras reinicio | PROD | Reinicio real de la VM: 7 contenedores, `ready: true` y datos conservados | — | Luis | Captura (`docker compose ps` tras el reinicio) | P2 | — |
| 7a. Roles y privilegios (admin y servicio) | PROD (API y analítica) · PRUEBA (worker) | Comprobado por el equipo en Azure: la API usa `craftcito_api` sin privilegios administrativos y la analítica no ve `usuarios` ni `pedidos`. **Hallazgo:** el worker usaba superusuario y root de MongoDB. Corregido en el PR #41 (33 pruebas de permisos y 43 de separación de credenciales, locales) | — | Luis | Desplegar y comprobar el worker en Azure (`PROCEDIMIENTO_DESPLIEGUE.md` §3); agregar salidas | P1 | PR nuevo |
| 7b. TLS en tránsito a PostgreSQL | PRUEBA (solo local) | Producción tiene `ssl=off` (comprobado por el equipo). Solución reproducible con CA interna y `verify-full`, probada en local (18 pruebas): `docs/infra/TLS_POSTGRES.md` | #13 | Luis | Aplicar la fase 1 en Azure y verificar `pg_stat_ssl`. **No está cumplido** hasta eso | P2 | Despliegue principal |
| 7c. Cifrado en reposo | PROD · EVID | Disco administrado de Azure cifrado con claves de la plataforma (comprobado por el equipo) y AES-256-GCM en evidencias (`cifrado.py`) | — | Luis | Captura del cifrado del disco | P2 | — |
| 7d. Seudonimización | LAB | Vistas `v_usuarios_seudonimizados` y `v_pedidos_analitica` | — | Luis | — | P3 | — |
| 8. MongoDB analítico | PROD · PRUEBA | `mongo` y `mongo_worker` en Azure. El PR #35 no llegó a `main`; se reaplicó en el PR nuevo (`mongo_db()` → `craftcito_analytics`) | #18 | Luis | Fusionar el PR nuevo y desplegar | P1 | PR nuevo |
| Shard key | DOC | Candidata `pedido_id` hashed | #5 | Luis | Justificarla [EQUIPO] | P2 | PR #26 |
| ~100 000 registros sintéticos | LAB | Local (100 012 pedidos) y laboratorio remoto (100 000) | — | Luis | — | P3 | — |

## 2. Programación Python

| Requisito | Estado | Evidencia | Issue | Responsable | Pendiente | Prio | Depende de |
|---|---|---|---|---|---|---|---|
| 1. Módulos, venv, PEP 8 y Git | LAB | ruff en CI | — | Luis | — | P3 | — |
| 2. try/except/else/finally, excepciones propias y pytest | LAB | **117 pruebas**, cobertura 92 % (2026-12-01) | — | Luis | — | P3 | — |
| 3. JSON/CSV con *context managers* y pandas | LAB | `file_tools.py`, `clean_catalog.py` | — | Luis | — | P3 | — |
| 4. POO, SOLID y type hints | LAB · DOC | Simulador, repositorios | — | Luis | Señalar los principios en el reporte | P2 | — |
| 5. DB-API 2.0 con transacciones y pymongo | PROD | psycopg3 en la API; pymongo en el worker | #18 | Luis | Nombre unificado: PR nuevo | P2 | PR nuevo |
| 6. Tres o más gráficas Matplotlib | LAB | 4 PNG en `docs/evidencias/analisis/` | — | Luis | — | P3 | — |
| 7. Proceso de análisis | LAB | `analyze_system.py`, `conclusion.txt` | — | Luis | — | P3 | — |
| API REST con autenticación, roles y CORS | PROD | `verificar_cabeceras.sh`: CORS estricto y 401 sin token; `test_cors_y_acceso.py` | — | Luis | — | P3 | — |
| Validación de entradas (SQL/NoSQL) | LAB | Consultas parametrizadas, Pydantic y escape de `%`/`_` en la búsqueda | — | Luis | — | P3 | — |
| CI: pruebas, ruff, bandit y pip-audit | LAB | Python CI en verde | — | Luis | — | P3 | — |
| OpenAPI | LAB | `docs/api/openapi.json` (28 rutas) | — | Luis | — | P3 | PR #33 |
| Conclusiones y bibliografía | DOC | — | — | Equipo | Redactar [EQUIPO] | P1 | — |

## 3. Programación de Dispositivos Móviles

| Requisito (IV.c / cotejo) | Estado | Evidencia | Issue | Responsable | Pendiente | Prio | Depende de |
|---|---|---|---|---|---|---|---|
| Flutter, una base de código (7 pts) | LAB | `mobile/craftcito_app` | — | Luis y Salvador | — | P3 | — |
| Interfaces, navegación y Material (10) | PROD (web) | Vercel | #29 | Luis | Capturas por plataforma | P1 | PR #30 |
| Formularios, eventos y validaciones (9) | LAB | Pruebas de widgets | — | Luis | — | P3 | — |
| Estado, ciclo de vida y arquitectura (11) | LAB | Provider/AppState, `refreshStock` cada 30 s | — | Luis | — | P3 | — |
| Recursos del dispositivo y permisos (8) | PRUEBA · EVID | Cámara/galería con rechazo y alternativa | #19 | Salvador | Video en Android físico (aceptar y rechazar) | P1 | APK |
| Persistencia local (12) | LAB · EVID | sqflite (Android), SharedPreferences (web) | #19 | Salvador | Cerrar y reabrir la app en Android | P1 | APK |
| API REST, JSON y asincronía (14) | PROD (web) | Catálogo, pedidos y seguimiento contra Azure | — | Luis | Captura sin red / error de conexión | P2 | — |
| Android, web y escritorio (8) | PROD (web) · EVID | Web publicada; Windows y Android sin evidencia | #19, #20 | Salvador | Ejecutable de Windows y Android | P1 | APK |
| Compilación y publicación (6) | PRUEBA | APK en CI (`android-apk` en verde en el PR #33); APK **firmado**: CI del PR #25 falla | #23 | Salvador | Corregir el PR #25 (solución comentada) | P1 | — |
| Mapa en la web (seguimiento y repartidor) | PRUEBA | **Bloqueado por la CSP de Vercel**; corregido en este PR | — | Luis | Publicar en Vercel y capturar el mapa | P1 | Este PR |
| GitHub y trazabilidad (5) | LAB | Issues, PR, ramas, bitácora de IA | #9 | Ambos | Revisiones de Salvador en los PR | P1 | — |
| Contribución individual (10) | EVID | Riesgo: casi todo el código es de Luis | — | Salvador | Commits y revisiones propios (#19, #20, #22, #23, #25) | P1 | — |
| Pruebas funcionales en 3 plataformas | EVID | — | #19, #20, #22 | Salvador y Luis | Tabla de casos con captura por plataforma | P1 | APK, Windows |
| Bosquejos | DOC | PR #27 | #6 | Ambos | Aprobación | P2 | PR #27 |

## 4. Seguridad en Sistemas de Cómputo I

| Requisito | Estado | Evidencia | Issue | Responsable | Pendiente | Prio | Depende de |
|---|---|---|---|---|---|---|---|
| 1. Riesgos CIA (incluida la IA) | DOC | PR #28 | #7 | Ambos | Ratificar [EQUIPO] | P1 | PR #28 |
| 2a. HTTPS con TLS | PROD · EVID | Let's Encrypt (vence 2027-03-01); renovación simulada correcta; OpenSSL: TLS 1.3, `TLS_AES_256_GCM_SHA384`, ECDSA, X25519, `Verification OK` (equipo) | — | Luis | Agregar la salida de OpenSSL y la captura de `--dry-run` | P2 | — |
| 2b. SSH solo con llaves | PROD · EVID | Ed25519; 22/tcp filtrado en internet | — | Luis | Captura de `sshd -T` (passwordauthentication no) | P2 | — |
| 2c. VPN | PROD · EVID | WireGuard; SSH y réplica por la VPN; `tcpdump` con dos capturas de 15 paquetes bidireccionales (equipo) | — | Luis | Agregar `wg show` y las capturas | P2 | — |
| 3. Firewall, ACL, puertos mínimos y roles en la API | PROD · EVID | nmap: solo 80/443 públicos. El equipo verificó UFW, los puertos TCP y UDP del servidor y el NSG (solo 80/TCP, 443/TCP y 51820/UDP de entrada pública). Roles probados | — | Luis | Agregar las capturas de UFW, `ss` y NSG | P2 | — |
| 4. Bitácoras de red y accesos | PROD · EVID | JSON del gateway, `login_fallido` y auditd: el equipo comprobó que registra escritura y cambio de permisos con usuario, proceso y fecha | — | Luis | Extractos de producción (sin IP reales completas) | P2 | — |
| 5. Hash, cifrado simétrico y firma | LAB | pwdlib (Argon2), AES-GCM, Ed25519 | — | Luis | — | P3 | — |
| 6. Hardening, IDS y tráfico | PROD · EVID | Pruebas del equipo en Azure: AIDE; Fail2ban (5/5, bloqueo y desbloqueo, 4/600/3600); auditd; actualizaciones automáticas; **`tcpdump` en la VM** (HTTPS 20 paquetes, PostgreSQL 20, 0 descartados) y PCAP HTTPS de 50 paquetes leído (auditoría §9 y §10) | — | Luis | Agregar las salidas y el PCAP (sin datos de usuarios) | P2 | — |
| 7. Hackeo ético (nmap, ZAP) | PROD · PRUEBA | Auditoría con matriz de 9 alertas; informe HTML oficial de ZAP generado por el equipo (0/2/2/5); riesgos D1–D3 aprobados | — | Ambos | Agregar el informe HTML y las capturas de nmap; aplicar las correcciones y repetir ZAP y nmap con fecha | P1 | PR #36 y este PR |
| Marco legal (LFPDPPP) | DOC | — | #21 | Luis | Redactar sin IA [EQUIPO] | P1 | — |
| Secretos fuera del código | LAB | gitleaks sin fugas; `.env` y `.dockerignore` | — | Luis | — | P3 | — |
| Actualizaciones de seguridad del SO | PROD · EVID | `unattended-upgrades` activo y temporizadores configurados (reportado por el equipo) | — | Luis | Agregar la salida | P3 | — |
| Riesgos residuales web (CSP de estilos, `sessionStorage`, CORS `*` en estáticos) | DOC ✅ | Aprobados por el equipo como D1–D3 (auditoría §8) | — | Equipo | Mejoras después de la entrega | P3 | — |

## 4b. Ampliación comercial: catálogo de 1,000 productos, promociones, vista previa y UX

Detalle técnico, comandos y rollback en `docs/CATALOGO_PROMOCIONES_CHECKOUT.md`. Estados de esta tabla:
**Implementado** (código en la rama), **Probado localmente** (pruebas automáticas o ensayo local),
**Integrado** (fusionado en `main`), **Desplegado** (Azure/Vercel), **Verificado en producción**,
**Pendiente**. Nada de esta sección está integrado ni desplegado todavía.

| Requisito | Materia | Estado | Evidencia | Pendiente |
|---|---|---|---|---|
| 1,000 productos en 10 categorías (952 nuevos), SKU y nombres únicos, ficha completa, sin certificaciones | Datos / Python | Implementado · Probado localmente | `catalogo_variantes.py`; `test_catalogo_demo.py` (10) | Revisión del equipo; integración |
| 1,000 imágenes SVG propias con respaldo | Móviles | Implementado · Probado localmente | `assets/productos/` (1,000, < 8 KB); prueba de imágenes huérfanas | Publicar la app antes de **cargar el catálogo** (orden completo en §7) |
| 3,000 registros de inventario, niveles distintos por zona, sin reiniciar existencias | Datos | Implementado · Probado localmente | Carga local: +952 por zona, 2.ª corrida +0, 100,011 pedidos conservados | Carga en producción (equipo, con autorización) |
| Carga segura: simulacro, `--apply`, `--verify`, idempotente, transacción por zona, cuenta admin | Datos / Seguridad | Implementado · Probado localmente | `scripts/catalogo_demo.py`; `test_catalogo_demo_integracion.py` | — |
| Promociones con Decimal, vigencia, no acumulación, 0 < % ≤ 90, replicadas en 3 zonas | Python / Datos | Implementado · Probado localmente | `test_precios.py` (14); detección y reconciliación entre zonas: `test_alineacion_promociones.py` (17) | — |
| Promoción inicial 10 % en Bombas de agua | Python | Implementado · Probado localmente | Migración idempotente; visible en catálogo, ficha, carrito, vista previa, historial y métricas | Desplegar |
| Panel de promociones (RBAC admin) y bitácora de seguridad | Seguridad / Móviles | Implementado · Probado localmente | `require_admin`; 401/403 probados; eventos `promocion_*` | Capturas |
| Cotización sin efectos y confirmación idempotente con revalidación (campos obligatorios) | Python / Datos | Implementado · Probado localmente | `test_promociones_pedidos_integracion.py` (30), incluida concurrencia; apps anteriores: 426 | Publicar la web junto con la API |
| Vista previa del pedido (Carrito → Destino → Vista previa → Confirmación) | Móviles | Implementado · Probado localmente | `checkout_preview_test.dart` (8) | Capturas |
| Modo oscuro WCAG AA en todas las áreas (cliente, administración y reparto), tema persistente | Móviles | Implementado · Probado localmente | `CraftColorsTheme`; `textContrastGuideline` en claro y oscuro; `staff_dark_mode_test.dart` (12) | Revisión visual en Android físico |
| Logo al inicio, flechas con respaldo, botón Atrás, sin callejones | Móviles | Implementado · Probado localmente | `theme_navigation_test.dart` | Probar Atrás en Android físico |
| Responsivo (incluida la barra superior de Windows) | Móviles | Implementado · Probado localmente | 18 combinaciones de tamaño sin desbordes; build Windows release | Captura en Windows |
| Rendimiento con 1,000 productos | Datos | Probado localmente | `medir_catalogo.py`: p95 ≤ 176 ms (HTTP local), 7.3 ms en PostgreSQL | Medición en un entorno autorizado |
| Compatibilidad con mínimo privilegio, Outbox, CORS/CSP/HSTS, JWT, CI | Seguridad | Probado localmente | `test_minimo_privilegio.sh` 38/38; `test_separacion_credenciales.sh` 46/46; pytest 218; bandit y pip-audit limpios | CI del PR |
| Compilaciones | Móviles | Probado localmente | `flutter build web` y `flutter build windows` correctos | APK en GitHub Actions; Android físico |
| Despliegue en Azure/Vercel y carga en producción | Comunes | **Pendiente** | — | Lo ejecuta el equipo con un SHA aprobado |

## 5. Comunes

| Actividad | Estado | Responsable | Prio | Depende de |
|---|---|---|---|---|
| Revisar y aprobar el PR de mínimo privilegio, nombre de MongoDB y TLS preparado (los PR #24–#37 ya están fusionados en `main`) | Pendiente | Salvador | P1 | — |
| Desplegar en Azure un SHA exacto de `main` y publicar en Vercel (`docs/infra/PROCEDIMIENTO_DESPLIEGUE.md`); después, opcionalmente, TLS interno (`docs/infra/TLS_POSTGRES.md`) | Pendiente | Luis (con WireGuard) | P1 | Aprobación del PR nuevo |
| Revisar el PR de catálogo masivo, promociones y vista previa; publicar la app y luego cargar el catálogo (`CATALOGO_PROMOCIONES_CHECKOUT.md` §7) | Pendiente | Salvador (revisión), Luis (despliegue) | P1 | PR de mínimo privilegio |
| Carta de uso de IA firmada | DOC | Ambos (#8) | P1 | — |
| Reporte técnico: introducción, conclusiones, bibliografía e integrantes | DOC [EQUIPO] | Ambos | P1 | Evidencias |
| Bitácora de IA: revisor humano por entrada | DOC | Salvador | P2 | Revisiones |
| Preparar la defensa individual | — | Cada uno | P2 | — |

## 6. Orden recomendado hasta el 3 de diciembre

1. **2 dic, mañana:**
   - Salvador revisa y aprueba los PR en cadena (#30→#36 y este) y corrige el #25.
   - Luis aplica en Azure (`OPERACION_PRODUCCION.md` §5) y publica en Vercel.
2. **2 dic, tarde:**
   - Repetir `verificar_cabeceras.sh`, ZAP y nmap.
   - Subir al repositorio las salidas de las pruebas ya hechas en Azure (restauración, MongoDB, AIDE, Fail2ban, auditd, UFW/NSG, informe ZAP).
   - Tomar las capturas de seguridad (§7 de la auditoría) y de la réplica remota.
3. **3 dic, mañana:**
   - Evidencias de Android (APK firmado, permisos, persistencia y simulador) y de Windows.
   - Tabla de pruebas en las 3 plataformas.
4. **3 dic, tarde:**
   - Redactar CAP, shard key, riesgos, marco legal y conclusiones [EQUIPO].
   - Firmar la carta de IA.
   - **19:00–20:00:** revisión final.

Mejoras **opcionales** (no bloquean la entrega):

- nonce de CSP;
- cookies `HttpOnly` con la API en el mismo sitio;
- renovación por webroot;
- despliegue de la web con Actions;
- TLS propio de PostgreSQL en el laboratorio.
