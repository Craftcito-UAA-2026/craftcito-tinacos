import 'package:flutter/material.dart';

import '../design/design_system.dart';
import '../design/reduced_motion.dart';
import 'product_artwork.dart';

/// Editorial asymmetry: a typographic lead and a photographic materials panel.
/// Images illustrate the trade and are not individual SKU photographs.
class EditorialHero extends StatelessWidget {
  const EditorialHero({super.key, required this.width});
  final double width;

  @override
  Widget build(BuildContext context) {
    final desktop = width >= 930;
    final mobile = width < 700;
    final height = desktop ? 172.0 : mobile ? 144.0 : 162.0;

    final message = Container(
      height: height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: CraftPalette.petroleum,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Stack(
        children: [
          Positioned(
            top: -80, right: -45,
            child: Icon(Icons.water_drop_outlined, size: 290,
              color: CraftPalette.lime.withValues(alpha: 0.09)),
          ),
          Positioned(
            right: 8, top: -7, bottom: -10,
            child: SizedBox(width: 95,
              child: CustomPaint(painter: _IndustrialPipe())),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(mobile ? 19 : 29, 14, 18, 12),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('CRAFTCITO  /  TIENDA HIDRÁULICA',
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: 'Manrope',
                    color: CraftPalette.lime, letterSpacing: 1.3,
                    fontSize: 10, fontWeight: FontWeight.w900)),
                const SizedBox(height: 8),
                Text('Todo para el agua.',
                  maxLines: 1,
                  style: TextStyle(fontFamily: 'Barlow Condensed',
                    fontWeight: FontWeight.w800, letterSpacing: -0.4,
                    color: CraftPalette.bone,
                    fontSize: mobile ? 37 : 53, height: 0.95)),
                const SizedBox(height: 10),
                const Text('Tinacos, conexiones, tuberías y mucho más.',
                  maxLines: 2,
                  style: TextStyle(color: CraftPalette.bone,
                    fontFamily: 'Manrope', fontSize: 11)),
                if (desktop) ...[
                  const SizedBox(height: 13),
                  const Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.check_circle_outline,
                      color: CraftPalette.lime, size: 14),
                    SizedBox(width: 5),
                    Text('Inventario por zona',
                      style: TextStyle(color: CraftPalette.lime,
                        fontSize: 10, fontWeight: FontWeight.w700)),
                    SizedBox(width: 16),
                    Icon(Icons.local_shipping_outlined,
                      color: CraftPalette.lime, size: 15),
                    SizedBox(width: 5),
                    Text('Entregas simuladas',
                      style: TextStyle(color: CraftPalette.lime,
                        fontSize: 10, fontWeight: FontWeight.w700)),
                  ]),
                ],
              ],
            ),
          ),
        ],
      ),
    );

    final content = desktop
      ? Row(children: [
          Expanded(flex: 7, child: message),
          const SizedBox(width: 14),
          Expanded(flex: 3, child: SizedBox(
            height: height, child: const _MaterialsPhoto())),
        ])
      : message;

    if (reduceCraftMotion(context)) return content;
    return TweenAnimationBuilder<double>(
      duration: const Duration(milliseconds: 520),
      curve: Curves.easeOutCubic,
      tween: Tween(begin: 0, end: 1),
      builder: (_, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, (1 - value) * 15),
          child: child)),
      child: content,
    );
  }
}

class _MaterialsPhoto extends StatelessWidget {
  const _MaterialsPhoto();

  static const url =
      'https://images.unsplash.com/photo-1548946447-79802ebb8311'
      '?auto=format&fit=crop&w=960&q=82';

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(22),
    child: Stack(fit: StackFit.expand, children: [
      Image.network(
        url, fit: BoxFit.cover,
        errorBuilder: (_, __, ___) =>
          const ProductArtwork(category: 'Conexiones CPVC')),
      DecoratedBox(decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter, end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            CraftPalette.ink.withValues(alpha: .72),
          ],
        ),
      )),
      Positioned(left: 14, bottom: 13, child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 11, vertical: 8),
        decoration: BoxDecoration(
          color: CraftPalette.copper,
          borderRadius: BorderRadius.circular(7)),
        child: const Text('CATÁLOGO DE DEMOSTRACIÓN',
          style: TextStyle(color: CraftPalette.onCopper,
            fontWeight: FontWeight.w900,
            letterSpacing: 0.5, fontSize: 10)),
      )),
    ]),
  );
}

class _IndustrialPipe extends CustomPainter {
  const _IndustrialPipe();

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = CraftPalette.lime.withValues(alpha: .27)
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;
    canvas.drawPath(Path()
      ..moveTo(10, -5)
      ..lineTo(10, size.height * .43)
      ..quadraticBezierTo(10, size.height * .60,
        size.width * .65, size.height * .60)
      ..lineTo(size.width + 15, size.height * .60), stroke);
    canvas.drawCircle(Offset(size.width * .65, size.height * .60),
      6, Paint()..color = CraftPalette.copper);
  }

  @override
  bool shouldRepaint(covariant _IndustrialPipe oldDelegate) => false;
}
