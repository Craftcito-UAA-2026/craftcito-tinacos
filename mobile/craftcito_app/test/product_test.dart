import 'package:flutter_test/flutter_test.dart';
import 'package:craftcito_app/models/product.dart';

void main() {
  test('Producto convierte JSON de FastAPI sin perder stock', () {
    final item = Product.fromJson({
      'id': 1, 'sku': 'TIN-1100', 'nombre': 'Tinaco',
      'categoria': 'Tinacos', 'precio': 2899.00,
      'existencias': 5, 'sucursal_id': 1,
    });
    expect(item.stock, 5);
    expect(item.toJson()['sku'], 'TIN-1100');
  });
}
