import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../design/money.dart';
import 'shopping_sheets.dart';

class CustomerHome extends StatelessWidget {
  const CustomerHome({super.key, required this.onCatalog, required this.onOrders,
    required this.onTracking});
  final VoidCallback onCatalog, onOrders, onTracking;
  static const ink = Color(0xFF001933);
  static const blue = Color(0xFF0066CC);

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final width = MediaQuery.sizeOf(context).width;
    final edge = width > 1300 ? (width - 1220) / 2 : 20.0;
    return Material(color: Colors.white, child: ListView(
      padding: EdgeInsets.fromLTRB(edge, 26, edge, 40), children: [
        Container(color: const Color(0xFFEAF4FF), padding: const EdgeInsets.all(25),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(app.userName == null ? 'Materiales para tu proyecto' : 'Hola, ${app.userName}',
              style: const TextStyle(color: ink, fontSize: 30, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text('Explora materiales disponibles en la zona ${app.zone}.',
              style: const TextStyle(color: Color(0xFF526B7C))),
            const SizedBox(height: 18),
            OutlinedButton.icon(onPressed: onCatalog, icon: const Icon(Icons.search),
              label: const Text('Buscar en el catálogo'),
              style: OutlinedButton.styleFrom(foregroundColor: ink, backgroundColor: Colors.white,
                minimumSize: const Size(230, 48), shape: const RoundedRectangleBorder())),
          ])),
        const SizedBox(height: 28),
        const Text('Explora por categoría', style: TextStyle(color: ink, fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        if (app.categories.isEmpty) TextButton(onPressed: onCatalog, child: const Text('Ver catálogo'))
        else Wrap(spacing: 8, runSpacing: 8, children: [
          for (final category in app.categories) OutlinedButton(
            onPressed: () { app.selectCategory(category); onCatalog(); },
            child: Text(category)),
        ]),
        const SizedBox(height: 24),
        Row(children: [const Expanded(child: Text('Productos en tu zona',
          style: TextStyle(color: ink, fontSize: 22, fontWeight: FontWeight.w800))),
          TextButton(onPressed: onCatalog, child: const Text('Ver todos →'))]),
        if (app.loading) const LinearProgressIndicator(),
        if (app.error != null) Padding(padding: const EdgeInsets.symmetric(vertical: 10),
          child: Text(app.error!, style: const TextStyle(color: Color(0xFF8B3A2B)))),
        if (app.products.isEmpty && !app.loading)
          const Padding(padding: EdgeInsets.symmetric(vertical: 18), child: Text('No hay productos para mostrar.')),
        for (final product in app.products.take(4))
          Container(decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFD7E5ED)))),
            child: ListTile(contentPadding: EdgeInsets.zero, onTap: () => showProductDetails(context, product),
              leading: Container(width: 48, height: 48, alignment: Alignment.center,
                color: const Color(0xFFEAF4FF), child: const Icon(Icons.inventory_2_outlined, color: blue)),
              title: Text(product.name, style: const TextStyle(color: ink, fontWeight: FontWeight.w700)),
              subtitle: Text('${product.sku} · ${product.stock} disponibles'),
              trailing: Text(formatMxn(product.price),
                style: const TextStyle(color: ink, fontWeight: FontWeight.w800)))),
        if (app.token != null) ...[
          const SizedBox(height: 28),
          const Text('Tus pedidos', style: TextStyle(color: ink, fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          _RecentOrders(onOrders: onOrders),
          Wrap(spacing: 10, runSpacing: 10, children: [
            OutlinedButton.icon(onPressed: onOrders, icon: const Icon(Icons.receipt_long_outlined), label: const Text('Mis pedidos')),
            if (app.lastOrderId != null) OutlinedButton.icon(onPressed: onTracking,
              icon: const Icon(Icons.route_outlined), label: const Text('Seguir última entrega')),
          ]),
        ],
      ]));
  }
}

class _RecentOrders extends StatefulWidget {
  const _RecentOrders({required this.onOrders});
  final VoidCallback onOrders;
  @override
  State<_RecentOrders> createState() => _RecentOrdersState();
}

class _RecentOrdersState extends State<_RecentOrders> {
  String? _token;
  List<Map<String, dynamic>> _orders = [];
  bool _loading = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final token = context.watch<AppState>().token;
    if (token == _token) return;
    _token = token;
    _orders = [];
    _error = null;
    if (token != null) {
      _loading = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _load(token));
    }
  }

  Future<void> _load(String token) async {
    if (!mounted || token != _token) return;
    try {
      final data = await context.read<AppState>().api.request('/v1/orders/me', token: token) as List;
      if (mounted && token == _token) {
        setState(() { _orders = data.map((item) => Map<String, dynamic>.from(item as Map)).take(2).toList(); _error = null; });
      }
    } catch (_) {
      if (mounted && token == _token) setState(() => _error = 'No se pudieron cargar tus pedidos.');
    } finally {
      if (mounted && token == _token) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const LinearProgressIndicator();
    if (_error != null) return Text(_error!, style: const TextStyle(color: Color(0xFF8B3A2B), fontSize: 13));
    if (_orders.isEmpty) return const Text('Aún no tienes pedidos.', style: TextStyle(color: Color(0xFF526B7C)));
    return Column(children: [for (final order in _orders) ListTile(
      contentPadding: EdgeInsets.zero, onTap: widget.onOrders,
      leading: const Icon(Icons.receipt_long_outlined, color: CustomerHome.blue),
      title: Text('Pedido #${order['id']} · ${order['zona']}'),
      subtitle: Text('Estado: ${order['estado']}'),
      trailing: const Icon(Icons.chevron_right),
    )]);
  }
}
