import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:shared_preferences/shared_preferences.dart';

import '../sim/sim_map.dart';
import '../models/product.dart';
import '../models/quote.dart';
import '../services/api_client.dart';
import '../services/cache.dart' as cache;
import '../services/token_store.dart';

class AppState extends ChangeNotifier {
  final ApiClient api;
  AppState({ApiClient? api}) : api = api ?? ApiClient() {
    this.api.onUnauthorized = (failedToken) {
      if (token == failedToken) signOut(expired: true);
    };
  }

  String zone = 'centro';

  /// Esquina de entrega elegida en el mapa del simulador (0–48) y su nombre.
  int? deliveryNode;
  String? deliveryLabel;
  SimMapData? simMap;
  Future<SimMapData?>? _simMapLoad;
  String? token;
  String? role;
  String? userName;
  String? expiredRole;
  bool restoringSession = false;
  String? sessionRestoreError;
  Timer? _sessionExpiry;
  Future<void>? _resumeValidation;
  int? lastOrderId;
  String? lastOrderZone;
  bool loading = false;
  String? error;
  bool offlineCache = false;
  List<Product> products = [];
  List<String> categories = [];
  String searchQuery = '';
  String? selectedCategory;
  /// Filtros del catálogo masivo: solo con descuento, solo disponibles y orden.
  bool promoOnly = false;
  bool availableOnly = false;
  String sortOrder = 'relevancia';
  static const sortOrders = ['relevancia', 'precio_asc', 'precio_desc', 'nombre'];
  /// Promociones vigentes (banner de la portada).
  List<Map<String, dynamic>> promotions = [];

  /// Tema elegido por la persona (se conserva entre sesiones).
  ThemeMode themeMode = ThemeMode.system;

  /// Pestaña del área de cliente (0 inicio, 1 tienda, 2 pedidos, 3 seguimiento) y si
  /// un visitante sin sesión ya pasó de la portada a la tienda. Viven aquí para que el
  /// logo pueda volver al inicio desde cualquier pantalla sin perder carrito ni sesión.
  int homeTab = 0;
  bool browsing = false;

  /// Vista previa vigente y clave de idempotencia del intento de compra actual.
  Quote? quote;
  String? _checkoutKey;
  int currentPage = 1;
  final int pageSize = 24;
  int totalProducts = 0;
  int totalPages = 1;
  int _catalogRequestId = 0;

  final Map<int, int> cart = {};
  final Map<int, Product> _cartProducts = {};

  int get cartCount => cart.values.fold(0, (a, b) => a + b);
  /// Total estimado con promociones (solo informativo: la API calcula el definitivo).
  double get cartTotal => cart.entries.fold<double>(
    0, (sum, item) => sum + (_cartProducts[item.key]?.finalPrice ?? 0) * item.value,
  );
  double get cartSavings => cart.entries.fold<double>(
    0, (sum, item) => sum + (_cartProducts[item.key]?.savings ?? 0) * item.value,
  );

  /// Detalle del carrito conservado al cambiar de página del catálogo.
  List<({Product product, int quantity})> get cartLines => [
    for (final item in cart.entries)
      if (_cartProducts[item.key] != null)
        (product: _cartProducts[item.key]!, quantity: item.value),
  ];

  Future<void> initialize() async {
    restoringSession = true;
    final prefs = await SharedPreferences.getInstance();
    zone = prefs.getString('zone') ?? 'centro';
    themeMode = _themeFrom(prefs.getString('theme'));
    deliveryNode = prefs.getInt('deliveryNode');
    deliveryLabel = prefs.getString('deliveryLabel');
    lastOrderId = prefs.getInt('lastOrderId');
    lastOrderZone = prefs.getString('lastOrderZone');
    await restoreSession();
    await _restoreCart();
    notifyListeners();
    await loadCategories();
    await loadCatalog();
    await loadPromotions();
  }

