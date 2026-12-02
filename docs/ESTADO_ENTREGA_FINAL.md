# Estado de la entrega final por materia (corte: 2026-12-01, noche; actualizado con pruebas del equipo en Azure)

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
| 6a. Monitoreo de nodos, conexiones y almacenamiento | LAB · EVID | `/v1/admin/metrics` | — | Propuesto: Luis | Captura en producción | P2 | — |
| 6b. Respaldo y recuperación de PostgreSQL | PROD · EVID | Respaldo en Azure (2026-12-01_203100). El equipo restauró Norte, Centro y Sur en un contenedor aislado y recuperó los 2 pedidos existentes. Scripts reproducibles probados en local | — | Luis | Agregar la salida al repositorio | P2 | — |
| 6b'. Respaldo y recuperación de MongoDB | PROD · EVID | El equipo hizo en Azure un `mongodump` comprimido con SHA-256 y una restauración aislada (10 documentos, 0 errores, índices restaurados) | — | Luis | Agregar la salida al repositorio | P2 | — |
| 6c. Recuperación automática tras reinicio | PROD | Reinicio real de la VM: 7 contenedores, `ready: true` y datos conservados | — | Luis | Captura (`docker compose ps` tras el reinicio) | P2 | — |
| 7a. Roles y privilegios (admin y servicio) | LAB · EVID | `002_seguridad.sql`, `privilegios_bd.md` | — | Luis | Captura en Azure de que la API usa la cuenta de servicio | P2 | — |
| 7b. TLS en tránsito a PostgreSQL | IMPL | Hoy van en la red interna de Docker y por WireGuard + SSH en el laboratorio | #13 | Luis | `ssl=on` con certificado propio o justificarlo [EQUIPO] | P2 | — |
| 7c. Cifrado en reposo | PRUEBA | AES-256-GCM en evidencias (`cifrado.py`) | — | Luis | Volumen cifrado o justificación (Azure cifra el disco administrado por omisión: documentarlo con captura) | P2 | — |
| 7d. Seudonimización | LAB | Vistas `v_usuarios_seudonimizados` y `v_pedidos_analitica` | — | Luis | — | P3 | — |
| 8. MongoDB analítico | PROD · PRUEBA | `mongo` y `mongo_worker` en Azure | #18 | Luis | Fusionar PR #35 (nombre unificado) | P1 | PR #26 |
| Shard key | DOC | Candidata `pedido_id` hashed | #5 | Luis | Justificarla [EQUIPO] | P2 | PR #26 |
| ~100 000 registros sintéticos | LAB | Local (100 012 pedidos) y laboratorio remoto (100 000) | — | Luis | — | P3 | — |

## 2. Programación Python

| Requisito | Estado | Evidencia | Issue | Responsable | Pendiente | Prio | Depende de |
|---|---|---|---|---|---|---|---|
| 1. Módulos, venv, PEP 8 y Git | LAB | ruff en CI | — | Luis | — | P3 | — |
| 2. try/except/else/finally, excepciones propias y pytest | LAB | **117 pruebas**, cobertura 92 % (2026-12-01) | — | Luis | — | P3 | — |
| 3. JSON/CSV con *context managers* y pandas | LAB | `file_tools.py`, `clean_catalog.py` | — | Luis | — | P3 | — |
| 4. POO, SOLID y type hints | LAB · DOC | Simulador, repositorios | — | Luis | Señalar los principios en el reporte | P2 | — |
| 5. DB-API 2.0 con transacciones y pymongo | PROD | psycopg3 en la API; pymongo en el worker | #18 | Luis | PR #35 | P1 | — |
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
| 2a. HTTPS con TLS | PROD | Let's Encrypt (vence 2027-03-01); renovación simulada correcta | — | Luis | Captura del candado y de `--dry-run` | P2 | — |
| 2b. SSH solo con llaves | PROD · EVID | Ed25519; 22/tcp filtrado en internet | — | Luis | Captura de `sshd -T` (passwordauthentication no) | P2 | — |
| 2c. VPN | PROD · EVID | WireGuard; SSH y réplica por la VPN | — | Luis | Captura de `wg show` | P2 | — |
| 3. Firewall, ACL, puertos mínimos y roles en la API | PROD · EVID | nmap: solo 80/443 públicos. El equipo verificó UFW, los puertos TCP y UDP del servidor y el NSG (solo 80/TCP, 443/TCP y 51820/UDP de entrada pública). Roles probados | — | Luis | Agregar las capturas de UFW, `ss` y NSG | P2 | — |
| 4. Bitácoras de red y accesos | PROD · EVID | JSON del gateway, `login_fallido` y auditd: el equipo comprobó que registra escritura y cambio de permisos con usuario, proceso y fecha | — | Luis | Extractos de producción (sin IP reales completas) | P2 | — |
| 5. Hash, cifrado simétrico y firma | LAB | pwdlib (Argon2), AES-GCM, Ed25519 | — | Luis | — | P3 | — |
| 6. Hardening, IDS y tráfico | PROD · EVID | Pruebas del equipo en Azure: AIDE con línea base y detección de cambios; Fail2ban con 5/5 intentos detectados, bloqueo y desbloqueo de 192.0.2.123 y política 4/600/3600; auditd; actualizaciones automáticas activas (auditoría §9) | — | Luis | Agregar las salidas de esas pruebas y una captura `tcpdump` **en la VM** (la actual es local) | P1 | — |
| 7. Hackeo ético (nmap, ZAP) | PROD · PRUEBA | Auditoría con matriz de 9 alertas; informe HTML oficial de ZAP generado por el equipo (0/2/2/5); riesgos D1–D3 aprobados | — | Ambos | Agregar el informe HTML y las capturas de nmap; aplicar las correcciones y repetir ZAP y nmap con fecha | P1 | PR #36 y este PR |
| Marco legal (LFPDPPP) | DOC | — | #21 | Luis | Redactar sin IA [EQUIPO] | P1 | — |
| Secretos fuera del código | LAB | gitleaks sin fugas; `.env` y `.dockerignore` | — | Luis | — | P3 | — |
| Actualizaciones de seguridad del SO | PROD · EVID | `unattended-upgrades` activo y temporizadores configurados (reportado por el equipo) | — | Luis | Agregar la salida | P3 | — |
| Riesgos residuales web (CSP de estilos, `sessionStorage`, CORS `*` en estáticos) | DOC ✅ | Aprobados por el equipo como D1–D3 (auditoría §8) | — | Equipo | Mejoras después de la entrega | P3 | — |

## 5. Comunes

| Actividad | Estado | Responsable | Prio | Depende de |
|---|---|---|---|---|
| Revisar y aprobar la cadena #30 → #31 → #32 → #33 → #36 → este PR, más #24, #26–#28, #34 y #35 | Pendiente (ningún PR tiene revisión todavía) | Salvador | P1 | — |
| Aplicar en Azure el PR #36 y este PR y publicar en Vercel (`docs/infra/PROCEDIMIENTO_DESPLIEGUE_PR37.md`) | Pendiente | Luis (con WireGuard) | P1 | Aprobación |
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
