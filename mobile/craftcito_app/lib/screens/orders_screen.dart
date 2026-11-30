import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../design/design_system.dart';
import '../design/money.dart';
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

  @override
  Widget build(BuildContext context) {
    final session = context.watch<AppState>();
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
            child: Text(failure!, style: const TextStyle(
              color: CraftPalette.copperDark))),
        Expanded(
          child: orders.isEmpty
            ? const Center(child: Padding(
                padding: EdgeInsets.all(22),
                child: Text('Pulsa Consultar para cargar tus pedidos.',
                  style: TextStyle(color: CraftPalette.quiet))))
            : ListView.separated(
                padding: EdgeInsets.symmetric(
                  horizontal: narrow ? 16 : 40, vertical: 24),
                itemCount: orders.length,
                separatorBuilder: (_, __) => const SizedBox(height: 13),
                itemBuilder: (context, i) {
                  final x = orders[i];
                  return RevealOnScroll(
                    key: ValueKey('order_${x['zona']}_${x['id']}'),
                    child: Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: CraftPalette.cream,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: CraftPalette.line)),
                      child: Row(children: [
                        Container(
                          width: 55, height: 55,
                          decoration: BoxDecoration(
                            color: CraftPalette.parchment,
                            borderRadius: BorderRadius.circular(14)),
                          child: const Icon(Icons.inventory_2_outlined,
                            color: CraftPalette.petroleum, size: 27)),
                        const SizedBox(width: 17),
                        Expanded(child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Pedido ${x['zona']}-${x['id']}',
                              style: const TextStyle(
                                fontFamily: 'Barlow Condensed',
                                fontWeight: FontWeight.w800,
                                fontSize: 23, color: CraftPalette.ink)),
                            const SizedBox(height: 5),
                            Text(
                              'Estado: ${x['estado']} · ${x['creado_en']}',
                              style: const TextStyle(
                                color: CraftPalette.quiet, fontSize: 11)),
                          ],
                        )),
                        if (!narrow) const SizedBox(width: 18),
                        Text(
                          formatMxn(x['total'] as num),
                          style: const TextStyle(
                            fontFamily: 'Barlow Condensed',
                            color: CraftPalette.petroleum,
                            fontSize: 23, fontWeight: FontWeight.w800)),
                      ]),
                    ),
                  );
                },
              ),
        ),
      ]);
    },
    );
  }
}
