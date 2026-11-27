import 'dart:convert';

import 'package:craftcito_app/services/api_client.dart';
import 'package:craftcito_app/state/app_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  ApiClient mockLogin(String role) => ApiClient(
    client: MockClient((request) async => http.Response(
      jsonEncode({'token': 'test-token', 'role': role}),
      200,
      headers: {'content-type': 'application/json'},
    )),
  );

  test('un administrador no puede entrar por el login de clientes', () async {
    final state = AppState(api: mockLogin('admin'));
    await expectLater(
      state.signIn('admin@example.com', 'clave-de-prueba',
        expectedRole: 'cliente'),
      throwsA(isA<ApiFailure>()),
    );
    expect(state.token, isNull);
    expect(state.role, isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('token'), isNull);
  });

  test('un cliente no puede entrar por el portal de repartidores', () async {
    final state = AppState(api: mockLogin('cliente'));
    await expectLater(
      state.signIn('cliente@example.com', 'clave-de-prueba',
        expectedRole: 'repartidor'),
      throwsA(isA<ApiFailure>()),
    );
    expect(state.token, isNull);
    expect(state.role, isNull);
  });

  test('un repartidor autorizado entra en su portal', () async {
    final state = AppState(api: mockLogin('repartidor'));
    await state.signIn('repartidor@example.com', 'clave-de-prueba',
      expectedRole: 'repartidor');
    expect(state.role, 'repartidor');
    expect(state.token, 'test-token');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('role'), 'repartidor');
  });
}
