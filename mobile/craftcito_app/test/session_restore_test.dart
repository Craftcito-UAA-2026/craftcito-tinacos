import 'dart:convert';

import 'package:craftcito_app/services/api_client.dart';
import 'package:craftcito_app/state/app_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('restaura el rol verificado por el servidor, no el rol local', () async {
    SharedPreferences.setMockInitialValues({'token': 'saved', 'role': 'admin'});
    final api = ApiClient(client: MockClient((request) async {
      expect(request.headers['Authorization'], 'Bearer saved');
      return http.Response(jsonEncode({'role': 'cliente', 'nombre': 'Ana'}), 200);
    }));
    final state = AppState(api: api);
    await state.restoreSession();
    expect(state.role, 'cliente');
    expect(state.userName, 'Ana');
    expect(state.token, 'saved');
  });

  test('descarta una sesión vencida y sus datos de seguimiento', () async {
    SharedPreferences.setMockInitialValues({'token': 'expired', 'role': 'admin',
      'lastOrderId': 4, 'lastOrderZone': 'centro'});
    final state = AppState(api: ApiClient(client: MockClient((_) async =>
      http.Response(jsonEncode({'detail': 'Token inválido'}), 401))));
    await state.restoreSession();
    final prefs = await SharedPreferences.getInstance();
    expect(state.token, isNull);
    expect(state.role, isNull);
    expect(state.expiredRole, 'admin');
    expect(prefs.getString('token'), isNull);
    expect(prefs.getInt('lastOrderId'), isNull);
  });

  test('un fallo de red no abre un portal protegido ni elimina la sesión guardada', () async {
    SharedPreferences.setMockInitialValues({'token': 'saved', 'role': 'admin'});
    final state = AppState(api: ApiClient(client: MockClient((_) async => throw Exception('offline'))));
    await state.restoreSession();
    final prefs = await SharedPreferences.getInstance();
    expect(state.token, isNull);
    expect(state.role, isNull);
    expect(state.expiredRole, isNull);
    expect(state.sessionRestoreError, isNotNull);
    expect(prefs.getString('token'), 'saved');
  });

  test('un 401 de una operación protegida cierra la sesión', () async {
    SharedPreferences.setMockInitialValues({'token': 'saved', 'role': 'cliente'});
    final api = ApiClient(client: MockClient((_) async => http.Response('denegado', 401)));
    final state = AppState(api: api)..token = 'saved'..role = 'cliente';
    await expectLater(api.request('/v1/orders/me', token: 'saved'), throwsA(isA<ApiFailure>()));
    expect(state.token, isNull);
    expect(state.role, isNull);
    expect(state.expiredRole, 'cliente');
  });

  testWidgets('el temporizador cierra la sesión al vencer el JWT', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final expiry = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000 + 2;
    final payload = base64Url.encode(utf8.encode(jsonEncode({'exp': expiry}))).replaceAll('=', '');
    final signedToken = 'header.$payload.signature';
    final state = AppState(api: ApiClient(client: MockClient((_) async =>
      http.Response(jsonEncode({'token': signedToken, 'role': 'cliente'}), 200))));
    await state.signIn('cliente@example.test', 'clave-de-prueba');
    expect(state.token, signedToken);
    await tester.pump(const Duration(seconds: 3));
    expect(state.token, isNull);
    state.dispose();
  });
}