  static ThemeMode _themeFrom(String? value) => switch (value) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };

  Future<void> setThemeMode(ThemeMode mode) async {
    themeMode = mode;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('theme', mode.name);
    } catch (_) {
      // Si no se puede guardar, el tema elegido sigue aplicado en esta sesión.
    }
  }

  /// Logo: vuelve al inicio del rol sin cerrar sesión ni vaciar el carrito.
  void goHome({bool toLanding = false}) {
    homeTab = 0;
    if (toLanding && token == null) browsing = false;
    notifyListeners();
  }

  void setHomeTab(int tab) {
    homeTab = tab;
    notifyListeners();
  }

  void startBrowsing({int tab = 1}) {
    browsing = true;
    homeTab = tab;
    notifyListeners();
  }

  Future<void> loadPromotions() async {
    try {
      final response = await api.request('/v1/promotions?zona=$zone') as Map<String, dynamic>;
      promotions = [for (final p in response['promotions'] as List) Map<String, dynamic>.from(p as Map)];
      notifyListeners();
    } catch (_) {
      promotions = [];   // el banner muestra sus textos informativos sin promociones
    }
  }

  /// Banner de promociones: lleva al catálogo filtrado por productos con descuento.
  Future<void> showDiscounted() async {
    promoOnly = true;
    searchQuery = '';
    selectedCategory = null;
    currentPage = 1;
    homeTab = 1;
    browsing = true;
    notifyListeners();
    await loadCatalog();
  }

  Future<void> setPromoOnly(bool value) async {
    promoOnly = value;
    currentPage = 1;
    await loadCatalog();
  }

  Future<void> setAvailableOnly(bool value) async {
    availableOnly = value;
    currentPage = 1;
    await loadCatalog();
  }

  Future<void> setSortOrder(String value) async {
    if (!sortOrders.contains(value) || value == sortOrder) return;
    sortOrder = value;
    currentPage = 1;
    await loadCatalog();
  }

  Map<String, String> _catalogQuery(String zona, int page) => {
    'zona': zona,
    'page': page.toString(),
    'page_size': pageSize.toString(),
    if (searchQuery.isNotEmpty) 'q': searchQuery,
    if (selectedCategory != null) 'categoria': selectedCategory!,
    if (promoOnly) 'promocion': 'true',
    if (availableOnly) 'disponible': 'true',
    if (sortOrder != 'relevancia') 'orden': sortOrder,
  };

  /// La identidad restaurada siempre se consulta al servidor, no al rol local.
  Future<void> restoreSession() async {
    restoringSession = true;
    sessionRestoreError = null;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    final savedToken = await TokenStore.read();
    final savedRole = prefs.getString('role');
    token = null;
    role = null;
    userName = null;
    if (savedToken == null || savedToken.isEmpty) {
      lastOrderId = null;
      lastOrderZone = null;
      await prefs.remove('lastOrderId');
      await prefs.remove('lastOrderZone');
    }
    if (savedToken != null && savedToken.isNotEmpty) {
      try {
        final profile = await api.request('/v1/auth/me', token: savedToken) as Map;
        final verifiedRole = profile['role']?.toString();
        if (!const ['cliente', 'repartidor', 'admin'].contains(verifiedRole)) {
          throw ApiFailure('La cuenta no tiene acceso a este portal.', statusCode: 403);
        }
        token = savedToken;
        role = verifiedRole;
        userName = profile['nombre']?.toString();
        _scheduleExpiry(savedToken);
        await prefs.setString('role', verifiedRole!);
      } on ApiFailure catch (failure) {
        if (failure.statusCode == 401 || failure.statusCode == 403) {
          expiredRole = const ['cliente', 'repartidor', 'admin'].contains(savedRole)
              ? savedRole : 'cliente';
          await TokenStore.delete();
          await prefs.remove('role');
          await prefs.remove('lastOrderId');
          await prefs.remove('lastOrderZone');
          lastOrderId = null;
          lastOrderZone = null;
        } else {
          sessionRestoreError = 'No se pudo verificar la sesión. Revisa tu conexión e inténtalo de nuevo.';
        }
      } catch (_) {
        sessionRestoreError = 'No se pudo verificar la sesión. Revisa tu conexión e inténtalo de nuevo.';
      }
    }
    restoringSession = false;
    notifyListeners();
  }

  void _scheduleExpiry(String value) {
    _sessionExpiry?.cancel();
    try {
      final parts = value.split('.');
      if (parts.length != 3) return;
      final payload = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(parts[1])))) as Map;
      final exp = payload['exp'];
      if (exp is! num) return;
      final remaining = DateTime.fromMillisecondsSinceEpoch(exp.toInt() * 1000, isUtc: true)
          .difference(DateTime.now().toUtc());
      if (remaining <= Duration.zero) {
        scheduleMicrotask(() { if (token == value) signOut(expired: true); });
      } else {
        _sessionExpiry = Timer(remaining, () { if (token == value) signOut(expired: true); });
      }
    } catch (_) {
      // La autorización siempre la valida el backend, incluso sin temporizador.
    }
  }

  @override
  void dispose() {
    _sessionExpiry?.cancel();
    api.onUnauthorized = null;
    super.dispose();
  }

  Future<void> setZone(String selected) async {
    if (!['norte','centro','sur'].contains(selected)) return;
    zone = selected;
    cart.clear();
    _cartProducts.clear();
    await _persistCart();
    searchQuery = '';
    selectedCategory = null;
    promoOnly = false;
    currentPage = 1;
    quote = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('zone', zone);
    notifyListeners();
    await loadCategories();
    await loadCatalog();
    await loadPromotions();
  }

  Future<void> loadCategories() async {
    try {
      final response = await api.request('/v1/categories?zona=$zone')
          as Map<String, dynamic>;
      categories = (response['categories'] as List)
          .map((entry) => (entry as Map)['nombre'].toString()).toList();
      notifyListeners();
    } catch (_) {
      // El catálogo sigue disponible aunque falle la consulta de categorías.
      categories = [];
      notifyListeners();
    }
  }

  Future<void> searchProducts(String term) async {
    searchQuery = term.trim();
    currentPage = 1;
    await loadCatalog();
  }

  Future<void> selectCategory(String? category) async {
    selectedCategory = category;
    currentPage = 1;
    await loadCatalog();
  }

  Future<void> goToPage(int page) async {
    if (page < 1 || page > totalPages || page == currentPage) return;
    currentPage = page;
    await loadCatalog();
  }

  Future<void> loadCatalog() async {
    final requestId = ++_catalogRequestId;
    final requestedZone = zone;
    final requestedSearch = searchQuery;
    final requestedCategory = selectedCategory;
    final requestedPage = currentPage;
    final requestedFilters = promoOnly || availableOnly || sortOrder != 'relevancia';
    loading = true;
    error = null;
    notifyListeners();
    final parameters = _catalogQuery(requestedZone, requestedPage);
    final query = Uri(queryParameters: parameters).query;
    try {
      final response = await api.request('/v1/products?$query')
          as Map<String, dynamic>;
      if (requestId != _catalogRequestId) return;
      products = (response['products'] as List)
          .map((entry) =>
              Product.fromJson(Map<String, dynamic>.from(entry as Map)))
          .toList();
      final pagination = response['pagination'] as Map;
      totalProducts = (pagination['total'] as num).toInt();
      totalPages = (pagination['total_pages'] as num).toInt();
      for (final product in products) {
        if (cart.containsKey(product.id)) _cartProducts[product.id] = product;
      }
      // Solo la primera página, sin filtros, se conserva para uso sin red.
      if (requestedPage == 1 &&
          requestedSearch.isEmpty &&
          requestedCategory == null &&
          !requestedFilters) {
        try {
          await cache.saveProductCache(
              requestedZone, jsonEncode(response['products']));
        } catch (_) {
          // Un fallo de almacenamiento local no invalida la respuesta de la API.
        }
      }
      offlineCache = false;
    } catch (e) {
      if (requestId != _catalogRequestId) return;
      String? saved;
      try {
        saved = await cache.readProductCache(requestedZone);
      } catch (_) {
        // El almacenamiento no disponible debe mostrar el error de conexión.
      }
      if (requestId != _catalogRequestId) return;
      if (saved != null) {
        products = (jsonDecode(saved) as List)
            .map((entry) =>
                Product.fromJson(Map<String, dynamic>.from(entry as Map)))
            .toList();
        searchQuery = '';
        selectedCategory = null;
        promoOnly = false;
        availableOnly = false;
        currentPage = 1;
        totalProducts = products.length;
        totalPages = 1;
        offlineCache = true;
        error = 'Sin conexión: catálogo guardado. Compras deshabilitadas.';
      } else {
        products = [];
        totalProducts = 0;
        totalPages = 1;
        offlineCache = true;
        error = e.toString();
      }
    } finally {
      if (requestId == _catalogRequestId) {
        loading = false;
        notifyListeners();
      }
    }
  }

  /// Recupera el carrito guardado en el dispositivo tras cerrar la app.
  Future<void> _restoreCart() async {
    try {
      final saved = await cache.readCart();
      if (saved == null || saved.zone != zone) return;
      for (final line in (jsonDecode(saved.lines) as List)) {
        final entry = Map<String, dynamic>.from(line as Map);
        final product =
            Product.fromJson(Map<String, dynamic>.from(entry['product'] as Map));
        cart[product.id] = (entry['quantity'] as num).toInt();
        _cartProducts[product.id] = product;
      }
    } catch (_) {
      // Un carrito local dañado no debe impedir el arranque.
      cart.clear();
      _cartProducts.clear();
    }
  }

  Future<void> _persistCart() async {
    try {
      if (cart.isEmpty) {
        await cache.clearCart();
      } else {
        await cache.saveCart(zone, jsonEncode([
          for (final line in cartLines)
            {'product': line.product.toJson(), 'quantity': line.quantity},
        ]));
      }
    } catch (_) {
      // El carrito sigue en memoria aunque falle el almacenamiento local.
    }
  }

  /// Ciclo de vida: al volver al primer plano se revalida sesión y catálogo.
  Future<void> onAppResumed() async {
    // Conservar el panel que espera la foto mientras se valida la sesión.
    if (token != null) {
      await (_resumeValidation ??= _revalidateActiveSession()
          .whenComplete(() => _resumeValidation = null));
    }
    if (offlineCache) {
      await loadCatalog();
    } else {
      await refreshStock();
    }
  }

  Future<void> _revalidateActiveSession() async {
    final checkedToken = token;
    if (checkedToken == null) return;
    try {
      final profile =
          await api.request('/v1/auth/me', token: checkedToken) as Map;
      // Una respuesta antigua no debe restaurar una cuenta que ya salió.
      if (token != checkedToken) return;
      final verifiedRole = profile['role']?.toString();
      if (!const ['cliente', 'repartidor', 'admin'].contains(verifiedRole)) {
        await signOut(expired: true);
        return;
      }
      final verifiedName = profile['nombre']?.toString();
      final changed = role != verifiedRole || userName != verifiedName;
      role = verifiedRole;
      userName = verifiedName;
      _scheduleExpiry(checkedToken);
      final prefs = await SharedPreferences.getInstance();
      if (token != checkedToken) return;
      await prefs.setString('role', verifiedRole!);
      if (changed) notifyListeners();
    } on ApiFailure catch (failure) {
      if (token == checkedToken &&
          (failure.statusCode == 401 || failure.statusCode == 403)) {
        await signOut(expired: true);
      }
      // Un fallo de red no desmonta la cámara ni concede permisos nuevos.
      // Las operaciones protegidas siguen siendo autorizadas por la API.
    } catch (_) {
      // Una respuesta ilegible tampoco reemplaza la sesión activa.
    }
  }

  /// Disponibilidad casi en tiempo real: vuelve a pedir la página visible sin
  /// mostrar carga ni mover la vista, y actualiza existencias (también en el carrito).
  Future<void> refreshStock() async {
    if (loading || offlineCache || products.isEmpty) return;
    final requestId = _catalogRequestId;
    final parameters = _catalogQuery(zone, currentPage);
    try {
      final response = await api.request(
          '/v1/products?${Uri(queryParameters: parameters).query}') as Map<String, dynamic>;
      // Si mientras tanto cambió la búsqueda, zona o página, se descarta.
      if (requestId != _catalogRequestId || loading) return;
      final fresh = {
        for (final entry in response['products'] as List)
          (entry as Map)['id'] as int:
              (entry['existencias'] as num).toInt(),
      };
      bool differs(Product p) => fresh[p.id] != null && fresh[p.id] != p.stock;
      var changed = products.any(differs);
      if (changed) {
        products = [
          for (final p in products) differs(p) ? p.withStock(fresh[p.id]!) : p,
        ];
      }
      for (final id in _cartProducts.keys.toList()) {
        final stock = fresh[id];
        if (stock != null && stock != _cartProducts[id]!.stock) {
          _cartProducts[id] = _cartProducts[id]!.withStock(stock);
          changed = true;
        }
      }
      if (changed) notifyListeners();
    } catch (_) {
      // Sin red: se conserva lo mostrado; la próxima recarga normal lo resuelve.
    }
  }

  /// Ciclo de vida: antes de pasar a segundo plano se asegura el carrito.
  Future<void> onAppPaused() => _persistCart();

  void addToCart(Product p) {
    final current = cart[p.id] ?? 0;
    if (current >= p.stock || current >= 20) {
      error = current >= 20
        ? 'Máximo 20 unidades por producto en un pedido.'
        : 'No hay más unidades disponibles en el catálogo.';
    } else {
      cart[p.id] = current + 1;
      _cartProducts[p.id] = p;
      error = null;
      _cartChanged();
    }
    notifyListeners();
  }

  /// Un carrito distinto invalida la vista previa y el intento de compra anterior.
  void _cartChanged() {
    quote = null;
    _checkoutKey = null;
    _persistCart();
  }

  void removeFromCart(int productId) {
    final qty = cart[productId] ?? 0;
    if (qty <= 1) {
      cart.remove(productId);
      _cartProducts.remove(productId);
    } else {
      cart[productId] = qty - 1;
    }
    _cartChanged();
    notifyListeners();
  }

  Future<void> signIn(String email, String password,
      {String? name, String expectedRole = 'cliente'}) async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final data = await api.request(name == null ? '/v1/auth/login' : '/v1/auth/register',
        method: 'POST', body: {if (name != null) 'nombre': name,
          'email': email, 'password': password}) as Map<String, dynamic>;
      final signedRole = data['role'] as String;
      if (signedRole != expectedRole) {
        throw ApiFailure(expectedRole == 'repartidor'
          ? 'Esta cuenta no está habilitada como repartidor. '
            'Ingresa con una cuenta de reparto asignada por administración.'
          : expectedRole == 'admin'
            ? 'Esta cuenta no tiene permisos de administrador.'
            : 'Esta cuenta pertenece al personal. '
              'Ingresa desde el acceso de tu función.');
      }
      token = data['token'] as String;
      role = signedRole;
      expiredRole = null;
      _scheduleExpiry(token!);
      final prefs = await SharedPreferences.getInstance();
      await TokenStore.write(token!);
      await prefs.setString('role', role!);
    } catch (e) {
      error = e.toString();
      rethrow;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  void dismissExpiredSession() {
    expiredRole = null;
    notifyListeners();
  }

  Future<void> signOut({bool expired = false}) async {
    _sessionExpiry?.cancel();
    expiredRole = expired ? (role ?? 'cliente') : null;
    token = null;
    role = null;
    userName = null;
    sessionRestoreError = null;
    quote = null;
    _checkoutKey = null;
    homeTab = 0;
    browsing = false;
    cart.clear();
    _cartProducts.clear();
    _persistCart();
    lastOrderId = null;
    lastOrderZone = null;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await TokenStore.delete();
    await prefs.remove('role');
    await prefs.remove('lastOrderId');
    await prefs.remove('lastOrderZone');
  }

  /// Geometría del mapa del simulador (se descarga una sola vez).
  Future<SimMapData?> ensureSimMap() {
    if (simMap != null) return Future.value(simMap);
    return _simMapLoad ??= () async {
      try {
        final data = await api.request('/v1/sim/mapa') as Map;
        simMap = SimMapData.fromJson(Map<String, dynamic>.from(data));
        notifyListeners();
        return simMap;
      } catch (_) {
        _simMapLoad = null;   // se reintenta la próxima vez
        return null;
      }
    }();
  }

  Future<void> setDelivery(int node, String label) async {
    deliveryNode = node;
    deliveryLabel = label;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('deliveryNode', node);
    await prefs.setString('deliveryLabel', label);
  }

  Map<String, dynamic> _orderBody() => {
    'zona': zone,
    // Sucursal de la zona que surte los productos del carrito.
    'sucursal_id': _cartProducts.isEmpty ? 1 : _cartProducts.values.first.branchId,
    'items': cart.entries.map((e) => {'producto_id': e.key, 'cantidad': e.value}).toList(),
  };

  static String _newKey() {
    final random = Random.secure();
    return List.generate(32, (_) => random.nextInt(16).toRadixString(16)).join();
  }

  /// Vista previa calculada por la API: no crea el pedido ni aparta inventario.
  Future<Quote> requestQuote() async {
    if (token == null) throw ApiFailure('Inicia sesión para revisar tu pedido.');
    if (cart.isEmpty) throw ApiFailure('Tu carrito está vacío.');
    if (offlineCache) throw ApiFailure('Necesitas conexión para calcular tu pedido.');
    final data = await api.request('/v1/orders/quote', method: 'POST', token: token, body: _orderBody())
        as Map<String, dynamic>;
    quote = Quote.fromJson(data);
    // Misma clave para todos los reintentos de ESTA confirmación.
    _checkoutKey ??= _newKey();
    notifyListeners();
    return quote!;
  }

  /// Confirma exactamente lo que el cliente vio. Si la API calcula otro total
  /// (promoción o precio cambió), no registra nada: actualiza [quote] y lanza el error
  /// para pedir una nueva confirmación. El carrito solo se vacía si el pedido se creó.
  Future<int> confirmOrder() async {
    final shown = quote;
    if (shown == null) throw ApiFailure('Revisa la vista previa antes de confirmar.');
    if (token == null) throw ApiFailure('Inicia sesión para comprar.');
    if (offlineCache) throw ApiFailure('Necesitas conexión para confirmar.');
    loading = true;
    error = null;
    notifyListeners();
    try {
      final data = await api.request('/v1/orders', method: 'POST', token: token, body: {
        ..._orderBody(),
        if (deliveryNode != null) 'destino_nodo': deliveryNode,
        'total_esperado': shown.total,
        'clave_idempotencia': _checkoutKey ??= _newKey(),
      }) as Map<String, dynamic>;
      lastOrderId = (data['id'] as num).toInt();
      lastOrderZone = zone;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('lastOrderId', lastOrderId!);
      await prefs.setString('lastOrderZone', zone);
      cart.clear();
      _cartProducts.clear();
      quote = null;
      _checkoutKey = null;
      await _persistCart();
      // Las existencias se actualizan en segundo plano: el pedido ya quedó registrado.
      unawaited(loadCatalog());
      return lastOrderId!;
    } on ApiFailure catch (e) {
      error = e.toString();
      if (e.code == 'cotizacion_cambiada' && e.detail?['cotizacion'] is Map) {
        quote = Quote.fromJson(Map<String, dynamic>.from(e.detail!['cotizacion'] as Map));
      } else if (e.statusCode == 409) {
        // Otro cliente se llevó las últimas unidades: se muestran existencias reales
        // y se conserva el carrito para que la persona ajuste cantidades.
        loading = false;
        await loadCatalog();
        error = e.toString();
      }
      rethrow;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  /// Compra en un paso (compatibilidad): cotiza y confirma ese mismo total.
  Future<int> checkout() async {
    if (token == null) throw ApiFailure('Inicia sesión para comprar.');
    if (cart.isEmpty) throw ApiFailure('Carrito vacío.');
    if (offlineCache) throw ApiFailure('Necesitas conexión para confirmar.');
    await requestQuote();
    return confirmOrder();
  }
}
