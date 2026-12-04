import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../design/design_system.dart';
import '../design/price_tag.dart';
import '../design/reduced_motion.dart';
import '../design/reveal_on_scroll.dart';
import '../models/product.dart';
import '../state/app_state.dart';
import 'product_image.dart';
import 'shopping_sheets.dart';

/// Ancho máximo del contenido y margen lateral según la pantalla.
double storeEdge(double width) => width > 1320 ? (width - 1240) / 2 : width < 600 ? 16 : 28;

const _zones = {'norte': 'Norte', 'centro': 'Centro', 'sur': 'Sur'};

/// Selector de zona tipo "Entregar en…".
class ZonePill extends StatelessWidget {
  const ZonePill({super.key, this.onDark = false});
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final fg = onDark ? Colors.white : context.craftText;
    return PopupMenuButton<String>(
      tooltip: 'Cambiar zona de entrega',
      onSelected: app.setZone,
      itemBuilder: (_) => [
        for (final entry in _zones.entries)
          CheckedPopupMenuItem(value: entry.key, checked: entry.key == app.zone,
            child: Text('Zona ${entry.value}')),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: onDark ? Colors.white.withValues(alpha: 0.16) : context.craftSoft,
          borderRadius: BorderRadius.circular(40),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.location_on_rounded, size: 18, color: onDark ? CraftPalette.mint : CraftPalette.copper),
          const SizedBox(width: 6),
          Flexible(child: Text.rich(TextSpan(children: [
            TextSpan(text: 'Entregar en ', style: CraftType.body(size: 13, color: fg.withValues(alpha: 0.75))),
            TextSpan(text: 'Zona ${_zones[app.zone]}', style: CraftType.body(size: 13, weight: FontWeight.w800, color: fg)),
          ]), maxLines: 1, overflow: TextOverflow.ellipsis)),
          Icon(Icons.expand_more_rounded, size: 18, color: fg),
        ]),
      ),
    );
  }
}

/// Portada con saludo, buscador grande y tiempo estimado.
class StoreHero extends StatefulWidget {
  const StoreHero({super.key, required this.onSearch, this.greeting});
  final ValueChanged<String> onSearch;
  final String? greeting;

  @override
  State<StoreHero> createState() => _StoreHeroState();
}

class _StoreHeroState extends State<StoreHero> {
  final _query = TextEditingController();

  @override
  void dispose() { _query.dispose(); super.dispose(); }

  void _submit() => widget.onSearch(_query.text.trim());

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final narrow = width < 760;
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: [CraftPalette.petroleum, Color(0xFF0B4A52), CraftPalette.copperDark],
        ),
      ),
      child: Stack(children: [
        // Burbujas decorativas animadas.
        const Positioned.fill(child: _Bubbles()),
        Padding(
          padding: EdgeInsets.fromLTRB(storeEdge(width), narrow ? 26 : 54, storeEdge(width), narrow ? 30 : 60),
          child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Expanded(flex: 6, child: RevealOnScroll(distance: 24, child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: [
                const ZonePill(onDark: true),
                SizedBox(height: narrow ? 18 : 26),
                Text(widget.greeting ?? 'Todo para el agua,\na la puerta de tu casa',
                  style: CraftType.body(size: narrow ? 32 : 52, weight: FontWeight.w800,
                    color: Colors.white, height: 1.05).copyWith(letterSpacing: -1.4)),
                const SizedBox(height: 12),
                Text('Tinacos, tuberías, bombas y accesorios de tu sucursal más cercana.',
                  style: CraftType.body(size: narrow ? 14 : 17, color: const Color(0xFFC8E8E3))),
                SizedBox(height: narrow ? 20 : 28),
                _SearchBox(controller: _query, onSubmit: _submit),
                const SizedBox(height: 16),
                Wrap(spacing: 10, runSpacing: 8, children: const [
                  _HeroChip(Icons.bolt_rounded, 'Entrega estimada 45–90 min'),
                  _HeroChip(Icons.verified_rounded, 'Existencias en tiempo real'),
                  _HeroChip(Icons.lock_rounded, 'Pago simulado y seguro'),
                ]),
              ]))),
            if (!narrow) ...[
              const SizedBox(width: 40),
              const Expanded(flex: 4, child: _HeroArt()),
            ],
          ]),
        ),
      ]),
    );
  }
}

