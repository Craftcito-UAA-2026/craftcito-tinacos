import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../design/craft_logo.dart';
import '../design/design_system.dart';
import '../design/reveal_on_scroll.dart';
import '../design/theme_mode_button.dart';
import '../state/app_state.dart';
import 'login_dialog.dart';
import 'shopping_sheets.dart';
import 'storefront.dart';

/// Portada pública estilo app de reparto: se puede comprar sin cuenta.
class PublicLanding extends StatelessWidget {
  const PublicLanding({super.key, required this.onShop});
  final VoidCallback onShop;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final width = MediaQuery.sizeOf(context).width;
    final edge = storeEdge(width);
    final narrow = width < 700;
    final wide = width >= 960;

    Future<void> search(String term) async {
      onShop();
      await app.searchProducts(term);
    }

    Future<void> category(String? name) async {
      onShop();
      await app.selectCategory(name);
    }

    return Scaffold(
      backgroundColor: context.craftBackground,
      body: CustomScrollView(slivers: [
        SliverAppBar(
          pinned: true,
          toolbarHeight: 68,
          backgroundColor: context.craftSurface.withValues(alpha: 0.97),
          foregroundColor: context.craftText,
          titleSpacing: edge,
          title: CraftBrand(compact: narrow),
          actions: [
            if (wide) ...[
              TextButton(onPressed: onShop, child: Text('Tienda', style: _nav(context))),
              TextButton(onPressed: () => Navigator.of(context).pushNamed('/repartidores'),
                child: Text('Repartidores', style: _nav(context))),
            ],
            const ThemeModeButton(),
            IconButton(
              tooltip: 'Carrito (${app.cartCount})',
              onPressed: () => showCartDetails(context, onShop),
              icon: Badge(isLabelVisible: app.cartCount > 0, label: Text('${app.cartCount}'),
                backgroundColor: CraftPalette.coral,
                child: const Icon(Icons.shopping_bag_outlined)),
            ),
            Padding(
              padding: EdgeInsets.only(right: edge - 8, left: 4),
              child: FilledButton(
                onPressed: () => showLoginDialog(context),
                style: FilledButton.styleFrom(backgroundColor: CraftPalette.copper,
                  minimumSize: Size(wide ? 120 : 80, 42),
                  shape: const StadiumBorder()),
                child: Text(wide ? 'Entrar / Registrarme' : 'Entrar'),
              ),
            ),
          ],
        ),
        SliverToBoxAdapter(child: StoreHero(onSearch: search)),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(edge, 30, edge, 0),
          sliver: SliverList.list(children: [
            PromoCarousel(onCategory: category),
            const SizedBox(height: 34),
            SectionTitle('Explora por categoría', subtitle: 'Todo lo que tu instalación necesita',
              action: 'Ver tienda', onAction: onShop),
            const SizedBox(height: 14),
            CategoryRail(onCategory: category),
            const SizedBox(height: 30),
            SectionTitle('Populares en tu zona', subtitle: 'Con existencias en la sucursal más cercana',
              action: 'Ver todo', onAction: () => category(null)),
            const SizedBox(height: 14),
            const PopularRail(),
            const SizedBox(height: 34),
            const SectionTitle('Así de fácil', subtitle: 'Tu pedido en tres pasos'),
            const SizedBox(height: 14),
            const HowItWorks(),
            const SizedBox(height: 40),
          ]),
        ),
        SliverToBoxAdapter(child: _StaffBanner(edge: edge)),
        SliverToBoxAdapter(child: _Footer(edge: edge)),
      ]),
    );
  }

  TextStyle _nav(BuildContext context) =>
      CraftType.body(size: 14, weight: FontWeight.w700, color: context.craftText);
}

class _StaffBanner extends StatelessWidget {
  const _StaffBanner({required this.edge});
  final double edge;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(horizontal: edge),
    child: RevealOnScroll(child: Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: const LinearGradient(colors: [CraftPalette.petroleum, Color(0xFF134B57)]),
      ),
      child: Wrap(spacing: 24, runSpacing: 18, alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 58, height: 58,
              decoration: BoxDecoration(color: CraftPalette.sun, borderRadius: BorderRadius.circular(18)),
              child: const Icon(Icons.delivery_dining_rounded, color: CraftPalette.petroleum, size: 34),
            ),
            const SizedBox(width: 16),
            Flexible(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text('¿Repartes con Craftcito?', style: CraftType.body(size: 21, weight: FontWeight.w800, color: Colors.white)),
              const SizedBox(height: 4),
              Text('Entra a tu panel para ver y completar tus entregas.',
                style: CraftType.body(size: 14, color: const Color(0xFFB9DCD6))),
            ])),
          ]),
          Wrap(spacing: 10, runSpacing: 10, children: [
            FilledButton.icon(
              onPressed: () => Navigator.of(context).pushNamed('/repartidores'),
              style: FilledButton.styleFrom(backgroundColor: CraftPalette.sun, foregroundColor: CraftPalette.petroleum,
                shape: const StadiumBorder(), minimumSize: const Size(170, 48)),
              icon: const Icon(Icons.arrow_forward_rounded),
              label: const Text('Soy repartidor'),
            ),
            OutlinedButton(
              onPressed: () => Navigator.of(context).pushNamed('/administracion'),
              style: OutlinedButton.styleFrom(foregroundColor: Colors.white,
                side: const BorderSide(color: Color(0x66FFFFFF)), shape: const StadiumBorder(),
                minimumSize: const Size(150, 48)),
              child: const Text('Administración'),
            ),
          ]),
        ]),
    )),
  );
}

class _Footer extends StatelessWidget {
  const _Footer({required this.edge});
  final double edge;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(edge, 34, edge, 30),
    child: Wrap(spacing: 20, runSpacing: 14, alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center, children: [
        const CraftBrand(compact: true),
        Text('Proyecto integrador UAA 2026 · Pagos, repartidores y rutas son simulados.',
          style: CraftType.body(size: 12, color: context.craftQuiet)),
      ]),
  );
}
