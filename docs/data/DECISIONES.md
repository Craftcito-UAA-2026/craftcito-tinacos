# Decisiones de diseño y estado del proyecto

Actualizado el 2026-12-01 a partir del código, las pruebas, los Issues y los PR del repositorio.
Las secciones 1 a 3 conservan las justificaciones técnicas originales. Donde el estado cambió,
se agrega una nota **Actualización** sin borrar lo anterior. Las secciones 4 a 7 reemplazan la
lista de pendientes antigua.

> **Las decisiones son propuestas hasta que el equipo las ratifique.** Los lineamientos (§5.2)
> no permiten delegar a la IA la fragmentación, la shard key, la postura CAP ni el análisis de
> riesgos: el equipo debe revisarlas, justificarlas con datos del sistema y defenderlas.

---

## 1. Fragmentación

- 3 fragmentos físicos PostgreSQL: `pg_norte` / `pg_centro` / `pg_sur`.
- Directorio explícito en `backend/app/config.py`, DSNs por zona.
- Sucursales ficticias por zona, ID 1 en cada nodo.
- Pedidos, inventario, detalles, pagos simulados y entregas quedan en su fragmento.
- Productos y categorías se siembran con el mismo catálogo en todos los nodos. **No hay sincronización continua del catálogo**.
  - **Actualización:** el catálogo ampliado (`scripts/catalogo_demo.py`, PR #33) se carga en los tres nodos con la misma ficha y **existencias distintas por zona**. Sigue sin haber sincronización continua: un cambio de precio en un nodo no se propaga a los demás.
- La autoridad de usuarios es `pg_centro`. Los usuarios no tienen FK transfrontera automática desde otros fragmentos; la identidad se valida en la API.

## 2. Consistencia y CAP

Se busca **consistencia transaccional para inventario en cada fragmento**. La confirmación escribe un pedido, detalles, pago simulado, entrega y outbox en una sola transacción. El trigger `trg_descuento_inventario` realiza `UPDATE ... WHERE existencias >= cantidad`. Si no alcanza, genera excepción y se revierte la operación. Esta prueba aún debe ejercitarse en PostgreSQL real bajo concurrencia.

- **Actualización:** ya existe `tests/test_postgres_concurrency.py`, que corre contra los tres PostgreSQL efímeros en CI. Las pruebas del catálogo también comprueban el descuento hasta agotar y el rechazo con 409 sin pedido parcial.

Con replicación futura se priorizará consistencia por fragmento frente a disponibilidad de escrituras en particiones de red. Todavía no se puede afirmar consenso, promoción segura ni réplicas sincronizadas.

- **Actualización:** el laboratorio `infra/replicacion` (1 primario + 2 réplicas con quórum `ANY 1`, árbitro y fencing) se probó **en un solo equipo**. Evidencia en `docs/evidencias/replicacion/20261129-103401/reporte.md`:
  - elección de nuevo primario en 18 s;
  - reincorporación del nodo caído como secundario;
  - partición de red en la que el nodo aislado no confirma escrituras y queda en solo lectura.

  Esto respalda la postura **CP por fragmento**, pero **falta repetirlo con una réplica en otra máquina por VPN** (Issue #13). La regla de elección (mayor LSN) y el quórum los debe ratificar el equipo.

## 3. Requisitos SQL ya expresados como código

- PK y FK, CHECK, índices, función `fn_stock_disponible`, procedimiento `sp_ajustar_inventario`, trigger `trg_descuento_inventario`.
- Monitoreo inicial por consulta `pg_stat_activity` y `pg_database_size`.
- `eventos_outbox` para transmisión eventual a MongoDB, reintentos e idempotencia.
- **Actualización:** las columnas de ficha de producto (`descripcion`, `marca`, `imagen` con CHECK, `especificaciones`) se agregan con migración aditiva (PR #33).

**Aviso:** MongoDB tiene un solo contenedor en este MVP; no confundir analítica con sharding ni con replica set.

---

## 4. Cómo leer el estado

| Marca | Significado |
|---|---|
| ✅ **Código terminado** | Implementado y probado en local o CI. No implica evidencia en producción. |
| 🟡 **Falta comprobar en producción** | Implementado y probado en local; falta ejecutarlo o capturarlo en Azure, Vercel o el dispositivo real. |
| 📸 **Evidencia pendiente** | El código existe; falta la captura, el video o la salida de comandos para la entrega. |
| 📝 **Documentación pendiente** | Falta redactar o ratificar el texto. Si dice [EQUIPO], no se delega a la IA (§5.2). |
| ❌ **Código pendiente** | Aún no está implementado. |

**Responsables:**

- Cuando la actividad tiene Issue, el responsable es el asignado en GitHub.
- «Propuesto» indica una sugerencia que el equipo debe confirmar.
- Solo aparecen dos integrantes en el repositorio (Luis Noé Carreto Gómez y Salvador
  Amezquita). Si el equipo tiene más miembros, falta asignarles actividades: los lineamientos
  piden que cada uno sea responsable principal de al menos un componente.

**Importante:** producción (Azure + Vercel) se desplegó desde `feature/seguridad-internet`, que **no está fusionada en `main`**. Mientras no se aprueben los PR de la sección 5, `main` no refleja lo que está publicado.

## 5. PR pendientes de aprobación y fusión (prioridad 0: bloquea lo demás)

Ningún PR abierto tiene revisiones. Ninguno se fusiona sin la aprobación de un integrante distinto al autor.

| Orden | PR | Contenido | Base | Autor | Revisor | Estado de CI | Depende de |
|---:|---|---|---|---|---|---|---|
| 1 | #30 | Diseño web: logo, portada, modo oscuro (Issue #29) | `main` | Luis | Salvador | ✅ | — |
| 2 | #31 | Simulador de entregas (Issue #14) | `feature/diseno-web` | Luis | Salvador | ✅ | #30 |
| 3 | #32 | Seguridad para internet (VM + Vercel) | `feature/issue-14-simulador` | Luis | Salvador | ✅ | #31 |
| 4 | #33 | Catálogo ampliado e inventario por zona | `feature/seguridad-internet` | Luis | Salvador | ✅ | #32 |
| — | #24 | Entrega 1: nodos, replicación y CAP (Issue #4) | `main` | Luis | Salvador | ✅ | — |
| — | #26 | Entrega 1: MongoDB y shard key candidata (Issue #5) | `main` | Luis | Salvador | ✅ | — |
| — | #27 | Entrega 1: bosquejos Flutter (Issue #6) | `main` | Luis | Salvador | ✅ | — |
| — | #28 | Entrega 1: riesgos CIA (Issue #7) | `main` | Luis | Salvador | ✅ | — |
| — | #25 | APK release firmado (Issue #23) | `main` | Salvador | Luis | ❌ falla `android-apk` | Corregir CI primero |

Al fusionar la cadena #30 → #33 se debe cambiar la base de cada PR siguiente a `main`, o fusionarlos en orden. Los Issues se cierran solo después de verificar la actividad (lineamientos §VI.5).

---

## 6. Pendientes por materia

Prioridades:

- **P1:** necesario para la entrega final y desbloqueado.
- **P2:** depende de algo de P0 o P1.
- **P3:** mejora o preparación de la defensa.

### 6.1 Ingeniería de Datos I

| Prio | Requisito (lineamientos IV.a) | Estado | Qué falta | Responsable | Depende de |
|---|---|---|---|---|---|
| P1 | 1. Análisis de requerimientos | 📝 | Está en `docs/entrega1/01–03`; falta que el equipo lo ratifique | Luis y Salvador (Issue #1) | — |
| P1 | 2. Esquema normalizado, SP, funciones, triggers | ✅ | Nada de código; explicarlo en la defensa | Luis (Issues #2 y #10, cerrados) | — |
| P1 | 3. Arquitectura distribuida y postura CAP | ✅ (laboratorio) · 📝 [EQUIPO] | Ratificar CP por fragmento, quórum y regla de elección | Luis (Issue #4, PR #24) | PR #24 |
| P1 | 4. Fragmentación y directorio | ✅ · 📝 | Está en `docs/entrega1/03`; falta ratificarlo [EQUIPO] | Luis (Issue #3, cerrado) | — |
| P2 | 5. Replicación y prueba de pérdida de nodo y partición | ✅ en un equipo · ❌ nodo remoto · 📸 | Réplica en otra VM o equipo por WireGuard; repetir `prueba_failover.sh`; ensayar la prueba en vivo | Luis y Salvador (Issue #13) | WireGuard en Azure |
| P2 | 6. Monitoreo y respaldo/recuperación | ✅ local · 🟡 | Capturar `/v1/admin/metrics` y un respaldo `pg_dump` con su restauración **en Azure** | Propuesto: Luis | PR #32 aprobado |
| P2 | 7a. Usuarios, roles y privilegios | ✅ · 🟡 | `002_seguridad.sql` y evidencia local en `privilegios_bd.md`; comprobar en Azure que la API usa la cuenta de servicio | Propuesto: Luis | — |
| P2 | 7b. TLS en tránsito a PostgreSQL | ❌ | Certificados de servidor, `ssl=on` y `DB_SSLMODE=verify-full`. `require` cifra pero no verifica identidad | Propuesto: Luis | Réplica remota (Issue #13) |
| P2 | 7c. Cifrado en reposo | 🟡 parcial · ❌ volumen | Evidencias cifradas con AES-256-GCM (`cifrado.py`); falta cifrar el volumen de la base o justificar la alternativa | Propuesto: Luis | — |
| P1 | 7d. Seudonimización | ✅ | Vistas `v_usuarios_seudonimizados` y `v_pedidos_analitica` | Luis | — |
| P1 | 8. MongoDB analítico | ✅ · ❌ nombres | Unificar `craftcito_analytics` (`dispatch_outbox.py`) y `craftcito_analitica` (`analyze_system.py`) | Luis (Issue #18) | — |
| P2 | Shard key de MongoDB | 📝 [EQUIPO] | Candidata `pedido_id` hashed; justificarla (Issue #5, PR #26) | Luis | PR #26 |
| P1 | Carga de ~100 000 registros | ✅ | `cargar_pedidos_sinteticos.py` (100 000 pedidos en el entorno local) | Luis (Issue #12, cerrado) | — |
| P2 | Catálogo ampliado en producción | 🟡 | Aplicar `catalogo_demo.py --apply` en Azure (`docs/CATALOGO_INVENTARIO.md` §7) | Propuesto: Luis | PR #33 aprobado |

### 6.2 Programación Python

| Prio | Requisito (IV.b) | Estado | Qué falta | Responsable | Depende de |
|---|---|---|---|---|---|
| P3 | 1. Módulos, paquetes, venv, PEP 8, Git | ✅ | ruff en CI | Luis | — |
| P3 | 2. try/except/else/finally, excepciones propias, pytest | ✅ | 96 pruebas con BD, 92 % de cobertura (mínimo exigido: 60 %) | Luis | — |
| P3 | 3. JSON y CSV con context managers; pandas | ✅ | `file_tools.py`, `clean_catalog.py` | Luis | — |
| P3 | 4. POO, SOLID, type hints | ✅ · 📝 | Señalar en el reporte dónde se aplica cada principio | Propuesto: Luis | — |
| P1 | 5. DB-API 2.0 con transacciones; pymongo | ✅ · ❌ nombres | Igual que Issue #18 | Luis (Issue #18) | — |
| P3 | 6. Tres o más gráficas Matplotlib | ✅ | 4 gráficas en `docs/evidencias/analisis/` | Luis | — |
| P3 | 7. Proceso de análisis | ✅ | `analyze_system.py` y `conclusion.txt` | Luis | — |
| P3 | Integración continua: pruebas, ruff, bandit, pip-audit | ✅ | — | Luis | — |
| P2 | Documentación OpenAPI | 🟡 | En producción `/docs` está oculto a propósito; falta exportar `openapi.json` al repositorio como evidencia | Propuesto: Luis | — |
| P2 | Reporte: conclusiones y bibliografía de Python | 📝 [EQUIPO] | Redactar | Equipo | — |

### 6.3 Programación de Dispositivos Móviles

| Prio | Requisito (IV.c y lista de cotejo) | Estado | Qué falta | Responsable | Depende de |
|---|---|---|---|---|---|
| P1 | APK release firmado | ❌ CI falla | Corregir el job `android-apk` del PR #25 | Salvador (Issue #23) | — |
| P1 | Evidencia en Android físico: cámara aceptando y rechazando el permiso, persistencia al cerrar y reabrir, modo sin red | ✅ código · 📸 | Video o capturas en el teléfono | Salvador (Issue #19) | APK (#25) |
| P1 | Simulador como repartidor en Android | ✅ código · 📸 | Probarlo en el teléfono contra la API publicada | Salvador (Issue #22) | APK, PR #31 |
| P1 | Ejecutable nativo de Windows | ✅ código · 📸 | Build release, carpeta distribuible y capturas | Salvador (Issue #20) | — |
| P2 | Web publicada (`craftcito.vercel.app`) | 🟡 | Volver a publicar con el catálogo nuevo; capturas en producción | Propuesto: Luis | PR #33 |
| P2 | Pruebas funcionales en las 3 plataformas (navegación, captura, API, adaptación) | 📸 | Tabla de casos con resultado y captura por plataforma | Salvador y Luis | Los 4 puntos anteriores |
| P3 | Interfaces, formularios, estado, ciclo de vida, persistencia, API | ✅ | 48 pruebas de widgets; explicar en la defensa | Luis y Salvador | — |
| P2 | Bosquejos por plataforma | 📝 | En PR #27; falta aprobación | Luis y Salvador (Issue #6) | PR #27 |

### 6.4 Seguridad en Sistemas de Cómputo I

| Prio | Requisito (IV.d) | Estado | Qué falta | Responsable | Depende de |
|---|---|---|---|---|---|
| P1 | 1. Análisis de riesgos CIA (incluida la IA) | 📝 | En PR #28; ratificarlo [EQUIPO] | Luis y Salvador (Issue #7) | PR #28 |
| P1 | 2. HTTPS con Let's Encrypt, SSH con llaves, VPN WireGuard | 🟡 | Se reporta en marcha en Azure; falta guardar evidencia: certificado válido, `sshd -T` sin contraseña, `wg show` | Propuesto: Luis | — |
| P1 | 3. Firewall, NAT, ACL, puertos mínimos y roles en la API | ✅ código · 🟡 | `ufw status verbose`, reglas del NSG de Azure y `nmap` externo que muestre solo 80, 443 y 51820/udp | Propuesto: Luis | — |
| P2 | 4. Bitácoras de red y de accesos | ✅ local · 🟡 | Extracto de la bitácora JSON del gateway y de `login_fallido` en producción | Propuesto: Luis | — |
| P3 | 5. Hash de contraseñas (pwdlib), cifrado simétrico (AES-GCM), firma de respaldos | ✅ | `test_cifrado.py` y `test_firma_respaldo.py`; explicar en la defensa | Luis | — |
| P1 | 6. Hardening, IDS y análisis de tráfico | ✅ script · 🟡 · 📸 | En Azure: salida de `verificar_nodo.sh` (UFW, fail2ban, AIDE, auditd) y captura `tcpdump`. La captura actual es local | Propuesto: Luis | — |
| P1 | 7. Hackeo ético (nmap, OWASP ZAP) | ✅ local · 🟡 | Repetirlo contra `craftcito.duckdns.org` y `craftcito.vercel.app`; documentar hallazgos y correcciones | Propuesto: Luis y Salvador | — |
| P1 | Marco legal (LFPDPPP, aviso de privacidad) | 📝 [EQUIPO] | Redactar sin IA | Luis (Issue #21) | — |
| P3 | Riesgo local: PostgreSQL ajeno al proyecto en `0.0.0.0:5432` | ❌ | Cerrarlo o filtrarlo en el equipo de desarrollo | Luis | — |
| P2 | Despliegue automático (GitHub Actions) | 📝 evaluado | Solo evaluado (`CATALOGO_INVENTARIO.md` §8); no se activa sin autorización | Luis | Autorización |

## 7. Pendientes comunes (GitHub, reporte y defensa)

| Prio | Actividad | Estado | Responsable | Depende de |
|---|---|---|---|---|
| P0 | Revisar y fusionar los PR de la sección 5 | Pendiente | Salvador (revisa los de Luis) · Luis (revisa #25) | — |
| P1 | Carta de acuerdo de uso de IA firmada por todos | 📝 | Luis y Salvador (Issue #8) | — |
| P1 | Profesores con rol Admin aceptado; Issues con etiquetas; Project al día | Verificar | Luis y Salvador (Issue #9) | — |
| P1 | Cerrar los Issues de Entrega 1 (#1, #4–#9) al fusionar sus PR | Pendiente | Asignados | P0 |
| P2 | `README.md` con las responsabilidades de cada integrante | 📝 [EQUIPO] | Equipo | — |
| P2 | Reporte técnico: introducción, conclusiones y bibliografía por materia; integrantes y componente que defiende cada uno | 📝 [EQUIPO] | Equipo | Evidencias de §6 |
| P2 | Bitácora de IA: nombrar al revisor humano de cada entrada (hoy dice «pendiente») | 📝 | Salvador como revisor | P0 |
| P3 | Defensa individual: explicar el componente propio, cambio pequeño en vivo, diagnóstico de una falla | Preparación | Cada integrante | — |
| P3 | Contribución individual equilibrada: commits, PR y revisiones de cada integrante | Riesgo actual: casi todo el código es de Luis | Equipo | — |

## 8. Orden sugerido

1. **P0:** Salvador aprueba #30 → #31 → #32 → #33 y los de documentación; Salvador corrige el CI de #25 y Luis lo revisa.
2. **P1 en paralelo:**
   - Salvador: APK, Windows y pruebas en Android (#19, #20, #22, #23).
   - Luis: evidencias de seguridad y datos en Azure, y el Issue #18.
3. **P2:**
   - Aplicar el catálogo en producción y volver a publicar la web.
   - Réplica remota por VPN y TLS `verify-full` (#13).
   - Pruebas funcionales en las tres plataformas.
4. **P2 y P3:** marco legal, reporte y carta de IA [EQUIPO]; luego preparar la defensa.

El calendario con fechas, responsables y trabajo en paralelo está en la sección 9.

---

## 9. Cronograma del 1 al 3 de diciembre de 2026

**Fecha límite interna: jueves 3 de diciembre de 2026 a las 20:00.** Para entonces debe estar
terminado y con evidencia todo lo de las secciones 5 a 7. El **viernes 4 de diciembre** queda
reservado solo para la entrega oficial e imprevistos: ese día no se planea trabajo.

### Reglas

- **Solo alcance obligatorio:** lineamientos v5 (§IV, §V, §VI, §IX) y lista de cotejo de
  Móviles. No se agregan funciones nuevas.
- **Cuándo una actividad se da por hecha:**
  - tiene evidencia en `docs/evidencias/` (captura, salida de comando, video o enlace);
  - su PR está aprobado por otro integrante y fusionado;
  - su Issue se cerró después de verificarla.

  Si falta algo de esto, sigue abierta.
- **Lo marcado [EQUIPO] no se delega a la IA (§5.2):** marco legal, conclusiones, ratificar CAP,
  shard key y riesgos, y la carta de IA.
- **Evidencias:** se guardan con fecha en
  `docs/evidencias/<materia>/produccion/AAAA-MM-DD_<tema>` y sin secretos (sin `.env`, llaves,
  contraseñas ni IP de WireGuard).

### Ruta crítica

```
Revisión y fusión de PR (Salvador) ──► catálogo en producción ──► capturas web y API en producción ──┐
APK de #25 sin fallo de CI ──► Android físico (#19, #22) ──────────────────────────────────────────┼─► pruebas en 3 plataformas ──► reporte ──► cierre
Ejecutable de Windows (#20) ───────────────────────────────────────────────────────────────────────┘
WireGuard en Azure ──► réplica remota (#13) ──► TLS verify-full ──► prueba de falla con nodo remoto ───────────────────────► reporte
```

Las tres primeras ramas no dependen entre sí y avanzan en paralelo. La más larga es la de la
réplica remota con TLS: si a las 14:00 del día 3 no está estable, se aplica el plan de
contingencia (abajo).

### Martes 1 de diciembre: desbloquear

| Horario | Luis | Salvador | Equipo |
|---|---|---|---|
| Tarde | Corregir el título del PR #33. Issue #18: unificar el nombre de la base MongoDB, en rama `fix/` con PR. | Revisar y aprobar en orden #30 → #31 → #32 → #33, más #24, #26, #27 y #28 (P0). | — |
| Tarde | Al aprobarse cada PR: cambiar la base del siguiente a `main` y fusionar. | Corregir el fallo `android-apk` del PR #25. | — |
| Noche | Revisar y aprobar el PR #25. Exportar `openapi.json` al repositorio. | Compilar el ejecutable de Windows (#20) y capturar que inicia y consume la API. | Redactar el borrador del marco legal LFPDPPP (#21) [EQUIPO]. |

**Al cierre del día 1:**

- los PR de la sección 5 están fusionados en `main`, o al menos aprobados;
- el CI del #25 pasa;
- hay un APK firmado disponible.

**Si no se cumple:** el día 2 por la mañana, lo primero es terminar las revisiones.

### Miércoles 2 de diciembre: producción y dispositivos (máximo paralelismo)

| Horario | Luis (Azure y Vercel) | Salvador (Android y Windows) | Equipo |
|---|---|---|---|
| 09:00–11:00 | Respaldo con `pg_dump` en Azure. Servidor en `main` (o en la rama aprobada). Aplicar el catálogo (`CATALOGO_INVENTARIO.md` §7). Volver a publicar en Vercel. | Instalar el APK firmado en el teléfono. Cámara aceptando y rechazando el permiso, persistencia al cerrar y reabrir, modo sin red (#19). | — |
| 11:00–14:00 | Evidencias de Seguridad en Azure: certificado, `sshd -T`, `wg show`, `ufw status verbose`, reglas del NSG, `verificar_nodo.sh` (fail2ban, AIDE, auditd), captura `tcpdump` y bitácoras del gateway y de inicio de sesión. | Simulador como repartidor en Android contra la API publicada (#22). Capturas de Windows (#20). | — |
| 14:00–17:00 | Hackeo ético contra producción: `nmap` externo y OWASP ZAP baseline a `craftcito.duckdns.org` y `craftcito.vercel.app`. Corregir lo que aparezca y repetir. | Tabla de pruebas funcionales en las 3 plataformas: navegación, captura, consulta a la API y adaptación. | Ratificar CP por fragmento, quórum, regla de elección y shard key [EQUIPO]. |
| 17:00–21:00 | Issue #13: segunda VM, o el equipo de Salvador, como réplica por WireGuard. Repetir `prueba_failover.sh` con el nodo remoto. Certificados de PostgreSQL y `DB_SSLMODE=verify-full`. | Apoyar la réplica remota si el nodo es su equipo. Pruebas web en celular y escritorio. | Carta de IA firmada (#8). Responsabilidades en `README.md`. |

**Al cierre del día 2:**

- las evidencias de Seguridad y Móviles están guardadas;
- el catálogo está en producción;
- la réplica remota está levantada o el problema está diagnosticado.

### Jueves 3 de diciembre: cierre (límite 20:00)

| Horario | Luis | Salvador | Equipo |
|---|---|---|---|
| 09:00–12:00 | Evidencias de Datos en Azure: métricas, crecimiento del almacenamiento, respaldo y restauración, cuenta de servicio sin DDL. Terminar #13 y TLS. Decidir sobre el cifrado en reposo del volumen (o justificar la alternativa en el reporte). | Completar la tabla de pruebas en 3 plataformas con capturas. Revisar los PR de evidencias de Luis. | — |
| 12:00–14:00 | **Hora de corte de la réplica remota y TLS:** si no está estable, se aplica la contingencia. | Revisar y aprobar los PR del día. | — |
| 14:00–17:00 | Revisar los PR de evidencias de Salvador. Nombrar al revisor en cada entrada de la bitácora de IA. | Ensayar la prueba de falla en vivo. | Reporte técnico: introducción, conclusiones y bibliografía por materia, apartado de IA y marco legal [EQUIPO]. |
| 17:00–19:00 | Cerrar los Issues verificados. Project al día. Comprobar que los profesores tienen rol Admin aceptado (#9). | Ensayo de defensa: componente propio, cambio pequeño en vivo, diagnóstico de una falla. | Ensayo de defensa de cada integrante. |
| 19:00–20:00 | **Revisión final de cierre (abajo).** | | |

### Revisión final del 3 de diciembre (19:00–20:00)

- [ ] `main` contiene todo lo publicado y el CI está en verde (pruebas, ruff, bandit, pip-audit, Flutter y APK).
- [ ] La web funciona en `craftcito.vercel.app`, la API responde en `craftcito.duckdns.org/api` y el catálogo está cargado.
- [ ] APK firmado y ejecutable de Windows adjuntos (Release de GitHub o carpeta de entrega), con sus instrucciones.
- [ ] Evidencias de las 3 plataformas, de Seguridad en producción y de Datos (incluida la prueba de falla) en `docs/evidencias/`.
- [ ] Reporte técnico completo, marco legal, carta de IA firmada, `README.md` con responsabilidades.
- [ ] `DECISIONES.md` ratificado por el equipo y bitácora de IA con revisores.
- [ ] Ningún Issue obligatorio abierto sin justificación; ningún secreto en el repositorio.

### Contingencias

| Riesgo | Señal | Respuesta |
|---|---|---|
| Revisiones de PR atrasadas | Día 1 a las 22:00 sin aprobaciones | Revisar en llamada el día 2 a las 08:00; nunca fusionar sin aprobación de otro integrante |
| El APK de #25 sigue fallando | Día 2 a las 09:00 | Usar el APK de la rama ya aprobada (CI verde) para las evidencias y documentar la firma como pendiente justificada |
| Réplica remota o TLS sin estabilidad | Día 3 a las 14:00 | Presentar el laboratorio local (ya probado) más la conectividad WireGuard al nodo remoto; documentar honestamente lo que falta. No marcarlo como completo |
| Falla de producción al actualizar | El health check falla después del paso 3 de la §7 | Volver al commit anterior y restaurar desde `pg_dump` si hace falta (`CATALOGO_INVENTARIO.md` §7) |
| Sin teléfono Android disponible | Día 2 a las 09:00 | Pedir un dispositivo físico a otro integrante; el emulador solo como respaldo, indicándolo en la evidencia |
| Hallazgo grave de ZAP o nmap | Día 2 por la tarde | Corregir en rama `fix/` con PR y repetir el escaneo; documentar el antes y el después |
