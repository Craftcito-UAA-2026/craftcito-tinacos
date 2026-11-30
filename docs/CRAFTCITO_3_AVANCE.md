# CRAFTCITO 3.0: avance y límites

## Experiencias

- La portada pública permite abrir el catálogo sin iniciar sesión y ofrece accesos separados de reparto y administración.
- El cliente tiene un inicio, catálogo, carrito, pedidos, seguimiento y cuenta. El inicio consulta pedidos recientes autenticados. El catálogo consume la API y distingue referencias por SKU cuando no hay una fotografía verificada; el carrito usa panel lateral en escritorio y hoja inferior en móvil.
- El repartidor conserva las etapas autorizadas por el servidor, la evidencia y el recorrido simulado.
- La administración dispone de navegación para resumen, pedidos y asignaciones, repartidores, zonas e inventario de consulta. La búsqueda de pedidos filtra los registros cargados (hasta 50 por zona); el inventario consulta y pagina la API.

## Sesión

Al arrancar se comprueba la identidad con `GET /v1/auth/me`; no se utiliza el rol local como autorización. Un 401 de una solicitud autenticada cierra la sesión y se programa el vencimiento que figura en el JWT. Si falla la red durante la restauración, no se abre el portal protegido y se permite reintentar.

Tras una expiración se solicita de nuevo el acceso del rol anterior. Los pedidos mostrados en memoria se limpian al cambiar de sesión para evitar que aparezcan en otra cuenta.

El backend actual emite JWT de cuatro horas y no ofrece renovación ni cookies de sesión. Se mantiene el almacenamiento de tokens ya existente mediante `shared_preferences`: **en web puede ser accesible a JavaScript y no es equivalente a una cookie HttpOnly; en plataformas nativas no sustituye al almacenamiento seguro del sistema**. Antes de desplegar para uso real hay que diseñar un contrato de sesión con cookies `HttpOnly`, `Secure`, `SameSite`, protección CSRF y renovación/revocación, y almacenamiento seguro nativo cuando corresponda. Este cambio requiere revisar autenticación, CORS y despliegue; no se alteró el contrato backend en este avance.

## Límites pendientes

- La API no entrega fotografías verificadas por SKU; se usan referencias tipográficas, no imágenes que representen un producto distinto.
- Las rutas y posiciones son simuladas. Las ventas del panel se etiquetan como simuladas.
- La edición de inventario, filtros del lado del servidor para pedidos, renovación de credenciales y estados de entrega más allá del contrato existente no se presentan como funciones terminadas.
- Las imágenes ambientales de la portada se cargan desde una fuente externa y cuentan con una alternativa visual si no están disponibles.
- La validación con cuentas reales de los tres roles, pagos/pedidos de prueba, cámara, galería y dispositivo físico requiere un entorno de prueba autorizado y credenciales adecuadas. Las pruebas automatizadas usan respuestas simuladas y no demuestran una operación real de extremo a extremo.

## Verificación de este avance

- `flutter analyze --no-pub`: sin observaciones.
- `flutter test --no-pub`: 35 pruebas aprobadas, incluyendo restauración, expiración, aislamiento de sesiones, navegación por rol, catálogo, carrito y administración.
- `flutter build web --no-pub --no-wasm-dry-run`: compilación correcta en `mobile/craftcito_app/build/web`; Flutter mostró una advertencia de fuentes Cupertino.
- La API local respondió saludable, con 719 productos en la zona centro; los endpoints protegidos probados rechazaron peticiones anónimas con 401.
- Mediante un proxy temporal de solo lectura se comprobó en navegador la entrada anónima al catálogo, búsqueda por `BOM-05`, filtro de Bombas y adición local al carrito. El proxy se retiró después de la prueba. La corrección posterior del precio recortado en móvil tiene prueba de widget; la segunda inspección visual no pudo completarse porque el servidor temporal devolvió una respuesta vacía.
- La portada se inspeccionó visualmente a 1440, 768 y 390 px. Las áreas autenticadas no se inspeccionaron con cuentas reales. El origen permitido por CORS, `localhost:8085`, estaba ocupado por una instancia Flutter preexistente y no se detuvo.
- No se ejecutó `pytest` de backend: no estaba instalado en Python local ni en el contenedor de la API. No se instalaron paquetes en el contenedor ni se modificaron las bases.
