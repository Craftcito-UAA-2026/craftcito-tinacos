import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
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

  Future<void> refresh() async {
    final app = context.read<AppState>();
    if (app.token == null) {
      await showLoginDialog(context);
      if (!mounted || context.read<AppState>().token == null) return;
    }
    setState(() { loading = true; failure = null; });
    try {
      final list = await app.api.request('/v1/orders/me', token: app.token) as List;
      if (mounted) setState(() => orders = list.map((e) => Map<String, dynamic>.from(e as Map)).toList());
    } catch (e) {
      if (mounted) setState(() => failure = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(children: [
    Padding(padding: const EdgeInsets.all(12), child: Row(children: [
      const Expanded(child: Text('Historial de pedidos simulados')),
      FilledButton.icon(onPressed: refresh,icon: const Icon(Icons.refresh),label: const Text('Consultar')),
    ])),
    if (loading) const LinearProgressIndicator(),
    if (failure != null) Text(failure!),
    Expanded(child: orders.isEmpty ? const Center(child: Text('Pulsa Consultar para cargar tus pedidos.'))
      : ListView.builder(itemCount: orders.length,itemBuilder: (ctx,i) {
        final x = orders[i];
        return Card(child: ListTile(
          leading: const Icon(Icons.inventory_2_outlined),
          title: Text('Pedido ${x['zona']}-${x['id']}'),
          subtitle: Text('Estado: ${x['estado']} · ${x['creado_en']}'),
          trailing: Text('\$${(x['total'] as num).toStringAsFixed(2)}')));
      })),
  ]);
}
