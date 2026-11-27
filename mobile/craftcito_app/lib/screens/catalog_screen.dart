import 'package:flutter/material.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:provider/provider.dart';

import '../design/design_system.dart';
import '../design/reduced_motion.dart';
import '../design/reveal_on_scroll.dart';
import '../models/product.dart';
import '../state/app_state.dart';
import 'catalog_filters.dart';
import 'product_artwork.dart';
import 'shopping_sheets.dart';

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

  void _showResults() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final max = _scroll.position.maxScrollExtent;
      if (reduceCraftMotion(context)) {
        _scroll.jumpTo(max < 245 ? max : 245);
      } else {
        _scroll.animateTo(max < 245 ? max : 245,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic);
      }
    });
  }

  Future<void> _page(AppState app, int next) async {
    await app.goToPage(next);
    if (mounted) _showResults();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final width = MediaQuery.sizeOf(context).width;
    final columns = width >= 1370 ? 4 : width >= 920 ? 3
        : width >= 600 ? 2 : 1;
    final edge = width > 1530
        ? (width - 1460) / 2 : width < 700 ? 16.0 : 30.0;
    final staff = app.role == 'admin' || app.role == 'repartidor';
    final showFeatured = width >= 1100 &&
        app.currentPage == 1 &&
        app.selectedCategory == null &&
        app.searchQuery.isEmpty &&
        app.products.length >= 3 &&
        !app.offlineCache;
    final offset = showFeatured ? 3 : 0;

    return Column(
      children: [
        Expanded(
          child: CustomScrollView(
            key: const Key('craftcito_catalog_scroll'),
            controller: _scroll,
            slivers: [
              SliverToBoxAdapter(
                child: CatalogFilters(onResultsChanged: _showResults)),
              if (app.loading)
                const SliverToBoxAdapter(
                  child: LinearProgressIndicator(
                    color: CraftPalette.copper)),
              if (app.error != null)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(edge, 10, edge, 0),
                    child: Text(app.error!, style: const TextStyle(
                      color: CraftPalette.copperDark)),
                  ),
                ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(edge, 20, edge, 14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            app.selectedCategory ?? 'Nuestros productos',
                            style: TextStyle(
                              fontFamily: 'Barlow Condensed',
                              fontSize: width < 700 ? 29 : 36,
                              height: .97,
                              color: CraftPalette.ink,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            app.searchQuery.isNotEmpty
                                ? 'Resultados para: ${app.searchQuery}'
                                : 'Encuentra lo que necesitas para tu proyecto',
                            style: const TextStyle(
                              color: CraftPalette.quiet, fontSize: 12),
                          ),
                        ],
                      )),
                      IconButton(
                        tooltip: 'Actualizar productos',
                        onPressed: app.loading ? null : app.loadCatalog,
                        icon: const Icon(Icons.refresh_rounded),
                        style: IconButton.styleFrom(
                          backgroundColor: CraftPalette.parchment,
                          foregroundColor: CraftPalette.petroleum)),
                    ],
                  ),
                ),
              ),
              if (app.products.isEmpty)
                SliverToBoxAdapter(child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 70),
                  child: Center(child: Column(
                    mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.search_off_outlined,
                        size: 48, color: CraftPalette.quiet),
                      const SizedBox(height: 12),
                      Text(app.loading ? 'Cargando productos...'
                          : 'No hay productos para esta búsqueda.'),
                    ],
                  )),
                ))
              else ...[
                if (showFeatured)
                  SliverToBoxAdapter(child: Padding(
                    padding: EdgeInsets.fromLTRB(edge, 0, edge, 18),
                    child: SizedBox(height: 340, child: Row(
                      children: [
                        Expanded(flex: 7,
                          child: RevealOnScroll(child: _FeaturedProduct(
                            product: app.products[0],
                            onOpen: () => showProductDetails(
                              context, app.products[0]),
                          ))),
                        const SizedBox(width: 16),
                        Expanded(flex: 4, child: Column(children: [
                          Expanded(child: RevealOnScroll(
                            child: _MiniProduct(
                              product: app.products[1],
                              onOpen: () => showProductDetails(
                                context, app.products[1]),
                            ),
                          )),
                          const SizedBox(height: 14),
                          Expanded(child: RevealOnScroll(
                            child: _MiniProduct(
                              product: app.products[2],
                              onOpen: () => showProductDetails(
                                context, app.products[2]),
                            ),
                          )),
                        ])),
                      ],
                    )),
                  )),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(edge, 0, edge, 28),
                  sliver: SliverMasonryGrid.count(
                    crossAxisCount: columns,
                    crossAxisSpacing: 16,
                    mainAxisSpacing: 16,
                    childCount: app.products.length - offset,
                    itemBuilder: (context, index) {
                      final product = app.products[index + offset];
                      return RevealOnScroll(
                        key: ValueKey('card_${app.zone}_${product.id}'),
                        child: _ProductCard(
                          product: product,
                          tall: index % 5 == 0,
                        ),
                      );
                    },
                  ),
                ),
              ],
              if (app.totalPages > 1)
                SliverToBoxAdapter(child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 6, 18, 30),
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 16, runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        onPressed: app.loading || app.currentPage <= 1
                            ? null : () => _page(app, app.currentPage - 1),
                        icon: const Icon(Icons.chevron_left),
                        label: const Text('Anterior'),
                      ),
                      Text('Página ${app.currentPage} de ${app.totalPages}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: CraftPalette.petroleum)),
                      FilledButton.icon(
                        onPressed: app.loading ||
                                app.currentPage >= app.totalPages
                            ? null : () => _page(app, app.currentPage + 1),
                        icon: const Icon(Icons.chevron_right),
                        label: const Text('Siguiente'),
                      ),
                    ],
                  ),
                )),
              const SliverToBoxAdapter(child: SizedBox(height: 38)),
            ],
          ),
        ),
        if (!staff && app.cart.isNotEmpty)
          SafeArea(top: false, child: Container(
            color: CraftPalette.petroleum,
            padding: EdgeInsets.symmetric(
              horizontal: width < 700 ? 16 : edge,
              vertical: 11),
            child: Row(children: [
              Container(
                width: 38, height: 38, alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: CraftPalette.lime, shape: BoxShape.circle),
                child: Text('${app.cartCount}', style: const TextStyle(
                  color: CraftPalette.ink, fontWeight: FontWeight.w900)),
              ),
              const SizedBox(width: 13),
              Expanded(child: Text(
                '${app.cartCount} artículos · MXN ${app.cartTotal.toStringAsFixed(2)}',
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: CraftPalette.bone,
                  fontWeight: FontWeight.w800))),
              FilledButton.icon(
                onPressed: app.loading ? null :
                    () => showCartDetails(context, widget.onOrdered),
                icon: const Icon(Icons.shopping_bag_outlined),
                label: const Text('Ver carrito'),
                style: FilledButton.styleFrom(
                  backgroundColor: CraftPalette.lime,
                  foregroundColor: CraftPalette.ink,
                  minimumSize: const Size(116, 47)),
              ),
            ]),
          )),
      ],
    );
  }
}