class _SearchBox extends StatelessWidget {
  const _SearchBox({required this.controller, required this.onSubmit});
  final TextEditingController controller;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(maxWidth: 620),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 30, offset: const Offset(0, 12))],
    ),
    padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
    child: Row(children: [
      const Icon(Icons.search_rounded, color: CraftPalette.copper, size: 26),
      const SizedBox(width: 10),
      Expanded(child: TextField(
        controller: controller,
        onSubmitted: (_) => onSubmit(),
        textInputAction: TextInputAction.search,
        style: CraftType.body(size: 16, color: CraftPalette.ink),
        decoration: InputDecoration(
          hintText: '¿Qué necesitas hoy? Tinaco, bomba, tubo…',
          hintStyle: CraftType.body(size: 15, color: CraftPalette.quiet),
          filled: false, border: InputBorder.none, enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none, isDense: true,
        ),
      )),
      FilledButton(
        onPressed: onSubmit,
        style: FilledButton.styleFrom(backgroundColor: CraftPalette.copper,
          minimumSize: const Size(96, 50),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
        child: const Text('Buscar'),
      ),
    ]),
  );
}

class _HeroChip extends StatelessWidget {
  const _HeroChip(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
    Icon(icon, size: 16, color: CraftPalette.mint),
    const SizedBox(width: 5),
    Flexible(child: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis,
      style: CraftType.body(size: 12.5, weight: FontWeight.w700, color: const Color(0xFFDDF3EF)))),
  ]);
}

/// Ilustración de la portada: tinaco con agua que sube y baja.
class _HeroArt extends StatefulWidget {
  const _HeroArt();
  @override
  State<_HeroArt> createState() => _HeroArtState();
}

class _HeroArtState extends State<_HeroArt> with SingleTickerProviderStateMixin {
  late final AnimationController _wave = AnimationController(vsync: this, duration: const Duration(seconds: 4));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceCraftMotion(context)) {
      _wave.stop();
    } else if (!_wave.isAnimating) {
      _wave.repeat();
    }
  }

  @override
  void dispose() { _wave.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 1,
    child: AnimatedBuilder(animation: _wave, builder: (_, __) =>
      CustomPaint(painter: _TankPainter(_wave.value))),
  );
}

class _TankPainter extends CustomPainter {
  _TankPainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final glow = Paint()..shader = RadialGradient(colors: [
      CraftPalette.aqua.withValues(alpha: 0.45), Colors.transparent,
    ]).createShader(Rect.fromCircle(center: Offset(w / 2, w / 2), radius: w / 2));
    canvas.drawCircle(Offset(w / 2, w / 2), w / 2, glow);
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.26, w * 0.24, w * 0.48, w * 0.56), Radius.circular(w * 0.08));
    canvas.drawRRect(body, Paint()..color = Colors.white.withValues(alpha: 0.95));
    canvas.save();
    canvas.clipRRect(body);
    final level = w * (0.50 + 0.03 * _sin(t * 6.283));
    final water = Path()..moveTo(body.left, level);
    for (var x = 0.0; x <= body.width; x += 2) {
      water.lineTo(body.left + x, level + 6 * _sin((x / body.width) * 6.283 * 1.5 + t * 6.283));
    }
    water..lineTo(body.right, body.bottom)..lineTo(body.left, body.bottom)..close();
    canvas.drawPath(water, Paint()..shader = CraftPalette.brandGradient.createShader(body.outerRect));
    canvas.restore();
    // Tapa y bandas del tinaco.
    final lid = Paint()..color = CraftPalette.mint;
    canvas.drawRRect(RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.36, w * 0.17, w * 0.28, w * 0.09), Radius.circular(w * 0.03)), lid);
    final band = Paint()..color = CraftPalette.petroleum.withValues(alpha: 0.12)..strokeWidth = 3;
    for (final y in [0.38, 0.52, 0.66]) {
      canvas.drawLine(Offset(body.left, w * y), Offset(body.right, w * y), band);
    }
    // Gotas que caen.
    for (var i = 0; i < 3; i++) {
      final p = (t + i / 3) % 1;
      final x = w * (0.18 + 0.32 * i);
      final y = w * (0.08 + 0.80 * p);
      canvas.drawCircle(Offset(x, y), 4 + 2 * (1 - p), Paint()..color = CraftPalette.mint.withValues(alpha: 1 - p));
    }
  }

  static double _sin(double x) {
    // Serie corta para no importar dart:math solo por esto.
    x = x % 6.283185307;
    if (x > 3.14159265) x -= 6.283185307;
    final x2 = x * x;
    return x * (1 - x2 / 6 * (1 - x2 / 20 * (1 - x2 / 42)));
  }

  @override
  bool shouldRepaint(_TankPainter old) => old.t != t;
}

