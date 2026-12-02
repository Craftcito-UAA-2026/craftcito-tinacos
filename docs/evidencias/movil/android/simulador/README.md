# Pruebas del simulador en Android — Issue #22

Estado: avance para revisión. La subida de foto no está validada; no cerrar el issue con esta evidencia parcial.

## Entorno

- Responsable: Salvador Amézquita.
- Dispositivo físico: 2201117SG, Android 13 (API 33).
- Fecha de la sesión: 1 de diciembre de 2026.
- Código probado: PR #31, commit `f380e24`.
- Ajustes locales para compilar: configuración de firma propia del commit `a483c9c`, AGP 9.1.1 y Gradle 9.5.1; dependencias resueltas con Flutter 3.50.1. Estos ajustes no se incluyen en este cambio documental.
- APK release instalado con la misma llave propia mediante `adb install -r`.
- API: Docker local, `http://localhost:8000`, accesible por USB con `adb reverse tcp:8000 tcp:8000`.
- API saludable y simulador activo comprobados mediante `/health` y `/v1/sim/estado`.
- Velocidad ×30; pedidos automáticos y aceptación de bots desactivados. Aceptación automática del repartidor de prueba desactivada.
- Rutas y posiciones simuladas; pedidos de prueba sin cobros reales.

## Evidencias revisadas

| Archivo | Resultado visible |
|---|---|
| [01_oferta.jpg](01_oferta.jpg) | Repartidor en línea con una oferta y cuenta regresiva de 17 segundos. Salvador confirmó su aceptación manual. |
| [02_ruta.jpg](02_ruta.jpg) | Recorrido hacia la sucursal, indicación de navegación y paso de recogida. |
| [03_antes_pausa.jpg](03_antes_pausa.jpg) | Estado del recorrido antes de enviar la app a segundo plano. |
| [04_despues_pausa.jpg](04_despues_pausa.jpg) | Recorrido activo después de volver; muestra paso de entrega. Las capturas no incluyen un identificador que permita comprobar por sí solo que es el mismo pedido; la continuidad fue reportada por Salvador. |
| [05_codigo.jpg](05_codigo.jpg) | Llegada al cliente y formulario para introducir el código de cuatro dígitos. No expone el código. |
| [06_entrega_confirmada.jpg](06_entrega_confirmada.jpg) | Una entrega registrada en el contador y estado «Esperando pedidos», después de la entrega con código reportada por Salvador. No muestra el mensaje transitorio de confirmación ni el ID del pedido. |
| [07_foto_guardada.jpg](07_foto_guardada.jpg) | Tras instalar la correcci?n, panel de entregas terminadas y mensaje ?Evidencia de entrega guardada?. La imagen muestra el pedido #4 de Centro entregado. |

Las capturas documentan momentos de la sesión, no una única secuencia continua: la imagen 06 muestra las 20:15 y las imágenes 03 y 04 las 20:23 y 20:24. No se presentan como una grabación cronológica del mismo pedido.


## Pasos y resultados reportados

1. Iniciar sesión administrativa en web y desactivar pedidos automáticos y aceptación de bots.
2. Conectar al repartidor desde Android y crear un pedido como cliente desde otra sesión web.
3. Recibir la oferta y aceptarla antes del vencimiento: realizado.
4. Seguir el recorrido simulado hacia sucursal y cliente: realizado.
5. Enviar la app a segundo plano y volver: el recorrido continuó según Salvador; se observó pérdida de posición de desplazamiento.
6. Consultar el código desde el cliente e introducirlo en Android: entrega realizada según Salvador, con contador posterior documentado.
7. Intentar adjuntar foto desde la tarjeta del pedido: la cámara abrió, pero al regresar la app volvió al inicio del panel; la subida no quedó confirmada.

## Contribución de Salvador y asistencia de IA

La participación en este issue incluyó diagnóstico, corrección de código con asistencia de Codex y validación en Android físico, además de recopilar capturas:

