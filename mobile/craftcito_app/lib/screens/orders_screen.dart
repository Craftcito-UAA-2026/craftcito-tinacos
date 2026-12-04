import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../design/design_system.dart';
import '../design/money.dart';
import '../design/price_tag.dart';
import '../design/reveal_on_scroll.dart';
import '../state/app_state.dart';
import 'login_dialog.dart';

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  List<Map<String, dynamic>> orders = [];
  bool loading = false;
  String? failure;
  String? _lastToken;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final currentToken = context.watch<AppState>().token;
    if (currentToken != _lastToken) {
      _lastToken = currentToken;
      orders = [];
      failure = null;
    }
  }

  Future<void> refresh() async {
    final app = context.read<AppState>();
    if (app.token == null) {
      await showLoginDialog(context);
      if (!mounted || context.read<AppState>().token == null) return;
    }
    setState(() { loading = true; failure = null; });
    final requestedToken = app.token;
    try {
      final list = await app.api.request(
        '/v1/orders/me', token: app.token) as List;
      if (!mounted || app.token != requestedToken) return;
      setState(() => orders = list
        .map((e) => Map<String, dynamic>.from(e as Map)).toList());
    } catch (e) {
      if (mounted && app.token == requestedToken) setState(() => failure = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  /// Detalle con los precios históricos guardados en el pedido.
  Future<void> _openDetail(Map<String, dynamic> order) async {
    final app = context.read<AppState>();
    await showModalBottomSheet<void>(
      context: context, isScrollControlled: true, useSafeArea: true, showDragHandle: true,
      builder: (_) => _OrderDetail(future: app.api.request(
        '/v1/orders/${order['zona']}/${order['id']}', token: app.token)
          .then((v) => Map<String, dynamic>.from(v as Map))));
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<AppState>();
    final c = context.craft;
    if (session.token == null || session.role != 'cliente') {
      return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('Inicia sesión para consultar tus pedidos.'),
        const SizedBox(height: 12),
        FilledButton(onPressed: () => showLoginDialog(context), child: const Text('Iniciar sesión')),
      ]));
    }
    return LayoutBuilder(
    builder: (context, limits) {
      final narrow = limits.maxWidth < 620;
      return Column(children: [
        Container(
          width: double.infinity,
          color: CraftPalette.petroleum,
          padding: EdgeInsets.symmetric(
            horizontal: narrow ? 18 : 42, vertical: 23),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16, runSpacing: 14,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('CRAFTCITO  /  PEDIDOS',
                    style: TextStyle(
                      color: CraftPalette.lime, fontSize: 10,
                      letterSpacing: 1.8, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 7),
                  Text('Historial de pedidos simulados',
                    style: TextStyle(
                      fontFamily: 'Barlow Condensed',
                      fontSize: narrow ? 29 : 40,
                      height: 1.0, color: CraftPalette.bone,
                      fontWeight: FontWeight.w800)),
                ],
              ),
              FilledButton.icon(
                onPressed: loading ? null : refresh,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Consultar'),
                style: FilledButton.styleFrom(
                  backgroundColor: CraftPalette.lime,
                  foregroundColor: CraftPalette.ink),
              ),
            ],
          ),
        ),
        if (loading) const LinearProgressIndicator(
          color: CraftPalette.copper),
        if (failure != null)
          Padding(padding: const EdgeInsets.all(14),
            child: Text(failure!, style: TextStyle(color: c.error))),
        Expanded(
          child: orders.isEmpty
            ? Center(child: Padding(
                padding: const EdgeInsets.all(22),
                child: Text('Pulsa Consultar para cargar tus pedidos.',
                  style: TextStyle(color: c.quiet))))
            : ListView.separated(
                padding: EdgeInsets.symmetric(
                  horizontal: narrow ? 16 : 40, vertical: 24),
                itemCount: orders.length,
                separatorBuilder: (_, __) => const SizedBox(height: 13),
                itemBuilder: (context, i) {
                  final x = orders[i];
                  final discount = (x['descuento_total'] as num?)?.toDouble() ?? 0;
                  return RevealOnScroll(
                    key: ValueKey('order_${x['zona']}_${x['id']}'),
                    child: Material(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(18),
                      child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => _openDetail(x),
                      child: Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: c.line)),
                      child: Row(children: [
                        Container(
                          width: 55, height: 55,
                          decoration: BoxDecoration(
                            color: c.soft,
                            borderRadius: BorderRadius.circular(14)),
                          child: Icon(Icons.inventory_2_outlined,
                            color: c.actionText, size: 27)),
                        const SizedBox(width: 17),
                        Expanded(child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Pedido ${x['zona']}-${x['id']}',
                              style: TextStyle(
                                fontFamily: 'Barlow Condensed',
                                fontWeight: FontWeight.w800,
                                fontSize: 23, color: c.text)),
                            const SizedBox(height: 5),
                            Text(
                              'Estado: ${x['estado']} · ${x['creado_en']}',
                              style: TextStyle(color: c.quiet, fontSize: 11)),
                            if (discount > 0) Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Row(children: [
                                Icon(Icons.local_offer_outlined, size: 13, color: c.success),
                                const SizedBox(width: 4),
                                Flexible(child: Text('Ahorraste ${formatMxn(discount)}',
                                  style: TextStyle(color: c.success, fontSize: 11, fontWeight: FontWeight.w700))),
                              ])),
                          ],
                        )),
                        if (!narrow) const SizedBox(width: 18),
                        Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
                          if (discount > 0)
                            Text(formatMxn(x['subtotal'] as num),
                              style: TextStyle(color: c.quiet, fontSize: 12,
                                decoration: TextDecoration.lineThrough, decorationColor: c.quiet)),
                          Text(
                            formatMxn(x['total'] as num),
                            style: TextStyle(
                              fontFamily: 'Barlow Condensed',
                              color: c.text,
                              fontSize: 23, fontWeight: FontWeight.w800)),
                        ]),
                        Icon(Icons.chevron_right_rounded, color: c.quiet),
                      ]),
                    ))),
                  );
                },
              ),
        ),
      ]);
    },
    );
  }
}

