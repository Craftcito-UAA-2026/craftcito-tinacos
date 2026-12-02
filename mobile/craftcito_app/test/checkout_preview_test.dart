import 'dart:async';
import 'dart:convert';

import 'package:craftcito_app/design/design_system.dart';
import 'package:craftcito_app/models/product.dart';
import 'package:craftcito_app/screens/checkout_preview.dart';
import 'package:craftcito_app/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_api.dart';

/// Abre la vista previa como lo hace el carrito y devuelve el resultado del push.
Future<List<bool?>> _open(WidgetTester tester, AppState app, {bool dark = false}) async {
  final results = <bool?>[];
  tester.view.physicalSize = const Size(900, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(ChangeNotifierProvider.value(value: app, child: MaterialApp(
    theme: craftcitoTheme(), darkTheme: craftcitoDarkTheme(),
    themeMode: dark ? ThemeMode.dark : ThemeMode.light,
    home: Scaffold(body: Builder(builder: (context) => TextButton(
      onPressed: () async => results.add(await Navigator.of(context).push<bool>(
        MaterialPageRoute(builder: (_) => const CheckoutPreviewScreen()))),
      child: const Text('carrito')))))));
  await app.requestQuote();
  await tester.tap(find.text('carrito'));
  await tester.pumpAndSettle();
  return results;
}

/// El caché del catálogo usa E/S real (sqflite); se deja terminar fuera del reloj falso.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.pumpAndSettle();
}