class _FeaturedProduct extends StatelessWidget {
  const _FeaturedProduct({
    required this.product,
    required this.onOpen,
  });
  final Product product;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final canAdd = product.stock > (app.cart[product.id] ?? 0) &&
        (app.cart[product.id] ?? 0) < 20 && !app.offlineCache &&
        app.role != 'admin' && app.role != 'repartidor';
    return Material(
      color: CraftPalette.parchment,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Stack(children: [
          Positioned.fill(right: 0, left: 240,
            child: ProductArtwork(category: product.category)),
          Positioned.fill(child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  CraftPalette.parchment,
                  CraftPalette.parchment.withValues(alpha: .92),
                  CraftPalette.parchment.withValues(alpha: .02),
                ],
                stops: const [0, .52, 1],
              ),
            ),
          )),
          Positioned(left: 25, top: 23, bottom: 20, width: 320,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(product.category.toUpperCase(),
                  style: const TextStyle(color: CraftPalette.copperDark,
                    fontSize: 10, fontWeight: FontWeight.w900,
                    letterSpacing: 1.2)),
                const SizedBox(height: 15),
                Text(product.name,
                  maxLines: 3, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Barlow Condensed', fontSize: 32,
                    height: 1.04, color: CraftPalette.ink,
                    fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Text('SKU · ${product.sku}',
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: CraftPalette.quiet, fontSize: 11)),
                const Spacer(),
                Text('MXN ${product.price.toStringAsFixed(2)}',
                  style: const TextStyle(fontFamily: 'Barlow Condensed',
                    fontSize: 34, color: CraftPalette.petroleum,
                    fontWeight: FontWeight.w800)),
                const SizedBox(height: 9),
                if (app.role != 'admin' && app.role != 'repartidor')
                  FilledButton.icon(
                    onPressed: canAdd ? () => app.addToCart(product) : null,
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Añadir al carrito'),
                  ),
              ],
            ),
          ),
          const Positioned(right: 15, top: 14, child: _ReferenceTag()),
        ]),
      ),
    );
  }
}

class _MiniProduct extends StatelessWidget {
  const _MiniProduct({
    required this.product, required this.onOpen,
  });
  final Product product;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => Material(
    color: CraftPalette.cream,
    borderRadius: BorderRadius.circular(19),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onOpen,
      child: Row(children: [
        SizedBox(width: 146,
          height: double.infinity,
          child: ProductArtwork(category: product.category)),
        Expanded(child: Padding(
          padding: const EdgeInsets.fromLTRB(13, 13, 12, 11),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(product.category.toUpperCase(),
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: CraftPalette.copperDark,
                  fontSize: 9, fontWeight: FontWeight.w900)),
              const SizedBox(height: 4),
              Text(product.name,
                maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontFamily: 'Barlow Condensed',
                  fontSize: 21, height: 1, color: CraftPalette.ink,
                  fontWeight: FontWeight.w800)),
              const Spacer(),
              Text('MXN ${product.price.toStringAsFixed(2)}',
                style: const TextStyle(color: CraftPalette.petroleum,
                  fontWeight: FontWeight.w900, fontSize: 14)),
              const SizedBox(height: 5),
              const Row(children: [
                Text('Ver producto', style: TextStyle(
                  color: CraftPalette.copperDark, fontSize: 11,
                  fontWeight: FontWeight.w700)),
                SizedBox(width: 4),
                Icon(Icons.arrow_forward, color: CraftPalette.copperDark,
                  size: 13),
              ]),
            ],
          ),
        )),
      ]),
    ),
  );
}