/// Detalle de un pedido: cada línea con el precio original, el descuento y el precio
/// pagado que se guardaron al confirmar (no cambian si la promoción termina).
class _OrderDetail extends StatelessWidget {
  const _OrderDetail({required this.future});
  final Future<Map<String, dynamic>> future;

  @override
  Widget build(BuildContext context) {
    final c = context.craft;
    double n(Object? v) => double.tryParse('$v') ?? 0;
    return FutureBuilder<Map<String, dynamic>>(future: future, builder: (context, snap) {
      if (snap.hasError) {
        return Padding(padding: const EdgeInsets.all(24),
          child: Text('No se pudo cargar el detalle: ${snap.error}', style: TextStyle(color: c.error)));
      }
      if (!snap.hasData) {
        return const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()));
      }
      final o = snap.data!;
      final lines = [for (final l in o['lineas'] as List) Map<String, dynamic>.from(l as Map)];
      return Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 660), child: ListView(
        shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 0, 20, 28), children: [
          Text('Pedido ${o['zona']}-${o['id']}', style: TextStyle(fontFamily: 'Barlow Condensed',
            fontSize: 30, fontWeight: FontWeight.w800, color: c.text)),
          Text('${o['sucursal']} · ${o['estado']}', style: TextStyle(color: c.quiet)),
          const SizedBox(height: 14),
          for (final l in lines) Padding(padding: const EdgeInsets.only(bottom: 12), child: Row(
            crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${l['nombre']}', style: TextStyle(color: c.text, fontWeight: FontWeight.w800)),
                Text('SKU ${l['sku']} · ${l['cantidad']} u.', style: TextStyle(color: c.quiet, fontSize: 12)),
                const SizedBox(height: 4),
                PriceTag(price: n(l['precio_original']), finalPrice: n(l['precio_unitario']),
                  discountPct: n(l['descuento_pct']), size: 15, showSavings: false),
              ])),
              Text(formatMxn(n(l['importe'])), style: TextStyle(color: c.text, fontWeight: FontWeight.w900)),
            ])),
          const Divider(),
          _row(c, 'Subtotal', formatMxn(n(o['subtotal']))),
          if (n(o['descuento']) > 0) _row(c, 'Descuentos', '-${formatMxn(n(o['descuento']))}', color: c.success),
          _row(c, 'Total pagado (simulado)', formatMxn(n(o['total'])), bold: true),
        ])));
    });
  }

  Widget _row(CraftColorsTheme c, String a, String b, {Color? color, bool bold = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      Text(a, style: TextStyle(color: color ?? c.text, fontWeight: bold ? FontWeight.w900 : FontWeight.w600)),
      Text(b, style: TextStyle(color: color ?? c.text, fontWeight: FontWeight.w900, fontSize: bold ? 18 : 14)),
    ]));
}
