import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../design/design_system.dart';
import '../design/money.dart';
import '../design/price_tag.dart';
import '../models/quote.dart';
import '../services/api_client.dart';
import '../state/app_state.dart';

/// Vista previa del pedido: muestra lo que calculó la API (sin crear el pedido ni
/// apartar inventario). "Confirmar pedido" envía el total mostrado y una clave de
/// idempotencia; si el precio cambió, la API no registra nada y aquí se muestra la
/// nueva cotización para volver a confirmar. Devuelve `true` al navegador si el
/// pedido se creó.
class CheckoutPreviewScreen extends StatefulWidget {
  const CheckoutPreviewScreen({super.key});

  @override
  State<CheckoutPreviewScreen> createState() => _CheckoutPreviewScreenState();
}

class _CheckoutPreviewScreenState extends State<CheckoutPreviewScreen> {
  bool _confirming = false;
  String? _notice;
  bool _priceChanged = false;

  Future<void> _confirm() async {
    if (_confirming) return;
    final app = context.read<AppState>();
    setState(() { _confirming = true; _notice = null; });
    try {
      await app.confirmOrder();
      if (mounted) Navigator.of(context).pop(true);
    } on ApiFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _priceChanged = e.code == 'cotizacion_cambiada';
        _notice = _priceChanged
            ? 'Los precios cambiaron desde que abriste la vista previa. Revisa el nuevo total y confirma de nuevo.'
            : e.statusCode == 409
                ? '${e.message}. Tu carrito se conservó: regresa para ajustar las cantidades.'
                : e.message;
      });
    } catch (e) {
      if (mounted) setState(() => _notice = e.toString());
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final quote = app.quote;
    final c = context.craft;
    return PopScope(
      // No se puede salir mientras se confirma: el pedido podría quedar a medias en pantalla.
      canPop: !_confirming,
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Regresar al carrito',
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: _confirming ? null : () => Navigator.of(context).maybePop(false)),
          title: const Text('Vista previa del pedido'),
        ),
        body: quote == null
            ? Center(child: Padding(padding: const EdgeInsets.all(24),
                child: Text('El carrito cambió. Regresa para revisar tu pedido.',
                  textAlign: TextAlign.center, style: TextStyle(color: c.text))))
            : Align(alignment: Alignment.topCenter, child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: ListView(padding: const EdgeInsets.fromLTRB(18, 12, 18, 28), children: [
                  _Steps(color: c),
                  const SizedBox(height: 16),
                  _Destination(quote: quote, label: app.deliveryLabel),
                  const SizedBox(height: 14),
                  for (final line in quote.lines) _LineCard(line: line),
                  const SizedBox(height: 8),
                  _Totals(quote: quote),
                  if (_notice != null) ...[
                    const SizedBox(height: 14),
                    _Notice(text: _notice!, warning: _priceChanged),
                  ],
                  if (!quote.available) ...[
                    const SizedBox(height: 14),
                    const _Notice(text: 'Algún producto ya no tiene existencias suficientes. Regresa al carrito para ajustarlo.',
                      warning: false),
                  ],
                  const SizedBox(height: 20),
                  Wrap(spacing: 12, runSpacing: 10, alignment: WrapAlignment.end, children: [
                    OutlinedButton.icon(
                      key: const Key('regresar-carrito'),
                      onPressed: _confirming ? null : () => Navigator.of(context).pop(false),
                      icon: const Icon(Icons.shopping_bag_outlined),
                      label: const Text('Regresar al carrito')),
                    FilledButton.icon(
                      key: const Key('confirmar-pedido'),
                      onPressed: _confirming || !quote.available ? null : _confirm,
                      style: FilledButton.styleFrom(minimumSize: const Size(220, 50)),
                      icon: _confirming
                          ? const SizedBox(width: 18, height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.check_circle_outline),
                      label: Text(_confirming ? 'Confirmando...'
                          : _priceChanged ? 'Confirmar con el nuevo total' : 'Confirmar pedido')),
                  ]),
                  const SizedBox(height: 12),
                  Text('Demostración académica: pago simulado, sin cobro real. Envío sin costo en la simulación.',
                    style: TextStyle(color: c.quiet, fontSize: 12)),
                ]),
              )),
      ),
    );
  }
}

class _Steps extends StatelessWidget {
  const _Steps({required this.color});
  final CraftColorsTheme color;

