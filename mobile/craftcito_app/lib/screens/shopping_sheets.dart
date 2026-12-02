import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/product.dart';
import '../state/app_state.dart';
import '../design/design_system.dart';
import '../design/money.dart';
import '../design/reduced_motion.dart';
import '../sim/delivery_picker.dart';
import 'login_dialog.dart';
import 'product_identity.dart';

const _ink = CraftPalette.ink;
const _mint = CraftPalette.lime;
const _muted = CraftPalette.quiet;

Future<void> showProductDetails(BuildContext context, Product product) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: CraftPalette.cream,
      sheetAnimationStyle: reduceCraftMotion(context)
          ? AnimationStyle.noAnimation : null,
      showDragHandle: true,
      builder: (_) => _ProductDetails(product: product),
    );

Future<void> showCartDetails(BuildContext context, VoidCallback onOrdered) {
  if (MediaQuery.sizeOf(context).width >= 900) {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Cerrar carrito',
      barrierColor: Colors.black54,
      transitionDuration: reduceCraftMotion(context)
          ? Duration.zero : const Duration(milliseconds: 180),
      pageBuilder: (_, __, ___) => Align(alignment: Alignment.centerRight,
        child: SizedBox(width: 480, height: double.infinity,
          child: Material(color: CraftPalette.cream,
            child: SafeArea(child: _CartDetails(onOrdered: onOrdered))))),
    );
  }
  return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: CraftPalette.cream,
      sheetAnimationStyle: reduceCraftMotion(context)
          ? AnimationStyle.noAnimation : null,
      showDragHandle: true,
      builder: (_) => _CartDetails(onOrdered: onOrdered),
    );
}

class _ProductDetails extends StatelessWidget {
  const _ProductDetails({required this.product});
  final Product product;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final count = app.cart[product.id] ?? 0;
    final readonly = app.role == 'admin' || app.role == 'repartidor';
    final available = count < product.stock && count < 20 &&
        product.stock > 0 && !app.offlineCache;
    return Center(child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 550),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (product.assetImage != null)
              // La ilustración es 4:3; se muestra completa sin recortes.
              Center(child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 280),
                child: AspectRatio(aspectRatio: 4 / 3, child: ClipRRect(
                  borderRadius: BorderRadius.circular(19),
                  child: ProductIdentity(product: product)))))
            else
              ClipRRect(
                borderRadius: BorderRadius.circular(19),
                child: SizedBox(height: 195,
                  child: ProductIdentity(product: product)),
              ),
            const SizedBox(height: 19),
            Text(product.category.toUpperCase(),
              style: const TextStyle(
                fontSize: 11, fontWeight: FontWeight.w900,
                color: Color(0xFF07846E))),
            const SizedBox(height: 8),
            Text(product.name,
              style: const TextStyle(fontFamily: 'Barlow Condensed',
                color: _ink, fontSize: 39, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            Text([
              if (product.brand != null) 'Marca: ${product.brand}',
              'SKU: ${product.sku}',
            ].join('  •  '), style: const TextStyle(color: _muted)),
            const SizedBox(height: 8),
            _StockLine(stock: product.stock, zone: app.zone),
            const SizedBox(height: 14),
            Text(formatMxn(product.price),
              style: const TextStyle(fontFamily: 'Barlow Condensed',
                color: _ink, fontSize: 36, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            const Text('Precio de referencia para la demostración; no es una cotización oficial.',
              style: TextStyle(color: _muted, fontSize: 12)),
            if (product.description != null) ...[
              const SizedBox(height: 16),
              Text(product.description!,
                style: const TextStyle(color: _ink, fontSize: 15, height: 1.4)),
            ],
            if (product.specs.isNotEmpty) ...[
              const SizedBox(height: 18),
              const Text('CARACTERÍSTICAS TÉCNICAS', style: TextStyle(
                fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF07846E))),
              const SizedBox(height: 8),
              _SpecsTable(specs: product.specs),
            ],
            const SizedBox(height: 12),
            Text(product.assetImage != null
                ? 'Ilustración de referencia; no es una fotografía del producto.'
                : 'Presentación de referencia; la fotografía del producto no está disponible.',
              style: const TextStyle(color: _muted, fontSize: 12)),
            const SizedBox(height: 22),
            if (!readonly)
              SizedBox(width: double.infinity,
                child: FilledButton.icon(
                  onPressed: available ? () {
                    app.addToCart(product);
                    Navigator.of(context).pop();
                  } : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: _ink,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(200, 52)),
                  icon: const Icon(Icons.add_shopping_cart_outlined),
                  label: Text(count == 0
                    ? 'Añadir al carrito' : 'Añadir otra unidad'),
                )),
          ],
        ),
      ),
    ));
  }
}

/// Disponibilidad en la sucursal de la zona elegida.
class _StockLine extends StatelessWidget {
  const _StockLine({required this.stock, required this.zone});
  final int stock;
  final String zone;

