# Riesgos de seguridad y controles CIA (Issue #7)

> Amplía [`docs/security/PLAN.md`](../security/PLAN.md) con probabilidad, impacto y
> prioridad. Los controles y su evidencia están en
> [`docs/security/CONTROLES_Y_EVIDENCIAS.md`](../security/CONTROLES_Y_EVIDENCIAS.md).
> **[EQUIPO]** validar las calificaciones y firmar el alcance de pruebas.

## Escala

- **Probabilidad (P)** y **impacto (I)** de 1 (bajo) a 3 (alto). **Riesgo = P × I**: 1–2 bajo · 3–4 medio · 6–9 alto.
- Se califica el riesgo **inherente** (sin el control) y el **residual** (con el control ya implementado).

## Activos

| Activo | Dónde vive | C | I | D |
|---|---|---|---|---|
| Cuentas de usuario (correo y hash) | `usuarios` en pg_centro | Alta | Alta | Media |
| Pedidos y pagos simulados | Fragmentos norte/centro/sur | Media | **Alta** | Alta |
| Inventario | `inventario_sucursal` por zona | Baja | **Alta** | Alta |
| API y JWT_SECRET | Contenedor `api`, `.env` | Alta | Alta | Alta |
| Fotos de evidencia de entrega | Volumen de la API (cifradas) | Alta | Media | Baja |
| Respaldos | `backups/` firmados | Alta | Alta | Alta |
| Nodos y red (VPN, SSH) | Docker local; nodo remoto pendiente | Media | Alta | Alta |
| Código y dependencias | GitHub | Media | Alta | Media |

## Matriz CIA

| # | Riesgo | CIA | P | I | Inh. | Control implementado | Res. |
|---|---|---|---|---|---|---|---|
| R1 | Dos clientes compran el último tinaco (inventario negativo) | I | 3 | 3 | **9** | Trigger con `UPDATE … WHERE existencias >= n` + `CHECK >= 0` + transacción única; probado en concurrencia | 1 |
| R2 | Pérdida de un nodo PostgreSQL (pedidos perdidos) | D/I | 2 | 3 | **6** | Réplica síncrona + árbitro (laboratorio); respaldos Ed25519 con prueba de restauración | 2 |
| R3 | Fuerza bruta o robo de credenciales | C | 3 | 3 | **9** | Argon2, límite de 5 intentos/min por IP (429), bitácora de fallos | 3 |
| R4 | Escalada de privilegios (cliente entra a operaciones) | C/I | 2 | 3 | **6** | Rol consultado en BD en cada ruta (`require_staff/admin/driver`); 401/403 probados | 2 |
| R5 | Escucha de tráfico (credenciales en claro) | C | 2 | 3 | **6** | HTTPS TLS 1.2/1.3 + HSTS; Android bloquea HTTP en claro | 2 |
| R6 | Split-brain tras partición (dos primarios) | I | 2 | 3 | **6** | Commit síncrono `ANY 1` + fencing de solo lectura | 2 |
| R7 | Robo de `.env`, secretos o respaldos | C | 2 | 3 | **6** | `.env` ignorado por git; llaves por variable de entorno; respaldos firmados | 4 |
| R8 | Acceso a fotos de evidencia ajenas | C | 2 | 2 | 4 | Autorización por dueño del pedido; AES-256-GCM en reposo con contexto zona:pedido | 1 |
| R9 | Cuenta de BD de la app con demasiados permisos (SQLi → DROP) | I/D | 2 | 3 | **6** | Cuenta de servicio sin DDL ni DELETE; consultas parametrizadas | 2 |
| R10 | Fuga de datos personales en logs o analítica | C | 2 | 2 | 4 | Bitácora con correo seudonimizado; vistas seudonimizadas; outbox sin datos personales; datos sintéticos | 1 |
| R11 | Puerto expuesto en la LAN (servicio olvidado) | C/I | 2 | 3 | **6** | Solo el gateway publicado. **Hallazgo nmap:** PostgreSQL de Windows ajeno en 0.0.0.0:5432 (pendiente del dueño del equipo) | **6** |
| R12 | Token JWT guardado en `SharedPreferences` | C | 2 | 2 | 4 | Riesgo aceptado temporalmente; no usar datos reales | 4 |
| R13 | Dependencia vulnerable o paquete falso sugerido por IA | C/I/D | 2 | 3 | **6** | `pip-audit`, Bandit, Ruff y `flutter analyze` en CI; revisión de PR; bitácora de IA | 2 |
| R14 | Código generado por IA con errores lógicos no detectados | I | 3 | 2 | **6** | Pruebas (59 en Python; 93 % de cobertura medida con BD) y revisión humana obligatoria antes de `main` | 2 |
| R15 | Nodo remoto sin hardening (SSH con contraseña) | C/I | 2 | 3 | **6** | Script de hardening y WireGuard listos; **sin nodo remoto aún** | **6** |

## Riesgos priorizados

**Acceso**

| Prioridad | Riesgo | Estado |
|---|---|---|
| 1 | R3 Fuerza bruta | Mitigado |
| 2 | R4 Escalada de privilegios | Mitigado |
| 3 | R11 Puerto expuesto | ⚠️ Pendiente del dueño del equipo |
| 4 | R15 Nodo remoto | ⚠️ Depende del Issue #13 |

**Pérdida de datos**

| Prioridad | Riesgo | Estado |
|---|---|---|
| 1 | R2 Caída de nodo | Mitigado en laboratorio |
| 2 | R6 Split-brain | Mitigado en laboratorio |
| 3 | R7 Robo de secretos o respaldos | Parcial: falta cifrar el respaldo además de firmarlo |

**Inventario**

| Prioridad | Riesgo | Estado |
|---|---|---|
| 1 | R1 Doble venta | Mitigado y probado |
| 2 | R9 Permisos de la cuenta de servicio | Mitigado |

**Residuales más altos que siguen abiertos:** R11 y R15 (6 cada uno), y R7 y R12 (4 cada uno).

## Alcance autorizado de pruebas de seguridad

**[EQUIPO]** Revisar y firmar antes de ejecutar pruebas nuevas.

**Dentro del alcance (infraestructura propia):**

- Contenedores del proyecto en el equipo de desarrollo: gateway `:8443/:8080`, API, PostgreSQL y MongoDB.
- La subred local del equipo de desarrollo, **solo para escaneo de puertos (nmap)** de los equipos de los integrantes.
- El futuro nodo remoto del equipo, una vez que exista y su dueño lo autorice.

**Herramientas permitidas:** nmap (descubrimiento y puertos), OWASP ZAP *baseline* (pasivo),
tcpdump/Wireshark en la red Docker del proyecto, pruebas automatizadas de 401/403/429,
Bandit y pip-audit.

**Fuera del alcance:**

- Redes, servidores o servicios de la universidad, de terceros, de Railway, de Vercel o de GitHub.
- Escaneo activo de ZAP (*active scan*) contra servicios que no sean el gateway local.
- Ataques de denegación de servicio y pruebas con datos personales reales.
- Explotar el hallazgo R11: solo se reporta.

**Reglas:** cada prueba deja su evidencia en `docs/evidencias/seguridad/` con fecha y comando
exacto. Si una prueba afecta algo fuera del alcance, se detiene y se reporta.

## Criterios de aceptación del Issue

- [x] Matriz CIA con riesgo/impacto/probabilidad y controles
- [x] Riesgos priorizados de acceso, pérdida de datos e inventario
- [x] Alcance de pruebas de seguridad autorizado delimitado — **[EQUIPO]** firmar
