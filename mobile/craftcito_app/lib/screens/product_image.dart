import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../models/product.dart';
import 'product_artwork.dart';

/// Ilustración del SKU (asset SVG original). Si el producto no tiene imagen o no
/// carga, se muestra el respaldo (por defecto, el arte de su categoría).
class ProductImage extends StatelessWidget {
  const ProductImage({super.key, required this.product, this.fallback});
  final Product product;
  final Widget? fallback;

  @override
  Widget build(BuildContext context) {
    final respaldo = fallback ?? ProductArtwork(category: product.category);
    final path = product.assetImage;
    if (path == null) return respaldo;
    return Semantics(
      label: 'Ilustración de ${product.name}',
      image: true,
      child: SvgPicture.asset(path, fit: BoxFit.cover,
        width: double.infinity, height: double.infinity,
        placeholderBuilder: (_) => respaldo,
        errorBuilder: (_, __, ___) => respaldo),
    );
  }
}
