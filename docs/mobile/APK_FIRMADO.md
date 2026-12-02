# APK firmado — Issue #23 / PR #25

## Identidades de firma

- **Entrega de Salvador:** llave propia existente en `C:/Users/vargv/craftcito-firma/craftcito-release.jks`, fuera del repositorio. No generar otra llave para actualizar la instalación existente.
- **CI:** certificado temporal `CN=Craftcito CI ONLY`, generado en cada ejecución. El artefacto `craftcito-apk-pruebas-ci` verifica la compilación, pero no es el entregable firmado con la llave de Salvador y no actualiza su APK instalado.

La huella SHA-256 verificada en el APK original de Salvador fue:

```text
1bb486df996de97363d35540306b1cee1609885fd1caad8af0b7a8c69d24e80c
```

Comparar el nuevo APK con esa huella; el certificado es público, la llave y sus contraseñas son privadas.

## Configuración y compilación local

`mobile/craftcito_app/android/key.properties` contiene `storeFile`, `storePassword`, `keyAlias` y `keyPassword`. Está ignorado por Git; sus valores no deben copiarse a informes ni logs.

Gradle carga ese archivo únicamente si existe. Debug funciona sin él. Las tareas release exigen configuración de firma y no recurren automáticamente al certificado de debug. Se conserva el mínimo Android 7+ del almacenamiento seguro de sesión.

Desde `mobile/craftcito_app`, para prueba local mediante USB:

```powershell
flutter pub get
flutter test --no-pub
flutter build apk --release --dart-define=API_BASE_URL=http://localhost:8000
```

Para distribución, usar la URL HTTPS aprobada del despliegue. `localhost` depende del túnel USB y no es una configuración de distribución independiente.

## Evidencia de firma

Desde `mobile/craftcito_app`, verificar antes de instalar:

```powershell
New-Item -ItemType Directory -Force ../../docs/evidencias/movil/android | Out-Null
& "$env:LOCALAPPDATA\Android\Sdk\build-tools\36.0.0\apksigner.bat" verify --verbose --print-certs build/app/outputs/flutter-apk/app-release.apk | Tee-Object ../../docs/evidencias/movil/android/firma_release.txt
```

La versión de Build Tools puede variar según el SDK instalado. El comando debe terminar correctamente y la huella debe coincidir con la original.

Una vez acordada la versión de código que se instalará, conectar el teléfono y actualizar conservando los datos:

```powershell
adb reverse tcp:8000 tcp:8000
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

No desinstalar una app con otra firma sin antes decidir cómo conservar sus datos. Registrar commit, URL compilada, modelo del teléfono, Android, fecha e instalación/apertura.

## CI sin la llave privada

El workflow parte sin `key.properties`, compila debug, crea un keystore temporal en el directorio privado del runner, compila release y verifica el APK con `apksigner`. No usa la llave personal de Salvador ni requiere que su contraseña se comparta con GitHub. La contraseña aleatoria de CI se enmascara y los archivos temporales se eliminan al terminar.

Se usa Flutter 3.50.1, la versión del entorno de Salvador. Los resultados de una ejecución real de GitHub Actions deben revisarse antes de declarar completado CI.

El primer intento de CI falló en análisis por 44 avisos informativos `deprecated_member_use` de los imports de Material/Cupertino del SDK, sin errores ni warnings en ese log. Se usa `flutter analyze --no-fatal-infos`: los avisos siguen mostrándose y los errores y warnings mantienen el fallo de CI. La migración de esas bibliotecas queda como mantenimiento separado del firmado de APK. El cambio requiere comprobar una nueva ejecución de Actions.

## Estado de esta actualización

- [x] Reutilizar la configuración local de la llave existente, ignorada por Git.
- [x] Preparar configuración de firma compatible con debug sin llave y release firmado.
- [x] Preparar CI con firma temporal identificada como pruebas.
- [x] Pruebas de esta rama ejecutadas por Salvador: 48 aprobadas (`flutter test --no-pub`).
- [x] APK release disponible y firma verificada con `apksigner` por Salvador; huella SHA-256 idéntica a la del APK original. Evidencia en `docs/evidencias/movil/android/firma_release.txt`.
- [ ] Instalación y apertura de la versión final acordada.
- [ ] Ejecución real de CI en verde.
- [ ] Revisión de Luis.

El PR #22 contiene la corrección de retorno de cámara. Integrarla o usar una base que la incluya antes de dar por validado el APK conjunto; esta rama del #23 actualiza firma y CI sobre `main` sin atribuirse cambios del #22.
