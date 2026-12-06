# Ampliación del catálogo e inventario distribuido

Rama: `feature/ampliacion-catalogo-inventario` (parte de `feature/seguridad-internet`).

> **Datos de demostración.** Las marcas (AquaRoca, HidroBrío, Tubonorte, Válvex, PuraGota,
> Selloflex, Craftcito Pro) son **inventadas**. Los precios son de referencia para la demo, **no
> cotizaciones oficiales**, y la app lo indica en la ficha de cada producto. Las imágenes son
> ilustraciones propias (SVG), no fotos de fabricantes.

> **Actualización (2026-12-02):** el catálogo creció a **1,000 productos** con promociones y vista previa
> del pedido. Ver `docs/CATALOGO_PROMOCIONES_CHECKOUT.md`. Este documento describe la primera etapa (48).

## 1. Qué se agregó

48 productos en 10 categorías: **44 nuevos** y 4 de la semilla original (`TIN-1100`, `TIN-750`,
`BOM-05`, `ACC-001`). A los 4 originales solo se les completa la ficha; no se duplican ni se
cambian su nombre, su precio o sus existencias.

| Categoría | Productos | SKU |
|---|---:|---|
| Tinacos | 7 | TIN-450, TIN-600, TIN-750, TIN-1100, TIN-1200, TIN-2500, TIN-5000 |
| Cisternas | 4 | CIS-1200, CIS-2800, CIS-5000, CIS-10000 |
| Bombas de agua | 5 | BOM-05, BOM-075P, BOM-1C, BOM-SUM05, BOM-POZO1 |
| Presurizadores | 4 | PRE-24, PRE-VV1, PRE-CTL, PRE-HN50 |
| Tuberías PVC y CPVC | 6 | TUB-PVC12, TUB-PVC34, TUB-PVC1, TUB-SAN4, TUB-CP12, TUB-CP34 |
| Conexiones hidráulicas | 5 | CON-CD12, CON-TE34, CON-TU1, CON-CP12, CON-AM34 |
| Válvulas y llaves de paso | 5 | VAL-ES12, VAL-ES1L, VAL-CH1, VAL-AN12, VAL-CO34 |
| Filtros de agua | 4 | FIL-SED10, FIL-CAR10, FIL-ENT, FIL-RO5 |
| Accesorios hidráulicos | 5 | ACC-001, ACC-TEF, ACC-CEM, ACC-FLX40, ACC-MULTI |
| Kits de instalación | 3 | KIT-TIN, KIT-CIS, KIT-PRE |

Cada producto tiene SKU único, nombre comercial, descripción, categoría, marca, precio en MXN
(de $35 a $31,500), ilustración propia y características técnicas (en orden de lectura).
Fuente única de los datos: `backend/app/catalogo_demo.py`.

`BOM-05` y `ACC-001` pasan de las categorías originales «Bombas» y «Accesorios» a «Bombas de
agua» y «Accesorios hidráulicos». Las categorías viejas se conservan vacías: no se borra nada.

## 2. Inventario por zona (fragmentos PostgreSQL)

Cada fragmento (norte, centro, sur) recibe **sus propias existencias** para la sucursal de su
zona. En los 44 productos nuevos ninguno tiene la misma cantidad en las tres zonas:

| Zona | Agotados | Pocas unidades (1–5) | Abundantes (>20) | SKU agotados |
|---|---:|---:|---:|---|
| Norte | 3 | 15 | 14 | CIS-5000, BOM-SUM05, FIL-RO5 |
| Centro | 5 | 13 | 13 | TIN-5000, BOM-POZO1, PRE-HN50, CON-CP12, ACC-MULTI |
| Sur | 7 | 18 | 9 | TIN-600, TIN-2500, CIS-10000, PRE-VV1, TUB-SAN4, VAL-AN12, KIT-CIS |

No cambian ni el trigger `fn_descontar_inventario`, ni `CHECK (existencias >= 0)`, ni
`sp_ajustar_inventario`, ni la transacción única de `registrar_pedido`. Un pedido sigue
descontando solo en su fragmento, y si no alcanza el stock se revierte completo (HTTP 409).

## 3. Cambios en la base

Columnas nuevas en `productos` (solo `ADD COLUMN IF NOT EXISTS`):

| Columna | Tipo | Nota |
|---|---|---|
| `descripcion` | TEXT | |
| `marca` | TEXT | |
| `imagen` | TEXT | `CHECK` contra `^assets/productos/[a-z0-9-]+\.svg$`: solo assets empaquetados con la app, nunca URLs externas |
| `especificaciones` | JSONB, por defecto `[]` | Pares `[nombre, valor]` (una lista conserva el orden; un objeto JSONB no) |

También se agrega el índice `idx_productos_categoria`.

- **Volúmenes nuevos:** las columnas ya vienen en `database/001_schema.sql`.
- **Bases existentes:** `scripts/migrate_roles.py` corre `migrar_ficha()` en el servicio
  `migraciones`, con la cuenta administrativa, igual que las migraciones anteriores. La cuenta de servicio
  de la API (`DB_APP_USER`) no necesita permisos nuevos: `GRANT SELECT, INSERT, UPDATE ON ALL
  TABLES` es por tabla y cubre las columnas nuevas.

