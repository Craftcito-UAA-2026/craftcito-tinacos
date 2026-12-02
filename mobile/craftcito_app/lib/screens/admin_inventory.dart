import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../design/design_system.dart';
import '../design/money.dart';
import '../models/product.dart';
import '../state/app_state.dart';

/// Consulta de inventario existente, sin presentar edición no implementada.
class AdminInventory extends StatefulWidget {
  const AdminInventory({super.key});
  @override
  State<AdminInventory> createState() => _AdminInventoryState();
}

class _AdminInventoryState extends State<AdminInventory> {
  final query = TextEditingController();
  String zone = 'centro';
  int page = 1, totalPages = 1, requestId = 0;
  bool loading = false;
  String? error;
  List<Product> products = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => load());
  }

  @override
  void dispose() { query.dispose(); super.dispose(); }

  Future<void> load() async {
    final current = ++requestId;
    setState(() { loading = true; error = null; });
    final parameters = {'zona': zone, 'page': '$page', 'page_size': '24',
      if (query.text.trim().isNotEmpty) 'q': query.text.trim()};
    try {
      final data = await context.read<AppState>().api.request('/v1/products?${Uri(queryParameters: parameters).query}') as Map;
      final list = (data['products'] as List).map((item) => Product.fromJson(Map<String, dynamic>.from(item as Map))).toList();
      if (!mounted || current != requestId) return;
      final count = ((data['pagination'] as Map)['total_pages'] as num).toInt();
      setState(() { products = list; totalPages = count < 1 ? 1 : count; });
    } catch (e) {
      if (mounted && current == requestId) setState(() => error = e.toString());
    } finally {
      if (mounted && current == requestId) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (context.watch<AppState>().role != 'admin') return const Center(child: Text('Acceso restringido.'));
    final c = context.craft;
    return ListView(padding: const EdgeInsets.all(20), children: [
      Text('Inventario por zona', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: c.text)),
      const SizedBox(height: 5),
      Text('Consulta existencias y precios del catálogo.', style: TextStyle(color: c.quiet)),
      const SizedBox(height: 18),
      Wrap(spacing: 12, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
        SizedBox(width: 300, child: TextField(controller: query,
          onSubmitted: (_) { page = 1; load(); },
          decoration: const InputDecoration(labelText: 'Producto o SKU', prefixIcon: Icon(Icons.search), isDense: true))),
        DropdownButton<String>(value: zone, items: const [
          DropdownMenuItem(value: 'norte', child: Text('Norte')),
          DropdownMenuItem(value: 'centro', child: Text('Centro')),
          DropdownMenuItem(value: 'sur', child: Text('Sur')),
        ], onChanged: (value) { if (value != null) { setState(() { zone = value; page = 1; }); load(); } }),
        OutlinedButton(onPressed: loading ? null : () { page = 1; load(); }, child: const Text('Buscar')),
      ]),
      const SizedBox(height: 14),
      if (loading) const LinearProgressIndicator(),
      if (error != null) Padding(padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(error!, style: TextStyle(color: c.error))),
      if (!loading && error == null && products.isEmpty) const Padding(
        padding: EdgeInsets.symmetric(vertical: 24), child: Text('No hay productos para esta búsqueda.')),
      if (!loading && error == null) for (final product in products) Container(
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))),
        child: ListTile(contentPadding: EdgeInsets.zero,
          title: Text(product.name, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text('${product.sku} · ${product.stock} unidades · ${product.category}'),
          trailing: Text(formatMxn(product.price)))),
      const SizedBox(height: 14),
      Wrap(spacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
        OutlinedButton(onPressed: loading || page <= 1 ? null : () { setState(() => page--); load(); }, child: const Text('Anterior')),
        Text('Página $page de $totalPages'),
        OutlinedButton(onPressed: loading || page >= totalPages ? null : () { setState(() => page++); load(); }, child: const Text('Siguiente')),
      ]),
    ]);
  }
}
