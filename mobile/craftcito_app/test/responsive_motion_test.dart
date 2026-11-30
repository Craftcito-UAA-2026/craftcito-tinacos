import 'package:craftcito_app/design/reduced_motion.dart';
import 'package:craftcito_app/design/reveal_on_scroll.dart';
import 'package:craftcito_app/models/product.dart';
import 'package:craftcito_app/screens/catalog_screen.dart';
import 'package:craftcito_app/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('catálogo usable en pantalla de teléfono', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final app = AppState();
    app.products = const [
      Product(
        id: 1, sku: 'ART-1', name: 'Tinaco de prueba',
        category: 'Tinacos', price: 450, stock: 4, branchId: 1),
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
    expect(find.text('Tinaco de prueba'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('preferencia de movimiento reducido evita entradas',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: Scaffold(body: _ReducedMotionProbe()),
      ),
    ));
    await tester.pump();
    expect(find.text('Movimiento reducido'), findsOneWidget);
    expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
  });
}

class _ReducedMotionProbe extends StatelessWidget {
  const _ReducedMotionProbe();

  @override
  Widget build(BuildContext context) {
    assert(reduceCraftMotion(context));
    return const RevealOnScroll(
      child: Text('Movimiento reducido'),
    );
  }
}

void _noop() {}
