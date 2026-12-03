class Product {
  final int id;
  final String sku;
  final String name;
  final String category;
  /// Precio original de referencia (sin promoción).
  final double price;
  final int stock;
  final int branchId;
  // Ficha ampliada; puede faltar en respuestas antiguas o en el caché sin red.
  final String? description;
  final String? brand;
  final String? image;
  final Map<String, String> specs;
  /// Precio con la promoción vigente calculado por la API (solo para mostrar: el
  /// importe que se cobra lo recalcula el backend al cotizar y al confirmar).
  final double finalPrice;
  final double discountPct;
  final String? promotionName;

  const Product({required this.id, required this.sku, required this.name,
    required this.category, required this.price, required this.stock,
    required this.branchId, this.description, this.brand, this.image,
    this.specs = const {}, double? finalPrice, this.discountPct = 0,
    this.promotionName}) : finalPrice = finalPrice ?? price;

  bool get hasDiscount => discountPct > 0 && finalPrice < price;
  double get savings => hasDiscount ? price - finalPrice : 0;

  /// Solo se aceptan ilustraciones empaquetadas con la app (no URLs externas).
  String? get assetImage {
    final value = image;
    if (value == null) return null;
    return RegExp(r'^assets/productos/[a-z0-9-]+\.svg$').hasMatch(value) ? value : null;
  }

  factory Product.fromJson(Map<String, dynamic> value) {
    final price = (value['precio'] as num).toDouble();
    final promotion = value['promocion'];
    return Product(
      id: (value['id'] as num).toInt(),
      sku: value['sku'] as String,
      name: value['nombre'] as String,
      category: value['categoria'] as String,
      price: price,
      stock: (value['existencias'] as num).toInt(),
      branchId: (value['sucursal_id'] as num).toInt(),
      description: value['descripcion'] as String?,
      brand: value['marca'] as String?,
      image: value['imagen'] as String?,
      specs: _specs(value['especificaciones']),
      finalPrice: (value['precio_final'] as num?)?.toDouble() ?? price,
      discountPct: (value['descuento_pct'] as num?)?.toDouble() ?? 0,
      promotionName: promotion is Map ? promotion['nombre']?.toString()
          : value['promocion_nombre'] as String?,
    );
  }

  /// La API envía pares [nombre, valor] (conservan el orden); se acepta también
  /// un objeto por compatibilidad.
  static Map<String, String> _specs(Object? raw) {
    if (raw is List) {
      return {
        for (final pair in raw)
          if (pair is List && pair.length == 2) pair[0].toString(): pair[1].toString(),
      };
    }
    if (raw is Map) return raw.map((k, v) => MapEntry(k.toString(), v.toString()));
    return const {};
  }

  Map<String, dynamic> toJson() => {
    'id': id, 'sku': sku, 'nombre': name, 'categoria': category,
    'precio': price, 'existencias': stock, 'sucursal_id': branchId,
    if (description != null) 'descripcion': description,
    if (brand != null) 'marca': brand,
    if (image != null) 'imagen': image,
    if (specs.isNotEmpty)
      'especificaciones': [for (final e in specs.entries) [e.key, e.value]],
    'precio_final': finalPrice,
    'descuento_pct': discountPct,
    if (promotionName != null) 'promocion_nombre': promotionName,
  };

  Product withStock(int value) => Product(id: id, sku: sku, name: name,
    category: category, price: price, stock: value, branchId: branchId,
    description: description, brand: brand, image: image, specs: specs,
    finalPrice: finalPrice, discountPct: discountPct, promotionName: promotionName);
}
