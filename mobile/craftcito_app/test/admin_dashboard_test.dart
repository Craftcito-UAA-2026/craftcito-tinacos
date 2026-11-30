import 'package:craftcito_app/screens/role_panel.dart';
import 'package:craftcito_app/services/api_client.dart';
import 'package:craftcito_app/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class AdminApi extends ApiClient {
  bool assigned = false;

  @override
  Future<dynamic> request(String path,
      {String method = 'GET', String? token, Map<String, dynamic>? body}) async {
    if (method == 'POST') {
      assigned = body?['repartidor_usuario_id'] == 3;
      return {};
    }
    if (path.endsWith('/orders')) {
      return {'orders': [
        {'id': 7, 'zona': 'centro', 'estado': 'confirmado',
          'estado_entrega': assigned ? 'asignado' : 'sin_asignar',
          'repartidor_usuario_id': assigned ? 3 : null,
          'cliente_nombre': 'Cliente de prueba', 'total': 179}
      ]};
    }
    if (path.endsWith('/drivers')) {
      return {'drivers': [{'id': 3, 'nombre': 'Repartidor de prueba', 'email': 'reparto@example.test'}]};
    }
    return {'zonas': {'centro': {'pedidos': 1, 'productos': 4,
      'entregas_pendientes': 1, 'ventas_simuladas': 179}},
      'usuarios_por_rol': {'cliente': 1, 'repartidor': 1}};
  }
}

void main() {
  testWidgets('admin se adapta a un teléfono', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final state = AppState(api: AdminApi())..token = 'token';
    await tester.pumpWidget(ChangeNotifierProvider.value(value: state,
      child: const MaterialApp(home: Scaffold(body: RolePanel(admin: true)))));
    await tester.pumpAndSettle();
    expect(find.text('Por asignar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('asigna un repartidor y actualiza la cola', (tester) async {
    tester.view.physicalSize = const Size(1100, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = AdminApi();
    final state = AppState(api: api)..token = 'token';
    await tester.pumpWidget(ChangeNotifierProvider.value(value: state,
      child: const MaterialApp(home: Scaffold(body: RolePanel(admin: true)))));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'panel inicial');
    expect(find.text('Por asignar'), findsOneWidget);
    expect(find.text('Ventas simuladas'), findsNWidgets(3));
    await tester.tap(find.text('Asignar repartidor').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'diálogo de asignación');
    await tester.tap(find.text('Repartidor de prueba'));
    await tester.pumpAndSettle();
    expect(api.assigned, isTrue);
    expect(find.text('No hay pedidos por asignar.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