class _Bubbles extends StatefulWidget {
  const _Bubbles();
  @override
  State<_Bubbles> createState() => _BubblesState();
}

class _BubblesState extends State<_Bubbles> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 14));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceCraftMotion(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() { _c.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => IgnorePointer(child: AnimatedBuilder(
    animation: _c,
    builder: (_, __) => CustomPaint(painter: _BubblePainter(_c.value)),
  ));
}

class _BubblePainter extends CustomPainter {
  _BubblePainter(this.t);
  final double t;
  static const _seeds = [0.08, 0.21, 0.37, 0.52, 0.66, 0.81, 0.93];

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < _seeds.length; i++) {
      final p = (t + i * 0.137) % 1;
      final r = 10.0 + (i % 3) * 14;
      final center = Offset(size.width * _seeds[i], size.height * (1.1 - 1.3 * p));
      canvas.drawCircle(center, r, Paint()
        ..color = Colors.white.withValues(alpha: 0.05 + 0.04 * (i % 2))
        ..style = i.isEven ? PaintingStyle.fill : PaintingStyle.stroke
        ..strokeWidth = 2);
    }
  }

  @override
  bool shouldRepaint(_BubblePainter old) => old.t != t;
}

/// Encabezado de sección con acción opcional.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.subtitle, this.action, this.onAction});
  final String title;
  final String? subtitle;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: CraftType.body(size: 24, weight: FontWeight.w800, color: context.craftText)
        .copyWith(letterSpacing: -0.6)),
      if (subtitle != null) ...[
        const SizedBox(height: 3),
        Text(subtitle!, style: CraftType.body(size: 14, color: context.craftQuiet)),
      ],
    ])),
    if (action != null)
      TextButton(onPressed: onAction, style: TextButton.styleFrom(foregroundColor: CraftPalette.copper),
        child: Text('$action →', style: CraftType.label(size: 13, color: CraftPalette.copper, spacing: 0))),
  ]);
}

class _Promo {
  const _Promo(this.tag, this.title, this.detail, this.icon, this.colors, this.category,
    {this.discounted = false});
  final String tag, title, detail;
  final IconData icon;
  final List<Color> colors;
  final String? category;
  /// Promoción real de la API: al tocarla se abre el catálogo con descuento.
  final bool discounted;
}

/// Tarjetas informativas (no son descuentos). Los fondos son oscuros para que el
/// texto blanco cumpla 4.5:1.
const _infoCards = [
  _Promo('ENVÍO', 'Envío sin costo en la simulación', 'Los pedidos de la demostración no cobran envío.',
    Icons.local_shipping_rounded, [Color(0xFF00696A), Color(0xFF004F58)], null),
  _Promo('TEMPORADA DE CALOR', 'Tinacos listos para el verano', 'Capacidades de 450 a 2,500 litros con entrega en el día.',
    Icons.water_rounded, [Color(0xFF0B2E3A), Color(0xFF145C6B)], 'Tinacos'),
];

