# Auditoría de seguridad de producción — 1 de diciembre de 2026

Alcance: **solo infraestructura del equipo** (lineamientos §VII).

| Activo | Dirección |
|---|---|
| Web Flutter (Vercel) | `https://craftcito.vercel.app` |
| API FastAPI detrás de nginx (Azure, `vm-craftcito`) | `https://craftcito.duckdns.org/api` |
| IP pública de la VM | 135.232.179.204 |
| Administración (WireGuard) | 10.8.0.1 |

Todas las pruebas contra producción fueron **pasivas o de solo lectura** (GET, HEAD, OPTIONS, nmap
de conexión, ZAP en modo seguro). Las pruebas activas se hicieron en local, con contenedores
desechables.

## 1. Fuentes de evidencia

| # | Prueba | Quién | Dónde está | Estado de la evidencia |
|---|---|---|---|---|
| E1 | nmap 7.95 `-sT -sV --top-ports 1000` desde la laptop (Docker) | Claude, revisado por Luis | `docs/evidencias/seguridad/produccion/2026-12-01/nmap_*.txt` | En el repositorio |
| E2 | ZAP *baseline* (CLI) contra `/api/health` y la web | Claude, revisado por Luis | `.../2026-12-01/zap_api.*`, `zap_web.*` | En el repositorio |
| E3 | nmap de 14 puertos TCP (Windows), SSH por WireGuard y 51820/udp | Equipo | **Falta la captura** (resultados transcritos en §2) | 📸 pendiente |
| E4 | ZAP 2.17.1 GUI, proxy `localhost:8081`, navegación manual con Chrome | Equipo | **Falta el reporte HTML exportado** | 📸 pendiente |
| E5 | Cabeceras y CORS antes de corregir (`scripts/verificar_cabeceras.sh`) | Claude | `.../2026-12-01/cabeceras_antes_de_corregir.txt` | En el repositorio |
| E6 | Análisis de las «marcas de tiempo» de `main.dart.js` | Claude | `.../2026-12-01/main_dart_js_marcas_tiempo.txt` | En el repositorio |
| E7 | Prueba de CSP sin `'unsafe-inline'` (build local servida con CSP estricta) | Claude | §4, hallazgo 1 (salida de consola transcrita) | Descrita aquí |
| E8 | Gateway en contenedor con API falsa (`scripts/validar_gateway.sh`) | Claude y CI | Salida en la CI `Infra CI - Craftcito` | En CI |

## 2. Descubrimiento de red (nmap)

**E3 (equipo, 14 puertos TCP seleccionados contra 135.232.179.204):**

| Puerto | Estado | Lectura |
|---|---|---|
| 80/tcp | open | nginx; redirige con 301 a `https://craftcito.duckdns.org/` |
| 443/tcp | open | gateway HTTPS (web y `/api`) |
| 22/tcp | filtered | SSH no es accesible desde internet |
| 25, 5432–5435, 8000, 8080, 8443, 27017, 27018, 56432/tcp | filtered | PostgreSQL, MongoDB, API, laboratorio de réplica y puertos de desarrollo no expuestos |
| 22/tcp vía 10.8.0.1 (WireGuard) | open | Administración solo dentro de la VPN |
| 51820/udp | open\|filtered | **No prueba por sí solo** que el puerto esté abierto: UDP sin respuesta es indistinguible de filtrado. Que WireGuard funciona se demostró con el SSH por la VPN y la réplica remota |

**E1 (top 1000 TCP):** la misma conclusión. Los «abiertos» 21, 554, 1723 y 5060 aparecen idénticos
contra `scanme.nmap.org` (control), así que los intercepta la red de origen (ALG del router/ISP) y no
son del servidor.

**Conclusión:** de los puertos TCP evaluados, solo 80 y 443 son públicos. No se cambió el firewall.

**Pendiente:** captura de `sudo ufw status verbose`, `sudo ss -tlnp` y de las reglas del NSG de Azure
para cerrar el falso positivo de E1 desde dentro del servidor.

## 3. Resumen de ZAP

| Sesión | Altas | Medias | Bajas | Informativas | Total |
|---|---|---|---|---|---|
| E4 completa (incluye Google) | 0 | 2 | 5 | 5 | 12 tipos |
| E4 solo dominios de Craftcito | 0 | 2 | 2 | 5 | 9 tipos |

Que ZAP muestre una alerta no significa que haya una vulnerabilidad explotable. Cada una se clasificó
como:

- **V** = vulnerabilidad confirmada;
- **C** = configuración mejorable;
- **I** = informativa;
- **FP** = falso positivo justificado;
- **RA** = riesgo aceptado;
- **EXT** = fuera del alcance (servicio de terceros).

## 4. Matriz de hallazgos

La confianza es la que reporta ZAP; si la celda dice «—», hay que tomarla del reporte E4 al exportarlo.

### Hallazgo 1 — CSP: `style-src 'unsafe-inline'` (ZAP 10055) · Media · Clase **RA** (con mejora parcial)

| Campo | Detalle |
|---|---|
| URL | `https://craftcito.vercel.app/` (también en el CSP del gateway) |
| Evidencia | `style-src 'self' 'unsafe-inline' https://fonts.googleapis.com` |
| Causa raíz | Había dos `<style>` en línea: **(a)** la pantalla de entrada de `web/index.html` (código propio) y **(b)** la hoja que el motor de Flutter inserta en `<flutter-view>`. Las reglas de esta hoja dependen del navegador (`-webkit-autofill`, `outline` calculado) |
| Prueba (E7) | Build local servida con la CSP **sin** `'unsafe-inline'`. La app carga y se puede buscar, pero Chrome bloquea el `<style>` del motor (dos violaciones `style-src`). Las reglas bloqueadas ocultan el cursor y la selección nativos y el autocompletado sobre el canvas. Sin ellas pueden verse artefactos al escribir o autocompletar |
| Corrección aplicada | (a) Los estilos de la pantalla de entrada pasan a `web/splash.css` (hoja externa). Ahora solo el motor de Flutter necesita `'unsafe-inline'` |
| Alternativas evaluadas | **Hash `sha256-…`:** al declarar un hash, el navegador ignora `'unsafe-inline'`. Como el contenido cambia por navegador y por versión de Flutter, Firefox o Safari perderían estilos. Descartada. **Nonce de Flutter (`config.nonce`):** en un hosting estático el nonce sería fijo, lo que equivale a no tenerlo. Un nonce real por respuesta exige un *middleware* de Vercel que reescriba el HTML y la CSP. Queda propuesto como mejora futura (decisión §8) |
| Medidas compensatorias | `script-src` **sin** `'unsafe-inline'` ni `'unsafe-eval'` (solo `'wasm-unsafe-eval'` para CanvasKit), `object-src 'none'`, `base-uri 'self'`, `frame-ancestors 'none'`, `form-action 'self'` y `X-Content-Type-Options: nosniff`. Una inyección de estilo no puede ejecutar código |
| Archivos | `mobile/craftcito_app/web/index.html`, `mobile/craftcito_app/web/splash.css` |
| Validación | `flutter build web --release` correcto; CSP estricta en local (E7); `flutter test` 48/48 |
| Estado | Mejora implementada; riesgo residual **aceptado y documentado** |
| Riesgo residual | Bajo: una inyección HTML podría alterar la presentación (p. ej., *clickjacking* visual dentro de la misma página), no robar el token |

### Hallazgo 2 — Cross-Domain Misconfiguration (ZAP 10098) · Media · Clase **RA** (estáticos) / **FP** para la API

| Campo | Detalle |
|---|---|
| URL | `/`, `/flutter_bootstrap.js`, `/main.dart.js`, `/manifest.json`, `/splash.js` en Vercel; fuentes y CanvasKit de Google (EXT) |
| Evidencia | `Access-Control-Allow-Origin: *` (E5, sección 5) |
| Causa raíz | Vercel agrega `*` por defecto a todos los archivos estáticos |
| Análisis | Son archivos **públicos** (el mismo JS que cualquiera descarga), sin cookies ni datos de usuario. `*` sin credenciales no permite leer nada privado |
| API | **No** usa `*`. E5: GET y preflight desde un origen ajeno **no** reciben `Access-Control-Allow-Origin` y el preflight responde 400. Desde `craftcito.vercel.app` sí se permiten. Sin `Allow-Credentials` |
| Autenticación independiente de CORS | E5 y `tests/test_cors_y_acceso.py`: sin token, con token falso, con `alg: none` o vencido, las rutas protegidas responden **401** aunque el origen sea el permitido |
| Corrección | Ninguna en Vercel (no hay riesgo que corregir). Pruebas nuevas que fijan el comportamiento de la API |
| Archivos | `backend/tests/test_cors_y_acceso.py` (21 pruebas) |
| Estado | Riesgo aceptado (estáticos públicos); la API ya cumple |

### Hallazgo 3 — Divulgación de marcas de tiempo Unix (ZAP 10096) · Baja · Clase **FP**

