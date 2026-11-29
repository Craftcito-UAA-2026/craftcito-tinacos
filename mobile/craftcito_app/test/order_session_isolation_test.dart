import 'package:craftcito_app/screens/orders_screen.dart';
import 'package:craftcito_app/services/api_client.dart';
import 'package:craftcito_app/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _OrdersApi extends ApiClient {
  @override
  Future<dynamic> request(String path, {String method = 'GET', String? token, Map<String, dynamic>? body}) async => [
    {'id': 18, 'zona': 'centro', 'estado': 'confirmado', 'creado_en': '2026-11-27', 'total': 100},
  ];
}

void main() {
  testWidgets('los pedidos de una sesión no se muestran tras cambiar de cuenta', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final state = AppState(api: _OrdersApi())..token = 'primero'..role = 'cliente';
    await tester.pumpWidget(ChangeNotifierProvider.value(value: state,
      child: const MaterialApp(home: Scaffold(body: OrdersScreen()))));
    await tester.tap(find.text('Consultar'));
    await tester.pumpAndSettle();
    expect(find.text('Pedido centro-18'), findsOneWidget);
    await state.signOut();
    await tester.pump();
    expect(find.text('Pedido centro-18'), findsNothing);
    state.token = 'segundo';
    state.role = 'cliente';
    state.notifyListeners();
    await tester.pump();
    expect(find.text('Pedido centro-18'), findsNothing);
  });
}