String _fecha(String iso) {
  final d = DateTime.tryParse(iso)?.toLocal();
  if (d == null) return '';
  const meses = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
  return '${d.day} ${meses[d.month - 1]} ${d.year}';
}

/// Promociones vigentes de la API convertidas en tarjetas del banner.
List<_Promo> _promoCards(List<Map<String, dynamic>> promotions) => [
  for (final p in promotions)
    _Promo('PROMOCIÓN',
      '${p['nombre']}',
      '${DiscountBadge.label((p['porcentaje'] as num).toDouble()).substring(1)} de descuento'
      '${p['categoria'] != null ? ' en ${p['categoria']}' : ''} hasta el ${_fecha('${p['fin']}')}. Toca para ver los productos.',
      Icons.local_offer_rounded, const [Color(0xFFB3401A), Color(0xFF8A2E10)], p['categoria'] as String?,
      discounted: true),
];

/// Carrusel de la portada: promociones vigentes (de la API) y avisos informativos.
class PromoCarousel extends StatefulWidget {
  const PromoCarousel({super.key, required this.onCategory});
  final ValueChanged<String?> onCategory;

  @override
  State<PromoCarousel> createState() => _PromoCarouselState();
}

class _PromoCarouselState extends State<PromoCarousel> {
  final _pages = PageController(viewportFraction: 0.92);
  List<_Promo> _promos = _infoCards;
  Timer? _timer;
  int _page = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _timer?.cancel();
    if (!reduceCraftMotion(context)) {
      _timer = Timer.periodic(const Duration(seconds: 5), (_) {
        if (!_pages.hasClients) return;
        final next = (_page + 1) % _promos.length;
        _pages.animateToPage(next, duration: const Duration(milliseconds: 650), curve: Curves.easeOutCubic);
      });
    }
  }

  @override
  void dispose() { _timer?.cancel(); _pages.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 700;
    final app = context.watch<AppState>();
    _promos = [..._promoCards(app.promotions), ..._infoCards];
    if (_page >= _promos.length) _page = 0;
    return Column(children: [
      SizedBox(height: narrow ? 170 : 200, child: PageView.builder(
        controller: _pages,
        itemCount: _promos.length,
        onPageChanged: (i) => setState(() => _page = i),
        itemBuilder: (_, i) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: _PromoCard(promo: _promos[i], narrow: narrow,
            onTap: () => _promos[i].discounted
                ? app.showDiscounted()
                : widget.onCategory(_promos[i].category)),
        ),
      )),
      const SizedBox(height: 12),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var i = 0; i < _promos.length; i++)
          Semantics(
            button: true,
            label: 'Ver aviso ${i + 1} de ${_promos.length}',
            child: GestureDetector(
            onTap: () => _pages.animateToPage(i, duration: const Duration(milliseconds: 400), curve: Curves.easeOut),
            child: AnimatedContainer(
              duration: craftMotion(context, 300),
              margin: const EdgeInsets.symmetric(horizontal: 4),
              width: i == _page ? 26 : 8, height: 8,
              decoration: BoxDecoration(
                color: i == _page ? CraftPalette.copper : context.craftLine,
                borderRadius: BorderRadius.circular(8)),
            ),
          )),
      ]),
    ]);
  }
}

