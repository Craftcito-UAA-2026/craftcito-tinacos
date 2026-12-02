import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _clave = 'craftcito_token';
const _seguro = FlutterSecureStorage();

/// En `flutter test` no hay plugins nativos (y el reloj simulado de las pruebas
/// nunca completa una llamada al canal), así que se usa el respaldo directamente.
final bool _enPruebas = Platform.environment.containsKey('FLUTTER_TEST');

/// Si el plugin no está disponible (pruebas o plataforma sin soporte) se usa
/// SharedPreferences como respaldo para no dejar la app sin sesión.
Future<T> _conRespaldo<T>(Future<T> Function() seguro, Future<T> Function() respaldo) async {
  if (_enPruebas) return respaldo();
  try {
    return await seguro();
  } on MissingPluginException {
    return respaldo();
  } on PlatformException {
    return respaldo();
  }
}

Future<String?> leer() => _conRespaldo(() async {
  final valor = await _seguro.read(key: _clave);
  if (valor != null) return valor;
  // Migración: token guardado por versiones anteriores en texto plano.
  final prefs = await SharedPreferences.getInstance();
  final anterior = prefs.getString('token');
  if (anterior != null) {
    await _seguro.write(key: _clave, value: anterior);
    await prefs.remove('token');
  }
  return anterior;
}, () async => (await SharedPreferences.getInstance()).getString('token'));

Future<void> guardar(String token) => _conRespaldo(() async {
  await _seguro.write(key: _clave, value: token);
  await (await SharedPreferences.getInstance()).remove('token');
}, () async {
  await (await SharedPreferences.getInstance()).setString('token', token);
});

Future<void> borrar() => _conRespaldo(() async {
  await _seguro.delete(key: _clave);
  await (await SharedPreferences.getInstance()).remove('token');
}, () async {
  await (await SharedPreferences.getInstance()).remove('token');
});
