import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/product.dart';
import '../services/api_client.dart';
import '../services/cache.dart' as cache;

class AppState extends ChangeNotifier {
  final ApiClient api;
  AppState({ApiClient? api}) : api = api ?? ApiClient();

  String zone = 'centro';
  String? token;
  String? role;
  int? lastOrderId;
  String? lastOrderZone;
  bool loading = false;
  String? error;
  bool offlineCache = false;
  List<Product> products = [];
  final Map<int, int> cart = {};

  int get cartCount => cart.values.fold(0, (a, b) => a + b);
  double get cartTotal => products.where((p) => cart.containsKey(p.id))
    .fold(0, (sum, p) => sum + p.price * (cart[p.id] ?? 0));

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    token = prefs.getString('token');
    role = prefs.getString('role');
    zone = prefs.getString('zone') ?? 'centro';
    lastOrderId = prefs.getInt('lastOrderId');
    lastOrderZone = prefs.getString('lastOrderZone');
    notifyListeners();
    await loadCatalog();
  }

  Future<void> setZone(String selected) async {
    if (!['norte','centro','sur'].contains(selected)) return;
    zone = selected;
    cart.clear();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('zone', zone);
    notifyListeners();
    await loadCatalog();
  }

  Future<void> loadCatalog() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final response = await api.request('/v1/products?zona=$zone') as Map<String, dynamic>;
      products = (response['products'] as List)
        .map((e) => Product.fromJson(Map<String, dynamic>.from(e as Map))).toList();
      await cache.saveProductCache(zone, jsonEncode(response['products']));
      offlineCache = false;
    } catch (e) {
      final saved = await cache.readProductCache(zone);
      if (saved != null) {
        products = (jsonDecode(saved) as List)
          .map((e) => Product.fromJson(Map<String, dynamic>.from(e as Map))).toList();
        offlineCache = true;
        error = 'Sin conexión: mostrando catálogo guardado, no se pueden confirmar pedidos.';
      } else {
        error = e.toString();
        products = [];
      }
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  void addToCart(Product p) {
    final current = cart[p.id] ?? 0;
    if (current >= p.stock) {
      error = 'No hay más unidades disponibles en el catálogo.';
    } else {
      cart[p.id] = current + 1;
      error = null;
    }
    notifyListeners();
  }

  void removeFromCart(int productId) {
    final qty = cart[productId] ?? 0;
    if (qty <= 1) { cart.remove(productId); } else { cart[productId] = qty - 1; }
    notifyListeners();
  }

  Future<void> signIn(String email, String password, {String? name}) async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final data = await api.request(name == null ? '/v1/auth/login' : '/v1/auth/register',
        method: 'POST', body: {if (name != null) 'nombre': name,
          'email': email, 'password': password}) as Map<String, dynamic>;
      token = data['token'] as String;
      role = data['role'] as String;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('token', token!);
      await prefs.setString('role', role!);
    } catch (e) {
      error = e.toString();
      rethrow;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> signOut() async {
    token = null;
    role = null;
    cart.clear();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('token');
    await prefs.remove('role');
    notifyListeners();
  }

  Future<int> checkout() async {
    if (token == null) throw ApiFailure('Inicia sesión para comprar.');
    if (cart.isEmpty) throw ApiFailure('Carrito vacío.');
    if (offlineCache) throw ApiFailure('Necesitas conexión para confirmar.');
    loading = true;
    error = null;
    notifyListeners();
    try {
      final data = await api.request('/v1/orders', method: 'POST', token: token,
        body: {'zona': zone, 'sucursal_id': 1,
          'items': cart.entries.map((e) => {'producto_id': e.key,'cantidad': e.value}).toList()})
        as Map<String, dynamic>;
      lastOrderId = (data['id'] as num).toInt();
      lastOrderZone = zone;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('lastOrderId', lastOrderId!);
      await prefs.setString('lastOrderZone', zone);
      cart.clear();
      await loadCatalog();
      return lastOrderId!;
    } catch (e) {
      error = e.toString();
      rethrow;
    } finally {
      loading = false;
      notifyListeners();
    }
  }
}
