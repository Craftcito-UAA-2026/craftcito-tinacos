import 'dart:convert';

import 'package:craftcito_app/services/api_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Producto como lo devuelve /v1/products (con o sin promoción).
Map<String, dynamic> productJson({int id = 1, String sku = 'BOM-05', String name = 'Bomba periférica 1/2 HP',
    String category = 'Bombas de agua', double price = 1599, int stock = 12, bool promo = true}) => {
  'id': id, 'sku': sku, 'nombre': name, 'categoria': category, 'precio': price,
  'precio_final': promo ? double.parse((price * 0.9).toStringAsFixed(2)) : price,
  'descuento_pct': promo ? 10.0 : 0.0,
  'promocion': promo ? {'codigo': 'bombas-10', 'nombre': 'Bombas de agua -10 %'} : null,
  'existencias': stock, 'sucursal_id': 1, 'marca': 'HidroBrío',
  'descripcion': 'Bomba periférica para elevar agua al tinaco en viviendas de uno o dos niveles.',
  'especificaciones': [['Potencia', '1/2 HP'], ['Material', 'Hierro fundido']],
};

Map<String, dynamic> quoteJson({String total = '1439.10', String unit = '1439.10', int stock = 12}) => {
  'zona': 'centro', 'sucursal_id': 1, 'sucursal': 'Sucursal Centro', 'moneda': 'MXN',
  'lineas': [{
    'producto_id': 1, 'sku': 'BOM-05', 'nombre': 'Bomba periférica 1/2 HP', 'categoria': 'Bombas de agua',
    'imagen': null, 'cantidad': 1, 'precio_original': '1599.00', 'precio_unitario': unit,
    'descuento_pct': unit == '1599.00' ? '0' : '10',
    'promocion': unit == '1599.00' ? null : {'codigo': 'bombas-10', 'nombre': 'Bombas de agua -10 %'},
    'importe': unit, 'ahorro': (1599 - double.parse(unit)).toStringAsFixed(2),
    'existencias': stock, 'disponible': stock > 0}],
  'subtotal': '1599.00', 'descuento': (1599 - double.parse(total)).toStringAsFixed(2),
  'envio': '0.00', 'total': total, 'disponible': stock > 0, 'pago': 'simulado', 'simulation': true,
};

/// API falsa: responde catálogo, categorías y promociones; las rutas de pedido se
/// pueden sustituir con [orders]. Registra cada solicitud en [requests].
class FakeApi {
  FakeApi({this.products, this.promotions = true, this.orders});
  List<Map<String, dynamic>>? products;
  bool promotions;
  Future<http.Response> Function(http.Request request)? orders;
  final requests = <http.Request>[];

  ApiClient get client => ApiClient(client: MockClient((request) async {
    requests.add(request);
    final path = request.url.path;
    if (path.startsWith('/v1/orders') && orders != null) return orders!(request);
    if (path == '/v1/categories') {
      return _json({'categories': [{'nombre': 'Bombas de agua', 'productos': 80}, {'nombre': 'Tinacos', 'productos': 70}]});
    }
    if (path == '/v1/promotions') {
      return _json({'zona': 'centro', 'promotions': promotions ? [{
        'codigo': 'bombas-10', 'nombre': 'Bombas de agua -10 %', 'porcentaje': 10.0,
        'categoria': 'Bombas de agua', 'sku': null, 'inicio': '2026-12-01T06:00:00+00:00',
        'fin': '2027-02-01T06:00:00+00:00', 'activa': true, 'vigente': true}] : []});
    }
    if (path == '/v1/products') {
      final list = products ?? [productJson(), productJson(id: 2, sku: 'TIN-1100', name: 'Tinaco tricapa 1,100 L',
        category: 'Tinacos', price: 2899, promo: false)];
      final onlyPromo = request.url.queryParameters['promocion'] == 'true';
      final shown = onlyPromo ? list.where((p) => (p['descuento_pct'] as num) > 0).toList() : list;
      return _json({'zona': 'centro', 'products': shown,
        'pagination': {'page': 1, 'page_size': 24, 'total': shown.length, 'total_pages': 1, 'has_next': false}});
    }
    return _json({}, status: 404);
  }));
}

http.Response _json(Object body, {int status = 200}) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

http.Response jsonResponse(Object body, {int status = 200}) => _json(body, status: status);
