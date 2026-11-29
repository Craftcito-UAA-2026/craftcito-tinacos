import 'package:craftcito_app/models/product.dart';
import 'package:craftcito_app/screens/customer_home.dart';
import 'package:craftcito_app/services/api_client.dart';
import 'package:craftcito_app/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _RecentApi extends ApiClient {
  @override
  Future<dynamic> request(String path, {String method = 'GET', String? token, Map<String, dynamic>? body}) async => [
    {'id': 9, 'zona': 'centro', 'estado': 'confirmado'},
  ];
}

void main() {
  testWidgets('inicio cliente muestra datos de productos en teléfono', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final state = AppState()
      ..categories = ['Tinacos']
      ..products = const [Product(id: 1, sku: 'TIN-1100', name: 'Tinaco 1100 L',
        category: 'Tinacos', price: 2899, stock: 5, branchId: 1)];
    await tester.pumpWidget(ChangeNotifierProvider.value(value: state,
      child: MaterialApp(home: Scaffold(body: CustomerHome(onCatalog: () {}, onOrders: () {}, onTracking: () {})))));
    await tester.pump();
    expect(find.text('Tinaco 1100 L'), findsOneWidget);
    expect(find.text('MXN 2,899.00'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('inicio cliente consulta pedidos recientes autorizados', (tester) async {
    final state = AppState(api: _RecentApi())..token = 'token'..role = 'cliente';
    // "Reducir movimiento" apaga las animaciones infinitas de la portada.
    await tester.pumpWidget(ChangeNotifierProvider.value(value: state,
      child: MaterialApp(home: MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: Scaffold(body: CustomerHome(onCatalog: () {}, onOrders: () {}, onTracking: () {}))))));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Pedido #9 · centro'), 300,
      scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first);
    expect(find.text('Pedido #9 · centro'), findsOneWidget);
  });
}
