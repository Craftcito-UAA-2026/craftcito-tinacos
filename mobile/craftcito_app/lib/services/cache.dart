// La rama web almacena en preferencias del navegador; Android/Windows/Linux
// usa SQLite. Así evitamos importar dart:io al compilar web.
import 'cache_web.dart' if (dart.library.io) 'cache_native.dart' as platform;

Future<void> saveProductCache(String zone, String jsonContent) =>
    platform.saveProductCache(zone, jsonContent);
Future<String?> readProductCache(String zone) => platform.readProductCache(zone);

/// Carrito persistente: una fila por producto (llave primaria) evita duplicados.
Future<void> saveCart(String zone, String jsonLines) =>
    platform.saveCart(zone, jsonLines);
Future<({String zone, String lines})?> readCart() => platform.readCart();
Future<void> clearCart() => platform.clearCart();
