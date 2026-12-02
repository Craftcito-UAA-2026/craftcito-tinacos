import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../design/design_system.dart';
import 'storefront.dart';

class CustomerHome extends StatelessWidget {
  const CustomerHome({super.key, required this.onCatalog, required this.onOrders,
    required this.onTracking});
  final VoidCallback onCatalog, onOrders, onTracking;
  static const ink = CraftPalette.ink;
  static const blue = CraftPalette.copper;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final edge = storeEdge(MediaQuery.sizeOf(context).width);
    final name = app.userName?.split(' ').first;

    Future<void> search(String term) async {
      onCatalog();
      await app.searchProducts(term);
    }

    Future<void> category(String? value) async {
      onCatalog();
      await app.selectCategory(value);
    }

    return Material(color: context.craftBackground, child: ListView(
      padding: EdgeInsets.zero, children: [
        StoreHero(onSearch: search,
          greeting: name == null ? null : 'Hola, $name.\n¿Qué necesitas hoy?'),
        Padding(padding: EdgeInsets.fromLTRB(edge, 28, edge, 40), child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (app.token != null && app.lastOrderId != null) ...[
              _ActiveOrderBanner(onTracking: onTracking),
              const SizedBox(height: 26),
            ],
            PromoCarousel(onCategory: category),
            const SizedBox(height: 32),
            SectionTitle('Explora por categoría', action: 'Ver tienda', onAction: onCatalog),
            const SizedBox(height: 14),
            CategoryRail(onCategory: category),
            const SizedBox(height: 28),
            SectionTitle('Populares en tu zona', subtitle: 'Con existencias en tu sucursal',
              action: 'Ver todo', onAction: () => category(null)),
            const SizedBox(height: 14),
            const PopularRail(),
            if (app.token != null) ...[
              const SizedBox(height: 30),
              SectionTitle('Tus pedidos recientes', action: 'Ver todos', onAction: onOrders),
              const SizedBox(height: 8),
              _RecentOrders(onOrders: onOrders),
            ],
          ])),
      ]));
  }
}

/// Aviso destacado del último pedido, con acceso directo al seguimiento.
class _ActiveOrderBanner extends StatelessWidget {
  const _ActiveOrderBanner({required this.onTracking});
  final VoidCallback onTracking;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return HoverLift(onTap: onTracking, radius: 22, child: Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: CraftPalette.brandGradient, borderRadius: BorderRadius.circular(22)),
      child: Row(children: [
        Container(width: 52, height: 52,
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), shape: BoxShape.circle),
          child: const Icon(Icons.delivery_dining_rounded, color: Colors.white, size: 30)),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Pedido #${app.lastOrderId} · ${app.lastOrderZone ?? ''}',
            style: CraftType.body(size: 16, weight: FontWeight.w800, color: Colors.white)),
          Text('Toca para ver al repartidor en el mapa',
            style: CraftType.body(size: 13, color: Colors.white.withValues(alpha: 0.85))),
        ])),
        const Icon(Icons.arrow_forward_rounded, color: Colors.white),
      ]),
    ));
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
