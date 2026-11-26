import 'package:shared_preferences/shared_preferences.dart';

Future<void> saveProductCache(String zone, String jsonContent) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString('catalog_$zone', jsonContent);
}

Future<String?> readProductCache(String zone) async {
  final prefs = await SharedPreferences.getInstance();
  return prefs.getString('catalog_$zone');
}