class _PromoCard extends StatelessWidget {
  const _PromoCard({required this.promo, required this.narrow, required this.onTap});
  final _Promo promo;
  final bool narrow;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => HoverLift(
    onTap: onTap,
    radius: 24,
    child: Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(colors: promo.colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
      ),
      padding: EdgeInsets.all(narrow ? 18 : 28),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(20)),
            child: Text(promo.tag, style: CraftType.label(size: 10, color: Colors.white, spacing: 1.2)),
          ),
          const SizedBox(height: 10),
          Text(promo.title, maxLines: 2, overflow: TextOverflow.ellipsis,
            style: CraftType.body(size: narrow ? 20 : 28, weight: FontWeight.w800, color: Colors.white, height: 1.1)),
          const SizedBox(height: 6),
          Text(promo.detail, maxLines: 2, overflow: TextOverflow.ellipsis,
            style: CraftType.body(size: narrow ? 12 : 14, color: Colors.white)),
        ])),
        const SizedBox(width: 12),
        Container(
          width: narrow ? 74 : 120, height: narrow ? 74 : 120,
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), shape: BoxShape.circle),
          child: Icon(promo.icon, color: Colors.white, size: narrow ? 38 : 60),
        ),
      ]),
    ),
  );
}

/// Ícono representativo para cada familia de producto.
IconData categoryIcon(String category) {
  final key = category.toLowerCase();
  if (key.contains('tinaco') || key.contains('cisterna')) return Icons.water_damage_rounded;
  if (key.contains('presuriz')) return Icons.speed_rounded;
  if (key.contains('kit')) return Icons.inventory_2_rounded;
  if (key.contains('accesorio')) return Icons.build_circle_rounded;
  if (key.contains('bomba')) return Icons.settings_input_component_rounded;
  if (key.contains('calenta')) return Icons.local_fire_department_rounded;
  if (key.contains('filtro') || key.contains('purific')) return Icons.filter_alt_rounded;
  if (key.contains('riego') || key.contains('jard')) return Icons.grass_rounded;
  if (key.contains('válv') || key.contains('valv') || key.contains('llave')) return Icons.tune_rounded;
  if (key.contains('tuber') || key.contains('tubo') || key.contains('conex')) return Icons.plumbing_rounded;
  if (key.contains('medi')) return Icons.speed_rounded;
  if (key.contains('manguera')) return Icons.cable_rounded;
  if (key.contains('sellador') || key.contains('adhesiv')) return Icons.format_color_fill_rounded;
  if (key.contains('herramient')) return Icons.handyman_rounded;
  if (key.contains('baño') || key.contains('sanitar')) return Icons.bathtub_rounded;
  return Icons.water_drop_rounded;
}

/// Fila de categorías con íconos circulares, como en las apps de reparto.
class CategoryRail extends StatelessWidget {
  const CategoryRail({super.key, required this.onCategory});
  final ValueChanged<String> onCategory;

  @override
  Widget build(BuildContext context) {
    final categories = context.watch<AppState>().categories;
    if (categories.isEmpty) {
      return SizedBox(height: 112, child: ListView.separated(
        scrollDirection: Axis.horizontal, itemCount: 7,
        separatorBuilder: (_, __) => const SizedBox(width: 14),
        itemBuilder: (_, __) => Column(children: [
          Container(width: 72, height: 72, decoration: BoxDecoration(color: context.craftSoft, shape: BoxShape.circle)),
          const SizedBox(height: 8),
          Container(width: 60, height: 10, color: context.craftSoft),
        ]),
      ));
    }
    return SizedBox(height: 118, child: ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: categories.length,
      separatorBuilder: (_, __) => const SizedBox(width: 10),
      itemBuilder: (context, i) => RevealOnScroll(
        delay: Duration(milliseconds: 40 * i),
        child: _CategoryTile(name: categories[i], onTap: () => onCategory(categories[i])),
      ),
    ));
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({required this.name, required this.onTap});
  final String name;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(width: 92, child: HoverLift(
    onTap: onTap, radius: 16, lift: 4,
    child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [
      Container(
        width: 70, height: 70,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(colors: context.isDark
            ? [const Color(0xFF12404A), const Color(0xFF0C2F37)]
            : [CraftPalette.parchment, CraftPalette.lime]),
        ),
        child: Icon(categoryIcon(name), color: context.isDark ? CraftPalette.mint : CraftPalette.copperDark, size: 32),
      ),
      const SizedBox(height: 8),
      Text(name, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis,
        style: CraftType.body(size: 12, weight: FontWeight.w700, color: context.craftText, height: 1.15)),
    ])),
  ));
}

