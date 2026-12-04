import 'package:flutter/material.dart';

import 'design_system.dart';
import 'money.dart';

/// Etiqueta "-10 %" de una promoción. Lleva texto e ícono: el estado nunca depende
/// solo del color.
class DiscountBadge extends StatelessWidget {
  const DiscountBadge({super.key, required this.pct, this.compact = false});
  final double pct;
  final bool compact;

  static String label(double pct) =>
      '-${pct == pct.roundToDouble() ? pct.toStringAsFixed(0) : pct.toStringAsFixed(2)} %';

  @override
  Widget build(BuildContext context) {
    final c = context.craft;
    return Semantics(
      label: 'Descuento de ${label(pct).substring(1)}',
      excludeSemantics: true,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: compact ? 7 : 9, vertical: compact ? 3 : 4),
        decoration: BoxDecoration(color: c.promo, borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.local_offer_rounded, size: compact ? 12 : 14, color: c.onPromo),
          const SizedBox(width: 4),
          Text(label(pct), style: CraftType.label(size: compact ? 11 : 12, spacing: 0.1, color: c.onPromo)),
        ]),
      ),
    );
  }
}

/// Precio con promoción: original tachado, precio final, porcentaje y ahorro.
/// Sin promoción muestra solo el precio.
class PriceTag extends StatelessWidget {
  const PriceTag({super.key, required this.price, required this.finalPrice,
    this.discountPct = 0, this.size = 22, this.showSavings = true, this.quantity = 1,
    this.showBadge = true});
  final double price;
  final double finalPrice;
  final double discountPct;
  final double size;
  final bool showSavings;
  final int quantity;
  /// Falso cuando la etiqueta ya aparece sobre la imagen (tarjetas del catálogo).
  final bool showBadge;

  bool get _discounted => discountPct > 0 && finalPrice < price;

  @override
  Widget build(BuildContext context) {
    final c = context.craft;
    final main = Text(formatMxn(finalPrice), style: TextStyle(fontFamily: 'Barlow Condensed',
      fontSize: size, fontWeight: FontWeight.w800, color: _discounted ? c.promoText : c.text));
    if (!_discounted) return main;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        main,
        Semantics(
          label: 'Antes ${formatMxn(price)}',
          excludeSemantics: true,
          child: Text(formatMxn(price), style: TextStyle(fontSize: size * 0.55, color: c.quiet,
            decoration: TextDecoration.lineThrough, decorationColor: c.quiet)),
        ),
        if (showBadge) DiscountBadge(pct: discountPct, compact: size < 22),
      ]),
      if (showSavings)
        Padding(padding: const EdgeInsets.only(top: 2),
          child: Text('Ahorras ${formatMxn((price - finalPrice) * quantity)}',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.success))),
    ]);
  }
}
