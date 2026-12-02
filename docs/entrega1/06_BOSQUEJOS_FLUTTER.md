# Bosquejos de interfaz Flutter: Android, web y escritorio (Issue #6)

> Los bosquejos (wireframes) muestran la **estructura** de cada plataforma, no el diseño
> final. Las capturas de la app real están en
> [`docs/evidencias/movil/web/`](../evidencias/movil/web/). **[EQUIPO]** validar.
> El mapa y el repartidor son **simulados**: no hay rastreo GPS real.

## Bosquejos

### Android (teléfono)

![Bosquejo Android](bosquejos/android.svg)

1. Catálogo por zona. 2. Carrito en hoja inferior. 3. Seguimiento del reparto ficticio.

### Navegador web (escritorio y tablet)

![Bosquejo web](bosquejos/web.svg)

1. Catálogo en cuadrícula con filtros. 2. Seguimiento en panel lateral.

### Escritorio nativo (Windows / Linux)

![Bosquejo escritorio](bosquejos/escritorio.svg)

Panel de operaciones: indicadores por zona, pedidos sin asignar, ruta simulada y ajuste de inventario.

## Funciones comunes (un solo código Dart)

| Función | Pantalla |
|---|---|
| Catálogo por zona, búsqueda y filtros por categoría | `catalog_screen.dart`, `catalog_filters.dart` |
| Carrito persistente y compra simulada | `shopping_sheets.dart`, `state/app_state.dart` |
| Registro e inicio de sesión por rol | `login_dialog.dart`, `staff_access_screen.dart` |
| Historial de pedidos | `orders_screen.dart` |
| **Seguimiento del reparto ficticio** (etapas, dos semáforos, mapa simulado) | `tracking_screen.dart`, con datos de `backend/app/tracking.py` |
| Panel del repartidor ficticio y evidencia | `driver_panel.dart`, `driver_route_screen.dart` |
| Administración: inventario, métricas y asignación | `admin_workspace.dart`, `admin_inventory.dart` |

## Adaptaciones por plataforma

Se adapta por **ancho de ventana** (no por sistema operativo) y por **capacidades del
dispositivo**:

| Aspecto | Android | Web | Escritorio Windows/Linux |
|---|---|---|---|
| Navegación | `NavigationBar` inferior | Barra superior con enlaces; rutas con URL (`/`, `/repartidores`, `/administracion`) | `NavigationRail` lateral (compacto desde 900 px, expandido desde 1180 px) |
| Catálogo | 1–2 columnas | 2–4 columnas (desde 850 px: 3, desde 1200 px: 4) | 3–4 columnas |
| Carrito | Hoja inferior (`showModalBottomSheet`) | Panel/diálogo desde 900 px | Panel/diálogo |
| Evidencia de entrega | **Cámara nativa** con permiso en tiempo de ejecución (`permission_handler`) o galería | Selector de archivo | Selector de archivo |
| Persistencia local | SQLite (`sqflite`) | `shared_preferences` (el navegador no tiene SQLite) | SQLite (`sqflite_common_ffi`) |
| Teclado | — | Ctrl+K (buscar), / (filtrar), Esc (limpiar) | Igual que web |
| Ciclo de vida | Guarda el carrito al pausar y recarga al volver (`WidgetsBindingObserver`) | Igual | Igual |

## Estrategia de consumo de la API

- **Un solo cliente HTTP** (`lib/services/api*.dart`). La URL base se fija al compilar con `--dart-define=API_BASE_URL=...`. En local es `/api`, porque el gateway nginx sirve la app y la API en el mismo origen y así se evitan problemas de CORS. En el despliegue se apuntará a la URL pública de la API.
- **Autenticación.** El JWT se envía en `Authorization: Bearer`. Un 401 cierra la sesión. Si la cuenta no corresponde al portal (403), se rechaza el acceso. El rol lo decide el backend, nunca la app.
- **Tiempo límite.** 8 s por petición normal y 15 s para subir la evidencia (multipart).
- **Sin conexión.** El catálogo se guarda en caché local. Si la API no responde, se muestra lo último guardado con el aviso "Sin conexión: catálogo guardado. Compras deshabilitadas." Las compras se bloquean para no vender con existencias viejas, y el carrito no se pierde.
- **Seguimiento.** El cliente consulta `GET /v1/orders/{zona}/{id}/tracking` cada **3 s** y el repartidor actualiza su ruta cada **5 s**. Se usa sondeo (polling), sin WebSockets, para no requerir infraestructura extra.
- **Identificador de pedido.** Siempre (zona, id), porque cada fragmento numera por separado.
- **Transporte.** HTTPS vía gateway. En Android, `network_security_config` bloquea HTTP en claro, salvo hacia el equipo de desarrollo.

## Criterios de aceptación del Issue

- [x] Bosquejos legibles de las tres plataformas
- [x] Pantalla de seguimiento del reparto ficticio incluida
- [x] Funciones comunes y adaptaciones por plataforma documentadas
- [x] Estrategia de consumo de API descrita
