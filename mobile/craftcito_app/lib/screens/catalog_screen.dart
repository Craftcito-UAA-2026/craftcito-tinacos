import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/product.dart';
import '../state/app_state.dart';
import 'login_dialog.dart';
import 'catalog_filters.dart';

class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key, required this.onOrdered});
  final VoidCallback onOrdered;

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _goToPage(AppState state, int page) async {
    await state.goToPage(page);
    if (!mounted || !_scroll.hasClients) return;
    await _scroll.animateTo(
      220,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _checkout(BuildContext context) async {
    final state = context.read<AppState>();
    if (state.token == null) {
      await showLoginDialog(context);
      if (!context.mounted || context.read<AppState>().token == null) return;
    }
    try {
      await context.read<AppState>().checkout();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Pedido confirmado · Pago simulado.'),
      ));
      widget.onOrdered();
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final width = MediaQuery.sizeOf(context).width;
    final columns = width >= 1400 ? 4 : width >= 980 ? 3
        : width >= 600 ? 2 : 1;
    final horizontal = width > 1500 ? (width - 1440) / 2
        : width < 700 ? 16.0 : 30.0;
    final staff = state.role == 'admin' || state.role == 'repartidor';
    return Column(children: [
      Expanded(child: CustomScrollView(
        controller: _scroll,
        slivers: [
          const SliverToBoxAdapter(child: CatalogFilters()),
          if (state.loading)
            const SliverToBoxAdapter(child: LinearProgressIndicator()),
          if (state.error != null)
            SliverToBoxAdapter(child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: horizontal, vertical: 12),
              child: Text(state.error!, style: TextStyle(
                color: Theme.of(context).colorScheme.error)),
            )),
          SliverToBoxAdapter(child: Padding(
            padding: EdgeInsets.fromLTRB(horizontal, 20, horizontal, 16),
            child: Row(children: [
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(state.selectedCategory ?? 'Nuestros productos',
                    style: const TextStyle(
                      color: Color(0xFF172C2C),
                      fontSize: 23, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 4),
                  Text(state.searchQuery.isNotEmpty
                      ? 'Resultados para: '+state.searchQuery
                      : 'Encuentra lo que necesitas para tu proyecto',
                    style: const TextStyle(
                      color: Color(0xFF687575), fontSize: 12)),
                ],
              )),
              IconButton(
                tooltip: 'Actualizar productos',
                onPressed: state.loading ? null : state.loadCatalog,
                icon: const Icon(Icons.refresh)),
            ]),
          )),
          if (state.products.isEmpty)
            SliverToBoxAdapter(child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 60),
              child: Center(child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.search_off_outlined, size: 48,
                    color: Color(0xFF687575)),
                  const SizedBox(height: 12),
                  Text(state.loading ? 'Cargando productos...' :
                      'No hay productos para esta búsqueda.'),
                ],
              )),
            ))
          else
            SliverPadding(
              padding: EdgeInsets.fromLTRB(horizontal, 0, horizontal, 20),
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns, crossAxisSpacing: 16,
                  mainAxisSpacing: 16, mainAxisExtent: 333,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) =>
                    _ProductCard(product: state.products[index]),
                  childCount: state.products.length,
                ),
              ),
            ),
          if (state.totalPages > 1)
            SliverToBoxAdapter(child: Padding(
              padding: const EdgeInsets.fromLTRB(15, 8, 15, 45),
              child: Row(mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: state.loading || state.currentPage <= 1
                        ? null : () => _goToPage(
                            state, state.currentPage - 1),
                    icon: const Icon(Icons.chevron_left),
                    label: const Text('Anterior'),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Text('Página ${state.currentPage} de ${state.totalPages}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700)),
                  ),
                  FilledButton.icon(
                    onPressed: state.loading ||
                        state.currentPage >= state.totalPages
                      ? null : () => _goToPage(state, state.currentPage + 1),
                    icon: const Icon(Icons.chevron_right),
                    label: const Text('Siguiente'),
                  ),
                ],
              ),
            )),
          const SliverToBoxAdapter(child: SizedBox(height: 22)),
        ],
      )),
      if (!staff && state.cart.isNotEmpty)
        SafeArea(top: false, child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          decoration: const BoxDecoration(
            color: Color(0xFF172C2C),
            boxShadow: [BoxShadow(color: Color(0x18000000),
              blurRadius: 12, offset: Offset(0, -4))]),
          child: Row(children: [
            CircleAvatar(
              backgroundColor: const Color(0xFF2E544C),
              child: Text('${state.cartCount}', style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.w900)),
            ),
            const SizedBox(width: 13),
            Expanded(child: Text(
              '${state.cartCount} artículos · MXN ${state.cartTotal.toStringAsFixed(2)}',
              style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.w800))),
            FilledButton.icon(
              onPressed: state.loading ? null : () => _checkout(context),
              icon: const Icon(Icons.shopping_bag_outlined),
              label: const Text('Hacer pedido'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF95F3D3),
                foregroundColor: const Color(0xFF162B28)),
            ),
          ]),
        )),
    ]);
  }
}

class _ProductCard extends StatefulWidget {
  const _ProductCard({required this.product});
  final Product product;

  @override
  State<_ProductCard> createState() => _ProductCardState();
}

class _ProductCardState extends State<_ProductCard> {
  bool hovered = false;

  Product get product => widget.product;

