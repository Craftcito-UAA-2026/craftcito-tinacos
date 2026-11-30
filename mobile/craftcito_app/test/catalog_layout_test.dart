import 'package:craftcito_app/models/product.dart';
import 'package:craftcito_app/screens/catalog_screen.dart';
import 'package:craftcito_app/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('precio y total permanecen completos en móvil', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final product = const Product(id: 1, sku: 'BOM-05', name: 'Bomba de agua 1/2 HP',
      category: 'Bombas', price: 1599, stock: 6, branchId: 1);
    final app = AppState()..products = [product]..totalProducts = 1;
    app.addToCart(product);
    await tester.pumpWidget(ChangeNotifierProvider.value(value: app,
      child: const MaterialApp(home: Scaffold(body: CatalogScreen(onOrdered: _noop)))));
    await tester.pumpAndSettle();
    expect(find.text('MXN 1,599.00'), findsNWidgets(2));
    expect(find.ancestor(of: find.text('MXN 1,599.00').first, matching: find.byType(FittedBox)), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('el catálogo muestra productos y permite desplazarse',
      (tester) async {
    tester.view.physicalSize = const Size(1300, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final app = AppState();
    app.products = List.generate(24, (i) => Product(
      id: i + 1,
      sku: 'ART-${i + 1}',
      name: 'Tinaco prueba ${i + 1}',
      category: 'Tinacos',
      price: 499.90,
      stock: 5,
      branchId: 1,
    ));
    app.categories = ['Tinacos'];
    app.totalProducts = 24;
    app.totalPages = 1;

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: app,
        child: const MaterialApp(
          home: Scaffold(body: CatalogScreen(onOrdered: _noop)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Tinaco prueba 1'), findsOneWidget);
    expect(find.text('Tinaco prueba 24'), findsNothing);

    // El catálogo comparte un único scroll vertical con encabezado y filtros.
    await tester.scrollUntilVisible(
      find.text('Tinaco prueba 24'),
      340,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Tinaco prueba 24'), findsOneWidget);
  });

  testWidgets('se puede añadir un producto al carrito',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final app = AppState();
    app.products = [
      const Product(id: 1, sku: 'T-01', name: 'Tinaco prueba',
        category: 'Tinacos', price: 300, stock: 2, branchId: 1),
    ];
    app.totalProducts = 1;
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: app,
        child: const MaterialApp(
          home: Scaffold(body: CatalogScreen(onOrdered: _noop)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Añadir al carrito'));
    await tester.pumpAndSettle();
    expect(app.cartCount, 1);
    expect(app.cartTotal, 300);
  });
}

void _noop() {}
