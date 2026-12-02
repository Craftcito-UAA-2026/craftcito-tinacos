import 'package:flutter/material.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:provider/provider.dart';

import '../design/design_system.dart';
import '../design/money.dart';
import '../design/price_tag.dart';
import '../design/reduced_motion.dart';
import '../design/reveal_on_scroll.dart';
import '../models/product.dart';
import '../state/app_state.dart';
import 'catalog_filters.dart';
import 'product_identity.dart';
import 'shopping_sheets.dart';

class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key, required this.onOrdered});
  final VoidCallback onOrdered;

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  final ScrollController _scroll = ScrollController();
  final GlobalKey _resultsKey = GlobalKey();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _showResults() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _resultsKey.currentContext;
      if (!mounted || target == null) return;
      Scrollable.ensureVisible(target,
        duration: reduceCraftMotion(context) ? Duration.zero : const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic);
    });
  }

  Future<void> _page(AppState app, int next) async {
    await app.goToPage(next);
    if (mounted) _showResults();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final c = context.craft;
    final width = MediaQuery.sizeOf(context).width;
    final columns = width >= 1200 ? 4 : width >= 850 ? 3
        : width >= 350 ? 2 : 1;
    final edge = width > 1530
        ? (width - 1460) / 2 : width < 700 ? 16.0 : 30.0;
    final staff = app.role == 'admin' || app.role == 'repartidor';
    final showFeatured = width >= 2000 &&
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
                SliverToBoxAdapter(
                  child: LinearProgressIndicator(
                    color: c.action)),
              if (app.error != null)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(edge, 10, edge, 0),
                    child: Text(app.error!, style: TextStyle(
                      color: c.actionText)),
                  ),
                ),
              SliverToBoxAdapter(
                child: Padding(
                  key: _resultsKey,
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
                              color: c.text,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            app.searchQuery.isNotEmpty
                                ? 'Resultados para: ${app.searchQuery}'
                                : 'Encuentra lo que necesitas para tu proyecto',
                            style: TextStyle(
                              color: c.quiet, fontSize: 12),
                          ),
                        ],
                      )),
                      IconButton(
                        tooltip: 'Actualizar productos',
                        onPressed: app.loading ? null : app.loadCatalog,
                        icon: Icon(Icons.refresh_rounded),
                        style: IconButton.styleFrom(
                          backgroundColor: c.soft,
                          foregroundColor: c.actionText)),
                    ],
                  ),
                ),
              ),
              if (app.products.isEmpty)
                SliverToBoxAdapter(child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 70),
                  child: Center(child: Column(
                    mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.search_off_outlined,
                        size: 48, color: c.quiet),
                      const SizedBox(height: 12),
                      Text(app.loading ? 'Cargando productos...'
                          : app.error != null ? 'No se pudo cargar el catálogo.'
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
                      return _ProductCard(key: ValueKey('card_${app.zone}_${product.id}'), product: product);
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
                        icon: Icon(Icons.chevron_left),
                        label: Text('Anterior'),
                      ),
                      Text('Página ${app.currentPage} de ${app.totalPages}',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: c.actionText)),
                      FilledButton.icon(
                        onPressed: app.loading ||
                                app.currentPage >= app.totalPages
                            ? null : () => _page(app, app.currentPage + 1),
                        icon: Icon(Icons.chevron_right),
                        label: Text('Siguiente'),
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
                width < 700 ? formatMxn(app.cartTotal)
                  : '${app.cartCount} artículos · ${formatMxn(app.cartTotal)}',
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
    final c = context.craft;
    final canAdd = product.stock > (app.cart[product.id] ?? 0) &&
        (app.cart[product.id] ?? 0) < 20 && !app.offlineCache &&
        app.role != 'admin' && app.role != 'repartidor';
    return Material(
      color: c.soft,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Stack(children: [
          Positioned.fill(right: 0, left: 240,
            child: ProductIdentity(product: product)),
          Positioned.fill(child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  c.soft,
                  c.soft.withValues(alpha: .92),
                  c.soft.withValues(alpha: .02),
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
                  style: TextStyle(color: c.actionText,
                    fontSize: 10, fontWeight: FontWeight.w900,
                    letterSpacing: 1.2)),
                const SizedBox(height: 15),
                Text(product.name,
                  maxLines: 3, overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Barlow Condensed', fontSize: 32,
                    height: 1.04, color: c.text,
                    fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Text('SKU · ${product.sku}',
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: c.quiet, fontSize: 11)),
                const Spacer(),
                PriceTag(price: product.price, finalPrice: product.finalPrice,
                  discountPct: product.discountPct, size: 34),
                const SizedBox(height: 9),
                if (app.role != 'admin' && app.role != 'repartidor')
                  FilledButton.icon(
                    onPressed: canAdd ? () => app.addToCart(product) : null,
                    icon: Icon(Icons.add, size: 18),
                    label: Text('Añadir al carrito'),
                  ),
              ],
            ),
          ),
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
  Widget build(BuildContext context) {
    final c = context.craft;
    return Material(
    color: c.surface,
    borderRadius: BorderRadius.circular(19),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onOpen,
      child: Row(children: [
        SizedBox(width: 146,
          height: double.infinity,
          child: ProductIdentity(product: product)),
        Expanded(child: Padding(
          padding: const EdgeInsets.fromLTRB(13, 13, 12, 11),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(product.category.toUpperCase(),
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: c.actionText,
                  fontSize: 9, fontWeight: FontWeight.w900)),
              const SizedBox(height: 4),
              Text(product.name,
                maxLines: 2, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontFamily: 'Barlow Condensed',
                  fontSize: 21, height: 1, color: c.text,
                  fontWeight: FontWeight.w800)),
              const Spacer(),
              PriceTag(price: product.price, finalPrice: product.finalPrice,
                discountPct: product.discountPct, size: 16, showSavings: false),
              const SizedBox(height: 5),
              Row(children: [
                Text('Ver producto', style: TextStyle(
                  color: c.actionText, fontSize: 11,
                  fontWeight: FontWeight.w700)),
                SizedBox(width: 4),
                Icon(Icons.arrow_forward, color: c.actionText,
                  size: 13),
              ]),
            ],
          ),
        )),
      ]),
    ),
  );
  }
}

