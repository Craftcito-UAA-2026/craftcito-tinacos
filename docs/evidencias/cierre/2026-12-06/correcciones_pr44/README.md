# Correcciones del PR #44 — 2026-12-06

Versión desplegada: `3791bd4` (Azure y Vercel). Los cambios de servidor de esta carpeta (TLS interno y
Postfix) los autorizó Luis Noé Carreto Gómez en la sesión; no cambian el código desplegado. Ningún archivo
contiene contraseñas, tokens ni valores del `.env`. Las direcciones `172.18.0.x` son internas de Docker.

| Archivo | Qué comprueba | Comando | Resultado |
|---|---|---|---|
| `cuentas_servicio.txt`, `prueba_cuentas.py` | Usuario efectivo y privilegios de la API y el worker; origen de `craftcito\|2`; separación de credenciales; outbox | Muestreo de `pg_stat_activity` con tráfico; `prueba_cuentas.py` dentro de cada contenedor con sus propias variables (escrituras en transacción revertida); `mongosh` de lectura | API `craftcito_api`, worker `craftcito_worker`, sin superusuario ni DDL; MongoDB: worker solo en `craftcito_analytics.eventos`. `craftcito\|2` = la sesión `psql` de la propia comprobación + `logical replication launcher` (proceso interno). Outbox: 0 pendientes; 8,520 eventos y 0 `event_id` duplicados |
| `seguridad/tls_postfix_revision_previa.txt` | Comprobación previa de TLS y Postfix (solo lectura) | SSH + `docker compose config`, `postconf`, `ss`, `ufw` | Compose de la fase 1 válido; SAN `pg_norte/pg_centro/pg_sur`; nada depende de Postfix |
| `seguridad/postfix_loopback.txt` | Postfix limitado a loopback | `postconf -e inet_interfaces=loopback-only` | Escucha solo en `127.0.0.1:25` y `[::1]:25`; correo local `status=sent`; UFW idéntico; desde la VPN el 25 no responde |
| `seguridad/tls_postgres.txt`, `seguridad/prueba_tls.py` | TLS interno, fases 1 y 2 | `TLS_POSTGRES.md` §4 con respaldo validado previo | TLSv1.3 + `verify-full` (API y worker, 3 zonas); conexión por IP rechazada (identidad del servidor); sin TLS: `pg_hba.conf rejects ... no encryption` |
| `seguridad/cabeceras_tls.txt` | HTTPS, HSTS, CSP, CORS, protocolos y certificado públicos | `curl -I`, `openssl s_client` | Una HSTS; CSP en API y web; CORS solo para `craftcito.vercel.app`; TLS 1.0/1.1 rechazados |
| `seguridad/nmap_tcp_top1000.txt` | Puertos públicos | nmap 7.95 `-Pn -sT -sV --top-ports 1000` | 80 y 443 (nginx). 21/554/1723/5060 aparecen igual en el control contra `scanme.nmap.org` del 2026-12-01: los responde la red local del equipo que escanea |
| `seguridad/zap_api.*`, `seguridad/zap_api_consola.txt` | OWASP ZAP baseline (pasivo) sobre la API | `zap-baseline.py -t https://craftcito.duckdns.org/api/health` | 0 FAIL, 65 PASS, 3 WARN bajos (caché, contenido no almacenable, `style-src 'unsafe-inline'` que Flutter requiere) |
| `seguridad/zap_web.*`, `seguridad/zap_web_consola.txt` | OWASP ZAP baseline (pasivo) sobre la web | `zap-baseline.py -t https://craftcito.vercel.app/ -m 1` | 0 FAIL, 60 PASS, 8 WARN: caché de estáticos (10015/10049/10050), `style-src 'unsafe-inline'` (Flutter), marca de tiempo en `main.dart.js` (revisada el 2026-12-01), `Access-Control-Allow-Origin: *` de Vercel en archivos públicos sin credenciales (10098), aplicación moderna (informativo) y sin COEP. Ninguno requiere cambio para la entrega. El primer intento se cortó porque Docker dejó de responder; se repitió completo |
| `web_recursos.txt`, `web/*.jpg` | Recursos de Vercel, catálogo, promoción, tema, navegación y consola | `curl` y navegador | Recursos 200; 1,000 productos por zona; bombas −10 %; tema claro/oscuro; consola sin errores. `assets/assets/brand/logo.svg` era una ruta de prueba equivocada (el logo es `/logo.svg` y `CraftLogo`) |

## Hallazgos de la revisión del PR #44

| # | Hallazgo | Corrección | Estado |
|---|---|---|---|
| R1 | Documentos con catálogo, promociones, Azure y Vercel «por desplegar» | Estados actualizados en README, `ESTADO_ENTREGA_FINAL.md`, `DESPLIEGUE_VERSION_FINAL.md`, `OPERACION_PRODUCCION.md`, `TLS_POSTGRES.md`, `REPORTE_TECNICO.md` y la auditoría | Corregido |
| R2 | `aplicar.log` y `respaldo.log` no estaban en el PR | El `.gitignore` excluye `*.log`; se agregaron los originales sin modificar (revisados: sin secretos) | Corregido |
| R3 | `craftcito\|2` en `verificacion.txt` | Eran la sesión de la comprobación y un proceso interno de PostgreSQL; el worker usa `craftcito_worker` | Aclarado, sin cambio |
| R4 | PostgreSQL con `ssl=off` | TLS interno fases 1 y 2 | Corregido en producción |
| R5 | Postfix en `0.0.0.0:25` | Solo loopback | Corregido en producción |
| R6 | `logo.svg` con 404 | Ruta de prueba equivocada; recursos reales en 200 | Sin defecto |
