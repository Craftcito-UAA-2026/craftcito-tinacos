# Ampliación del catálogo hidráulico — Craftcito

## Objetivo
El proyecto se presenta como tienda de **tinacos y materiales hidráulicos para conducción, almacenamiento, filtración, bombeo, medición e instalación de agua**. No se limita a tinacos.

Se preparó un catálogo **SINTÉTICO** y reproducible de **715 SKU** repartidos en **22 categorías**. Precios en MXN e inventarios son FICTICIOS y se usan únicamente para pruebas académicas. No son marcas, cotizaciones ni productos verificados de proveedores.

### Categorías
Tinacos; Cisternas; Bombas de agua; Tubería PVC hidráulico; Tubería CPVC; Tubería PPR; Tubería PEAD; Tubería de cobre; Conexiones PVC; Conexiones CPVC; Conexiones PPR; Conexiones de cobre; Válvulas; Mangueras; Filtros y purificación; Riego; Medición y control; Selladores y adhesivos; Herramientas de instalación; Calentadores de agua; Accesorios para tinacos; Sanitarios hidráulicos.

## Cómo ejecutarlo desde PowerShell en Windows

En la carpeta local `CRAFTCITO_tinacos`, sobre la rama `feature/base-integrador-4-materias`:

```powershell
git status
git pull origin feature/base-integrador-4-materias
docker compose up -d --build api
docker compose run --rm migraciones python -m scripts.ampliar_catalogo
```

El último comando **solo muestra un resumen, NO escribe en las bases**. Si el total indicado es 715 y se autoriza cargar datos de prueba:

```powershell
docker compose run --rm migraciones python -m scripts.ampliar_catalogo --apply
docker compose run --rm migraciones python -m scripts.ampliar_catalogo --verify
```

Se insertan SKU e inventarios inexistentes en las tres bases `pg_norte`, `pg_centro` y `pg_sur`. La carga es **idempotente**: repetirla NO duplica SKU y NO restaura ni altera precios/stocks ya existentes. Tampoco elimina ni modifica pedidos. Se confirma por transacción en cada zona; si una zona falla puede reintentarse la carga, sin duplicar las otras.

**IMPORTANTE:** no ejecutar `docker compose down -v`, `TRUNCATE`, `DROP` ni recrear volúmenes. El contenedor Docker no es una copia de seguridad de la BD. Antes de realizar cambios estructurales, preparar un `pg_dump` por zona.

## Verificar desde la API (PowerShell)
```powershell
$r = Invoke-RestMethod "http://localhost:8000/v1/products?zona=centro"
$r.products.Count
$r.products | Group-Object categoria | Sort-Object Count -Descending |
    Select-Object Count, Name
$r.products | Where-Object { $_.sku -like "HID-*" } |
    Select-Object -First 10 sku,nombre,precio,existencias
```

El stock de `TIN-1100` en Centro seguirá siendo el que quedó tras las compras reales de prueba; el cargador no lo reinicia. El identificador `id` de nuevos productos puede variar entre nodos. El mismo SKU identifica la referencia lógica, no los ID numéricos.

## Datos sintéticos para analítica (sin afectar las ventas reales)
El generador de registros CSV ahora usa los 715 SKU y su precio asociado:

```powershell
docker compose exec api python -m scripts.synthetic_csv --count 100000 --output outputs/pedidos_sinteticos_100k.csv
```

El CSV es sintético, se crea dentro del contenedor `api` y **no inserta 100,000 ventas en PostgreSQL**. Para conservarlo en la computadora:

```powershell
docker cp craftcito-api-1:/app/outputs/pedidos_sinteticos_100k.csv .\pedidos_sinteticos_100k.csv
```

Si cambia el nombre del contenedor, consultar `docker compose ps`. Para descargar una lista de 715 SKU desde el contenedor:

```powershell
docker compose run --rm -T migraciones python -m scripts.ampliar_catalogo --csv > catalogo_hidraulico.csv
```

## Evolución posterior del modelo de datos
El modelo actual tiene categorías, productos, inventario por sucursal, pedidos y detalles. Para un catálogo comercial real se recomienda **migrar** gradualmente agregando: marcas, proveedores, unidades de medida, especificaciones/variantes técnicas (diámetro, material, presión nominal, capacidad), imágenes, ubicaciones de almacén, precios vigentes e historial de costos. No crear una nueva base por cada categoría.

La API cuenta con **búsqueda, filtro por categoría y paginación opcional**:
- `GET /v1/categories?zona=centro`: categorías y cantidades activas disponibles en Centro.
- `GET /v1/products?zona=centro&q=tubo&page=1&page_size=24`: productos cuyo nombre o SKU contiene "tubo" (sin importar mayúsculas).
- `GET /v1/products?zona=centro&categoria=V%C3%A1lvulas&page=1&page_size=24`: filtra por categoría exacta.
- `GET /v1/products?zona=centro&page=2&page_size=24`: segunda página.

La respuesta paginada añade `pagination: {page, page_size, total, total_pages, has_next}` y respeta el límite de **1 a 100** por página. Sin búsqueda, filtros ni `page`, el endpoint antiguo devuelve el catálogo completo, para **no romper la versión Flutter actual**. La integración visual de filtros, paginación y búsqueda en Flutter continúa pendiente: hasta que la actualicemos, su pantalla seguirá solicitando todo el catálogo. Las pruebas de rendimiento también están pendientes.

**Estado:** scripts y tests integrados en la rama de desarrollo; la carga a la BD del usuario aún no está ejecutada ni verificada.