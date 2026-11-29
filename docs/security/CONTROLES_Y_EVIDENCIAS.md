# Seguridad en Sistemas de Cómputo I — Controles y evidencias

Estado al 2026-11-29. ✅ verificado en este equipo · 🟡 implementado, falta evidencia en nodo remoto real · ❌ pendiente.
Las decisiones de diseño y el análisis de riesgos (`PLAN.md`) deben ser revisados y firmados por el equipo (lineamientos §5.2).

| # | Requisito | Control implementado | Evidencia | Estado |
|---|---|---|---|---|
| 1 | Análisis de riesgos CIA, incluida la IA | Matriz de activos, amenazas y defensas | `docs/security/PLAN.md` | 🟡 revisar y completar marco legal |
| 2 | HTTPS con TLS | Gateway nginx: TLS 1.2/1.3, CA local, HSTS, redirección 80→443 | `docs/evidencias/seguridad/gateway_https.txt` (TLS 1.1 y cert. no confiable rechazados) | ✅ |
| 2 | SSH solo con llaves | `infra/seguridad/hardening_nodo.sh` (PasswordAuthentication no, sin root, MaxAuthTries 3) | `verificar_nodo.sh` en cada nodo | 🟡 |
| 2 | Túnel/VPN a nodos remotos | WireGuard 10.8.0.0/24, plantillas en `infra/seguridad/wireguard/` | captura `wg show` en nodos | 🟡 |
| 3 | Firewall, NAT, ACL, solo puertos necesarios | Contenedores de BD y API en `127.0.0.1`; único puerto publicado = gateway 8443/8080. UFW por lista blanca y solo 51820/udp en NAT del router | `nmap_puertos_lan.txt`; `ufw status` en nodos | ✅ local · 🟡 nodos |
| 3 | Autenticación y autorización por roles en API | JWT HS256 + Argon2; dependencias `require_admin/driver/staff`; 401/403 probados | `backend/tests/test_roles.py`, `test_integracion_api.py` | ✅ |
| 4 | Bitácoras de red y accesos | nginx `accesos.json` (IP, ruta, estado, TLS); API `craftcito.accesos` (login, fallos, denegados, token inválido, sin datos personales); UFW `ufw.log`; auditd | `docker compose exec gateway tail /var/log/nginx/accesos.json`; `docker compose logs api` | ✅ local · 🟡 UFW/auditd |
| 5 | Hash seguro de contraseñas | Argon2 (`pwdlib`) | `backend/app/auth.py` | ✅ |
| 5 | Cifrado simétrico de dato sensible | Fotos de evidencia de entrega cifradas en reposo con AES-256-GCM (llave `EVIDENCE_KEY`, contexto = zona:pedido) | `backend/app/cifrado.py`, `tests/test_cifrado.py` | ✅ |
| 5 | Firma con llave pública/privada | Respaldos firmados con Ed25519 y verificados antes de restaurar | `backend/scripts/firmar_respaldo.py`, `scripts/backup.sh`, `tests/test_firma_respaldo.py` | ✅ |
| 6 | Hardening Linux | sysctl, servicios innecesarios, actualizaciones automáticas, SSH | `infra/seguridad/hardening_nodo.sh` | 🟡 |
| 6 | IDS | fail2ban (bloqueo de fuerza bruta SSH), AIDE (integridad de archivos) en nodos; límite de peticiones en gateway (429) | `gateway_https.txt` (429 tras 5 intentos) | ✅ gateway · 🟡 nodos |
| 6 | Análisis de tráfico | tcpdump en la red del gateway | `docs/evidencias/seguridad/captura_tcpdump.md` | ✅ |
| 7 | Hackeo ético (nmap, OWASP ZAP) | Escaneo de puertos LAN y ZAP baseline al gateway | `nmap_puertos_lan.txt`, `zap_inicial/`, `zap_baseline_corregido.*` | ✅ |
| BD | Cuentas separadas, privilegios mínimos, seudonimización | `database/002_seguridad.sql` | `docs/evidencias/seguridad/privilegios_bd.md` | ✅ |

## Hallazgos de la prueba de hackeo ético

| Hallazgo | Herramienta | Riesgo | Corrección |
|---|---|---|---|
| Falta `Content-Security-Policy` | ZAP 10038 | Medio | CSP restrictiva en `infra/gateway/nginx.conf`; app web verificada en navegador con la política activa |
| Faltan cabeceras COOP/CORP | ZAP 90004 | Bajo | `Cross-Origin-Opener-Policy` y `Cross-Origin-Resource-Policy: same-origin` |
| Sin límite de intentos de inicio de sesión | Revisión | Medio | `limit_req` 5/min por IP en `/api/v1/auth/*` (429) |
| PostgreSQL **ajeno al proyecto** (servicio Windows `postgresql-x64-18`) escuchando en `0.0.0.0:5432` | nmap | Alto si la red no es de confianza | **Pendiente del dueño del equipo:** detener el servicio si no se usa, o `listen_addresses='localhost'` y regla de firewall. No se modificó automáticamente por ser configuración del sistema |
| Resultado tras corregir (ZAP) | ZAP | — | Inicial: 0 altos · 1 medio · 3 bajos. Corregido: 0 altos · 1 medio · 1 bajo (`zap_baseline_corregido.md`) |
| CSP con `style-src 'unsafe-inline'` | ZAP 10055 | Medio (residual aceptado) | Flutter web inyecta estilos en línea para su motor de renderizado; sin él la app no dibuja. Mitigado: `script-src` sin `unsafe-inline`, `object-src 'none'`, `frame-ancestors 'none'` |
| Falta `Cross-Origin-Embedder-Policy` | ZAP 90004 | Bajo (residual aceptado) | `require-corp` bloquearía las fotos externas de portada y las teselas del mapa que no envían CORP |
| Tráfico gateway→API en claro dentro de Docker | tcpdump | Bajo (red privada) | Aceptado en un solo host; con nodos remotos usar WireGuard o `sslmode=require` |
| El gateway no es alcanzable desde la LAN (8443 filtrado por Windows Defender Firewall) | nmap | Disponibilidad | Para la demo con teléfono: regla de entrada solo para 8443/TCP en perfil privado (decisión del dueño del equipo) |

## Pendientes que requieren infraestructura del equipo

1. Al menos un nodo remoto real (VM o equipo de otro integrante) con Ubuntu Server: ejecutar
   `hardening_nodo.sh`, levantar WireGuard y guardar la salida de `verificar_nodo.sh`.
2. Mover una réplica del laboratorio (`infra/replicacion`) a ese nodo a través de la VPN.
3. Marco legal (LFPDPPP) y conclusiones redactadas por el equipo (no delegables a IA, §5.2).
