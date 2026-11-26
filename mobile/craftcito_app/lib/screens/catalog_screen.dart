import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/product.dart';
import '../state/app_state.dart';
import 'login_dialog.dart';
import 'catalog_filters.dart';

class CatalogScreen extends StatelessWidget {
  const CatalogScreen({super.key, required this.onOrdered});
  final VoidCallback onOrdered;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Column(children: [
      const CatalogFilters(),
      if (state.error != null) Padding(padding: const EdgeInsets.all(8),
        child: Text(state.error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
      if (state.loading) const LinearProgressIndicator(),
      Expanded(child: state.products.isEmpty
        ? const Center(child: Text('Sin productos disponibles por ahora'))
        : LayoutBuilder(builder: (context, constraints) {
          final columns = constraints.maxWidth > 1300 ? 4 : constraints.maxWidth > 850 ? 3 : constraints.maxWidth > 530 ? 2 : 1;
          return GridView.builder(padding: const EdgeInsets.all(12),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns, crossAxisSpacing: 12, mainAxisSpacing: 12,
              mainAxisExtent: 255), itemCount: state.products.length,
            itemBuilder: (context, index) => _ProductCard(product: state.products[index]));
        })),

      if (state.totalPages > 1) Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton.filledTonal(
            tooltip: 'Anterior',
            onPressed: state.loading || state.currentPage <= 1
              ? null : () => state.goToPage(state.currentPage - 1),
            icon: const Icon(Icons.chevron_left)),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Text('Página ${state.currentPage} de ${state.totalPages}',
              style: const TextStyle(fontWeight: FontWeight.w600))),
          IconButton.filledTonal(
            tooltip: 'Siguiente',
            onPressed: state.loading || state.currentPage >= state.totalPages
              ? null : () => state.goToPage(state.currentPage + 1),
            icon: const Icon(Icons.chevron_right)),
        ]),
      ),
      if (state.cart.isNotEmpty && state.role != 'admin' &&
          state.role != 'repartidor') SafeArea(top: false, child: Card(
        margin: const EdgeInsets.all(8), child: Padding(padding: const EdgeInsets.all(12),
          child: Row(children: [
            Expanded(child: Text('${state.cartCount} artículos · \$${state.cartTotal.toStringAsFixed(2)} MXN')),
            FilledButton.icon(onPressed: state.loading ? null : () async {
              if (state.token == null) {
                await showLoginDialog(context);
                if (!context.mounted || context.read<AppState>().token == null) return;
              }
              try {
                await context.read<AppState>().checkout();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('Pedido confirmado. Pago simulado.')));
                  onOrdered();
                }
              } catch (e) {
                if (context.mounted) ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(e.toString())));
              }
            }, icon: const Icon(Icons.shopping_bag_outlined),label: const Text('Comprar')),
          ])))),
    ]);
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({required this.product});
  final Product product;

  IconData get pictogram {
    final name = product.category.toLowerCase();
    if (name.contains('tinaco') || name.contains('cisterna')) {
      return Icons.water_drop_outlined;
    }
    if (name.contains('tuber') || name.contains('conex')) return Icons.plumbing;
    if (name.contains('bomba')) return Icons.settings_suggest_outlined;
    if (name.contains('riego')) return Icons.grass;
    if (name.contains('herramient')) return Icons.handyman_outlined;
    if (name.contains('filtro')) return Icons.filter_alt_outlined;
    return Icons.opacity;
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final qty = state.cart[product.id] ?? 0;
    const navy = Color(0xFF12314A);
    const teal = Color(0xFF007E89);

    return Card(
      elevation: 0,
      color: Colors.white,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE0E7EC)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          height: 70,
          width: double.infinity,
          color: const Color(0xFFE6F5F5),
          child: Row(children: [
            const SizedBox(width: 16),
            Icon(pictogram, color: teal, size: 35),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: product.stock > 0
                    ? Colors.white : const Color(0xFFFFE8E8),
                borderRadius: BorderRadius.circular(15),
              ),
              child: Text(product.stock > 0 ? 'Disponible' : 'Agotado',
                style: TextStyle(
                  fontSize: 10, fontWeight: FontWeight.bold,
                  color: product.stock > 0 ? teal : Colors.red)),
            ),
            const SizedBox(width: 13),
          ]),
        ),
        Expanded(child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(product.category.toUpperCase(),
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: teal,
                  fontSize: 10, letterSpacing: 0.5,
                  fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(product.name, maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: navy,
                  fontWeight: FontWeight.w700,
                  fontSize: 14)),
              Text(product.sku, maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF6B8794), fontSize: 11)),
              const Spacer(),
              Row(children: [
                Expanded(child: Text('\$${product.price.toStringAsFixed(2)}',
                  style: const TextStyle(color: navy, fontSize: 17,
                    fontWeight: FontWeight.w800))),
                Text('${product.stock} uds.',
                  style: const TextStyle(
                    color: Color(0xFF6B8794), fontSize: 11)),
              ]),
              Row(children: [
                IconButton(
                  tooltip: 'Quitar unidad',
                  onPressed: state.role == 'admin' || state.role == 'repartidor' || qty == 0
                    ? null : () => state.removeFromCart(product.id),
                  icon: const Icon(Icons.remove_circle_outline)),
                Text('$qty',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
                IconButton(
                  tooltip: 'Agregar unidad',
                  onPressed: state.role == 'admin' || state.role == 'repartidor' ||
                      product.stock <= qty || state.offlineCache
                    ? null : () => state.addToCart(product),
                  icon: const Icon(Icons.add_circle_outline, color: teal)),
                const Spacer(),
                if (qty > 0)
                  const Icon(Icons.shopping_cart_outlined, color: teal),
              ]),
            ],
          ),
        )),
      ]),
    );
  }
}
