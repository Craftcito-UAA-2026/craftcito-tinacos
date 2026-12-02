import 'package:shared_preferences/shared_preferences.dart';
import 'package:web/web.dart' as web;

const _clave = 'craftcito_token';

/// En web el token vive solo en sessionStorage: no sobrevive al cierre de la
/// pestaña y no queda en localStorage, donde antes persistía indefinidamente.
Future<String?> leer() async {
  final valor = web.window.sessionStorage.getItem(_clave);
  if (valor != null) return valor;
  final prefs = await SharedPreferences.getInstance();
  final anterior = prefs.getString('token');
  if (anterior != null) {
    web.window.sessionStorage.setItem(_clave, anterior);
    await prefs.remove('token');
  }
  return anterior;
}

Future<void> guardar(String token) async {
  web.window.sessionStorage.setItem(_clave, token);
  await (await SharedPreferences.getInstance()).remove('token');
}

Future<void> borrar() async {
  web.window.sessionStorage.removeItem(_clave);
  await (await SharedPreferences.getInstance()).remove('token');
}
