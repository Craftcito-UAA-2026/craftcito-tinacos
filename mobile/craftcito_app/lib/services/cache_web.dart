import 'package:shared_preferences/shared_preferences.dart';

Future<void> saveProductCache(String zone, String jsonContent) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString('catalog_$zone', jsonContent);
}

Future<String?> readProductCache(String zone) async {
  final prefs = await SharedPreferences.getInstance();
  return prefs.getString('catalog_$zone');
}

Future<void> saveCart(String zone, String jsonLines) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString('cart_zone', zone);
  await prefs.setString('cart_lines', jsonLines);
}

Future<({String zone, String lines})?> readCart() async {
  final prefs = await SharedPreferences.getInstance();
  final zone = prefs.getString('cart_zone');
  final lines = prefs.getString('cart_lines');
  if (zone == null || lines == null) return null;
  return (zone: zone, lines: lines);
}

Future<void> clearCart() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.remove('cart_zone');
  await prefs.remove('cart_lines');
}
