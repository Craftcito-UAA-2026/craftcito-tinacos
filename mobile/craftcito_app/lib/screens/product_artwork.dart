import 'package:flutter/material.dart';
import '../design/design_system.dart';

/// Arte vectorial original por familia de producto.
/// Es una ilustración referencial; no una fotografía del SKU específico.
class ProductArtwork extends StatelessWidget {
  const ProductArtwork({super.key, required this.category});
  final String category;

  @override
  Widget build(BuildContext context) {
    final key = category.toLowerCase();
    final kind = key.contains('tinaco') || key.contains('cisterna')
        ? 0
        : key.contains('tuber') || key.contains('conex')
          ? 1
          : key.contains('bomba') ? 2
          : key.contains('válv') || key.contains('valv')
            ? 3
            : key.contains('calenta') ? 4
            : key.contains('filtro') ? 5 : 6;
    final colors = switch (kind) {
      0 => [const Color(0xFFE8E9D9), const Color(0xFFD9E1CC)],
      1 => [const Color(0xFFF4E9DA), const Color(0xFFEAD9BF)],
      2 => [const Color(0xFFE9EBDD), const Color(0xFFD5DECF)],
      3 => [const Color(0xFFF6EADB), const Color(0xFFE8CFB7)],
      4 => [const Color(0xFFF1EBDE), const Color(0xFFE0D6C6)],
      5 => [const Color(0xFFE8F1DF), const Color(0xFFD3E3CE)],
      _ => [const Color(0xFFE9E6D9), const Color(0xFFD4DDC9)],
    };
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: colors)),
      child: SizedBox.expand(
        child: CustomPaint(painter: _HydraulicIllustration(kind)),
      ),
    );
  }
}

class _HydraulicIllustration extends CustomPainter {
  const _HydraulicIllustration(this.kind);
  final int kind;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate((size.width - size.height * 1.7) / 2, 0);
    canvas.scale(size.height / 170);
    final ink = CraftPalette.petroleum;
    final accent = CraftPalette.copperDark;
    final steel = const Color(0xFF81999A);
    final light = CraftPalette.cream;
    final shadow = Paint()..color = const Color(0x270A353B);
    canvas.drawOval(
      const Rect.fromLTWH(45, 143, 200, 14), shadow);
    canvas.drawCircle(
      const Offset(230, 24), 62,
      Paint()..color = const Color(0x15FFFFFF));
    canvas.drawCircle(
      const Offset(55, 135), 47,
      Paint()..color = const Color(0x23FFFFFF));