/// Cliente con una bomba en el carrito. El carrito se guarda en SQLite (E/S real),
/// así que se agrega fuera del reloj falso de la prueba.
Future<AppState> _clientAsync(WidgetTester tester, FakeApi api) async {
  final app = AppState(api: api.client)..token = 'sesion'..role = 'cliente';
  await tester.runAsync(() async {
    app.addToCart(Product.fromJson(productJson()));
    await Future<void>.delayed(const Duration(milliseconds: 300));
  });
  return app;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('la vista previa muestra precio original, descuento, ahorro y total de la API', (tester) async {
    final api = FakeApi(orders: (r) async => jsonResponse(quoteJson()));
    final app = await _clientAsync(tester, api);
    await _open(tester, app);
    expect(find.text('Vista previa del pedido'), findsOneWidget);
    expect(find.text('Bomba periférica 1/2 HP'), findsOneWidget);
    expect(find.text('MXN 1,599.00'), findsWidgets);                 // original tachado y subtotal
    expect(find.text('-10 %'), findsOneWidget);
    expect(find.text('Ahorras MXN 159.90'), findsOneWidget);
    expect(find.text('-MXN 159.90'), findsOneWidget);                 // descuentos
    expect(find.text('Sin costo'), findsOneWidget);                   // envío
    expect(tester.widget<Text>(find.byKey(const Key('total-cotizado'))).data, 'MXN 1,439.10');
    expect(find.text('Confirmar pedido'), findsOneWidget);
    expect(find.text('Regresar al carrito'), findsOneWidget);
    // La cotización no creó ningún pedido.
    expect(api.requests.where((r) => r.url.path == '/v1/orders'), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('confirmar envía el total mostrado y la clave; el carrito se vacía solo con éxito', (tester) async {
    Map<String, dynamic>? sent;
    final api = FakeApi(orders: (r) async {
      if (r.url.path == '/v1/orders/quote') return jsonResponse(quoteJson());
      sent = jsonDecode(r.body) as Map<String, dynamic>;
      return jsonResponse({'id': 77, 'zona': 'centro', 'total': '1439.10'}, status: 201);
    });
    final app = await _clientAsync(tester, api);
    final results = await _open(tester, app);
    await tester.tap(find.byKey(const Key('confirmar-pedido')));
    await _settle(tester);
    expect(sent!['total_esperado'], '1439.10');
    expect(sent!['clave_idempotencia'], matches(RegExp(r'^[0-9a-f]{32}$')));
    expect(sent!['items'], [{'producto_id': 1, 'cantidad': 1}]);
    expect(sent!.keys, isNot(contains('precio')));
    expect(results, [true]);
    expect(app.cart, isEmpty);
    expect(app.lastOrderId, 77);
  });

  testWidgets('el botón se desactiva mientras se confirma y no se envía dos veces', (tester) async {
    final pending = Completer<http.Response>();
    var posts = 0;
    final api = FakeApi(orders: (r) async {
      if (r.url.path == '/v1/orders/quote') return jsonResponse(quoteJson());
      posts++;
      return pending.future;
    });
    final app = await _clientAsync(tester, api);
    await _open(tester, app);
    await tester.tap(find.byKey(const Key('confirmar-pedido')));
    await tester.pump();
    expect(find.text('Confirmando...'), findsOneWidget);
    final button = tester.widget<FilledButton>(find.ancestor(
      of: find.text('Confirmando...'), matching: find.byWidgetPredicate((w) => w is FilledButton)));
    expect(button.onPressed, isNull);
    await tester.tap(find.text('Confirmando...'), warnIfMissed: false);
    await tester.pump();
    expect(posts, 1);
    pending.complete(jsonResponse({'id': 5, 'zona': 'centro', 'total': '1439.10'}, status: 201));
    await _settle(tester);
    expect(app.cart, isEmpty);
  });

  testWidgets('si el precio cambió no se registra nada y se pide confirmar el nuevo total', (tester) async {
    final keys = <String>[];
    final totals = <String>[];
    var attempt = 0;
    final api = FakeApi(orders: (r) async {
      if (r.url.path == '/v1/orders/quote') return jsonResponse(quoteJson());
      final body = jsonDecode(r.body) as Map<String, dynamic>;
      keys.add(body['clave_idempotencia'] as String);
      totals.add(body['total_esperado'] as String);
      if (attempt++ == 0) {
        return jsonResponse({'detail': {'codigo': 'cotizacion_cambiada',
          'mensaje': 'El total cambió; revisa y confirma de nuevo',
          'cotizacion': quoteJson(total: '1599.00', unit: '1599.00')}}, status: 409);
      }
      return jsonResponse({'id': 9, 'zona': 'centro', 'total': '1599.00'}, status: 201);
    });
    final app = await _clientAsync(tester, api);
    final results = await _open(tester, app);
    await tester.tap(find.byKey(const Key('confirmar-pedido')));
    await _settle(tester);
    expect(find.textContaining('Los precios cambiaron'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('total-cotizado'))).data, 'MXN 1,599.00');
    expect(find.text('Confirmar con el nuevo total'), findsOneWidget);
    expect(app.cart, isNotEmpty);
    expect(results, isEmpty);
    await tester.tap(find.byKey(const Key('confirmar-pedido')));
    await _settle(tester);
    expect(totals, ['1439.10', '1599.00']);
    expect(keys.toSet(), hasLength(1), reason: 'la misma intención de compra reutiliza su clave');
    expect(results, [true]);
  });

  testWidgets('sin existencias se conserva el carrito y se explica cómo continuar', (tester) async {
    final api = FakeApi(orders: (r) async {
      if (r.url.path == '/v1/orders/quote') return jsonResponse(quoteJson());
      return jsonResponse({'detail': {'codigo': 'stock_insuficiente',
        'mensaje': 'Stock insuficiente para Bomba periférica 1/2 HP'}}, status: 409);
    });
    final app = await _clientAsync(tester, api);
    final results = await _open(tester, app);
    await tester.tap(find.byKey(const Key('confirmar-pedido')));
    await _settle(tester);
    expect(find.textContaining('Tu carrito se conservó'), findsOneWidget);
    expect(app.cartCount, 1);
    expect(results, isEmpty);
  });

  testWidgets('regresar al carrito no confirma y conserva todo', (tester) async {
    final api = FakeApi(orders: (r) async => jsonResponse(quoteJson()));
    final app = await _clientAsync(tester, api);
    final results = await _open(tester, app);
    await tester.tap(find.byKey(const Key('regresar-carrito')));
    await tester.pumpAndSettle();
    expect(results, [false]);
    expect(app.cartCount, 1);
    expect(api.requests.where((r) => r.url.path == '/v1/orders'), isEmpty);
  });

  for (final dark in [false, true]) {
    testWidgets('la vista previa cumple contraste WCAG AA (oscuro=$dark)', (tester) async {
      final api = FakeApi(orders: (r) async => jsonResponse(quoteJson()));
      final app = await _clientAsync(tester, api);
      final handle = tester.ensureSemantics();
      await _open(tester, app, dark: dark);
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
    });
  }
}
