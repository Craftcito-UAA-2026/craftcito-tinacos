# Pruebas del simulador en Android — Issue #22

Estado: pruebas del flujo de reparto y de guardado de foto realizadas; 54 pruebas Flutter aprobadas tras integrar main. Pendiente de revisión e integración del PR de Salvador.

## Entorno y versiones

- Responsable: Salvador Amézquita.
- Dispositivo físico: 2201117SG, Android 13 (API 33).
- Sesión de pruebas físicas: 1 de diciembre de 2026.
- Base de las pruebas iniciales: simulador del PR #31, commit `f380e24`.
- Corrección de cámara: commit `b241a04`, validado por Salvador tras recompilar e instalar el APK con su misma llave.
- Integración posterior: `main` en `a4a5e17`, conservando TokenStore, actualización de existencias y la corrección de cámara. Sobre esta combinación Salvador ejecutó `flutter test --no-pub`: 54 pruebas aprobadas. Esa ejecución no sustituye una nueva prueba física del APK integrado.
- Conexión: API local de Docker en `http://localhost:8000`, con `adb reverse tcp:8000 tcp:8000`.
- Simulación a velocidad ×30, pedidos automáticos y aceptación de bots desactivados. Repartidor de prueba con aceptación manual.
- Posiciones, recorridos y ganancias simulados; sin GPS ni cobros reales.

## Capturas

| Archivo | Evidencia visible |
|---|---|
| [01_oferta.jpg](01_oferta.jpg) | Oferta con cuenta regresiva de 17 segundos; Salvador confirmó su aceptación manual. |
| [02_ruta.jpg](02_ruta.jpg) | Recorrido hacia la sucursal e indicaciones de recogida. |
| [03_antes_pausa.jpg](03_antes_pausa.jpg) | Recorrido antes de mandar la app a segundo plano. |
| [04_despues_pausa.jpg](04_despues_pausa.jpg) | Recorrido activo al volver, en paso de entrega. |
| [05_codigo.jpg](05_codigo.jpg) | Solicitud del código de cuatro dígitos al llegar al cliente. |
| [06_entrega_confirmada.jpg](06_entrega_confirmada.jpg) | Una entrega registrada y estado «Esperando pedidos» después de confirmar con código, según Salvador. |
| [07_foto_guardada.jpg](07_foto_guardada.jpg) | Mensaje «Evidencia de entrega guardada» y pedido #4 de Centro entregado, tras instalar la corrección. |

Las capturas son momentos de la sesión, no una grabación continua: 06 muestra las 20:15 y 03–04 las 20:23–20:24. En 03–04 no aparece el ID que permitiría comprobar visualmente que es el mismo pedido; la continuidad fue confirmada por Salvador.

## Contribución y asistencia de IA

Salvador preparó el entorno local, compiló e instaló el APK firmado y probó el flujo con cuentas cliente, administrador y repartidor. Detectó y reprodujo el regreso al inicio al volver de la cámara, compartió logs, solicitó la corrección y ejecutó pruebas automatizadas y físicas.

Con asistencia de Codex se modificó `lib/state/app_state.dart` para revalidar la sesión activa sin desmontar el panel. Se mantienen el cierre por 401/403 y la protección frente a respuestas tardías de otra cuenta. `lib/screens/driver_panel.dart` admite inyección de `DeviceMedia` para probar el adjunto sin un dispositivo nativo.

Codex preparó los cambios y pruebas de regresión siguiendo el fallo reportado por Salvador. Salvador ejecutó las pruebas, compartió sus resultados, recompiló, instaló y confirmó la solución en Android. El uso de IA está registrado en `docs/BITACORA_IA.md`; no se atribuye escritura manual de las líneas asistidas.

## Fallo encontrado y corrección

Antes de corregirlo, volver de la cámara reiniciaba el panel; no apareció un POST a `/evidence` en los logs del intervalo compartido. La revalidación activaba la pantalla de arranque y desmontaba el widget que esperaba la foto.

Después de aplicar la corrección, Salvador confirmó que se guardó la foto y se conservó el panel. La captura 07 documenta el mensaje de éxito. No se volvieron a inspeccionar logs después de corregirlo.

Las advertencias de sqflite no bloquearon las pruebas. Primero pasaron las 12 pruebas conjuntas de cámara, restauración y aislamiento; después de integrar main pasaron las 54 pruebas completas de Flutter.

Los saltos de desplazamiento también se observaron durante capturas o actividades externas. El retorno desde cámara se comprobó corregido; no se afirma haber aislado todos los demás desencadenantes.

## Resultado y cierre

- [x] Oferta recibida y aceptada manualmente.
- [x] Recorrido y entrega con código probados.
- [x] Continuidad al volver de segundo plano reportada por Salvador.
- [x] Foto guardada y captura de confirmación revisada.
- [x] Corrección y pruebas subidas en `b241a04`.
- [x] Integración local con main y suite Flutter: 54 pruebas aprobadas.
- [ ] Confirmar y subir el merge de actualización.
- [ ] Revisión por Luis e integración del PR.

Los permisos aceptado/rechazado del issue #19 se conservan como antecedente del APK anterior; la captura 07 demuestra el adjunto después de corregir esta versión.
