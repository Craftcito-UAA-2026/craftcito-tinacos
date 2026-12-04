# Evidencias de Android físico — Issue #19 / PR #38

**Estado: recopilación de capturas finalizada, según confirmación del equipo.** Evidencias disponibles para revisión e integración.

## Entorno

- Responsable: Salvador Amézquita.
- Dispositivo: 2201117SG, Android 13 (API 33).
- Sesiones de prueba: 29 de noviembre y 1 de diciembre de 2026, según el registro original.
- APK inicial: release firmado con llave propia, commit `a483c9c`, según el registro de instalación.
- API local de Docker en `http://localhost:8000`, mediante USB con `adb reverse tcp:8000 tcp:8000`.

## Evidencias incorporadas

| Archivo | Caso documentado según el nombre del archivo y los resultados comunicados |
|---|---|
| [inicio.jpg](issue-19/inicio.jpg) | Apertura de la aplicación |
| [catalogo.jpg](issue-19/catalogo.jpg) | Catálogo de productos |
| [carritoAntes.jpg](issue-19/carritoAntes.jpg) | Estado del carrito |
| [panelAdmivo.jpg](issue-19/panelAdmivo.jpg) | Panel administrativo |
| [seguimiento.jpg](issue-19/seguimiento.jpg) | Seguimiento del pedido |
| [solCamara.jpg](issue-19/solCamara.jpg) | Solicitud del permiso de cámara |
| [camRechazada.jpg](issue-19/camRechazada.jpg) | Rechazo del permiso |
| [testCam.jpg](issue-19/testCam.jpg) | Prueba de cámara |

## Resultados comunicados por el equipo

- Instalación, apertura y carga de catálogo confirmadas por Salvador.
- Carrito y seguimiento probados en Android.
- Persistencia: Salvador confirmó que el carrito se conservó al cerrar y reabrir. Para reproducir: agregar productos, registrar el estado, forzar la detención sin borrar datos, reabrir y comparar.
- Pruebas de cámara y permisos realizadas según confirmación del equipo.

## Integración del bloque de Móviles

- #19 / #38: evidencias de Android físico (este documento).
- #22 / #39: flujo de reparto, retorno de cámara, ciclo de vida y guardado de fotografía; incluye evidencias complementarias.
- #23 / #25: firma del APK y procedimiento de compilación.
- #20: evidencias y distribución de Windows.

El equipo confirmó el 2 de diciembre de 2026 que concluyó la toma de capturas. Se verificó la existencia de los ocho archivos en GitHub; su contenido visual debe revisarse por una persona. No se afirma que existan dos capturas independientes de persistencia antes/después: esa prueba se conserva como resultado manual comunicado por Salvador.

La validación del APK definitivo con las nuevas funcionalidades se registra por separado. El cierre del Issue y la aprobación humana del PR corresponden al proceso habitual de revisión.

Actualización documental con asistencia de ChatGPT, a solicitud del equipo.
