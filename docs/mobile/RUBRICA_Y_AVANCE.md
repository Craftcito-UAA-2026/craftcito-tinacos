# Móviles — Correspondencia con la lista de cotejo (100 puntos)

Actualizado 2026-11-29. "Evidencia" señala archivos o pruebas que el profesor puede revisar;
"Falta" es lo que solo el equipo puede producir (dispositivo físico, capturas, defensa).

| Criterio | Pts | Implementación | Evidencia | Falta |
|---|---:|---|---|---|
| Flutter y estructura | 7 | Un solo proyecto con `android/`, `web/`, `windows/`; `lib/{models,services,state,screens,design}` | `flutter analyze` sin observaciones | — |
| Interfaces, navegación, Material | 10 | NavigationBar/rail, rutas por rol, catálogo, carrito, pedidos, seguimiento, paneles admin/repartidor | pruebas `role_navigation_test`, `catalog_layout_test` | capturas por plataforma |
| Formularios y validaciones | 9 | login/registro, alta de repartidor, ajustes; mensajes de error/confirmación | `role_login_test`, `widget_test` | — |
| Estado, ciclo de vida, arquitectura | 11 | Provider + `ChangeNotifier`; `ApiClient`/`cache`/`DeviceMedia` separados de la UI; `WidgetsBindingObserver` guarda al pausar y revalida al reanudar | `lib/main.dart`, `lib/state/app_state.dart` | — |
| Recursos del dispositivo y permisos | 8 | Cámara con `permission_handler` (concedido, rechazado, bloqueado → Ajustes); galería; en web/Windows selector de archivos | `local_persistence_test` (alternativa por plataforma) | **video/capturas en Android real** aceptando y rechazando el permiso |
| Persistencia local | 12 | SQLite: catálogo y carrito (PK por producto, transacción, migración v1→v2); web: preferencias del navegador | `local_persistence_test` (sin duplicados, recuperación) | demostrar cierre/reapertura en Android |
| API REST, JSON, asincronía | 14 | `http` con timeouts, JSON, 401 cierra sesión, catálogo sin conexión desde caché | `session_restore_test`, `order_session_isolation_test`; app web probada contra la API real (719 productos) | captura de modo sin red en Android |
| Android, web, escritorio | 8 | Diseño adaptable por ancho; teclado (Ctrl+K, /, Esc) y ratón en escritorio/web | `responsive_motion_test`, `keyboard_shortcuts_test`, `cart_responsive_test` | capturas en las 3 plataformas |
| Compilación, publicación, pruebas | 6 | APK release, `.exe` Windows release, web servida por HTTPS (`https://<IP>:8443`) | `dist/` (local, no versionado); CI sube el APK como artefacto | instalar en teléfono y registrar pruebas |
| GitHub, trazabilidad, IA | 5 | ramas `feature/` `test/`, commits con "IA:", bitácora de IA | `docs/BITACORA_IA.md` | **Admin de profesores, Issues/Project, PR revisados por otro integrante** |
| Contribución individual | 10 | — | — | **commits y PR de cada integrante**; hoy casi todo está bajo una sola cuenta |

## Cómo probar en un Android físico

```powershell
adb install -r dist\Craftcito-android.apk
adb reverse tcp:8000 tcp:8000      # el APK usa http://localhost:8000 (permitido solo hacia localhost)
```

Para usar HTTPS del gateway desde el teléfono: instalar `infra/tls/certs/ca.crt` como CA de usuario,
permitir 8443/TCP en el firewall de Windows (perfil privado) y compilar con
`--dart-define=API_BASE_URL=https://<IP-LAN>:8443/api`.
