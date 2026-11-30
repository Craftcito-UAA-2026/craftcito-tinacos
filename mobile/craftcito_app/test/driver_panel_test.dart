import 'package:craftcito_app/screens/driver_panel.dart';
import 'package:craftcito_app/screens/driver_route_screen.dart';
import 'package:craftcito_app/services/api_client.dart';
import 'package:craftcito_app/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class DriverApi extends ApiClient {
  String stage = 'asignado';
  bool fail = false;
  int updates = 0;

  @override
  Future<dynamic> request(String path,
      {String method = 'GET', String? token, Map<String, dynamic>? body}) async {
    if (fail) throw ApiFailure('Sin conexión');
    if (method == 'POST') {
      updates++;
      stage = body!['estado'] as String;
      return {};
    }
    return {
      'orders': [
        {'id': 8, 'zona': 'centro', 'total': 2899, 'estado_entrega': stage}
      ]
    };
  }
}

void main() {
  testWidgets('sin recorrido el mapa muestra un estado vacío seguro', (tester) async {
    final api = DriverApi();
    final state = AppState(api: api)..token = 'token'..role = 'repartidor';
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: state,
      child: const MaterialApp(home: DriverRouteScreen(zone: 'centro', orderId: 8)),
    ));
    await tester.pump();
    await tester.pump();
    expect(find.text('No hay recorrido disponible para este pedido.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('avanza el pedido y conserva la siguiente acción correcta',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = DriverApi();
    final state = AppState(api: api)..token = 'token';
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: state,
      child: const MaterialApp(home: Scaffold(body: DriverPanel())),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Pedido #8'), findsOneWidget);
    expect(find.text('Aceptar pedido'), findsOneWidget);
    expect(find.text('Adjuntar evidencia'), findsNothing);
    await tester.tap(find.text('Aceptar pedido'));
    await tester.pumpAndSettle();
    expect(api.updates, 1);
    expect(find.text('Confirmar recogida'), findsOneWidget);
    expect(find.text('Adjuntar evidencia'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('muestra el error y permite reintentar', (tester) async {
    final api = DriverApi()..fail = true;
    final state = AppState(api: api)..token = 'token';
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: state,
      child: const MaterialApp(home: Scaffold(body: DriverPanel())),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Sin conexión'), findsOneWidget);
    api.fail = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('Pedido #8'), findsOneWidget);
  });
}
