import 'token_store_native.dart'
    if (dart.library.js_interop) 'token_store_web.dart' as plataforma;

/// Dónde se guarda el token de sesión (JWT).
///
/// - Android, Windows y Linux: almacenamiento seguro del sistema (Android
///   Keystore, DPAPI de Windows, libsecret en Linux).
/// - Web: `sessionStorage`; la sesión se pierde al cerrar la pestaña y no
///   queda guardada en el disco del navegador.
///
/// Si el token estaba en `SharedPreferences` (versiones anteriores), se mueve
/// al almacenamiento nuevo la primera vez y se borra de ahí.
abstract final class TokenStore {
  static Future<String?> read() => plataforma.leer();
  static Future<void> write(String token) => plataforma.guardar(token);
  static Future<void> delete() => plataforma.borrar();
}