class _ProductCard extends StatefulWidget {
  const _ProductCard({super.key, required this.product});
  final Product product;

  @override
  State<_ProductCard> createState() => _ProductCardState();
}

class _ProductCardState extends State<_ProductCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final c = context.craft;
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
          color: c.surface,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: _hovered ? c.action :
                c.line),
          boxShadow: _hovered ? [
            BoxShadow(
              color: c.actionText.withValues(alpha: .12),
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
            SizedBox(height: MediaQuery.sizeOf(context).width < 600 ? 125 : 190,
              child: Stack(fit: StackFit.expand, children: [
                InkWell(
                  onTap: () => showProductDetails(context, p),
                  child: ProductIdentity(product: p)),
                if (p.hasDiscount)
                  Positioned(top: 13, left: 13,
                    child: DiscountBadge(pct: p.discountPct, compact: true)),
                Positioned(top: 13, right: 13,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9, vertical: 6),
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(10)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(p.stock == 0 ? Icons.block_rounded
                          : p.stock <= 5 ? Icons.warning_amber_rounded : Icons.check_circle_rounded,
                        size: 12,
                        color: p.stock == 0 ? c.stockOut : p.stock <= 5 ? c.stockLow : c.stockOk),
                      const SizedBox(width: 5),
                      Text(p.stock == 0 ? 'Agotado' : p.stock <= 5 ? 'Pocas piezas' : 'En existencia',
                        style: TextStyle(
                          color: c.text,
                          fontWeight: FontWeight.w800,
                          fontSize: 10)),
                    ]),
                  )),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(11, 12, 11, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.category.toUpperCase(),
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: c.actionText,
                      fontSize: 10, letterSpacing: 0.8,
                      fontWeight: FontWeight.w900)),
                  const SizedBox(height: 7),
                  InkWell(
                    onTap: () => showProductDetails(context, p),
                    child: Text(p.name,
                      maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: c.text,
                        fontFamily: 'Barlow Condensed',
                        fontSize: 19, height: 1.04,
                        fontWeight: FontWeight.w800)),
                  ),
                  const SizedBox(height: 7),
                  Text('SKU · ${p.sku}',
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: c.quiet, fontSize: 10)),
                  const SizedBox(height: 14),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Precio completo aun en tarjetas angostas (se reduce, nunca se corta).
                      SizedBox(width: double.infinity, child: FittedBox(
                        alignment: Alignment.centerLeft, fit: BoxFit.scaleDown,
                        child: PriceTag(price: p.price, finalPrice: p.finalPrice,
                          discountPct: p.discountPct, size: 21, showSavings: false, showBadge: false))),
                      const SizedBox(height: 4),
                      Text('${p.stock} uds.',
                        style: TextStyle(
                          fontSize: 10, color: c.quiet)),
                    ],
                  ),
                  const SizedBox(height: 13),
                  if (staff)
                    Text('Consulta de catálogo',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: c.quiet, fontSize: 12))
                  else if (qty == 0)
                    SizedBox(width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: enabled
                            ? () => app.addToCart(p) : null,
                        icon: Icon(Icons.add, size: 18),
                        label: Text(MediaQuery.sizeOf(context).width < 600
                          ? 'Añadir' : 'Añadir al carrito'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(40, 43)),
                      ))
                  else
                    Row(children: [
                      IconButton.filledTonal(
                        tooltip: 'Quitar una unidad',
                        onPressed: () => app.removeFromCart(p.id),
                        icon: Icon(Icons.remove, size: 18)),
                      Expanded(child: Center(
                        child: Text('$qty en carrito',
                          style: TextStyle(fontSize: 11,
                            fontWeight: FontWeight.w800)))),
                      IconButton.filled(
                        tooltip: 'Añadir una unidad',
                        onPressed: enabled ? () => app.addToCart(p) : null,
                        icon: Icon(Icons.add, size: 18)),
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

