class Product {
  final int id;
  final String sku;
  final String name;
  final String category;
  final double price;
  final int stock;
  final int branchId;
  // Ficha ampliada; puede faltar en respuestas antiguas o en el caché sin red.
  final String? description;
  final String? brand;
  final String? image;
  final Map<String, String> specs;

  const Product({required this.id, required this.sku, required this.name,
    required this.category, required this.price, required this.stock,
    required this.branchId, this.description, this.brand, this.image,
    this.specs = const {}});

  /// Solo se aceptan ilustraciones empaquetadas con la app (no URLs externas).
  String? get assetImage {
    final value = image;
    if (value == null) return null;
    return RegExp(r'^assets/productos/[a-z0-9-]+\.svg$').hasMatch(value) ? value : null;
  }

  factory Product.fromJson(Map<String, dynamic> value) => Product(
    id: (value['id'] as num).toInt(),
    sku: value['sku'] as String,
    name: value['nombre'] as String,
    category: value['categoria'] as String,
    price: (value['precio'] as num).toDouble(),
    stock: (value['existencias'] as num).toInt(),
    branchId: (value['sucursal_id'] as num).toInt(),
    description: value['descripcion'] as String?,
    brand: value['marca'] as String?,
    image: value['imagen'] as String?,
    specs: _specs(value['especificaciones']),
  );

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
  };

  Product withStock(int value) => Product(id: id, sku: sku, name: name,
    category: category, price: price, stock: value, branchId: branchId,
    description: description, brand: brand, image: image, specs: specs);
}