  @override
  Widget build(BuildContext context) {
    final sucursal = 'sucursal ${zone[0].toUpperCase()}${zone.substring(1)}';
    final (texto, color, icono) = stock == 0
        ? ('Agotado en $sucursal', CraftPalette.coral, Icons.remove_shopping_cart_outlined)
        : stock <= 5
            ? ('Últimas $stock unidades en $sucursal', const Color(0xFFB26A00), Icons.warning_amber_rounded)
            : ('$stock unidades disponibles en $sucursal', const Color(0xFF07846E), Icons.check_circle_outline);
    return Row(children: [
      Icon(icono, size: 18, color: color),
      const SizedBox(width: 6),
      Flexible(child: Text(texto, style: TextStyle(color: color, fontWeight: FontWeight.w700))),
    ]);
  }
}

class _SpecsTable extends StatelessWidget {
  const _SpecsTable({required this.specs});
  final Map<String, String> specs;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      border: Border.all(color: CraftPalette.line),
      borderRadius: BorderRadius.circular(10)),
    child: Column(children: [
      for (final (i, entry) in specs.entries.indexed)
        Container(
          color: i.isEven ? CraftPalette.bone : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 150, child: Text(entry.key,
              style: const TextStyle(color: _muted, fontWeight: FontWeight.w600))),
            Expanded(child: Text(entry.value,
              style: const TextStyle(color: _ink, fontWeight: FontWeight.w700))),
          ]),
        ),
    ]),
  );
}

class _CartDetails extends StatefulWidget {
  const _CartDetails({required this.onOrdered});
  final VoidCallback onOrdered;

  @override
  State<_CartDetails> createState() => _CartDetailsState();
}

class _CartDetailsState extends State<_CartDetails> {
  bool _submitting = false;
  String? _error;

  Future<void> _confirm() async {
    if (_submitting) return;
    final app = context.read<AppState>();
    if (app.token == null) {
      await showLoginDialog(context);
      if (!mounted || app.token == null) return;
    }
    setState(() { _submitting = true; _error = null; });
    try {
      await app.checkout();
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(
          'Pedido registrado correctamente · Pago simulado')));
      widget.onOrdered();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final items = app.cartLines;
    return Center(child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 660),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Tu carrito', style: TextStyle(
              fontFamily: 'Barlow Condensed',
              color: _ink, fontSize: 38, fontWeight: FontWeight.w800)),
            const SizedBox(height: 5),
            const Text('Revisa los artículos antes de confirmar el pedido.',
              style: TextStyle(color: _muted, fontSize: 13)),
            const SizedBox(height: 16),
            if (items.isEmpty)
              const Padding(padding: EdgeInsets.symmetric(vertical: 18),
                child: Text('Tu carrito está vacío. Explora el catálogo para añadir productos.')),
            for (final item in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 13),
                child: Row(children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(width: 66, height: 66,
                      child: ProductIdentity(product: item.product, compact: true))),
                  const SizedBox(width: 12),
                  Expanded(child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.product.name,
                        maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _ink, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 4),
                      Text('${formatMxn(item.product.price)} c/u',
                        style: const TextStyle(
                          color: _muted, fontSize: 12)),
                    ],
                  )),
                  IconButton(
                    tooltip: 'Quitar una unidad',
                    onPressed: _submitting ? null :
                        () => app.removeFromCart(item.product.id),
                    icon: const Icon(Icons.remove_circle_outline)),
                  Text('${item.quantity}', style: const TextStyle(
                    fontWeight: FontWeight.w900)),
                  IconButton(
                    tooltip: 'Añadir una unidad',
                    onPressed: _submitting ||
                        item.quantity >= item.product.stock ||
                        item.quantity >= 20 ? null
                        : () => app.addToCart(item.product),
                    icon: const Icon(Icons.add_circle_outline)),
                ]),
              ),
            if (items.isNotEmpty) ...[
              const SizedBox(height: 6),
              const DeliveryPicker(),
            ],
            const Divider(height: 25),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Subtotal', style: TextStyle(
                  fontSize: 17, fontWeight: FontWeight.w800)),
                Text(formatMxn(app.cartTotal),
                  style: const TextStyle(
                    fontSize: 21, fontWeight: FontWeight.w900)),
              ]),
            const SizedBox(height: 13),
            const Text(
              'Demostración académica: no se realiza ningún cobro real ni se calcula una tarifa de envío.',
              style: TextStyle(color: _muted, fontSize: 12)),
            if (_error != null)
              Padding(padding: const EdgeInsets.only(top: 12),
                child: Text(_error!, style: const TextStyle(
                  color: Colors.red))),
            const SizedBox(height: 20),
            SizedBox(width: double.infinity,
              child: FilledButton.icon(
                onPressed: _submitting || items.isEmpty ||
                    app.offlineCache ? null : _confirm,
                style: FilledButton.styleFrom(
                  backgroundColor: _ink, foregroundColor: _mint,
                  minimumSize: const Size(200, 53)),
                icon: const Icon(Icons.check_circle_outline),
                label: Text(_submitting ? 'Confirmando...' :
                  'Confirmar pedido simulado'),
              )),
          ],
        ),
      ),
    ));
  }
}
