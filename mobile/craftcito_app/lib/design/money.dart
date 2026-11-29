/// Formato de moneda para importes en pesos mexicanos.
String formatMxn(num value) {
  final parts = value.toStringAsFixed(2).split('.');
  final integer = parts[0];
  final negative = integer.startsWith('-');
  final digits = negative ? integer.substring(1) : integer;
  final grouped = StringBuffer();
  for (var index = 0; index < digits.length; index++) {
    if (index > 0 && (digits.length - index) % 3 == 0) grouped.write(',');
    grouped.write(digits[index]);
  }
  return 'MXN ${negative ? '-' : ''}$grouped.${parts[1]}';
}
