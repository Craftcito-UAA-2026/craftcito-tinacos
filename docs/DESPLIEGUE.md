# Despliegue en internet: VM Linux (backend) + Vercel (web)

**Decisión propuesta [EQUIPO]:** el backend va en una **VM Linux propia** y la web en
**Vercel**. Railway se descartó porque no permite SSH, firewall, hardening, IDS ni VPN,
que pide Seguridad I; tampoco sirve como nodo remoto real para Ingeniería de Datos.

| Pieza | Dónde | Por qué |
|---|---|---|
| Web Flutter (estática) | Vercel | HTTPS y CDN gratis; cabeceras de seguridad con `vercel.json` |
| API, 3 PostgreSQL, MongoDB, gateway | VM Linux (Oracle Cloud Always Free o Azure for Students) | Control total: SSH con llaves, UFW, WireGuard, fail2ban, AIDE, nmap |
| Réplica remota de PostgreSQL | Otra VM o el equipo de un integrante, por WireGuard | Distribución local-remota real (#13) |

```mermaid
flowchart LR
    U[Navegador / Android / Windows] -- HTTPS --> V[Vercel<br/>web estática + CSP]
    U -- HTTPS /api --> G[VM: gateway nginx 443<br/>Let's Encrypt, límite de intentos]
    G --> A[API FastAPI<br/>ENTORNO=produccion]
    A --> N[(PG norte)] & C[(PG centro)] & S[(PG sur)]
    A --> M[(MongoDB)]
    C -. WireGuard 51820/udp .- R[(Réplica remota)]
```

Solo 80/443 (y 51820/udp de WireGuard) quedan abiertos a internet. API, PostgreSQL y
MongoDB no publican puertos (`compose.produccion.yaml`).

## 1. Preparar la VM (una vez)

1. Crear una VM Ubuntu Server 24.04 (1–2 vCPU y 4 GB de RAM alcanzan; en Oracle, la ARM Always Free sobra). En el **firewall del proveedor** (Security List en Oracle, NSG en Azure) abrir solo 22/tcp (temporalmente), 80/tcp, 443/tcp y 51820/udp.
2. Entrar por SSH con llave (nunca con contraseña) e instalar Docker:
   `curl -fsSL https://get.docker.com | sh` y `sudo usermod -aG docker $USER`.
3. Configurar WireGuard con las plantillas de `infra/seguridad/wireguard/` y **comprobar que entras por la VPN** antes del siguiente paso.
4. Aplicar el hardening con el rol `api`: `sudo bash infra/seguridad/hardening_nodo.sh api`. Desde aquí, SSH solo funciona por la VPN. Después, cerrar el 22 en el firewall del proveedor.
5. Guardar la salida de `sudo bash infra/seguridad/verificar_nodo.sh` en `docs/evidencias/seguridad/nodo_remoto/`.

> Docker publica puertos por fuera de UFW. Por eso producción solo publica el gateway:
> no agregues `ports:` a otros servicios.

## 2. Dominio y certificado

1. Conseguir un nombre que apunte a la IP pública de la VM. Gratis: un subdominio de [DuckDNS](https://www.duckdns.org).
2. Sacar el certificado de Let's Encrypt **antes** de levantar el gateway (el puerto 80 debe estar libre):
   `sudo apt install certbot && sudo certbot certonly --standalone -d TU_DOMINIO`
3. Renovación automática sin cortar el servicio:
   `sudo certbot renew --pre-hook "docker compose -f ~/craftcito/compose.yaml -f ~/craftcito/compose.produccion.yaml stop gateway" --post-hook "docker compose -f ~/craftcito/compose.yaml -f ~/craftcito/compose.produccion.yaml start gateway"` (programarlo con `cron` una vez al día).

## 3. Levantar el backend

```bash
git clone https://github.com/Craftcito-UAA-2026/craftcito-tinacos.git ~/craftcito && cd ~/craftcito
cp .env.example .env && nano .env        # secretos NUEVOS, distintos a los locales
```

Cada contenedor recibe solo las variables de su servicio
([`SEPARACION_CREDENCIALES.md`](security/SEPARACION_CREDENCIALES.md)): las cuentas y sus contraseñas deben
ser distintas entre sí o los scripts se detienen. En `.env`, además de los secretos (contraseñas de BD y Mongo, `JWT_SECRET` ≥ 32
caracteres, `EVIDENCE_KEY`, `SEUDONIMO_SAL`):

```
DOMINIO=tu-dominio.duckdns.org
CORS_ORIGINS=https://tu-app.vercel.app
```

```bash
docker compose up -d pg_norte pg_centro pg_sur mongo --wait
bash scripts/aplicar_seguridad_bd.sh          # cuentas con privilegio mínimo
docker compose -f compose.yaml -f compose.produccion.yaml --env-file .env up -d --build
curl -s https://TU_DOMINIO/api/health
```

> Instalación inicial. La producción actual (Azure, desde el 2026-12-06) opera con TLS interno hacia
> PostgreSQL: después de instalar, aplica `docs/infra/TLS_POSTGRES.md` y usa siempre el comando de Compose de
> `docs/infra/DESPLIEGUE_VERSION_FINAL.md` §8.

En producción la API **no publica `/docs`**, rechaza `CORS_ORIGINS='*'` y orígenes sin
HTTPS, limita los intentos de inicio de sesión (5 por minuto por IP y bloqueo de 15
minutos tras 10 fallos de una cuenta) y responde con cabeceras de seguridad (HSTS,
`nosniff`, `DENY`).

## 4. Publicar la web en Vercel

En tu laptop (Vercel no tiene Flutter, así que se sube la carpeta ya compilada):

```bash
bash scripts/preparar_vercel.sh https://TU_DOMINIO/api
npx vercel deploy mobile/craftcito_app/build/web --prod
```

El script compila con `API_BASE_URL` apuntando a la API y escribe `vercel.json` con la
CSP (`connect-src` solo hacia tu API), HSTS, `X-Frame-Options`, `Permissions-Policy`,
COOP/CORP y el reenvío de rutas (`/repartidores`, `/administracion`) a `index.html`.
Después, poner la URL final de Vercel en `CORS_ORIGINS` del `.env` de la VM y
reiniciar la API.

## 5. Evidencias que pide la rúbrica (después de publicar)

- `nmap -Pn TU_DOMINIO`: solo deben aparecer 80, 443 y, si aplica, 51820/udp.
- OWASP ZAP *baseline* contra la URL de Vercel y contra `https://TU_DOMINIO/api/health`.
- Captura de `ufw status verbose`, `wg show`, `fail2ban-client status sshd` y del certificado válido en el navegador.
- Guardar todo en `docs/evidencias/seguridad/produccion/` con fecha.

## 6. Actualizaciones posteriores

Para actualizar un despliegue que ya está en marcha (respaldo con `pg_dump`, `git pull`,
reconstruir solo la API, migraciones aditivas y carga idempotente del catálogo) sigue
[`CATALOGO_INVENTARIO.md`, sección 7](CATALOGO_INVENTARIO.md#7-actualizar-producción-sin-perder-información).
No uses `docker compose down -v` ni reemplaces el `.env` de producción.

Desde el 2026-12-01 la guía de operación es [`infra/OPERACION_PRODUCCION.md`](infra/OPERACION_PRODUCCION.md):
arquitectura actual, recuperación automática, certificado, respaldos con prueba de restauración,
actualización controlada (`scripts/actualizar_produccion.sh`) y rollback. La auditoría de seguridad está
en [`security/AUDITORIA_PRODUCCION_2026-12-01.md`](security/AUDITORIA_PRODUCCION_2026-12-01.md), la
réplica remota en [`infra/REPLICACION_REMOTA.md`](infra/REPLICACION_REMOTA.md) y el CI/CD en
[`infra/CI_CD.md`](infra/CI_CD.md).

## Pendiente de verificar

- **El despliegue real no se ha probado**: esta guía y `compose.produccion.yaml` se validaron con `docker compose config`, no en una VM con dominio y certificado reales.
- **TLS de PostgreSQL**: los contenedores aún no tienen certificado de servidor. Dentro de una sola VM el tráfico va por la red privada de Docker; hacia la réplica remota viaja por WireGuard. Para exigir TLS verificado falta emitir certificados, activar `ssl=on` en PostgreSQL y usar `DB_SSLMODE=verify-full`.

## Variables nuevas de configuración

| Variable | Para qué |
|---|---|
| `ENTORNO=produccion` | Sin `/docs`, CORS estricto (lo pone `compose.produccion.yaml`) |
| `DB_SSLMODE` | Se configura con `compose.tls-postgres.yaml`, no en `.env`. En producción solo se acepta `verify-full` |
| `DB_<ZONA>_URL` / `MONGO_URL` | Solo desarrollo fuera de Compose. **En producción se rechazan**: traen su propia cuenta y parámetros TLS. Usar un servicio administrado exigiría agregar soporte explícito para su cuenta y su CA |
| `LIMITE_LOGIN_POR_MINUTO`, `LIMITE_FALLOS_CUENTA` | Ajustar los límites de intentos (por defecto 5 y 10) |