- Salvador configuró y ejecutó el entorno local, compiló e instaló el APK firmado y probó el flujo con cuentas de cliente, administración y repartidor.
- Detectó y reprodujo el regreso al inicio del panel al volver de la cámara, compartió los logs y solicitó corregirlo durante las pruebas del #22.
- La corrección asistida modificó `lib/state/app_state.dart`: la sesión activa se revalida al volver sin desmontar el panel; se mantienen el cierre por 401/403 y la protección frente a respuestas tardías de otra cuenta.
- También se modificó `lib/screens/driver_panel.dart` para permitir inyectar `DeviceMedia` en las pruebas; el comportamiento normal sigue utilizando el servicio real de cámara.
- Codex preparó esos cambios y las pruebas de regresión siguiendo el problema reportado y la solicitud de Salvador. Salvador ejecutó las pruebas en su terminal, compartió los fallos para ajustar la prueba, recompiló e instaló el APK y confirmó físicamente el guardado de la foto sin reinicio del panel.

La autoría asistida se registra en `docs/BITACORA_IA.md` de la rama de corrección. Los cambios de código y la documentación requieren revisión de Luis antes de integrarse; este reporte no atribuye a Salvador escritura manual de líneas preparadas por Codex.

## Fallos y pendientes

### Regreso de cámara y foto sin confirmación

- Observado: al tomar la foto y volver a Craftcito, el panel del repartidor regresa al inicio.
- En los logs de API del intervalo de cinco minutos compartido por Salvador no apareció un `POST` a `/evidence`; sí hubo consultas de revalidación `/auth/me` y recarga de pedidos.
- Posible causa identificada mediante lectura del código: `onAppResumed()` llama a `restoreSession()`, que activa `restoringSession`; la pantalla principal reemplaza el panel por `_BrandSplash`, desmontando el widget que esperaba la foto. Es una hipótesis sustentada en el código, pendiente de corrección y nueva prueba.
- Resultado: no se acredita subida ni guardado de la foto. Abrir la cámara no equivale a confirmar el adjunto.

### Desplazamiento

Salvador reportó saltos al inicio del panel al tomar capturas o volver de actividades externas. Falta aislar todos los desencadenantes; no se atribuye únicamente al sondeo del simulador.

### Nueva prueba despu?s de la correcci?n

Se cambi? la revalidaci?n al reanudar para comprobar la sesi?n activa sin sustituir el panel por la pantalla de arranque. Se conservan el cierre por 401/403 y la protecci?n frente a respuestas de una cuenta anterior.

- Salvador ejecut? la prueba aislada `la foto se adjunta aunque la revalidaci?n siga pendiente`: `All tests passed!`. Salvador tambi?n ejecut? `flutter test --no-pub test/camera_resume_test.dart test/session_restore_test.dart test/order_session_isolation_test.dart`: 12 pruebas aprobadas (`All tests passed!`). Los avisos de sqflite no bloquearon la ejecuci?n.
- Tras recompilar e instalar el APK corregido, Salvador confirm? que apareci? el mensaje de guardado de evidencia y que no volvi? al inicio del panel.
- El fallo descrito arriba corresponde a la versi?n previa a esta correcci?n. Se revis? `07_foto_guardada.jpg`, que muestra el mensaje de ?xito. No se han vuelto a inspeccionar logs despu?s de la correcci?n.
- La correcci?n est? en la copia de trabajo `craftcito-issue22`, a?n sin commit; el commit `f380e24` identifica la base probada inicialmente, no incluye esta correcci?n.

### Cierre

- [ ] Corregir o resolver la interrupción al regresar de la cámara y repetir la prueba.
- [x] Guardado de foto confirmado por Salvador mediante el mensaje de ?xito en la app.
- [x] Adjuntar captura del mensaje de guardado y revisarla visualmente.
- [x] Registrar resultado final de la suite conjunta: 12 pruebas aprobadas.
- [ ] Subir y revisar la correcci?n junto con la documentaci?n actualizada.
- [ ] Revisión por Luis.

Las pruebas de permiso aceptado/rechazado del issue #19 corresponden al APK anterior y pueden consultarse como antecedente; no sustituyen la prueba del adjunto en esta versión.

Documento preparado con asistencia de IA a partir de las imágenes y los resultados comunicados por Salvador. Referencia: #22.
