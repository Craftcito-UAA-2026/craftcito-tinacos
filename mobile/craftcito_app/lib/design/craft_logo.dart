import 'package:flutter/material.dart';

import 'design_system.dart';

/// Logo Craftcito: gota blanca con una ola turquesa sobre fondo degradado.
/// Es el mismo dibujo que `web/logo.svg` y los íconos de la app.
class CraftLogo extends StatelessWidget {
  const CraftLogo({super.key, this.size = 42});
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Logo de Craftcito',
    image: true,
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _LogoPainter()),
    ),
  );
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 100;
    canvas.scale(k);
    const box = Rect.fromLTWH(0, 0, 100, 100);
    canvas.drawRRect(
      RRect.fromRectAndRadius(box, const Radius.circular(26)),
      Paint()..shader = CraftPalette.brandGradient.createShader(box),
    );
    final drop = Path()
      ..moveTo(50, 14)
      ..cubicTo(50, 14, 25, 43, 25, 61)
      ..arcToPoint(const Offset(75, 61), radius: const Radius.circular(25), clockwise: false)
      ..cubicTo(75, 43, 50, 14, 50, 14)
      ..close();
    canvas.drawPath(drop, Paint()..color = Colors.white);
    final wave = Path()
      ..moveTo(33, 63)
      ..quadraticBezierTo(41.5, 55, 50, 63)
      ..quadraticBezierTo(58.5, 71, 67, 63);
    canvas.drawPath(wave, Paint()
      ..color = CraftPalette.copper
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round);
    canvas.save();
    canvas.translate(39, 45);
    canvas.rotate(0.44);
    canvas.drawOval(const Rect.fromLTWH(-4, -7, 8, 14), Paint()..color = CraftPalette.mint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Logo + nombre, para barras superiores.
class CraftBrand extends StatelessWidget {
  const CraftBrand({super.key, this.compact = false, this.onDark = false});
  final bool compact;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final color = onDark || context.isDark ? Colors.white : CraftPalette.ink;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      CraftLogo(size: compact ? 34 : 40),
      const SizedBox(width: 10),
      Flexible(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('craftcito', maxLines: 1, softWrap: false, overflow: TextOverflow.fade,
          style: CraftType.body(size: compact ? 21 : 25, weight: FontWeight.w800, color: color, height: 1)
            .copyWith(letterSpacing: -0.8)),
        if (!compact)
          Text('TODO PARA EL AGUA', maxLines: 1, softWrap: false, overflow: TextOverflow.fade,
            style: CraftType.label(size: 8, spacing: 2,
              color: onDark || context.isDark ? CraftPalette.mint : CraftPalette.copper)),
      ])),
    ]);
  }
}
