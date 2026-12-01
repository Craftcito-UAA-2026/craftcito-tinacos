# Hackeo ético contra producción — 2026-12-01

Pruebas **solo sobre la infraestructura del equipo** (lineamientos §VII), lanzadas desde fuera
(la laptop de desarrollo, por internet):

- servidor Azure `craftcito.duckdns.org`;
- web en Vercel `craftcito.vercel.app`.

No se usaron credenciales ni pruebas activas de explotación. ZAP corrió en modo *baseline*
(pasivo).

| Archivo | Herramienta | Objetivo |
|---|---|---|
| `nmap_tcp_top1000.txt` | nmap 7.95 `-Pn -sT -sV --top-ports 1000` | Servidor de Azure |
| `nmap_control_scanme.txt` | nmap 7.95, mismos puertos dudosos | `scanme.nmap.org` (control) |
| `zap_api.html` / `zap_api.md` | OWASP ZAP baseline | `https://craftcito.duckdns.org/api/health` |
| `zap_web.html` / `zap_web.md` | OWASP ZAP baseline | `https://craftcito.vercel.app/` |
| `cabeceras_antes_de_corregir.txt` | `scripts/verificar_cabeceras.sh` (GET/HEAD/OPTIONS) | API y web: cabeceras, CORS, 401 sin token |
| `main_dart_js_marcas_tiempo.txt` | Análisis de las «marcas de tiempo» (ZAP 10096) | `main.dart.js` publicado |

La matriz completa de hallazgos (incluida la sesión ZAP GUI y el nmap de 14 puertos que hizo el equipo)
está en [`docs/security/AUDITORIA_PRODUCCION_2026-12-01.md`](../../../../security/AUDITORIA_PRODUCCION_2026-12-01.md).

## 1. Puertos expuestos (nmap)

| Puerto | Estado | Interpretación |
|---|---|---|
| 80/tcp | abierto (nginx) | Redirige con 301 a HTTPS |
| 443/tcp | abierto (nginx, TLS) | Gateway: web y `/api` |
| 22/tcp | **filtrado** | SSH no es accesible desde internet: solo por WireGuard, como se diseñó |
| 21, 554, 1723, 5060/tcp | «abiertos» sin servicio identificable | **Falso positivo de la red de origen:** el escaneo de control a `scanme.nmap.org` da exactamente los mismos cuatro puertos «abiertos». El router o ISP del equipo los intercepta (ALG de FTP, RTSP, PPTP y SIP); no son del servidor |

Falta verificar en el propio servidor con `ss -tlnp` y `ufw status verbose`, y en el NSG de
Azure, que esos cuatro puertos no están publicados. También falta escanear 51820/udp
(WireGuard) desde otra red.

## 2. Hallazgos de ZAP y correcciones

| Alerta (ID) | Riesgo | Dónde | Estado |
|---|---|---|---|
| Application Error Disclosure (90022) e Information Disclosure – Debug Error Messages (10023) | Bajo | `/robots.txt` y `/sitemap.xml` del servidor de Azure respondían **500** | **Corregido en el repositorio** (rama `fix/gateway-hallazgos-zap`). El servidor no tiene build web (la web vive en Vercel), así que `try_files ... /index.html` entraba en ciclo. Ahora `try_files $uri /index.html =404;`. Probado en local: sin build responde 404; con build, la app y los SVG siguen respondiendo 200 |
| Strict-Transport-Security Multiple Header Entries (10035) | Bajo | `/api/*` | **Corregido en el repositorio:** el gateway oculta (`proxy_hide_header`) las cabeceras de seguridad que la API también envía. Probado en local: una sola cabecera HSTS |
| Cross-Origin-Resource-Policy Header Missing or Invalid (90004) | Bajo | `/api/health` (la API enviaba `same-site`) | **Corregido** con el mismo cambio: queda solo `same-origin` del gateway |
| CSP: style-src unsafe-inline | Medio | API y web | **Riesgo residual aceptado:** Flutter Web inyecta estilos en línea; sin `unsafe-inline` la app no se dibuja. Se mitiga con `script-src` sin `unsafe-inline`, `object-src 'none'` y `frame-ancestors 'none'` |
| Cross-Domain Misconfiguration | Medio | Archivos estáticos de Vercel (`Access-Control-Allow-Origin: *`) | **Residual aceptado:** son archivos públicos sin datos de usuario (JS, fuentes e imágenes de la app); la API no usa `*` (CORS estricto en producción) |
| Cross-Origin-Embedder-Policy Header Missing (90004) | Bajo | Web | **Residual aceptado** (igual que en la evidencia local): `require-corp` bloquearía fotos de portada y teselas del mapa |

Sin hallazgos de riesgo **alto**.

## 3. Pendiente

> **Actualización (misma fecha, más tarde):** la diferencia de `nginx.conf` ya está resuelta en la
> rama `feature/auditoria-produccion-entrega-final`. Cada entorno monta su propio archivo de
> redirección (`infra/gateway/redireccion_local.conf` o `redireccion_produccion.conf`); ver
> `docs/infra/OPERACION_PRODUCCION.md` §5.1 antes del `git pull` en el servidor.

- **Aplicar la corrección en el servidor y repetir ZAP** contra la API. La evidencia corregida
  debe quedar con nueva fecha.
- **El `nginx.conf` del servidor no coincide con el del repositorio.** En producción el puerto
  80 redirige a `https://craftcito.duckdns.org/` (puerto 443), mientras que en el repositorio
  redirige a `:8443` (configuración local). Hay que subir esa diferencia al repositorio o
  separar la configuración de producción. Si no, `git pull` en el servidor puede chocar con
  los cambios locales.
