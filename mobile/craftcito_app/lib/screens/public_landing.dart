import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import 'login_dialog.dart';

/// Entrada comercial pública; el catálogo sigue disponible sin cuenta.
class PublicLanding extends StatelessWidget {
  const PublicLanding({super.key, required this.onShop});
  final VoidCallback onShop;

  static const ink = Color(0xFF001933);
  static const blue = Color(0xFF0066CC);
  static const pale = Color(0xFFEAF4FF);

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final mobile = width < 1000;
    final app = context.watch<AppState>();
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(child: ListView(children: [
        Padding(padding: EdgeInsets.symmetric(horizontal: mobile ? 18 : 42, vertical: 14),
          child: Row(children: [
            const Icon(Icons.water_drop, color: blue, size: 25),
            const SizedBox(width: 7),
            const Text('CRAFTCITO', style: TextStyle(color: ink, fontSize: 21, fontWeight: FontWeight.w900, letterSpacing: -0.7)),
            const Spacer(),
            if (!mobile) TextButton(onPressed: onShop, child: const Text('Materiales')),
            if (!mobile) TextButton(onPressed: () => Navigator.of(context).pushNamed('/repartidores'), child: const Text('Repartidores')),
            TextButton(onPressed: () => showLoginDialog(context), child: const Text('Ingresar')),
          ])),
        LayoutBuilder(builder: (context, constraints) {
          final stacked = constraints.maxWidth < 1000;
          final intro = Container(color: pale,
            padding: EdgeInsets.fromLTRB(stacked ? 22 : 48, stacked ? 34 : 65, stacked ? 22 : 40, 42),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('SUMINISTROS HIDRÁULICOS', style: TextStyle(color: blue,
                fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.4)),
              const SizedBox(height: 20),
              Text('El agua empieza con buenos materiales.',
                style: TextStyle(color: ink, fontSize: stacked ? 43 : 57,
                  fontWeight: FontWeight.w800, height: 1.04, letterSpacing: -1.6)),
              const SizedBox(height: 20),
              const Text('Encuentra suministros para instalación, almacenamiento y conducción de agua.',
                style: TextStyle(color: Color(0xFF486177), fontSize: 16, height: 1.5)),
              const SizedBox(height: 25),
              FilledButton.icon(onPressed: onShop,
                style: FilledButton.styleFrom(backgroundColor: blue, foregroundColor: Colors.white,
                  minimumSize: const Size(210, 54), shape: const RoundedRectangleBorder()),
                icon: const Icon(Icons.arrow_forward), label: const Text('Comprar materiales')),
              const SizedBox(height: 8),
              TextButton.icon(onPressed: () => Navigator.of(context).pushNamed('/repartidores'),
                icon: const Icon(Icons.local_shipping_outlined),
                label: const Text('Soy repartidor'),
                style: TextButton.styleFrom(foregroundColor: ink, minimumSize: const Size(0, 48))),
              const SizedBox(height: 16),
              const Text('Explora el catálogo sin necesidad de una cuenta.',
                style: TextStyle(color: Color(0xFF486177), fontSize: 12)),
            ]));
          final photo = SizedBox(height: stacked ? 230 : 500, child: Image.network(
            'https://images.pexels.com/photos/8556428/pexels-photo-8556428.jpeg?auto=compress&cs=tinysrgb&w=1100&q=80',
            fit: BoxFit.cover, width: double.infinity,
            semanticLabel: 'Azotea con depósito de agua',
            errorBuilder: (_, __, ___) => Container(color: const Color(0xFFB7D7EC),
              child: const Icon(Icons.water_outlined, color: ink, size: 64))));
          return stacked ? Column(crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [intro, photo]) : IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [Expanded(flex: 6, child: intro), Expanded(flex: 5, child: photo)]));
        }),
        Padding(padding: EdgeInsets.symmetric(horizontal: mobile ? 20 : 42, vertical: 38),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Materiales para cada instalación', style: TextStyle(color: ink,
              fontSize: 27, fontWeight: FontWeight.w800)),
            const SizedBox(height: 9),
            const Text('Consulta las familias disponibles en tu zona.', style: TextStyle(color: Color(0xFF526B7C))),
            const SizedBox(height: 20),
            if (app.categories.isEmpty)
              OutlinedButton(onPressed: onShop, child: const Text('Explorar materiales'))
            else Wrap(spacing: 10, runSpacing: 10, children: [
              for (final category in app.categories.take(6)) OutlinedButton.icon(
                onPressed: () { app.selectCategory(category); onShop(); },
                icon: const Icon(Icons.north_east, size: 17), label: Text(category),
                style: OutlinedButton.styleFrom(foregroundColor: ink,
                  minimumSize: const Size(130, 48), shape: const RoundedRectangleBorder())),
            ]),
            const SizedBox(height: 42),
            const Divider(),
            const SizedBox(height: 24),
            const Text('Cómo funciona', style: TextStyle(color: ink, fontSize: 27, fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            Wrap(spacing: 35, runSpacing: 15, children: const [
              _Step('01', 'Elige tu zona', 'Consulta el catálogo de tu sucursal.'),
              _Step('02', 'Arma tu pedido', 'Agrega materiales y revisa existencias.'),
              _Step('03', 'Sigue la entrega', 'Revisa el estado de tu pedido.'),
            ]),
          ])),
        Container(color: const Color(0xFF001933), padding: EdgeInsets.all(mobile ? 22 : 42),
          child: Wrap(spacing: 30, runSpacing: 16, alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center, children: [
              const Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text('¿Formas parte del equipo?', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                SizedBox(height: 6), Text('Accede a tu espacio de trabajo.', style: TextStyle(color: Color(0xFFB7CFE1))),
              ]),
              OutlinedButton(onPressed: () => Navigator.of(context).pushNamed('/repartidores'),
                style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white)),
                child: const Text('Soy repartidor')),
              TextButton(onPressed: () => Navigator.of(context).pushNamed('/administracion'),
                style: TextButton.styleFrom(foregroundColor: const Color(0xFFB7CFE1)),
                child: const Text('Administración')),
            ])),
      ])),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step(this.number, this.title, this.detail);
  final String number, title, detail;
  @override
  Widget build(BuildContext context) => SizedBox(width: 230, child: Row(
    crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(number, style: const TextStyle(color: PublicLanding.blue, fontWeight: FontWeight.w800)),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(color: PublicLanding.ink, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4), Text(detail, style: const TextStyle(color: Color(0xFF526B7C), fontSize: 13)),
      ])),
    ]));
}
