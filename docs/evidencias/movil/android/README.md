# Evidencias de Android físico — Issue #19

Estado: evidencia parcial; el issue todavía no cumple todos sus criterios de aceptación.

## Entorno

- Responsable de las pruebas: Salvador Amézquita.
- Dispositivo físico: modelo 2201117SG (identificado mediante ADB).
- Sistema: Android 13, API 33.
- Fechas de las capturas: 29 de noviembre y 1 de diciembre de 2026, según sus nombres de archivo.
- APK: release firmado con llave propia, compilado desde el commit `a483c9c`, según el registro de la sesión de instalación.
- Conexión de prueba: API local de Docker en `http://localhost:8000`, mediante USB con `adb reverse tcp:8000 tcp:8000`.

## Archivos revisados

Las capturas originales se conservan en `issue-19/`.

| Archivo | Contenido visible |
|---|---|
| `Screenshot_2026-11-29-23-00-18-662_mx.uaa.craftcito (1).jpg` | Portada de la app abierta en Android. |
| `Screenshot_2026-12-01-17-33-46-463_mx.uaa.craftcito.jpg` | Panel administrativo con un pedido de prueba pendiente de asignación. |
| `Screenshot_2026-12-01-17-35-21-113_com.google.android.permissioncontroller.jpg` | Solicitud del permiso de cámara desde el panel del repartidor, con un pedido aceptado. |
| `Screenshot_2026-12-01-17-36-44-824_mx.uaa.craftcito.jpg` | Carrito con un Tinaco 1100 L, cantidad 1, subtotal MXN 2,899.00. No muestra esquina de entrega. |

## Pruebas realizadas y límites de la evidencia

- Instalación y apertura: confirmadas por Salvador; la portada está capturada.
- Conexión al catálogo: Salvador confirmó que los productos cargaban desde la API. Falta captura del catálogo.
- Persistencia: Salvador confirmó que el carrito se conservó tras cerrar y reabrir. Falta una pareja de capturas antes/después o video para documentar la secuencia.
- Cámara: se observa la solicitud de permiso. Esta imagen por sí sola no demuestra la aceptación, el rechazo ni la carga de una foto.
- El panel administrativo no sustituye una captura de seguimiento del repartidor.

## Pendientes para cerrar #19

- [ ] Captura del catálogo.
- [ ] Carrito con esquina de entrega, en una versión que incluya esa función.
- [ ] Captura del seguimiento del repartidor.
- [ ] Evidencia del permiso de cámara rechazado y de la respuesta de la app.
- [ ] Evidencia del permiso aceptado y del uso de la cámara al adjuntar una foto de prueba.
- [ ] Evidencias de persistencia antes/después del cierre.
- [ ] Revisión del PR por Luis.

## Reproducción de la prueba de persistencia

1. Con la API disponible, abrir el catálogo y agregar productos al carrito.
2. Capturar productos, cantidades y zona.
3. Mandar la app a segundo plano y forzar su detención desde Ajustes de Android.
4. Reabrir sin borrar almacenamiento ni desinstalar.
5. Comparar el carrito y guardar la segunda captura.

Documento preparado con asistencia de IA, a partir de las capturas y de los resultados comunicados por Salvador. Pendiente de revisión humana antes de integrar.
