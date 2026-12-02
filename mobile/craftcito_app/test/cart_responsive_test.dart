import 'package:craftcito_app/models/product.dart';
import 'package:craftcito_app/screens/shopping_sheets.dart';
import 'package:craftcito_app/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('carrito de escritorio muestra producto y subtotal', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final state = AppState();
    state.addToCart(const Product(id: 1, sku: 'TIN-1100', name: 'Tinaco 1100 L',
      category: 'Tinacos', price: 2899, stock: 4, branchId: 1));
    await tester.pumpWidget(ChangeNotifierProvider.value(value: state,
      child: MaterialApp(home: Scaffold(body: Builder(builder: (context) =>
        TextButton(onPressed: () => showCartDetails(context, () {}), child: const Text('Abrir')))))));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(find.text('Tu carrito'), findsOneWidget);
    expect(find.text('Tinaco 1100 L'), findsOneWidget);
    // Precio de la línea y total estimado.
    expect(find.text('MXN 2,899.00'), findsNWidgets(2));
    expect(find.text('Revisar pedido'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
