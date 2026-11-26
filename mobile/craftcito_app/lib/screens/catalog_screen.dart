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
      if (state.cart.isNotEmpty) SafeArea(top: false, child: Card(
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

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final qty = state.cart[product.id] ?? 0;
    return Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(product.category.toUpperCase(), style: Theme.of(context).textTheme.labelSmall),
        const SizedBox(height: 6),
        Text(product.name, style: Theme.of(context).textTheme.titleMedium),
        Text(product.sku, style: Theme.of(context).textTheme.bodySmall),
        const Spacer(),
        Row(children: [
          Expanded(child: Text('\$${product.price.toStringAsFixed(2)} MXN',
            style: Theme.of(context).textTheme.titleSmall)),
          Text('Stock: ${product.stock}'),
        ]),
        Row(children: [
          IconButton(onPressed: qty == 0 ? null : () => state.removeFromCart(product.id),
            icon: const Icon(Icons.remove_circle_outline)),
          Text('$qty'),
          IconButton(onPressed: (product.stock <= qty || state.offlineCache)
            ? null : () => state.addToCart(product), icon: const Icon(Icons.add_circle_outline)),
          const Spacer(),
          Text(state.offlineCache ? 'Sin conexión' : 'Disponible'),
        ]),
      ],
    )));
  }
}
