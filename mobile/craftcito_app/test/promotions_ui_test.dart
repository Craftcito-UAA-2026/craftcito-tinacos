import 'package:craftcito_app/design/design_system.dart';
import 'package:craftcito_app/design/price_tag.dart';
import 'package:craftcito_app/models/product.dart';
import 'package:craftcito_app/screens/catalog_screen.dart';
import 'package:craftcito_app/screens/shopping_sheets.dart';
import 'package:craftcito_app/screens/storefront.dart';
import 'package:craftcito_app/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_api.dart';

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 120));
  }
}

Widget _wrap(AppState app, Widget child, {bool dark = false}) => ChangeNotifierProvider.value(
  value: app, child: MaterialApp(theme: craftcitoTheme(), darkTheme: craftcitoDarkTheme(),
    themeMode: dark ? ThemeMode.dark : ThemeMode.light, home: Scaffold(body: child)));

AppState _withProducts(FakeApi api) => AppState(api: api.client)
  ..products = [Product.fromJson(productJson()),
    Product.fromJson(productJson(id: 2, sku: 'TIN-1100', name: 'Tinaco tricapa 1,100 L',
      category: 'Tinacos', price: 2899, promo: false, stock: 3))]
  ..totalProducts = 2;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('el producto lee precio final, porcentaje, promoción y ahorro de la API', () {
    final p = Product.fromJson(productJson());
    expect(p.price, 1599);
    expect(p.finalPrice, 1439.1);
    expect(p.discountPct, 10);
    expect(p.hasDiscount, isTrue);
    expect(p.promotionName, 'Bombas de agua -10 %');
    expect(p.savings, closeTo(159.9, 0.001));
    final copia = Product.fromJson(p.toJson());   // caché sin conexión
    expect(copia.finalPrice, p.finalPrice);
    expect(copia.promotionName, p.promotionName);
    final sin = Product.fromJson(productJson(promo: false));
    expect(sin.hasDiscount, isFalse);
    expect(sin.finalPrice, sin.price);
  });

  testWidgets('la tarjeta muestra etiqueta, precio original tachado y precio final', (tester) async {
    final app = AppState(api: FakeApi().client);
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_wrap(app, Center(child: StoreProductCard(product: Product.fromJson(productJson())))));
    await _frames(tester);
    expect(find.text('-10 %'), findsOneWidget);
    expect(find.text('MXN 1,439.10'), findsOneWidget);
    final original = tester.widget<Text>(find.text('MXN 1,599.00'));
    expect(original.style?.decoration, TextDecoration.lineThrough);
    expect(find.bySemanticsLabel(RegExp('Descuento de 10 %')), findsOneWidget);
    expect(tester.takeException(), isNull);
    handle.dispose();
  });

  testWidgets('sin promoción solo se muestra el precio, sin etiqueta', (tester) async {
    final app = AppState(api: FakeApi().client);
    await tester.pumpWidget(_wrap(app, Center(child: StoreProductCard(
      product: Product.fromJson(productJson(promo: false))))));
    await _frames(tester);
    expect(find.byType(DiscountBadge), findsNothing);
    expect(find.text('MXN 1,599.00'), findsOneWidget);
  });

  testWidgets('la ficha muestra la promoción, el ahorro y que el importe final se confirma después', (tester) async {
    tester.view.physicalSize = const Size(420, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final app = AppState(api: FakeApi().client);
    await tester.pumpWidget(_wrap(app, Builder(builder: (context) => TextButton(
      onPressed: () => showProductDetails(context, Product.fromJson(productJson())), child: const Text('ver')))));
    await tester.tap(find.text('ver'));
    await _frames(tester);
    expect(find.text('Bombas de agua -10 %'), findsOneWidget);
    expect(find.text('Ahorras MXN 159.90'), findsOneWidget);
    expect(find.textContaining('se confirma en la vista previa'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('el banner usa la promoción vigente de la API y lleva al catálogo con descuento', (tester) async {
    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = FakeApi();
    final app = AppState(api: api.client);
    await tester.runAsync(app.loadPromotions);
    String? category;
    await tester.pumpWidget(_wrap(app, PromoCarousel(onCategory: (c) => category = c)));
    await _frames(tester);
    expect(find.text('Bombas de agua -10 %'), findsOneWidget);
    expect(find.textContaining('10 % de descuento en Bombas de agua'), findsOneWidget);
    expect(find.textContaining('ilustrativo'), findsNothing);
    await tester.tap(find.text('Bombas de agua -10 %'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await _frames(tester);
    expect(category, isNull, reason: 'no se usa el filtro por categoría sino el de descuentos');
    expect(app.promoOnly, isTrue);
    expect(app.homeTab, 1);
    expect(app.browsing, isTrue);
    final last = api.requests.lastWhere((r) => r.url.path == '/v1/products');
    expect(last.url.queryParameters['promocion'], 'true');
  });

  testWidgets('sin promociones vigentes el banner no muestra descuentos', (tester) async {
    final app = AppState(api: FakeApi(promotions: false).client);
    await tester.runAsync(app.loadPromotions);
    await tester.pumpWidget(_wrap(app, const PromoCarousel(onCategory: _noop)));
    await _frames(tester);
    expect(find.textContaining('de descuento'), findsNothing);
    expect(find.text('Tinacos listos para el verano'), findsOneWidget);
  });

  test('filtros y orden del catálogo viajan a la API y se reinicia la página', () async {
    final api = FakeApi();
    final app = AppState(api: api.client)..currentPage = 3;
    await app.setPromoOnly(true);
    await app.setAvailableOnly(true);
    await app.setSortOrder('precio_asc');
    final q = api.requests.lastWhere((r) => r.url.path == '/v1/products').url.queryParameters;
    expect(q['promocion'], 'true');
    expect(q['disponible'], 'true');
    expect(q['orden'], 'precio_asc');
    expect(q['page'], '1');
    await app.setSortOrder('no-valido');
    expect(app.sortOrder, 'precio_asc');
    expect(app.products.every((p) => p.hasDiscount), isTrue);
  });

  for (final dark in [false, true]) {
    testWidgets('catálogo y carrito cumplen contraste WCAG AA (oscuro=$dark)', (tester) async {
      tester.view.physicalSize = const Size(1100, 1500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final app = _withProducts(FakeApi())..token = 'sesion'..role = 'cliente';
      // El carrito se guarda en SQLite (E/S real): fuera del reloj falso de la prueba.
      await tester.runAsync(() async {
        app.addToCart(app.products.first);
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_wrap(app, CatalogScreen(onOrdered: _noop), dark: dark));
      await _frames(tester);
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      showCartDetails(tester.element(find.byType(CatalogScreen)), _noop);
      await _frames(tester);
      expect(find.text('Tu carrito'), findsOneWidget);
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      expect(tester.takeException(), isNull);
      handle.dispose();
    });
  }
}

void _noop([Object? _]) {}
