# Craftcito — Experiencia tipo marketplace y plataforma de reparto

**Objetivo:** obtener una experiencia de compra y entrega moderna inspirada en patrones generales de Uber Eats y de las aplicaciones de reparto, con diseño e identidad Craftcito propios y sin reproducir logos ni recursos de terceros.

## Las tres experiencias

| Público | Entrada | Funcionalidad |
| --- | --- | --- |
| Visitante / cliente | Tienda inicial (`/`) | Explora productos antes de iniciar sesión. Se registra como `cliente`, consulta precios por zona, busca y compra; tiene historial y seguimiento |
| Repartidor | Portal específico (`/repartidores`) | Inicio de sesión con rol `repartidor`, **sin autorregistro público**; ve solamente sus entregas asignadas, confirma etapas, abre mapa simulado y adjunta evidencia |
| Administrador | Acceso de operaciones (`/administracion`) | Sesión `admin`; consulta pedidos de tres zonas, métricas, crea repartidores y asigna entregas. En la tienda puede consultar catálogo sin comprar |

**La autorización real reside en FastAPI.** La interfaz comprueba que el rol devuelto por inicio de sesión corresponda a la puerta utilizada. El backend consulta el rol real en PostgreSQL Centro en cada ruta protegida.

## Recorridos del usuario

**Compra:**
`Tienda abierta → Buscar/filtrar → Añadir al carrito → Iniciar sesión o registrar cliente → Confirmar compra simulada → Pedido sin asignar → Consultar seguimiento → Entrega registrada`

**Repartidor:**
`Portal de reparto → Ingreso con cuenta autorizada → Mis entregas → Aceptar → Recoger → Iniciar recorrido → Terminar → Evidencia`

**Administrador:**
`Portal de operaciones → Ingreso con cuenta privilegiada → KPI por zona → Ver pedidos → Crear/consultar repartidores → Asignar → Supervisar`

**Seguridad y datos:** datos sensibles y pedidos privados no deben filtrarse al catálogo público. Las órdenes tienen una referencia **zona + id** porque cada nodo PostgreSQL usa su propio ID local. Pagos y rutas son simulaciones académicas.

## Diseño actual

- Paleta original Craftcito: azul noche `#102F3F`, turquesa `#008F8B`, menta `#78ECD4`, fondo suave `#F4F8F8`.
- Cabecera adaptable, acceso de cliente separado de reparto y operaciones, tarjetas con radios suaves.
- Portada de tienda con buscador, selector de zona, categorías extraídas de la API y recuento de resultados.
- Producto con ilustración categórica, SKU, precio, inventario, carrito interactivo y animación al pasar el cursor.
- Paneles operativos con indicadores por zona y botones por etapa de entrega.
- Mapa de recorrido ficticio en la cuenta del repartidor, además del seguimiento del cliente.

## Próximas mejoras de calidad

1. **Catálogo real**: imágenes propias/licenciadas por producto, descripción, variantes, ficha detallada y datos de almacén. Los 715 productos añadidos siguen siendo datos sintéticos, no se deben presentar fotografías genéricas como productos verificados.
2. **Experiencia de compra**: carrito lateral, dirección de entrega, pasos de checkout, cálculos transparentes de costo/logística cuando estén definidos, favoritos, historial con detalle de artículos, búsquedas sugeridas.
3. **Onboarding de reparto**: solicitud pública de aspirante y revisión/aprobación por administrador, sin elevación de rol desde el registro público; controles de disponibilidad y cupos.
4. **Reparto simulado más realista**: bandeja de entregas con detalles, paradas, cronología de eventos, avisos internos, accesibilidad y gestión de errores. GPS real solo mediante consentimiento, permisos y backend explícitos.
5. **Administración**: filtros por fecha/estado/zona, reportes de MongoDB, bitácoras de asignación, gestión de productos y usuarios, paginación de pedidos.
6. **Arquitectura**: separar funciones en `features/auth`, `features/store`, `features/orders`, `features/driver`, `features/admin`, migrar servicios a repositorios tipados, pruebas widget/integración y análisis estático en CI.
7. **Publicación**: rutas y redirecciones web seguras, URL de despliegue, HTTPS, buenas prácticas de sesión, diseño responsive y pruebas en Android/Windows.

## Estado de esta iteración

Los cambios están en `feature/base-integrador-4-materias`, no en `main`. Las pantallas nuevas y pruebas de rol requieren `flutter analyze`, `flutter test` y ejecución en Chrome antes de darse por verificadas. No se incluyen nuevos recursos gráficos protegidos de Uber ni se modifican datos de PostgreSQL en esta actualización de interfaz.