/// Carril horizontal de productos destacados de la zona.
class PopularRail extends StatelessWidget {
  const PopularRail({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (app.loading && app.products.isEmpty) {
      return const SizedBox(height: 290, child: Center(child: CircularProgressIndicator()));
    }
    if (app.products.isEmpty) {
      return Padding(padding: const EdgeInsets.symmetric(vertical: 24),
        child: Text(app.error ?? 'No hay productos para mostrar en esta zona.',
          style: CraftType.body(color: context.craftQuiet)));
    }
    final items = app.products.take(12).toList();
    // Alto suficiente para precio con descuento (original tachado + etiqueta).
    return SizedBox(height: 344, child: ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: items.length,
      padding: const EdgeInsets.only(bottom: 8),
      separatorBuilder: (_, __) => const SizedBox(width: 14),
      itemBuilder: (context, i) => RevealOnScroll(
        delay: Duration(milliseconds: 50 * i),
        child: StoreProductCard(product: items[i]),
      ),
    ));
  }
}

/// Tarjeta de producto con imagen, precio, existencias y botón para agregar.
class StoreProductCard extends StatelessWidget {
  const StoreProductCard({super.key, required this.product, this.width = 214});
  final Product product;
  final double width;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final inCart = app.cart[product.id] ?? 0;
    final low = product.stock <= 5;
    return SizedBox(width: width, child: HoverLift(
      onTap: () => showProductDetails(context, product),
      radius: 20,
      child: Container(
        decoration: BoxDecoration(
          color: context.craftSurface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: context.craftLine),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(height: 150, child: Stack(children: [
            Positioned.fill(child: ProductImage(product: product)),
            if (low || product.hasDiscount)
              Positioned(left: 10, top: 10, right: 60, child: Wrap(spacing: 6, runSpacing: 6, children: [
                if (product.hasDiscount) DiscountBadge(pct: product.discountPct, compact: true),
                if (low) _Badge(
                  product.stock == 0 ? 'Agotado' : '¡Quedan ${product.stock}!',
                  product.stock == 0 ? context.craft.stockOut : context.craft.stockLow,
                  product.stock == 0 ? context.craft.onError : context.craft.onWarning,
                  product.stock == 0 ? Icons.block_rounded : Icons.warning_amber_rounded),
              ])),
            Positioned(right: 10, bottom: 10, child: _AddButton(
              count: inCart,
              enabled: product.stock > inCart,
              onTap: () {
                app.addToCart(product);
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(SnackBar(
                    behavior: SnackBarBehavior.floating,
                    duration: const Duration(seconds: 2),
                    content: Text('${product.name} agregado al carrito')));
              },
            )),
          ])),
          Padding(padding: const EdgeInsets.fromLTRB(14, 12, 14, 14), child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(product.category.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis,
                style: CraftType.label(size: 9.5, color: context.craft.actionText, spacing: 1)),
              const SizedBox(height: 4),
              Text(product.name, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: CraftType.body(size: 14.5, weight: FontWeight.w800, color: context.craftText, height: 1.2)),
              const SizedBox(height: 6),
              // Una sola línea: el precio se reduce en tarjetas angostas, nunca se corta.
              SizedBox(width: double.infinity, child: FittedBox(fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: PriceTag(price: product.price, finalPrice: product.finalPrice,
                  discountPct: product.discountPct, size: 17, showSavings: false, showBadge: false))),
              const SizedBox(height: 3),
              Row(children: [
                Icon(Icons.schedule_rounded, size: 13, color: context.craftQuiet),
                const SizedBox(width: 4),
                Flexible(child: Text('Entrega 45–90 min', maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: CraftType.body(size: 11.5, color: context.craftQuiet))),
              ]),
            ])),
        ]),
      ),
    ));
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text, this.color, this.onColor, this.icon);
  final String text;
  final Color color, onColor;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(20)),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 12, color: onColor),
      const SizedBox(width: 3),
      Text(text, style: CraftType.label(size: 10.5, color: onColor, spacing: 0.2)),
    ]),
  );
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.count, required this.enabled, required this.onTap});
  final int count;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: enabled ? 'Agregar al carrito' : 'Sin más existencias',
    child: Material(
      color: enabled ? context.craftSurface : context.craftSoft,
      shape: const StadiumBorder(),
      elevation: 3,
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: enabled ? onTap : null,
        child: AnimatedSize(
          duration: craftMotion(context, 220),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: count > 0 ? 12 : 9, vertical: 9),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.add_rounded, size: 22, color: enabled ? context.craftText : context.craftQuiet),
              if (count > 0) ...[
                const SizedBox(width: 4),
                Text('$count', style: CraftType.label(size: 13, color: context.craft.actionText, spacing: 0)),
              ],
            ]),
          ),
        ),
      ),
    ),
  );
}

