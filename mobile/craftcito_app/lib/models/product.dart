class Product {
  final int id;
  final String sku;
  final String name;
  final String category;
  final double price;
  final int stock;
  final int branchId;

  const Product({required this.id, required this.sku, required this.name,
    required this.category, required this.price, required this.stock,
    required this.branchId});

  factory Product.fromJson(Map<String, dynamic> value) => Product(
    id: (value['id'] as num).toInt(),
    sku: value['sku'] as String,
    name: value['nombre'] as String,
    category: value['categoria'] as String,
    price: (value['precio'] as num).toDouble(),
    stock: (value['existencias'] as num).toInt(),
    branchId: (value['sucursal_id'] as num).toInt(),
  );

  Map<String, dynamic> toJson() => {
    'id': id, 'sku': sku, 'nombre': name, 'categoria': category,
    'precio': price, 'existencias': stock, 'sucursal_id': branchId,
  };
}