    Paint fill(Color color) {
      return Paint()
        ..color = color
        ..isAntiAlias = true;
    }
    void rect(double x, double y, double w, double h,
        Color color, [double r = 7]) {
      canvas.drawRRect(RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, w, h), Radius.circular(r)), fill(color));
    }
    void oval(double x, double y, double w, double h, Color color) {
      canvas.drawOval(Rect.fromLTWH(x, y, w, h), fill(color));
    }
    void line(Offset from, Offset to, Color color, double width) {
      canvas.drawLine(from, to, Paint()
        ..color = color..strokeWidth = width
        ..strokeCap = StrokeCap.round);
    }
    void circle(double x, double y, double radius, Color color) {
      canvas.drawCircle(Offset(x, y), radius, fill(color));
    }

    switch (kind) {
      case 0: // Tinaco/cisterna
        rect(90, 40, 122, 109, ink, 13);
        rect(96, 46, 109, 94, const Color(0xFF2B5559), 8);
        rect(104, 50, 12, 88, const Color(0xFF47787A), 6);
        rect(126, 50, 7, 87, const Color(0xFF427175), 4);
        rect(166, 50, 8, 88, const Color(0xFF47787A), 4);
        rect(191, 50, 6, 87, const Color(0xFF427175), 3);
        oval(90, 29, 122, 31, const Color(0xFF486E70));
        oval(100, 34, 101, 20, const Color(0xFF32595D));
        rect(140, 23, 26, 13, const Color(0xFF243F43), 4);
        rect(133, 87, 39, 29, const Color(0xFFE8F3EB), 14);
        circle(153, 101, 8, accent);
        break;
      case 1: // Tubería y conexiones
        rect(90, 80, 120, 24, const Color(0xFF7D9A9B), 11);
        rect(96, 78, 114, 9, const Color(0xFFD5E6E3), 5);
        oval(72, 78, 28, 27, const Color(0xFFABC3C2));
        oval(77, 83, 17, 17, const Color(0xFF5B7F81));
        rect(172, 38, 30, 79, const Color(0xFF6B9193), 9);
        rect(178, 38, 11, 78, const Color(0xFFB7D0CF), 5);
        oval(172, 30, 30, 19, const Color(0xFFE4F2EF));
        oval(177, 34, 20, 12, steel);
        rect(106, 117, 108, 14, const Color(0xFF77999A), 8);
        rect(110, 118, 100, 5, const Color(0xFFC5DAD9), 4);
        break;
      case 2: // Bomba
        rect(74, 130, 156, 15, ink, 5);
        rect(98, 81, 116, 53, const Color(0xFF3B6B70), 16);
        for (var i=0; i<6; i++) {
          rect(115 + i*13, 82, 6, 49, const Color(0xFF77A3A6), 2);
        }
        circle(100, 108, 31, const Color(0xFF214C52));
        circle(100, 108, 23, const Color(0xFF9FBBBC));
        circle(100, 108, 13, const Color(0xFF396A70));
        circle(100, 108, 5, light);
        rect(207, 94, 29, 17, const Color(0xFF2E6063), 4);
        rect(164, 65, 38, 17, steel, 5);
        rect(174, 52, 18, 16, ink, 5);
        break;
      case 3: // Válvula
        rect(65, 93, 172, 27, const Color(0xFF9F8B64), 11);
        rect(93, 86, 116, 40, const Color(0xFFB5A179), 12);
        oval(100, 89, 36, 36, const Color(0xFFE5D8B5));
        circle(118, 107, 11, const Color(0xFF7F7157));
        rect(147, 48, 11, 45, const Color(0xFF6B7877), 5);
        rect(120, 46, 78, 12, const Color(0xFFC84F43), 8);
        circle(153, 53, 6, const Color(0xFF9F342D));
        break;
      case 4: // Calentador
        rect(110, 22, 97, 128, const Color(0xFFA6BABC), 11);
        rect(118, 28, 81, 113, light, 8);
        rect(128, 40, 61, 8, const Color(0xFFBECFD0), 3);
        rect(136, 63, 45, 19, const Color(0xFF224E54), 5);
        rect(147, 68, 23, 7, const Color(0xFF91F2D5), 3);
        circle(159, 110, 12, const Color(0xFF8DA7A8));
        circle(159, 110, 5, light);
        rect(129, 143, 12, 14, steel, 2);
        rect(180, 143, 12, 14, steel, 2);
        break;
      case 5: // Filtro
        rect(110, 47, 88, 23, ink, 7);
        rect(122, 65, 65, 81, const Color(0xFFB7DBDE), 11);
        rect(129, 68, 10, 70, const Color(0xFFE9FAF7), 5);
        rect(177, 68, 6, 70, const Color(0xFF75BFC0), 3);
        oval(122, 131, 65, 18, const Color(0xFF88B5B6));
        rect(138, 33, 31, 16, const Color(0xFF315A60), 4);
        rect(95, 53, 20, 11, accent, 4);
        rect(192, 53, 21, 11, accent, 4);
        break;
      default: // Accesorios
        rect(85, 80, 130, 35, steel, 13);
        rect(91, 86, 118, 22, const Color(0xFFC5D9D8), 10);
        oval(72, 82, 29, 33, ink);
        oval(77, 87, 19, 23, const Color(0xFF6C9797));
        rect(169, 53, 36, 61, const Color(0xFF5D8688), 10);
        oval(169, 45, 36, 16, const Color(0xFFD9E9E7));
        line(const Offset(106, 120), const Offset(206, 120),
          const Color(0xAAFFFFFF), 3);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _HydraulicIllustration old) =>
      old.kind != kind;
}