  @override
  Widget build(BuildContext context) {
    const steps = ['Carrito', 'Destino', 'Vista previa', 'Confirmación'];
    return Semantics(
      label: 'Paso 3 de 4: vista previa',
      excludeSemantics: true,
      child: Wrap(spacing: 6, runSpacing: 6, children: [
        for (final (i, s) in steps.indexed)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(i < 2 ? Icons.check_circle_rounded : i == 2 ? Icons.radio_button_checked : Icons.radio_button_unchecked,
              size: 16, color: i <= 2 ? color.actionText : color.quiet),
            const SizedBox(width: 4),
            Text(s, style: TextStyle(fontSize: 12, color: i == 2 ? color.text : color.quiet,
              fontWeight: i == 2 ? FontWeight.w800 : FontWeight.w500)),
            if (i < steps.length - 1) Padding(padding: const EdgeInsets.only(left: 6),
              child: Icon(Icons.chevron_right_rounded, size: 16, color: color.quiet)),
          ]),
      ]),
    );
  }
}

class _Destination extends StatelessWidget {
  const _Destination({required this.quote, this.label});
  final Quote quote;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final c = context.craft;
    final zone = '${quote.zone[0].toUpperCase()}${quote.zone.substring(1)}';
    return Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('DESTINO Y SUCURSAL', style: CraftType.label(size: 11, color: c.quiet, spacing: 0.6)),
        const SizedBox(height: 6),
        Text('Zona $zone · ${quote.branchName.isEmpty ? 'Sucursal ${quote.branchId}' : quote.branchName}',
          style: TextStyle(color: c.text, fontWeight: FontWeight.w800)),
        const SizedBox(height: 2),
        Text(label == null ? 'Entrega: punto de la sucursal (elige un destino en el carrito)' : 'Entregar en: $label',
          style: TextStyle(color: c.quiet)),
      ])));
  }
}

class _LineCard extends StatelessWidget {
  const _LineCard({required this.line});
  final QuoteLine line;

  @override
  Widget build(BuildContext context) {
    final c = context.craft;
    return Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(line.name, style: TextStyle(color: c.text, fontWeight: FontWeight.w800, fontSize: 15)),
        Text('SKU ${line.sku} · ${line.quantity} ${line.quantity == 1 ? 'unidad' : 'unidades'}',
          style: TextStyle(color: c.quiet, fontSize: 12)),
        if (line.promotionName != null)
          Padding(padding: const EdgeInsets.only(top: 4),
            child: Text(line.promotionName!, style: TextStyle(color: c.promoText, fontSize: 12, fontWeight: FontWeight.w700))),
        const SizedBox(height: 6),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: PriceTag(price: money(line.originalPrice), finalPrice: money(line.unitPrice),
            discountPct: money(line.discountPct), size: 18, showSavings: false)),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(formatMxn(money(line.amount)),
              style: TextStyle(color: c.text, fontWeight: FontWeight.w900, fontSize: 16)),
            if (money(line.savings) > 0)
              Text('Ahorras ${formatMxn(money(line.savings))}',
                style: TextStyle(color: c.success, fontSize: 12, fontWeight: FontWeight.w700)),
          ]),
        ]),
        if (!line.available)
          Padding(padding: const EdgeInsets.only(top: 6), child: Row(children: [
            Icon(Icons.warning_amber_rounded, size: 16, color: c.stockOut),
            const SizedBox(width: 4),
            Flexible(child: Text('Solo hay ${line.stock} en existencia',
              style: TextStyle(color: c.stockOut, fontWeight: FontWeight.w700))),
          ])),
      ])));
  }
}

class _Totals extends StatelessWidget {
  const _Totals({required this.quote});
  final Quote quote;

  @override
  Widget build(BuildContext context) {
    final c = context.craft;
    Widget row(String label, String value, {Color? color, bool big = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Flexible(child: Text(label, style: TextStyle(color: color ?? c.text,
          fontWeight: big ? FontWeight.w900 : FontWeight.w600, fontSize: big ? 18 : 14))),
        const SizedBox(width: 12),
        Flexible(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight,
          child: Text(value, key: big ? const Key('total-cotizado') : null,
            style: TextStyle(color: color ?? c.text, fontWeight: FontWeight.w900, fontSize: big ? 22 : 14)))),
      ]));
    return Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(children: [
      row('Subtotal (precios originales)', formatMxn(money(quote.subtotal))),
      if (quote.hasDiscount) row('Descuentos', '-${formatMxn(money(quote.discount))}', color: c.success),
      row('Envío', money(quote.shipping) == 0 ? 'Sin costo' : formatMxn(money(quote.shipping))),
      const Divider(height: 18),
      row('Total', formatMxn(money(quote.total)), big: true),
    ])));
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text, required this.warning});
  final String text;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final c = context.craft;
    final color = warning ? c.warning : c.error;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(border: Border.all(color: color), borderRadius: BorderRadius.circular(12)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(warning ? Icons.info_outline_rounded : Icons.error_outline_rounded, color: color, size: 20),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: TextStyle(color: c.text))),
      ]),
    );
  }
}
