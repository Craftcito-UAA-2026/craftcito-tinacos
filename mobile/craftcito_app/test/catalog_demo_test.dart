import 'dart:convert';

import 'package:craftcito_app/models/product.dart';
import 'package:craftcito_app/screens/product_image.dart';
import 'package:craftcito_app/screens/shopping_sheets.dart';
import 'package:craftcito_app/screens/storefront.dart';
import 'package:craftcito_app/services/api_client.dart';
import 'package:craftcito_app/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _json({int id = 7, int stock = 9, String zone = 'norte'}) => {
  'id': id, 'sku': 'TIN-600', 'nombre': 'Tinaco bicapa 600 L', 'categoria': 'Tinacos',
  'precio': 1949.0, 'existencias': stock, 'sucursal_id': 3,
  'descripcion': 'Tinaco de 600 litros para viviendas de 2 a 3 personas.',
  'marca': 'AquaRoca', 'imagen': 'assets/productos/tin-600.svg',
  'especificaciones': [['Capacidad', '600 L'], ['Material', 'Polietileno bicapa']],
};

/// Cotización mínima como la devuelve POST /v1/orders/quote.
http.Response _quote({String zone = 'norte', int stock = 9}) => http.Response(jsonEncode({
  'zona': zone, 'sucursal_id': 3, 'sucursal': 'Sucursal prueba', 'moneda': 'MXN',
  'lineas': [{'producto_id': 7, 'sku': 'TIN-600', 'nombre': 'Tinaco bicapa 600 L', 'categoria': 'Tinacos',
    'imagen': null, 'cantidad': 1, 'precio_original': '1949.00', 'precio_unitario': '1949.00',
    'descuento_pct': '0', 'promocion': null, 'importe': '1949.00', 'ahorro': '0.00',
    'existencias': stock, 'disponible': stock > 0}],
  'subtotal': '1949.00', 'descuento': '0.00', 'envio': '0.00', 'total': '1949.00',
  'disponible': stock > 0, 'pago': 'simulado', 'simulation': true,
}), 200, headers: {'content-type': 'application/json'});

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('la ficha ampliada se lee y se conserva en el caché', () {
    final p = Product.fromJson(_json());
    expect(p.brand, 'AquaRoca');
    expect(p.specs['Capacidad'], '600 L');
    expect(p.specs.keys.first, 'Capacidad'); // orden de la API
    expect(Product.fromJson({..._json(), 'especificaciones': {'Tanque': '24 L'}}).specs,
        {'Tanque': '24 L'});
    expect(p.assetImage, 'assets/productos/tin-600.svg');
    final copia = Product.fromJson(p.toJson());
    expect(copia.description, p.description);
    expect(copia.specs, p.specs);
    expect(copia.withStock(0).stock, 0);
    expect(copia.withStock(0).brand, 'AquaRoca');
  });

  test('solo se aceptan imágenes empaquetadas con la app', () {
    for (final ruta in ['https://evil.example/x.svg', '../secretos.svg',
        'assets/productos/../../x.svg', 'assets/productos/X.SVG']) {
      expect(Product.fromJson({..._json(), 'imagen': ruta}).assetImage, isNull, reason: ruta);
    }
    // Respuestas antiguas sin ficha siguen funcionando.
    final viejo = Product.fromJson({'id': 1, 'sku': 'TIN-1100', 'nombre': 'Tinaco',
      'categoria': 'Tinacos', 'precio': 2899, 'existencias': 5, 'sucursal_id': 1});
    expect(viejo.assetImage, isNull);
    expect(viejo.specs, isEmpty);
  });

  testWidgets('la tarjeta usa la ilustración del SKU y marca los agotados', (tester) async {
    final app = AppState();
    final agotado = Product.fromJson(_json(stock: 0));
    await tester.pumpWidget(ChangeNotifierProvider.value(value: app,
      child: MaterialApp(home: Scaffold(body: Center(child: StoreProductCard(product: agotado))))));
    await tester.pumpAndSettle();
    expect(find.byType(ProductImage), findsOneWidget);
    expect(find.byType(SvgPicture), findsOneWidget);
    expect(find.text('Agotado'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('el detalle muestra marca, descripción, ficha técnica y disponibilidad', (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final app = AppState();
    final producto = Product.fromJson(_json(stock: 3));
    await tester.pumpWidget(ChangeNotifierProvider.value(value: app,
      child: MaterialApp(home: Builder(builder: (context) => Scaffold(body: Center(
        child: TextButton(onPressed: () => showProductDetails(context, producto),
          child: const Text('ver'))))))));
    await tester.tap(find.text('ver'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Marca: AquaRoca'), findsOneWidget);
    expect(find.textContaining('Tinaco de 600 litros'), findsOneWidget);
    expect(find.text('CARACTERÍSTICAS TÉCNICAS'), findsOneWidget);
    expect(find.text('Polietileno bicapa'), findsOneWidget);
    expect(find.textContaining('Últimas 3 unidades'), findsOneWidget);
    expect(find.textContaining('se confirma en la vista previa'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('la disponibilidad se actualiza sin recargar y el pedido usa la sucursal del producto', () async {
    var stock = 9;
    Map<String, dynamic>? pedido;
    final api = ApiClient(client: MockClient((request) async {
      if (request.url.path == '/v1/orders/quote') return _quote(stock: stock);
      if (request.url.path == '/v1/orders') {
        pedido = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(jsonEncode({'id': 41, 'zona': 'norte', 'total': 1949.0}), 201);
      }
      return http.Response(jsonEncode({
        'zona': 'norte', 'products': [_json(stock: stock)],
        'pagination': {'page': 1, 'page_size': 24, 'total': 1, 'total_pages': 1, 'has_next': false},
      }), 200, headers: {'content-type': 'application/json'});
    }));
    final app = AppState(api: api)..zone = 'norte';
    await app.loadCatalog();
    expect(app.products.single.stock, 9);
    app.addToCart(app.products.single);

    stock = 4; // otro cliente compró en la misma sucursal
    await app.refreshStock();
    expect(app.products.single.stock, 4);
    expect(app.cartLines.single.product.stock, 4);
    expect(app.products.single.brand, 'AquaRoca');

    app.token = 'token-prueba';
    await app.checkout();
    expect(pedido!['sucursal_id'], 3);
    expect(pedido!['zona'], 'norte');
    // Se confirma exactamente el total de la vista previa, con clave de idempotencia.
    expect(pedido!['total_esperado'], '1949.00');
    expect(pedido!['clave_idempotencia'], matches(RegExp(r'^[0-9a-f]{32}$')));
    expect(pedido!.containsKey('precio'), isFalse);
    expect(app.cart, isEmpty);
  });

  test('si el pedido choca con un agotado, el catálogo muestra las existencias reales', () async {
    var stock = 2;
    final api = ApiClient(client: MockClient((request) async {
      if (request.url.path == '/v1/orders/quote') return _quote(zone: 'sur', stock: stock);
      if (request.url.path == '/v1/orders') {
        stock = 0;
        return http.Response(jsonEncode({'detail': 'Stock insuficiente; no se registró ningún pedido'}), 409);
      }
      return http.Response(jsonEncode({
        'zona': 'sur', 'products': [_json(stock: stock, zone: 'sur')],
        'pagination': {'page': 1, 'page_size': 24, 'total': 1, 'total_pages': 1, 'has_next': false},
      }), 200);
    }));
    final app = AppState(api: api)..zone = 'sur';
    await app.loadCatalog();
    app.addToCart(app.products.single);
    app.token = 'token-prueba';
    await expectLater(app.checkout(), throwsA(isA<ApiFailure>()));
    expect(app.products.single.stock, 0);
    expect(app.error, contains('Stock insuficiente'));
    expect(app.cart, isNotEmpty, reason: 'el carrito se conserva si el pedido no se creó');
  });

  test('categorías nuevas tienen ícono propio', () {
    expect(categoryIcon('Presurizadores'), Icons.speed_rounded);
    expect(categoryIcon('Kits de instalación'), Icons.inventory_2_rounded);
    expect(categoryIcon('Válvulas y llaves de paso'), Icons.tune_rounded);
  });
}
