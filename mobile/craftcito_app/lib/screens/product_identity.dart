import 'package:flutter/material.dart';
import '../models/product.dart';
import 'product_image.dart';

/// Ilustración del SKU; si no hay, representación tipográfica de respaldo.
class ProductIdentity extends StatelessWidget {
  const ProductIdentity({super.key, required this.product, this.compact = false});
  final Product product;
  final bool compact;

  @override
  Widget build(BuildContext context) => product.assetImage != null
      ? ProductImage(product: product, fallback: _typographic())
      : _typographic();

  Widget _typographic() => Container(
    color: const Color(0xFFE3F6F3),
    padding: EdgeInsets.all(compact ? 6 : 14),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(product.category.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis,
        style: TextStyle(color: const Color(0xFF4C708D), fontSize: compact ? 8 : 10, fontWeight: FontWeight.w700)),
      const Spacer(),
      Text(product.sku, maxLines: 2, overflow: TextOverflow.ellipsis,
        // Verde petróleo oscuro: 4.5:1 sobre el fondo claro del respaldo (WCAG AA).
        style: TextStyle(color: const Color(0xFF00696A), fontSize: compact ? 11 : 20, fontWeight: FontWeight.w900)),
      if (!compact) ...[const SizedBox(height: 5),
        const Text('Referencia de catálogo', style: TextStyle(color: Color(0xFF526B7C), fontSize: 10))],
    ]));
}