## 4. Script de carga: `scripts/catalogo_demo.py`

```bash
docker compose run --rm migraciones python -m scripts.catalogo_demo            # simulacro: muestra qué haría y revierte
docker compose run --rm migraciones python -m scripts.catalogo_demo --apply    # aplica
docker compose run --rm migraciones python -m scripts.catalogo_demo --verify   # solo totales por zona
```

Garantías (cubiertas por pruebas):

- **Idempotente:** productos por `ON CONFLICT (sku)` y existencias por `ON CONFLICT
  (sucursal_id, producto_id) DO NOTHING`. Repetirlo no duplica nada.
- **No reinicia existencias:** las que ya existen, incluidas las modificadas por pedidos o
  ajustes, no se tocan.
- **No sobrescribe:** el precio y el nombre de un SKU existente se respetan. La ficha solo se
  completa donde está vacía, así que las ediciones del administrador se conservan.
- **No borra:** no hay `DELETE` ni `DROP`. Usuarios, pedidos, entregas, movimientos, pagos y
  outbox quedan igual.
- **Atómico por zona:** cada fragmento es una transacción. Un candado consultivo
  (`pg_advisory_xact_lock`) evita que dos ejecuciones simultáneas se crucen.

Ensayo en el entorno local, con 100 000 pedidos y el catálogo sintético `HID-*` ya cargado:
el simulacro y la carga reportaron +44 productos y +44 existencias por zona, y la segunda
carga reportó +0. Los pedidos y usuarios no cambiaron.

`scripts/generar_imagenes_catalogo.py` regenera las 48 ilustraciones en
`mobile/craftcito_app/assets/productos/` y falla si alguna se repite.

## 5. Frontend (Flutter)

Se conservan los componentes existentes. Solo cambia lo necesario:

- **Modelo `Product`:** marca, descripción, imagen y especificaciones, todas opcionales.
  Respuestas antiguas y el caché sin red siguen funcionando.
- **`ProductImage`:** dibuja el SVG del SKU con `flutter_svg`. Si falla, usa el arte por
  categoría de antes. Solo acepta rutas `assets/productos/*.svg`.
- **Ficha del producto:** marca, descripción, tabla de características, disponibilidad en la
  sucursal (disponible / últimas N / agotado) y el aviso de precio de referencia.
- **Disponibilidad en tiempo real:**
  - Cada 30 s, y al volver a la app, se vuelven a pedir las existencias de la página visible
    sin mostrar carga (`refreshStock`), también para lo que está en el carrito.
  - Si un pedido choca con un agotado (409), el catálogo se recarga con las cantidades reales.
- **Pedido:** usa la sucursal que surte los productos del carrito (antes era `1` fijo).
- **API:**
  - La búsqueda incluye marca y categoría, y escapa `%` y `_`.
  - Los productos con ficha aparecen primero.
  - `flutter_svg` es la única dependencia nueva. Los SVG se sirven del mismo origen, así que
    la CSP de Vercel (`connect-src 'self'`) no cambia.

Verificado en el navegador sobre el stack local:

- Búsqueda, filtro por categoría y cambio de zona.
- Ficha completa.
- Carrito con tope por existencias: con 2 unidades, el botón se desactiva.
- Pedido real en Sur: `TIN-1200` pasó de 2 a 0 solo en Sur; Norte y Centro no cambiaron.
- Vista de celular a 375 px.

## 6. Pruebas

| Suite | Resultado |
|---|---|
| Python con los 3 PostgreSQL efímeros | **96 pruebas**, cobertura de `app` 92 %; ruff y bandit sin hallazgos |
| Segunda corrida sobre la misma base | En verde (idempotencia entre ejecuciones) |
| Flutter | **48 pruebas**; `flutter analyze` sin observaciones; `flutter build web` correcto |

Pruebas nuevas:

- `tests/test_catalogo_demo.py`: más de 40 nuevos, SKU únicos, ficha completa, imagen propia
  sin repetir, y existencias distintas por zona con agotados, pocas unidades y abundantes.
- `tests/test_catalogo_demo_integracion.py`, contra la base:
  - sin duplicados al repetir, y el simulacro no guarda nada;
  - conserva usuarios, pedidos, entregas y movimientos;
  - no pisa precio ni ficha editados;
  - inventario independiente por zona;
  - repetir la carga no repone lo vendido;
  - búsqueda y filtros;
  - descuento hasta agotar y luego 409 sin pedido parcial.
- `test/catalog_demo_test.dart`: ficha y caché, rechazo de rutas de imagen externas, tarjeta
  agotada, detalle con ficha técnica, actualización de existencias, sucursal del pedido y
  recarga tras 409.

## 7. Actualizar producción sin perder información

> **Histórico** (carga del catálogo de 48 productos). Desde el 2026-12-06 producción está en `3791bd4` con TLS
> interno: usa el comando de Compose y las actualizaciones de `docs/infra/DESPLIEGUE_VERSION_FINAL.md` §8.