class _ProductCard extends StatefulWidget {
  const _ProductCard({
    super.key, required this.product, this.tall = false,
  });
  final Product product;
  final bool tall;

  @override
  State<_ProductCard> createState() => _ProductCardState();
}

class _ProductCardState extends State<_ProductCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final p = widget.product;
    final qty = app.cart[p.id] ?? 0;
    final staff = app.role == 'admin' || app.role == 'repartidor';
    final enabled = !staff && !app.offlineCache && p.stock > qty && qty < 20;
    final reduce = reduceCraftMotion(context);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: reduce ? Duration.zero :
            const Duration(milliseconds: 190),
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(
          0, !reduce && _hovered ? -4 : 0, 0),
        decoration: BoxDecoration(
          color: CraftPalette.cream,
          borderRadius: BorderRadius.circular(21),
          border: Border.all(
            color: _hovered ? CraftPalette.copper :
                CraftPalette.line),
          boxShadow: _hovered ? [
            BoxShadow(
              color: CraftPalette.petroleum.withValues(alpha: .12),
              blurRadius: 18,
              offset: const Offset(0, 7),
            ),
          ] : const [],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(height: widget.tall ? 190 : 143,
              child: Stack(fit: StackFit.expand, children: [
                InkWell(
                  onTap: () => showProductDetails(context, p),
                  child: ProductArtwork(category: p.category)),
                Positioned(top: 13, right: 13,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9, vertical: 6),
                    decoration: BoxDecoration(
                      color: CraftPalette.cream,
                      borderRadius: BorderRadius.circular(10)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.circle, size: 8,
                        color: p.stock > 0
                            ? CraftPalette.petroleum
                            : CraftPalette.copperDark),
                      const SizedBox(width: 5),
                      Text(p.stock > 0 ? 'En existencia' : 'Agotado',
                        style: const TextStyle(
                          color: CraftPalette.ink,
                          fontWeight: FontWeight.w800,
                          fontSize: 10)),
                    ]),
                  )),
                const Positioned(left: 10, bottom: 9,
                  child: _ReferenceTag()),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 13, 16, 15),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.category.toUpperCase(),
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: CraftPalette.copperDark,
                      fontSize: 10, letterSpacing: 0.8,
                      fontWeight: FontWeight.w900)),
                  const SizedBox(height: 7),
                  InkWell(
                    onTap: () => showProductDetails(context, p),
                    child: Text(p.name,
                      maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: CraftPalette.ink,
                        fontFamily: 'Barlow Condensed',
                        fontSize: 22, height: 1.04,
                        fontWeight: FontWeight.w800)),
                  ),
                  const SizedBox(height: 7),
                  Text('SKU · ${p.sku}',
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: CraftPalette.quiet, fontSize: 10)),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(child: Text(
                        'MXN ${p.price.toStringAsFixed(2)}',
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Barlow Condensed',
                          fontWeight: FontWeight.w800,
                          fontSize: 26, color: CraftPalette.petroleum)),
                      Text('${p.stock} uds.',
                        style: const TextStyle(
                          fontSize: 10, color: CraftPalette.quiet)),
                    ],
                  ),
                  const SizedBox(height: 13),
                  if (staff)
                    const Text('Consulta de catálogo',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: CraftPalette.quiet, fontSize: 12))
                  else if (qty == 0)
                    SizedBox(width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: enabled
                            ? () => app.addToCart(p) : null,
                        icon: const Icon(
                          Icons.add_shopping_cart_outlined, size: 18),
                        label: const Text('Añadir al carrito'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(40, 43)),
                      ))
                  else
                    Row(children: [
                      IconButton.filledTonal(
                        tooltip: 'Quitar una unidad',
                        onPressed: () => app.removeFromCart(p.id),
                        icon: const Icon(Icons.remove, size: 18)),
                      Expanded(child: Center(
                        child: Text('${qty} en carrito',
                          style: const TextStyle(fontSize: 11,
                            fontWeight: FontWeight.w800)))),
                      IconButton.filled(
                        tooltip: 'Añadir una unidad',
                        onPressed: enabled ? () => app.addToCart(p) : null,
                        icon: const Icon(Icons.add, size: 18)),
                    ]),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReferenceTag extends StatelessWidget {
  const _ReferenceTag();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
    decoration: BoxDecoration(
      color: CraftPalette.bone.withValues(alpha: .9),
      borderRadius: BorderRadius.circular(5)),
    child: const Text('ILUSTRACIÓN REFERENCIAL',
      style: TextStyle(
        fontSize: 8, fontWeight: FontWeight.w800,
        color: CraftPalette.quiet, letterSpacing: .25)),
  );
}
