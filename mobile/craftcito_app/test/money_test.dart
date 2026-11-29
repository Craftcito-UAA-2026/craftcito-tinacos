import 'package:craftcito_app/design/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('formatea importes MXN con centavos y separadores', () {
    expect(formatMxn(2899), 'MXN 2,899.00');
    expect(formatMxn(1234567.5), 'MXN 1,234,567.50');
    expect(formatMxn(0), 'MXN 0.00');
  });
}