Supuestos:

- El servidor corre `feature/seguridad-internet` en `~/craftcito`.
- Se usa `compose.yaml` + `compose.produccion.yaml` con el `.env` de producción, que **no se
  toca**.
- Ningún paso borra volúmenes: no uses `down -v` ni `docker volume rm`.

### 7.1 Backend (Azure, por WireGuard + SSH)

```bash
ssh <usuario>@<IP-del-servidor-en-WireGuard>
cd ~/craftcito
DC="docker compose -f compose.yaml -f compose.produccion.yaml --env-file .env"

# 0) Debe estar limpio (sin cambios locales sin commit)
git status --short

# 1) Respaldo de los tres fragmentos antes de cambiar nada
F=~/respaldos/$(date +%F_%H%M) && mkdir -p "$F"
for z in norte centro sur; do
  $DC exec -T pg_$z sh -c 'pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB" -Fc' > "$F/$z.dump"
done
ls -lh "$F"        # los tres archivos deben pesar más de 0 bytes

# 2) Traer el código (después de que el PR esté aprobado y fusionado en feature/seguridad-internet)
git fetch origin
git pull --ff-only
#    Antes de la fusión, para probar la rama directamente:
#    git switch feature/ampliacion-catalogo-inventario && git pull --ff-only

# 3) Migración aditiva (ADD COLUMN) en su propio contenedor y después SOLO la API.
#    No recrea PostgreSQL, Mongo ni el gateway, y no toca volúmenes ni .env.
$DC build migraciones
$DC run --rm --no-deps -T migraciones      # debe decir "Migración de roles terminada" en las 3 zonas
$DC up -d --no-deps --build api
curl -s https://craftcito.duckdns.org/api/health

# 4) Catálogo: simulacro, carga y verificación
$DC run --rm --no-deps -T migraciones python -m scripts.catalogo_demo
$DC run --rm --no-deps -T migraciones python -m scripts.catalogo_demo --apply
$DC run --rm --no-deps -T migraciones python -m scripts.catalogo_demo --verify
curl -s "https://craftcito.duckdns.org/api/v1/categories?zona=centro"
```

**Si algo sale mal:**

- **Volver al código anterior:** `git switch -` (o `git reset --hard <commit-anterior>`)
  seguido de `$DC up -d --no-deps --build api`. Las columnas nuevas no estorban al código
  viejo.
- **Ocultar los productos nuevos sin borrar nada:** `UPDATE productos SET activo=false WHERE
  sku IN (...)`. No uses `DELETE`: los pedidos los referencian.
- **Último recurso:** restaurar con `pg_restore --clean` desde `$F/<zona>.dump`, con la API
  detenida.

### 7.2 Frontend (Vercel, desde la laptop en Git Bash)

```bash
git switch feature/ampliacion-catalogo-inventario && git pull
bash scripts/preparar_vercel.sh https://craftcito.duckdns.org/api
npx vercel deploy mobile/craftcito_app/build/web --prod
```

Si Vercel pregunta por el proyecto, elige el existente (`craftcito`) y no crees uno nuevo.
`CORS_ORIGINS` no cambia, porque el dominio de Vercel es el mismo.

## 8. Automatizar con GitHub Actions (evaluación, **no activado**)

| Opción | Cómo | A favor | En contra |
|---|---|---|---|
| A. Runner autoalojado en la VM | Un runner de GitHub instalado en la VM ejecuta `git pull` + `$DC up -d --no-deps --build api`, solo con `workflow_dispatch` y un *environment* `produccion` que exige aprobación | No abre puertos ni expone la VPN; la VM *jala* el trabajo | El runner corre código del repo en el servidor: limitarlo a esa rama y a ese workflow |
| B. SSH desde un runner de GitHub | El runner entra a WireGuard con una llave guardada como secreto y luego hace SSH | No instala nada en la VM | La llave de la VPN y la de SSH quedan en GitHub; más superficie de ataque |
| C. Manual (actual) | Comandos de la sección 7 | Control total, ya probado | Depende de una persona |

Para Vercel: un job que compile Flutter Web en CI (ya existe en `flutter.yml`) y ejecute
`vercel deploy --prebuilt --prod` con un `VERCEL_TOKEN` en los secretos del repositorio.

**Recomendación:** la opción A para el backend y el job de Vercel para la web, ambos con
disparo manual y aprobación del *environment*. La migración y la carga del catálogo siguen
siendo pasos manuales. **No se creó ningún workflow ni secreto:** activarlo requiere tu
autorización, registrar el runner en la VM y crear `VERCEL_TOKEN`.

## 9. No verificado

- La actualización en el servidor real de Azure y en Vercel: los comandos de la sección 7 se
  ensayaron en el stack local con Docker, no en producción.
- Si producción ya tiene el catálogo sintético `HID-*` (715 productos de
  `scripts/ampliar_catalogo.py`), ambos conviven sin error. La tienda muestra primero los
  productos con ficha, pero las categorías sintéticas también aparecen en los filtros.