| Campo | Detalle |
|---|---|
| URL | `https://craftcito.vercel.app/main.dart.js` |
| Evidencia | Enteros de 9–10 dígitos que caen entre 2000 y 2030 |
| Causa raíz | E6 clasifica **todos**: valores iniciales y constantes K de SHA-256 (calculados según FIPS 180-4), máscaras de bits como 2³⁰−1 y 0x55555555 y patrones de float32. Ninguno es una fecha de la aplicación |
| Corrección | Ninguna (no se modifica el JS compilado) |
| Estado | Falso positivo justificado con evidencia reproducible |

### Hallazgo 4 — Strict-Transport-Security duplicado (ZAP 10035) · Baja · Clase **V** (de configuración)

| Campo | Detalle |
|---|---|
| URL | `/api/v1/categories`, `/api/v1/products?...` (y cualquier `/api/*`, también 404 y 401) |
| Evidencia | E5: dos HSTS (`max-age=31536000; includeSubDomains` de FastAPI y `max-age=31536000` de nginx). También se duplicaban `X-Frame-Options` y `X-Content-Type-Options`, y CORP llegaba dos veces y contradictorio (`same-site` y `same-origin`) |
| Causa raíz | FastAPI agrega cabeceras de seguridad para cuando corre sin gateway, y nginx agrega las suyas |
| Corrección | PR #36: `proxy_hide_header` de esas cabeceras en `proxy_comun.conf`. Este PR deja el mismo valor de HSTS (`max-age=31536000; includeSubDomains`) en nginx, la API y Vercel |
| Archivos | `infra/gateway/proxy_comun.conf` (PR #36), `infra/gateway/nginx.conf` |
| Validación | `scripts/validar_gateway.sh` (también en CI): una sola cabecera en 200 y en 404. La prueba negativa (quitar `proxy_hide_header`) detecta el duplicado. Pruebas de la API: `test_hsts_una_sola_vez_y_no_store_tambien_en_errores` |
| Estado | **Corregido en el repositorio; falta aplicarlo en Azure** y repetir E5 y ZAP |

### Hallazgo 5 — Aplicación web moderna (ZAP 10109) · Informativa · Clase **I**

Flutter Web es una SPA que dibuja en canvas. ZAP lo avisa para que se use el *spider* AJAX; no es una
vulnerabilidad.

### Hallazgo 6 — Información en `localStorage` (ZAP 120000, escáner del lado cliente) · Informativa · Clase **I** / **C**

Se revisó el código y el navegador:

| Clave (`localStorage`) | Contenido | ¿Sensible? |
|---|---|---|
| `flutter.catalog_<zona>` | Copia del catálogo público para el modo sin red | No |
| `flutter.cart_zone`, `flutter.cart_lines` | Carrito (ids y cantidades) | Bajo; se borra al cerrar sesión |
| `flutter.zone`, `flutter.deliveryNode`, `flutter.deliveryLabel` | Sucursal y punto de entrega **del mapa simulado** | No (no es una dirección real) |
| `flutter.role` | Rol de la última sesión | No; **no se usa para autorizar**: el rol se vuelve a pedir a `/v1/auth/me` y la API lo lee de la base, no del token |
| `flutter.lastOrderId`, `flutter.lastOrderZone` | Último pedido para el seguimiento | Bajo; se borra al cerrar sesión |

- **JWT:** está en `sessionStorage` (`craftcito_token`), **no** en `localStorage`. Se borra al
  cerrar la pestaña y migra cualquier token antiguo de `localStorage`
  (`lib/services/token_store_web.dart`). No hay *refresh tokens*, cookies ni contraseñas.
- **Comprobado en navegador** sin sesión: solo existía `flutter.catalog_centro` y no había cookies.
- **Riesgo:** un XSS podría leer `sessionStorage`. Se mitiga con `script-src` sin inline, el JWT de 4 h
  y la verificación del rol en el servidor.
- **Alternativa evaluada** (cookie `HttpOnly; Secure; SameSite`): Vercel y DuckDNS son **sitios
  distintos**. Una cookie de la API sería de terceros, la bloquean Safari y los navegadores con
  protección contra rastreo, exige `SameSite=None`, `Allow-Credentials` y defensa CSRF, y no aplica a
  Android ni a Windows. La forma limpia sería servir la API **en el mismo sitio** (*rewrite* de Vercel
  `/api/*` → Azure) y entonces usar cookies `SameSite=Strict`. Es un cambio de arquitectura y requiere
  aprobación (decisión §8). No se implementó para no romper el inicio de sesión.

### Hallazgo 7 — Recuperado de caché (ZAP 10050) · Informativa · Clase **I** / **C**

`X-Vercel-Cache: HIT` y `Age` en `/`, `flutter_bootstrap.js`, `manifest.json`, `splash.js` y
`FontManifest.json`. Son recursos públicos; la caché compartida de la CDN es correcta para ellos. La API
responde `Cache-Control: no-store` (también en errores), así que ninguna respuesta con datos
privados o existencias queda en cachés compartidas.

### Hallazgo 8 — Reexaminar Cache-Control (ZAP 10015) · Informativa · Clase **C** (corregido en Vercel)

| Campo | Detalle |
|---|---|
| API | `no-store` en todas las respuestas: las existencias nunca se sirven desde caché. ZAP 10015 lo menciona como recordatorio, no como error. Se mantiene |
| Vercel (hallazgo real) | `assets/*` tenía `public, max-age=604800, immutable`, pero Flutter **no** pone hash en los nombres (`AssetManifest.bin.json`, `FontManifest.json`, los SVG del catálogo). Tras publicar una versión nueva, un navegador podía usar manifiestos viejos hasta 7 días |
| Corrección | `assets/` e `icons/`: `public, max-age=3600, must-revalidate`; manifiestos y `NOTICES`: `no-cache`; `/`, `index.html`, `main.dart.js`, `flutter_bootstrap.js`, `manifest.json`, `splash.*`: `no-cache` (revalidan con ETag, 304 barato); `canvaskit/`: 1 día |
| Archivos | `infra/vercel/vercel.template.json` |
| Estado | Corregido en el repositorio; **falta publicar** en Vercel |

### Hallazgo 9 — Respuesta de gestión de sesión identificada (ZAP 10112) · Informativa · Clase **FP** (probable)

| Campo | Detalle |
|---|---|
| URL | `https://craftcito.vercel.app/assets/AssetManifest.bin.json` |
| Análisis | La respuesta no tiene `Set-Cookie` (E5 y `curl -I`) y la app no usa cookies de sesión. El archivo es un mapa binario codificado en base64 con los nombres de los recursos. La regla 10112 marca como «token de sesión» cualquier valor de alta entropía, y aquí lo dispara el propio manifiesto |
| Pendiente | Confirmar con el campo **Evidence** de la alerta en el reporte E4 qué valor la disparó |
| Estado | Falso positivo probable; no pertenece a la autenticación de Craftcito |

### Hallazgos de E2 (baseline CLI) ya corregidos en el PR #36

| Alerta | Corrección |
|---|---|
| 90022 / 10023: `robots.txt` y `sitemap.xml` del servidor respondían 500 | `try_files $uri /index.html =404` (validado en CI) |
| 90004 CORP inválido en la API | `proxy_hide_header Cross-Origin-Resource-Policy` |

### Hallazgo nuevo (no lo detectó ZAP) — el mapa no carga en la web publicada · Clase **V** (funcional)

| Campo | Detalle |
|---|---|
| Causa | La CSP de Vercel no tenía `https://tile.openstreetmap.org` en `connect-src`. `flutter_map` descarga las teselas con el cliente `http` (XHR/fetch), que está sujeto a `connect-src` |
| Evidencia | En la build local con la misma CSP, `fetch('https://tile.openstreetmap.org/0/0/0.png')` lo bloquea la CSP antes de salir a la red (`securitypolicyviolation: connect-src`). Código: `flutter_map-8.3.2/.../image_provider.dart` usa `httpClient.send` |
| Impacto | El mapa de seguimiento del cliente y la ruta del repartidor quedan sin fondo en la web |
| Corrección | Se agrega `https://tile.openstreetmap.org` a `connect-src` en `vercel.template.json`; la CI lo verifica |
| Pendiente | Publicar y comprobarlo con una cuenta de prueba (captura) |

### Fuera del alcance (EXT)

Bajas que aparecieron **solo** en servicios de Google durante la sesión E4:

- divulgación de versión en la cabecera `Server`;
- falta de `X-Content-Type-Options`;
- HSTS no establecido.

Los dominios fueron `clientservices.googleapis.com` (o el nombre exacto que registre E4),
`content-autofill.googleapis.com`, `fonts.gstatic.com`, `www.gstatic.com`, `accounts.google.com` y
`beacons.gcp.gvt2.com`. Los genera el propio Chrome o los recursos de Google (fuentes, CanvasKit). No son
servidores del equipo: **no se contabilizan** como vulnerabilidades de Craftcito y **no se hicieron pruebas
contra ellos**. Para la próxima sesión, conviene limitar el contexto de ZAP a `craftcito.vercel.app` y
`craftcito.duckdns.org` y usar un perfil de Chrome limpio.

## 5. Otras correcciones de seguridad de esta revisión

| Tema | Corrección |
|---|---|
| Imagen del backend | No existía `backend/.dockerignore`: `COPY . .` copiaba `.venv`, `runtime/` (evidencias) y cualquier `.env` presente en la VM. Se agregó |
| Redirección 80 → HTTPS | Usaba `$host:8443` (configuración local) y en Azure se había editado a mano. Ahora cada entorno monta su archivo: `redireccion_local.conf` (`:8443`) y `redireccion_produccion.conf` (dominio fijo). El dominio fijo evita que una cabecera `Host` arbitraria redirija a otro dominio |
| Búsqueda de secretos | `gitleaks` sobre todo el historial (155 commits): sin fugas. Los 18 avisos eran valores de prueba y se exceptúan en `.gitleaks.toml`. Se agregó a la CI |
| Dependencias | `pip-audit` sin vulnerabilidades conocidas. En Flutter **no** se actualizaron versiones mayores (`google_fonts 9`, `permission_handler 13`) para no introducir regresiones antes de la entrega |

## 6. Cómo repetir (después de aplicar los cambios)

```bash
# Cabeceras, CORS y autenticación (solo GET/HEAD/OPTIONS):
bash scripts/verificar_cabeceras.sh > docs/evidencias/seguridad/produccion/AAAA-MM-DD/cabeceras_despues.txt

# nmap (desde fuera de la VPN):
nmap -Pn -sT -p 22,25,80,443,5432-5435,8000,8080,8443,27017,27018,56432 135.232.179.204 -oN nmap_tcp.txt
sudo nmap -Pn -sU -p 51820 135.232.179.204 -oN nmap_udp.txt
# desde la VPN:
nmap -Pn -sT -p 22 10.8.0.1 -oN nmap_vpn.txt

# ZAP baseline (pasivo) con Docker:
docker run --rm -v "$PWD:/zap/wrk" ghcr.io/zaproxy/zaproxy:stable zap-baseline.py \
  -t https://craftcito.duckdns.org/api/health -r zap_api.html -w zap_api.md
docker run --rm -v "$PWD:/zap/wrk" ghcr.io/zaproxy/zaproxy:stable zap-baseline.py \
  -t https://craftcito.vercel.app/ -r zap_web.html -w zap_web.md
```

Para la sesión GUI (E4), repetir la misma navegación y exportar el reporte desde **Report → Generate
Report** (HTML y Markdown), con el contexto limitado a los dos dominios propios.

## 7. Capturas que debe agregar el equipo

Guardarlas en `docs/evidencias/seguridad/produccion/2026-12-01/` (nombres sugeridos):

1. `nmap_14_puertos.png` o `.txt`: escaneo E3 completo, con versión de nmap y fecha visibles.
2. `nmap_ssh_vpn.png`: 22/tcp abierto en 10.8.0.1 con WireGuard conectado.
3. `nmap_udp_51820.png`: resultado `open|filtered`.
4. `zap_gui_resumen.png` y `zap_gui_reporte.html`: E4 con las 12 alertas y el filtro de dominios.
5. `zap_10112_evidence.png`: detalle de la alerta «Session Management Response» (campo Evidence).
6. `ufw_ss_nsg.png`: `sudo ufw status verbose`, `sudo ss -tlnp` y las reglas de entrada del NSG.
7. Tras aplicar los cambios: `cabeceras_despues.txt` (script de §6) y un ZAP nuevo con fecha.
8. `mapa_web_vercel.png`: mapa de seguimiento con teselas en `craftcito.vercel.app` (cuenta de prueba).

## 8. Decisiones que requieren aprobación del equipo

| # | Decisión | Recomendación |
|---|---|---|
| D1 | Aceptar `style-src 'unsafe-inline'` como riesgo residual | Aceptar ahora; revisar el nonce con *middleware* después de la entrega |
| D2 | Servir la API en el mismo sitio (Vercel `/api` → Azure) y migrar a cookies `HttpOnly` | Después de la entrega; hoy implicaría riesgo para el inicio de sesión |
| D3 | Aceptar `Access-Control-Allow-Origin: *` en los estáticos de Vercel | Aceptar (público, sin credenciales) |