/// Eleva y agranda un poco su contenido al pasar el mouse o al tocarlo.
class HoverLift extends StatefulWidget {
  const HoverLift({super.key, required this.child, this.onTap, this.radius = 16, this.lift = 6});
  final Widget child;
  final VoidCallback? onTap;
  final double radius;
  final double lift;

  @override
  State<HoverLift> createState() => _HoverLiftState();
}

class _HoverLiftState extends State<HoverLift> {
  bool _hover = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final duration = craftMotion(context, 180);
    final scale = _pressed ? 0.97 : _hover ? 1.02 : 1.0;
    return MouseRegion(
      cursor: widget.onTap != null ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() { _hover = false; _pressed = false; }),
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: duration,
          curve: Curves.easeOutCubic,
          transform: Matrix4.translationValues(0, _hover ? -widget.lift : 0, 0),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            boxShadow: _hover ? [BoxShadow(
              color: Colors.black.withValues(alpha: context.isDark ? 0.4 : 0.12),
              blurRadius: 24, offset: const Offset(0, 12))] : const [],
          ),
          child: AnimatedScale(scale: scale, duration: duration, curve: Curves.easeOutCubic, child: widget.child),
        ),
      ),
    );
  }
}

/// "Cómo funciona" en tres pasos con íconos.
class HowItWorks extends StatelessWidget {
  const HowItWorks({super.key});

  @override
  Widget build(BuildContext context) {
    const steps = [
      (Icons.location_on_rounded, 'Elige tu zona', 'Ves precios y existencias reales de tu sucursal: Norte, Centro o Sur.'),
      (Icons.shopping_bag_rounded, 'Arma tu pedido', 'Agrega materiales al carrito; se guarda aunque cierres la app.'),
      (Icons.delivery_dining_rounded, 'Síguelo en vivo', 'Mira al repartidor en el mapa, etapa por etapa (recorrido simulado).'),
    ];
    return LayoutBuilder(builder: (context, c) {
      final columns = c.maxWidth >= 820 ? 3 : 1;
      final cardWidth = (c.maxWidth - (columns - 1) * 16) / columns;
      return Wrap(spacing: 16, runSpacing: 16, children: [
        for (var i = 0; i < steps.length; i++)
          SizedBox(width: cardWidth, child: RevealOnScroll(
            delay: Duration(milliseconds: 90 * i),
            child: Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: context.craftSurface,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: context.craftLine)),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  width: 52, height: 52,
                  decoration: BoxDecoration(gradient: CraftPalette.brandGradient, borderRadius: BorderRadius.circular(16)),
                  child: Icon(steps[i].$1, color: Colors.white, size: 26),
                ),
                const SizedBox(width: 16),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${i + 1}. ${steps[i].$2}', style: CraftType.body(size: 17, weight: FontWeight.w800, color: context.craftText)),
                  const SizedBox(height: 5),
                  Text(steps[i].$3, style: CraftType.body(size: 13.5, color: context.craftQuiet)),
                ])),
              ]),
            ),
          )),
      ]);
    });
  }
}
