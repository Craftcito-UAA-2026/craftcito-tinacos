# Móviles — Correspondencia con la lista de cotejo (100 puntos)

Actualizado 2026-12-06 sobre la versión final `3791bd4` (110 pruebas Flutter en CI; 111 con la corrección de la portada). "Evidencia" señala archivos o pruebas que el profesor puede revisar;
"Falta" es lo que solo el equipo puede producir (dispositivo físico, capturas, defensa).

| Criterio | Pts | Implementación | Evidencia | Falta |
|---|---:|---|---|---|
| Flutter y estructura | 7 | Un solo proyecto con `android/`, `web/`, `windows/`; `lib/{models,services,state,screens,design}` | `flutter analyze` sin observaciones | — |
| Interfaces, navegación, Material | 10 | NavigationBar/rail, rutas por rol, catálogo de 1,000, promociones, carrito, vista previa, pedidos, seguimiento, paneles admin/repartidor; logo al inicio, Atrás del sistema; modo claro y oscuro AA | `role_navigation_test`, `theme_navigation_test`, `staff_dark_mode_test`, `checkout_preview_test`; 15 capturas de Android (`docs/evidencias/movil/android/`) y web (`docs/evidencias/movil/web/`) | Capturas de la versión final tras el despliegue |
| Formularios y validaciones | 9 | login/registro, alta de repartidor, ajustes; mensajes de error/confirmación | `role_login_test`, `widget_test` | — |
| Estado, ciclo de vida, arquitectura | 11 | Provider + `ChangeNotifier`; `ApiClient`/`cache`/`DeviceMedia` separados de la UI; `WidgetsBindingObserver` guarda al pausar y revalida al reanudar | `lib/main.dart`, `lib/state/app_state.dart` | — |
| Recursos del dispositivo y permisos | 8 | Cámara con `permission_handler` (concedido, rechazado, bloqueado → Ajustes); galería; en web/Windows selector de archivos | `local_persistence_test`, `camera_resume_test`; Android físico: `solCamara.jpg`, `camRechazada.jpg`, `testCam.jpg` | — |
| Persistencia local | 12 | SQLite: catálogo y carrito (PK por producto, transacción, migración v1→v2); web: preferencias del navegador | `local_persistence_test` (sin duplicados, recuperación); en Android, confirmado por Salvador sin captura | Captura antes/después en el APK final |
| API REST, JSON, asincronía | 14 | `http` con timeouts, JSON, 401 cierra sesión, catálogo sin conexión desde caché | `session_restore_test`, `order_session_isolation_test`; app web probada contra la API real (719 productos) | captura de modo sin red en Android |
| Android, web, escritorio | 8 | Diseño adaptable por ancho; teclado (Ctrl+K, /, Esc) y ratón en escritorio/web | `responsive_motion_test`, `keyboard_shortcuts_test`, `cart_responsive_test`, 18 tamaños sin desbordes | Android y web con capturas; Windows: build release de `3791bd4` sin capturas de flujo |
| Compilación, publicación, pruebas | 6 | APK release, `.exe` Windows release, web servida por HTTPS (`https://<IP>:8443`) | APK en Flutter CI (`android-apk` en verde en `3791bd4`); firma en `docs/mobile/APK_FIRMADO.md`; web y Windows compilados en local | Firmar el APK final con la llave de Salvador y repetir solo las pruebas nuevas (`ESTADO_ENTREGA_FINAL.md` §6) |
| GitHub, trazabilidad, IA | 5 | ramas `feature/` `test/`, commits con "IA:", bitácora de IA | `docs/BITACORA_IA.md`; PR #25, #38, #39, #41, #42 y #43 fusionados | Revisor humano en cada entrada de la bitácora |
| Contribución individual | 10 | Commits y PR de Salvador (#25, #38, #39) | Contribución de Omar y Uriel [EQUIPO] |

## Cómo probar en un Android físico

```powershell
adb install -r dist\Craftcito-android.apk
adb reverse tcp:8000 tcp:8000      # el APK usa http://localhost:8000 (permitido solo hacia localhost)
```

Para usar HTTPS del gateway desde el teléfono: instalar `infra/tls/certs/ca.crt` como CA de usuario,
permitir 8443/TCP en el firewall de Windows (perfil privado) y compilar con
`--dart-define=API_BASE_URL=https://<IP-LAN>:8443/api`.
