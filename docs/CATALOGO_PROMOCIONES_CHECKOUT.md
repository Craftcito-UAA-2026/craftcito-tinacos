# Catálogo de 1,000 productos, promociones, vista previa del pedido y refinamiento de la app

Rama: `feature/catalogo-masivo-promociones-checkout-ux` (parte de `fix/minimo-privilegio-worker-tls`,
el PR de mínimo privilegio, porque usa la cuenta `craftcito_worker` y la separación de cuentas de ese PR).

> **Datos de demostración.** Marcas inventadas, precios de referencia en MXN (no son cotizaciones),
> ilustraciones SVG propias. No se mencionan certificaciones, normas ni garantías.
> El pago y el envío son **simulados**.

Estado: **implementado y probado en local**. Nada de esto se ha desplegado en Azure ni en Vercel,
y el catálogo de 1,000 productos **no** se ha cargado en producción.

---

## 1. Catálogo de 1,000 productos

### 1.1 Distribución

| Categoría | Curados (existentes) | Variantes nuevas | Total |
|---|---:|---:|---:|
| Tinacos | 7 | 63 | 70 |
| Cisternas | 4 | 46 | 50 |
| Bombas de agua | 5 | 75 | 80 |
| Presurizadores | 4 | 46 | 50 |
| Tuberías PVC y CPVC | 6 | 144 | 150 |
| Conexiones hidráulicas | 5 | 215 | 220 |
| Válvulas y llaves de paso | 5 | 145 | 150 |
| Filtros de agua | 4 | 76 | 80 |
| Accesorios hidráulicos | 5 | 95 | 100 |
| Kits de instalación | 3 | 47 | 50 |
| **Total** | **48** | **952** | **1,000** |

- Variantes generadas de forma **determinista** en `backend/app/catalogo_variantes.py`: cada familia
  combina medidas, materiales, capacidades o potencias reales del ramo (p. ej. tubo PVC hidráulico
  RD-26 de 1/2" a 6", válvula de esfera de latón de 1/2" a 2", bomba periférica de 1/2 a 1 HP).
- 9 marcas ficticias: AquaRoca, Fluvia, CaudalSur, HidroBrío, Válvex, Tubonorte, PuraGota,
  Selloflex y Craftcito Pro.
