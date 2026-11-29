import 'package:flutter/material.dart';
import '../design/design_system.dart';
import 'product_artwork.dart';

/// Fotografía ambiental; las ilustraciones no representan un SKU específico.
class EditorialHero extends StatelessWidget {
  const EditorialHero({super.key, required this.width, this.onExplore});
  final double width;
  final VoidCallback? onExplore;

  @override
  Widget build(BuildContext context) {
    final mobile = width < 700;
    return SizedBox(
      height: mobile ? 165 : 190,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Stack(fit: StackFit.expand, children: [
          const ColoredBox(color: CraftPalette.petroleum),
          Positioned.fill(child: Image.network(
            'https://images.unsplash.com/photo-1548946447-79802ebb8311?auto=format&fit=crop&w=1440&q=82',
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const ColoredBox(color: CraftPalette.petroleum),
          )),
          const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
            colors: [Color(0xF2173B32), Color(0xD9173B32), Color(0x66173B32)],
            stops: [0, .58, 1]))),
          Positioned(right: mobile ? -35 : 25, top: mobile ? 33 : 24, bottom: 15,
            child: Opacity(opacity: .82, child: SizedBox(width: mobile ? 170 : 300,
              child: const ProductArtwork(category: 'Tinacos')))),
          Positioned(left: mobile ? 18 : 30, top: mobile ? 18 : 26, right: mobile ? 100 : 280, bottom: 16,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
              Text('CRAFTCITO  /  DISTRITO HIDRÁULICO', maxLines: 1, overflow: TextOverflow.ellipsis,
                style: CraftType.label(size: 10, color: CraftPalette.lime, spacing: 1)),
              const SizedBox(height: 9),
              Text('EL AGUA\nEMPIEZA AQUÍ.', maxLines: 2,
                style: CraftType.display(size: mobile ? 30 : 44, color: CraftPalette.cream, height: .9)),
              const SizedBox(height: 10),
              InkWell(onTap: onExplore, child: const Padding(padding: EdgeInsets.symmetric(vertical: 5),
                child: Text('EXPLORAR CATÁLOGO  →', style: TextStyle(color: CraftPalette.lime, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: .5)))),
            ])),
          Positioned(right: 8, bottom: 6, child: Text('ILUSTRACIÓN REFERENCIAL', style: TextStyle(color: Colors.white.withValues(alpha: .8), fontSize: 8, fontWeight: FontWeight.bold))),
        ]),
      ),
    );
  }
}
