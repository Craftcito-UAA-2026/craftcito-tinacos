import 'package:craftcito_app/screens/admin_workspace.dart';
import 'package:craftcito_app/services/api_client.dart';
import 'package:craftcito_app/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _InventoryApi extends ApiClient {
  String? lastPath;
  @override
  Future<dynamic> request(String path, {String method = 'GET', String? token, Map<String, dynamic>? body}) async {
    lastPath = path;
    if (path.startsWith('/v1/products')) {
      return {'products': [{'id': 1, 'sku': 'TIN-1100', 'nombre': 'Tinaco 1100 L',
        'categoria': 'Tinacos', 'precio': 2899, 'existencias': 5, 'sucursal_id': 1}],
        'pagination': {'total_pages': 1}};
    }
    if (path.endsWith('/orders')) return {'orders': []};
    if (path.endsWith('/drivers')) return {'drivers': []};
    return {'zonas': {}, 'usuarios_por_rol': {}};
  }
}

void main() {
  testWidgets('admin puede consultar inventario real por zona', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = _InventoryApi();
    final state = AppState(api: api)..token = 'token'..role = 'admin';
    await tester.pumpWidget(ChangeNotifierProvider.value(value: state,
      child: const MaterialApp(home: Scaffold(body: AdminWorkspace()))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Inventario'));
    await tester.pumpAndSettle();
    expect(find.text('Tinaco 1100 L'), findsOneWidget);
    expect(find.textContaining('5 unidades'), findsOneWidget);
    expect(api.lastPath, contains('zona=centro'));
    expect(tester.takeException(), isNull);
  });
}