- Precios de MXN 19.00 a MXN 127,999.00, terminados en 9 y coherentes con la medida (un tubo de 4" cuesta
  más que uno de 1/2"). Se guardan como `NUMERIC(10,2)`.
- Cada producto tiene SKU único `[A-Z]{3}(-[A-Z0-9]+)+` (solo ASCII), nombre descriptivo único,
  marca, descripción (≥ 60 caracteres), ficha técnica (material y al menos una medida) e imagen.
- Se excluyeron explícitamente las variantes que duplicaban a un producto curado
  (p. ej. *Tubo PVC hidráulico cédula 40 1/2"* frente a `TUB-PVC12`).

Las pruebas `backend/tests/test_catalogo_demo.py` comprueban: 1,000 productos exactos, los 48 curados
sin cambios, SKU y nombres únicos, ficha con material y medida, precios en rango, sin palabras de
certificación (NOM, ISO, «garantía», «certificado»…), imágenes válidas y existencias reproducibles.

### 1.2 Imágenes

- **1,000 ilustraciones SVG propias** (`mobile/craftcito_app/assets/productos/`), una por SKU, generadas
  por `backend/scripts/generar_imagenes_catalogo.py` a partir de 30 familias de figuras
  (tinaco, cisterna, bomba, codo 45°, cople, tapón, cruz, reducción, válvula, filtro, kit, etc.).
- Cada SVG lleva el código del SKU en una esquina para distinguir variantes de la misma familia.
- Tamaño < 8 KB cada una; se escapan los textos (`&`, `<`, `"`); el generador borra SVG huérfanos.
- La app solo acepta rutas `assets/productos/<sku>.svg` (nunca URLs externas). Si falta la imagen se
  muestra un **respaldo tipográfico** (categoría y SKU) con contraste AA.
- Funcionan igual en Web, Windows y Android porque van empaquetadas con la app.
- **Publicación coordinada:** las imágenes viajan en el build de Flutter. Primero se publica la app
  (Vercel / APK / Windows) y **después** se carga el catálogo. Si se carga antes, los productos nuevos se
  ven con el respaldo tipográfico hasta que llegue el build nuevo (no hay errores).

### 1.3 Inventario por zona

- 3,000 registros de inventario (1,000 por fragmento). Las 952 variantes nuevas reciben existencias
  **independientes por zona** con un hash SHA-256 de `sku:zona` (reproducible):

| Nivel | Registros (de 2,856 nuevos) |
|---|---:|
| Agotado (0) | 214 |
| Pocas unidades (1–5) | 645 |
| Normal (6–20) | 1,278 |
| Abundante (21–80) | 719 |

- Las existencias que ya existían (los 48 productos curados y cualquier cambio por pedidos) **no se tocan**.

### 1.4 Carga segura (`backend/scripts/catalogo_demo.py`)

| Garantía | Cómo |
|---|---|
| Simulacro por omisión | Sin `--apply` se hace todo en transacción y se revierte |
| Idempotencia | `ON CONFLICT (sku)`; existencias solo si faltan. Segunda corrida: +0 |
| Sin borrados | Solo `INSERT` y completar campos vacíos de la ficha |
| Transacción por zona | Si una zona falla, queda como estaba |
| Cuenta administrativa | La carga crea tablas/columnas: corre en el contenedor desechable `migraciones`, el único con `DB_USER`. El contenedor de la API no tiene esa credencial ([`SEPARACION_CREDENCIALES.md`](security/SEPARACION_CREDENCIALES.md)) |
| Verificación | `--verify` solo consulta totales |

Ensayo local (pila de desarrollo con 763 productos sintéticos previos y 100,011 pedidos):

```
simulacro:   +952 productos y +952 existencias por zona (nada guardado)       4.6 s
--apply:     +952 productos y +952 existencias por zona; 1000/1000 fichas     7.4 s
2.º simulacro: +0 productos, +0 existencias (idempotente)
pedidos conservados: norte 30,001 · centro 45,009 · sur 25,002; usuarios intactos
```

---

## 2. Promociones (backend)

### 2.1 Modelo

Tabla `promociones` **replicada en las tres zonas** (`backend/app/promociones.py`):

| Campo | Regla |
|---|---|
| `codigo` | Identificador estable entre zonas (`^[a-z0-9][a-z0-9-]{2,40}$`) |
| `porcentaje` | `NUMERIC(5,2)`, `CHECK (porcentaje > 0 AND porcentaje <= 90)` |
| `categoria_id` **o** `producto_id` | Exactamente uno (`CHECK`) |
| `inicio`, `fin` | `TIMESTAMPTZ`, `CHECK (fin > inicio)` |
| `activa` | Encendido/apagado sin borrar |

Promoción inicial **`bombas-10`**: 10 % en *Bombas de agua*, del 2026-12-01 00:00 al 2027-02-01 00:00
(hora del centro de México). Se crea con `INSERT … ON CONFLICT DO NOTHING` (no pisa cambios del admin).

### 2.2 Reglas de precio (`backend/app/precios.py`)

- **Decimal en todo el cálculo**, nunca `float`. Redondeo `ROUND_HALF_UP` a centavos **sobre el precio
  unitario**; el importe es `precio_unitario × cantidad` (lo que ve el cliente cuadra al centavo).
- **Una sola promoción por producto** (no se acumulan): la de mayor porcentaje vigente; empate → código.
- Vigente = `activa AND inicio <= ahora < fin` (vencidas y futuras no aplican).
- Precio final nunca negativo ni mayor que el original; el porcentaje máximo es 90 %.
- El **cliente no envía precios**: los esquemas Pydantic usan `extra="forbid"`; un campo `precio`
  en el pedido se rechaza con 422.
- **Precios históricos:** cada línea de `detalle_pedido` guarda `precio_original`, `precio_unitario`,
  `descuento_pct` y `promocion_codigo`; el pedido guarda `subtotal` y `descuento_total`. Cambiar o
  terminar la promoción no altera pedidos anteriores.

### 2.3 Endpoints

| Método y ruta | Rol | Uso |
|---|---|---|
| `GET /v1/products?promocion=true&disponible=true&orden=precio_asc` | Público | Catálogo con `precio_final`, `descuento_pct`, `ahorro`, `promocion` |
| `GET /v1/promotions?zona=` | Público | Promociones vigentes (banner) |
| `POST /v1/orders/quote` | Cliente | **Vista previa sin efectos** (`SET TRANSACTION READ ONLY`) |
| `POST /v1/orders` | Cliente | Confirmación; `total_esperado` y `clave_idempotencia` son **obligatorios** |
| `GET /v1/orders/{zona}/{id}` | Dueño / staff | Detalle con precios históricos |
| `GET/POST /v1/admin/promotions`, `PUT/PATCH /v1/admin/promotions/{codigo}` | **Admin** (`require_admin`) | Crear, editar, activar y desactivar. La lista incluye `alineacion` (§2.5) |
| `POST /v1/admin/promotions/reconciliar` | **Admin** | Alinear las zonas en el momento |
| `GET /v1/admin/metrics` | Admin | Agrega `descuentos_otorgados` y `pedidos_con_descuento` (sin cancelados) |

Las altas y cambios de promociones quedan en la **bitácora de seguridad** (`promocion_creada`,
`promocion_modificada`, `promocion_activada`, `promocion_desactivada`) con el id del administrador.
Un cliente o repartidor recibe 403; sin sesión, 401.

### 2.4 Confirmación del pedido

1. Revalida existencias, precios y promociones **dentro de la transacción** (no confía en la vista previa).
2. Si el total calculado ≠ `total_esperado` → **409 `cotizacion_cambiada`** con la cotización nueva; no
   se registra nada y la app pide confirmar el nuevo total.
3. `clave_idempotencia` única por cliente (índice parcial): reintentar la misma confirmación devuelve el
   mismo pedido (`repetido: true`), incluso con dos solicitudes simultáneas (se atrapa `UniqueViolation`).
4. Sin existencias → **409 `stock_insuficiente`**; el carrito se conserva en la app.
5. El evento del outbox incluye subtotal, descuento, promociones y líneas (para `craftcito_analytics`).

**Versiones anteriores de la app.** `total_esperado` y `clave_idempotencia` quedaron opcionales en la primera
versión de esta rama para que las apps ya publicadas siguieran comprando. Eso dejaba abierto el camino que
el cambio quería cerrar: un pedido sin vista previa, sin comparar el total y sin protección contra
duplicados. Ahora son obligatorios. Una app anterior recibe **426** con un texto que ya sabe mostrar
(«Actualiza Craftcito para confirmar tu pedido…»); no se registra nada y su carrito se conserva. Un valor
presente pero inválido da 422. El simulador interno crea sus pedidos dentro del servidor, sin pasar por este
endpoint.

### 2.5 Escritura en tres zonas, detección y reconciliación

**Guardar.** Crear o editar una promoción abre una transacción por zona, valida en las tres (categoría o SKU
existentes, código duplicado) y **solo entonces** confirma cada una. No es un 2PC: si una zona cae justo
entre dos `COMMIT`, queda con la versión anterior y ese producto tendría otro precio en esa zona.

**Detectar.** Cada guardado escribe el **mismo `actualizado_en`** en las tres zonas, siempre mayor que el
anterior: funciona como número de versión. `app/alineacion_promociones.py` compara el contenido por `codigo`.

**Reconciliar.** Gana la versión más reciente y se copia a las zonas atrasadas o que no la tienen. Usa el mismo
bloqueo que el guardado, así que nunca ve un cambio a medias. Ocurre:

| Cuándo | Cómo |
|---|---|
| Al fallar un guardado a medias | La API lo completa enseguida. Si la zona sigue caída responde 503 y explica qué zona falta |
| Cada 60 s | Un hilo de la API (`PROMOCIONES_REVISION_SEG`, 0 lo apaga). Si una zona no responde, alinea las demás y reintenta |
| Al cambiar el estado | Antes de activar o desactivar, para partir de la versión vigente |
| A mano | Panel → Promociones → «Alinear ahora», o el comando de abajo |

```bash
sudo docker compose -f compose.yaml -f compose.produccion.yaml -f compose.tls-postgres.yaml -f compose.tls-postgres-estricto.yaml --env-file .env \
  exec -T api python -m scripts.promociones_alineacion           # revisa (salida 1 si algo no coincide)
```

Con `--apply` corrige. Corre con la cuenta de la API; no necesita la administrativa. Úsalo también después de
restaurar el respaldo de una sola zona.

**Lo que no se adivina.** Si dos zonas tienen la misma versión con contenido distinto (alguien editó con SQL),
se reporta como conflicto y no se toca; volver a guardar la promoción en el panel decide cuál vale. Tampoco
se copia a una zona donde falta la categoría o el producto: queda pendiente hasta cargar el catálogo.

**Límite.** Durante un fallo parcial las zonas pueden diferir hasta un minuto después de que la zona vuelva. En
ese lapso cada pedido sigue siendo correcto para su zona: se cobra lo que mostró su vista previa.

La bitácora anota `promocion_parcial`, `promociones_desalineadas` y `promociones_reconciliadas`.

### 2.6 Mínimo privilegio

`promociones.migrar` (lo ejecuta la tarea `migraciones`, que conoce el **nombre** de la cuenta de la API, no su
contraseña) concede a `craftcito_api` solo
`SELECT, INSERT, UPDATE` en `promociones` y `USAGE` de su secuencia. El worker del outbox
(`craftcito_worker`) **no** puede leer promociones ni las columnas de precio histórico. Probado en
`tests/infra/test_minimo_privilegio.sh` §4b.

---

## 3. App Flutter

### 3.1 Flujo de compra

**Catálogo → Carrito → Destino → Vista previa → Confirmación → Seguimiento**

- **Carrito** (`shopping_sheets.dart`): precio con descuento por línea, ahorro estimado, total
  estimado y selector de destino. El botón es **«Revisar pedido»** (ya no confirma directamente).
- **Vista previa** (`screens/checkout_preview.dart`): indicador de pasos, zona y sucursal, destino,
  cada línea (SKU, cantidad, promoción, precio original tachado, precio final, importe, ahorro),
  subtotal, descuentos, envío («Sin costo»), total y avisos. Botones **«Confirmar pedido»** y
  **«Regresar al carrito»**.
- **Confirmación** (`AppState.confirmOrder`): envía el `total_esperado` mostrado y una clave de 32
  hexadecimales generada con `Random.secure()`, la misma para los reintentos de esa intención de compra.
  El botón se desactiva y muestra «Confirmando…»; no se puede salir mientras tanto. El carrito se
  vacía **solo** si el pedido se creó.
- Precio cambiado → aviso y botón «Confirmar con el nuevo total». Sin existencias → aviso y carrito intacto.

### 3.2 Promociones en la interfaz

- Etiqueta **«-10 %»** con ícono (nunca solo color), precio original **tachado**, precio final y
  «Ahorras MXN …» en tarjetas, ficha, carrito, vista previa e historial.
- **Banner real**: las tarjetas de promoción salen de `GET /v1/promotions`; al tocarla se abre la tienda
  filtrada por productos con descuento (`promocion=true`). Se quitó el texto «Descuento ilustrativo».
- Filtros del catálogo: **Con descuento**, **Solo disponibles** y orden (relevancia, precio ↑/↓, nombre).
- **Historial**: cada pedido muestra el precio tachado y «Ahorraste …»; al tocarlo abre el detalle
  con los precios históricos.
- **Administración** → pestaña **Promociones**: lista con estado (Vigente, Programada, Vencida,
  Desactivada), interruptor de activación, alta y edición con validación de campos; el porcentaje se
  envía como texto decimal (no `float`). Métricas: descuentos otorgados y pedidos con descuento por zona.

### 3.3 Modo oscuro y colores

- `CraftColorsTheme` (`ThemeExtension`) centraliza los colores **semánticos** de claro y oscuro: fondo,
  superficie, texto, texto secundario, líneas, acción, éxito, advertencia, error, promoción y
  disponibilidad. Las pantallas del cliente leen `context.craft` en lugar de colores fijos.
- Se corrigieron textos invisibles en oscuro: título del catálogo, filtros, ficha, carrito (fondo crema
  fijo con texto claro), diálogo de inicio de sesión, historial y etiquetas blancas sobre coral.
- Temas de componentes (SnackBar, diálogos, hojas, menús, chips, tooltips, entradas, botones).
- **Persistencia**: el botón de tema alterna Sistema → Claro → Oscuro y se guarda en
  `SharedPreferences` (`theme`).
- **WCAG AA verificado** con `textContrastGuideline` en catálogo, carrito y vista previa (claro y
  oscuro) y con una prueba de razón de contraste ≥ 4.5:1 para cada par semántico.
- **Administración y reparto** también siguen el tema; el botón aparece para todos los roles.
  `staff_dark_mode_test.dart` comprueba AA en claro y oscuro: las siete secciones de administración y el
  diálogo de promoción, los estados del reparto (desconectado, esperando, oferta, recoger, cargar, en camino,
  entregar, error), el recorrido y los dos accesos.

### 3.4 Navegación

- El **logo** lleva al inicio del rol, cierra pantallas secundarias y **no** cierra sesión ni vacía el carrito.
- Flecha de regreso con **ruta de respaldo** (`CraftBackButton`): sin historial (enlace directo en web,
  p. ej. `/administracion`) vuelve a `/` en lugar de dejar a la persona sin salida.
- Botón Atrás de Android / navegador / Esc (`PopScope`): pestaña → Inicio → portada (visitante); la
  vista previa no se cierra mientras se confirma; el diálogo de promoción no se cierra mientras guarda.
- La pestaña, el filtro, el carrito, la sesión y el tema viven en `AppState`: no se pierden al navegar.

### 3.5 Responsivo

- Barra superior: las pestañas de escritorio se muestran solo si caben (≥ 1360 px para visitantes, que
  tienen más accesos; ≥ 1180 px con sesión). En anchos intermedios de Windows se usa la barra inferior;
  el logo se reduce con `FittedBox` en lugar de encimarse.
- Precios en una sola línea que se reduce (nunca se corta). Se corrigió un desborde previo a 360 px
  (chips de la portada) y se ajustó el alto del carril de productos para el precio rebajado.
- Prueba automática en **9 tamaños** (360, 390, 768, 1024, 1200, 1280, 1366, 1440, 1920) × claro/oscuro ×
  visitante/cliente × pestañas Inicio/Tienda/Pedidos: sin desbordes.

---

## 4. Rendimiento con 1,000 productos (medido en local)

`backend/scripts/medir_catalogo.py` (solo GET), 30 repeticiones por escenario, API en Docker Desktop
(Windows) sobre la base local de 1,715 productos por zona. Tiempos de extremo a extremo por HTTP:

| Escenario | Resultados (centro) | p50 (ms) | p95 (ms) |
|---|---:|---:|---:|
| Primera página (24) | 1,715 | 60 | 67 |
| Página 20 | 1,715 | 62 | 78 |
| Búsqueda «bomba» | 110 | 72 | 90 |
| Búsqueda por SKU «TUB-PVC» | 30 | 91 | 176 |
| Categoría «Conexiones hidráulicas» | 220 | 50 | 97 |
| Solo con promoción | 104 | 62 | 89 |
| Orden por precio ascendente | 1,715 | 64 | 104 |
| Precio descendente + disponibles | 1,633 | 48 | 63 |
| Combinado (texto + categoría + orden + disponibles) | 135 | 39 | 58 |
| `/v1/categories` | — | 33 | 48 |
| `/v1/promotions` | — | 31 | 40 |

Las tres zonas dan cifras similares (p95 máximo 176 ms). En PostgreSQL la búsqueda con orden tarda
**7.3 ms** (`EXPLAIN ANALYZE`); el resto es red de Docker Desktop y serialización. Índices:
`idx_productos_activos_precio` (nuevo), los de búsqueda existentes, `idx_promociones_categoria` e
`idx_promociones_producto` (parciales, solo activas).
Estas cifras **no** son de producción.

---

## 5. Pruebas

| Suite | Resultado (2026-12-02, local) |
|---|---|
| pytest con 3 PostgreSQL efímeros (`CRAFTCITO_TEST_DB=1`) | **218 aprobadas**, 0 fallidas |
| ruff | Sin hallazgos |
| bandit (`-ll`) | 0 de severidad media o alta |
| pip-audit | Sin vulnerabilidades conocidas |
| `flutter analyze` | Sin observaciones |
| `flutter test` | **104 aprobadas**, 0 fallidas |
| `tests/infra/test_minimo_privilegio.sh` | 38/38 (incluye §4b de promociones) |
| `tests/infra/test_separacion_credenciales.sh` | 46/46: la API lee las promociones que crea `migraciones`, alineación con la cuenta de la API, catálogo de 1,000 y rollback |

Pruebas nuevas destacadas:

- `test_precios.py` (14): redondeo, límites 0/90 %, no acumulación, vigencia, totales.
- `test_alineacion_promociones.py` (17): guardado a medias, creación incompleta, zona caída, conflicto manual,
  permisos, comando y vigilante.
- `test_promociones_pedidos_integracion.py` (30): app anterior rechazada sin registrar nada, 10 % en catálogo, filtros y orden, paginación, cotización
  sin escrituras, manipulación de precio → 422, confirmación con precios históricos y outbox,
  idempotencia secuencial y **concurrente** (hilos), cambio de precio → 409 y reconfirmación, sin
  existencias, RBAC 401/403, promociones inválidas, por producto, desactivada, vencida, futura, sin
  acumulación y métricas.
- Flutter: `checkout_preview_test.dart` (8), `promotions_ui_test.dart` (9),
  `theme_navigation_test.dart` (27: tema y persistencia, contraste, logo, atrás, sin historial,
  filtros y carrito conservados, 18 combinaciones de tamaño).

No se desactivó ninguna prueba. Se actualizaron tres pruebas existentes porque el contrato cambió a
propósito: el carrito muestra el precio en la línea **y** en el total, la ficha ya no dice «no es una
cotización oficial» sino que el importe se confirma en la vista previa, y el pedido ahora pasa por la
cotización (se verifica que envía `total_esperado` y la clave, y que no envía precios).

---

## 6. Compatibilidad

| Componente | Efecto |
|---|---|
| PR de mínimo privilegio (`craftcito_api`, `craftcito_worker`) | Sin permisos nuevos para el worker; la API solo recibe `SELECT/INSERT/UPDATE` en `promociones` |
| `craftcito_analytics` / Outbox | El evento conserva sus campos y agrega `subtotal`, `descuento`, `promociones` y `lineas` |
| CORS | Se agregan `PUT` y `PATCH` (solo para los orígenes ya permitidos): sin ellos, la web de Vercel no podía editar ni desactivar promociones |
| CSP, HSTS, gateway | Sin cambios; los endpoints nuevos usan el mismo prefijo `/v1` y el JWT existente |
| Apps ya instaladas o abiertas | Ven el catálogo y sus pedidos, pero no pueden confirmar hasta actualizarse (§2.4) |
| JWT / RBAC | `require_admin` en todas las rutas de administración de promociones |
| CI | Las suites corren igual; no se agregaron servicios |
| PR #39 (simulador Android de Salvador) | `driver_panel.dart` cambia solo colores; no se tocan el constructor, `_media`, `initState` ni `onAppResumed`. La fusión simulada (`git merge-tree`) no tiene conflictos |
| Pedidos anteriores | `COALESCE` en `subtotal` y `precio_original`; siguen mostrándose bien |

---

## 7. Despliegue (lo ejecuta el equipo; nada se aplicó en producción)

**Antes:** el PR #41 ya desplegado y estable con `PROCEDIMIENTO_DESPLIEGUE.md`. Ese procedimiento espera que el
catálogo no cambie, así que **no** se usa para este despliegue: aquí se aplica el general.

El orden importa. La app nueva necesita la API nueva (vista previa) y las apps anteriores no pueden confirmar
con la API nueva, así que los pasos 2 y 3 van **seguidos**.

```bash
cd ~/craftcito
# Vigente desde el 2026-12-06: TLS interno activo (fases 1 y 2). Ver DESPLIEGUE_VERSION_FINAL.md §8.
DC="sudo docker compose -f compose.yaml -f compose.produccion.yaml -f compose.tls-postgres.yaml -f compose.tls-postgres-estricto.yaml --env-file .env"
export ARCHIVOS_EXTRA="-f compose.tls-postgres.yaml -f compose.tls-postgres-estricto.yaml"
```

1. **Revisar** el SHA completo aprobado: `bash scripts/actualizar_produccion.sh --revisar <sha>`.
2. **API:** `bash scripts/actualizar_produccion.sh --aplicar <sha>`. Hace el respaldo validado, ejecuta
   `migraciones` en un contenedor aparte (crea `promociones`, columnas, índices, permisos y `bombas-10`),
   recrea `api`, `mongo_worker` y `gateway`, y verifica.
3. **Web** en Vercel, inmediatamente después, con el mismo SHA (incluye las 1,000 imágenes). Después el APK y
   Windows. Quien tenga la web abierta debe recargarla.
4. **Catálogo:** simulacro, revisar la salida y solo entonces aplicar. La credencial administrativa existe solo
   dentro de este contenedor, que se elimina al terminar:

```bash
$DC run --rm --no-deps -T migraciones python -m scripts.catalogo_demo            # simulacro
$DC run --rm --no-deps -T migraciones python -m scripts.catalogo_demo --apply    # aplicar
$DC run --rm --no-deps -T migraciones python -m scripts.catalogo_demo --verify   # verificar
$DC run --rm --no-deps -T migraciones python -m scripts.catalogo_demo            # debe decir +0
$DC ps -a --format '{{.Service}}' | grep migraciones || echo "OK no queda ningún contenedor administrativo"
```

5. **Verificar:** `GET /v1/promotions` muestra `bombas-10`; una bomba tiene `precio_final` = 90 %; la vista previa
   no crea pedidos; `$DC exec -T api python -m scripts.promociones_alineacion` termina en `PROMOCIONES ALINEADAS`.

### Rollback

- **App**: volver al despliegue anterior en Vercel (Promote) o reinstalar el APK anterior.
- **API**: `bash scripts/actualizar_produccion.sh --revertir <sha-anterior>`. Revertir **también la web**: la app
  nueva no puede confirmar con la API anterior. Las columnas nuevas son opcionales
  (`NULL`/`COALESCE`) y la API anterior las ignora; **no** hay que borrarlas.
- **Promoción**: desactivarla desde Administración o `PATCH /v1/admin/promotions/bombas-10 {"activa": false}`.
- **Catálogo**: no se borra. Si hiciera falta ocultarlo, `UPDATE productos SET activo = false` para los SKU
  de `catalogo_variantes` (decisión del equipo; los pedidos históricos se conservan). Como último recurso,
  restaurar el respaldo del paso 1.

---

## 8. Riesgos y pendientes reales

| # | Riesgo / pendiente | Mitigación |
|---|---|---|
| R1 | Escritura de promociones en 3 zonas sin 2PC | Detección y reconciliación automática (§2.5). Queda una ventana de hasta 60 s tras volver la zona |
| R2 | El envío es siempre 0 (simulado) | Documentado en la vista previa; el modelo de totales ya admite envío |
| R3 | Precios de referencia inventados | Aviso en la ficha y en la vista previa; no son cotizaciones |
| R4 | Cifras de rendimiento solo locales | Repetir `medir_catalogo.py` contra un entorno de pruebas autorizado |
| R5 | Las apps anteriores no pueden comprar tras actualizar la API | Publicar la web enseguida y avisar a quien tenga el APK (§7) |
| P1 | Probar en un **Android físico** (no se hizo) | Evidencia del equipo |
| P2 | Despliegue en Azure/Vercel y carga del catálogo en producción | Lo ejecuta el equipo con autorización |
| P3 | Capturas para el reporte | Lista en §9 |

## 9. Capturas que faltan (las toma el equipo)

1. Tienda con la etiqueta -10 % y precio tachado (claro y oscuro).
2. Banner de promoción → tienda filtrada «Con descuento».
3. Vista previa del pedido completa y pedido confirmado en el historial con «Ahorraste».
4. Aviso de precio cambiado (desactivar la promoción entre la vista previa y la confirmación).
5. Administración → Promociones (lista, edición) y métricas con descuentos.
6. Ventana de Windows a ~1200 px sin encimarse la barra superior.
7. Salida del simulacro, `--apply` y `--verify` del catálogo en el entorno donde se cargue.
