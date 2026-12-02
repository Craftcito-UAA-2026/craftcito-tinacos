/// Cotización calculada por la API (vista previa del pedido).
///
/// Los importes llegan como texto con dos decimales ("1439.10") porque la API calcula
/// con Decimal; aquí solo se muestran. El total exacto se reenvía como `total_esperado`
/// para que la API detecte cambios de precio antes de confirmar.
class QuoteLine {
  final int productId;
  final String sku;
  final String name;
  final String? image;
  final int quantity;
  final String originalPrice;
  final String unitPrice;
  final String discountPct;
  final String? promotionName;
  final String amount;
  final String savings;
  final int stock;
  final bool available;

  const QuoteLine({required this.productId, required this.sku, required this.name, this.image,
    required this.quantity, required this.originalPrice, required this.unitPrice,
    required this.discountPct, this.promotionName, required this.amount, required this.savings,
    required this.stock, required this.available});

  bool get hasDiscount => discountPct != '0';

  factory QuoteLine.fromJson(Map<String, dynamic> v) {
    final promo = v['promocion'];
    return QuoteLine(
      productId: (v['producto_id'] as num).toInt(), sku: v['sku'] as String, name: v['nombre'] as String,
      image: v['imagen'] as String?, quantity: (v['cantidad'] as num).toInt(),
      originalPrice: v['precio_original'] as String, unitPrice: v['precio_unitario'] as String,
      discountPct: v['descuento_pct'].toString(),
      promotionName: promo is Map ? promo['nombre']?.toString() : null,
      amount: v['importe'] as String, savings: v['ahorro'] as String,
      stock: (v['existencias'] as num).toInt(), available: v['disponible'] == true);
  }
}

class Quote {
  final String zone;
  final int branchId;
  final String branchName;
  final List<QuoteLine> lines;
  final String subtotal;
  final String discount;
  final String shipping;
  final String total;
  final bool available;

  const Quote({required this.zone, required this.branchId, required this.branchName,
    required this.lines, required this.subtotal, required this.discount, required this.shipping,
    required this.total, required this.available});

  bool get hasDiscount => discount != '0.00';

  factory Quote.fromJson(Map<String, dynamic> v) => Quote(
    zone: v['zona'] as String, branchId: (v['sucursal_id'] as num).toInt(),
    branchName: v['sucursal']?.toString() ?? '',
    lines: [for (final l in v['lineas'] as List) QuoteLine.fromJson(Map<String, dynamic>.from(l as Map))],
    subtotal: v['subtotal'] as String, discount: v['descuento'] as String,
    shipping: v['envio'] as String, total: v['total'] as String, available: v['disponible'] == true);
}

/// Importe de la API ("1439.10") en número para darle formato en pantalla.
double money(String value) => double.tryParse(value) ?? 0;