  IconData get categoryIcon {
    final cat = product.category.toLowerCase();
    if (cat.contains('tinaco') || cat.contains('cisterna')) {
      return Icons.water_drop_rounded;
    }
    if (cat.contains('tuber') || cat.contains('conex')) return Icons.plumbing;
    if (cat.contains('bomba')) return Icons.settings_suggest_outlined;
    if (cat.contains('riego')) return Icons.grass;
    if (cat.contains('herramient')) return Icons.handyman_outlined;
    if (cat.contains('filtro')) return Icons.filter_alt_outlined;
    if (cat.contains('valv') || cat.contains('válv')) return Icons.tune_rounded;
    if (cat.contains('calenta')) return Icons.thermostat_outlined;
    return Icons.water_outlined;
  }

  Color get categoryTint {
    final cat = product.category.toLowerCase();
    if (cat.contains('bomba')) return const Color(0xFFEAF2FB);
    if (cat.contains('tuber')) return const Color(0xFFE9F1FD);
    if (cat.contains('riego')) return const Color(0xFFEAF7ED);
    if (cat.contains('herramient')) return const Color(0xFFFFF4E7);
    return const Color(0xFFE8F8F5);
  }

  @override
  Widget build(BuildContext context) {
    const navy = Color(0xFF102F3F);
    const teal = Color(0xFF007F82);
    const muted = Color(0xFF6A7F89);
    final state = context.watch<AppState>();
    final count = state.cart[product.id] ?? 0;
    final staff = state.role == 'admin' || state.role == 'repartidor';
    final available = product.stock > 0 && !state.offlineCache;
    final canAdd = !staff && available &&
        count < product.stock && count < 20;

    return MouseRegion(
      onEnter: (_) => setState(() => hovered = true),
      onExit: (_) => setState(() => hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 170),
        curve: Curves.easeOut,
        transform: Matrix4.translationValues(0, hovered ? -3 : 0, 0),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: hovered
            ? const Color(0xFFA2DAD5)
            : const Color(0xFFE0E9EC)),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF173F4A).withValues(
                alpha: hovered ? 0.12 : 0.035),
              blurRadius: hovered ? 22 : 10,
              offset: Offset(0, hovered ? 9 : 3)),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 126,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [categoryTint, const Color(0xFFF8FCFA)])),
              child: Stack(alignment: Alignment.center, children: [
                Positioned(
                  right: -18, top: -47,
                  child: Icon(categoryIcon, size: 180,
                    color: teal.withValues(alpha: 0.04))),
                Container(
                  padding: const EdgeInsets.all(19),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.70),
                    borderRadius: BorderRadius.circular(25)),
                  child: Icon(categoryIcon, size: 57, color: teal),
                ),
                Positioned(top: 12, right: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      vertical: 6, horizontal: 10),
                    decoration: BoxDecoration(
                      color: product.stock > 0
                        ? Colors.white : const Color(0xFFFFE6E6),
                      borderRadius: BorderRadius.circular(16)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.circle, size: 7,
                        color: product.stock > 0
                          ? const Color(0xFF16A785) : Colors.red),
                      const SizedBox(width: 5),
                      Text(product.stock > 0 ? 'Disponible' : 'Agotado',
                        style: const TextStyle(
                          color: navy, fontSize: 10,
                          fontWeight: FontWeight.w800)),
                    ]),
                  ),
                ),
              ]),
            ),
            Expanded(child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(product.category.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: teal,
                      fontSize: 10, fontWeight: FontWeight.w800,
                      letterSpacing: 0.8)),
                  const SizedBox(height: 5),
                  Text(product.name, maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: navy, fontSize: 15,
                      height: 1.25, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 5),
                  Text('SKU · ${product.sku}', maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: muted, fontSize: 10)),
                  const Spacer(),
                  Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Expanded(child: Text(
                      '\${product.price.toStringAsFixed(2)}',
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: navy, fontSize: 22,
                        fontWeight: FontWeight.w900))),
                    Text('${product.stock} uds.',
                      style: const TextStyle(color: muted, fontSize: 11)),
                  ]),
                  const SizedBox(height: 11),
                  if (staff)
                    const Row(children: [
                      Icon(Icons.visibility_outlined, size: 17, color: muted),
                      SizedBox(width: 7),
                      Text('Consulta de catálogo',
                        style: TextStyle(color: muted, fontSize: 12)),
                    ])
                  else if (count == 0)
                    SizedBox(width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: canAdd
                          ? () => state.addToCart(product) : null,
                        icon: const Icon(Icons.add_shopping_cart_outlined,
                          size: 19),
                        label: const Text('Añadir al carrito'),
                        style: FilledButton.styleFrom(
                          backgroundColor: teal,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13))),
                      ))
                  else
                    Row(children: [
                      IconButton.filledTonal(
                        tooltip: 'Quitar una unidad',
                        onPressed: () => state.removeFromCart(product.id),
                        icon: const Icon(Icons.remove, size: 18)),
                      Expanded(child: Center(child: Text(
                        '$count en carrito',
                        style: const TextStyle(
                          color: navy, fontWeight: FontWeight.w700,
                          fontSize: 12)))),
                      IconButton.filled(
                        tooltip: 'Añadir una unidad',
                        onPressed: canAdd
                          ? () => state.addToCart(product) : null,
                        icon: const Icon(Icons.add, size: 18),
                        style: IconButton.styleFrom(
                          backgroundColor: teal,
                          foregroundColor: Colors.white)),
                    ]),
                ],
              ),
            )),
          ]),
      ),
    );
  }
}
