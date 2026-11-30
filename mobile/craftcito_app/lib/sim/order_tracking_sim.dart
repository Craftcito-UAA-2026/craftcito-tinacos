import 'package:flutter/material.dart';

import '../design/design_system.dart';
import '../design/money.dart';
import 'sim_map.dart';

/// Seguimiento del cliente con el simulador: repartidor en el mapa, llegada
/// estimada, etapas y código de entrega.
class SimOrderTracking extends StatelessWidget {
  const SimOrderTracking({super.key, required this.sim, required this.map,
    required this.onRefresh, this.onCancel, this.cancelling = false});

  final Map<String, dynamic> sim;
  final SimMapData map;
  final VoidCallback onRefresh;
  final VoidCallback? onCancel;
  final bool cancelling;

  static const _steps = ['Pedido recibido', 'Repartidor asignado', 'Recogiendo en la sucursal',
    'En camino a tu esquina', 'Entregado'];

  int get _current => switch (sim['estado']) {
    'buscando' => 1, 'a_sucursal' || 'cargando' => 2, 'en_camino' || 'en_puerta' => 3,
    'entregado' => 5, _ => -1,
  };

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final panel = ColoredBox(color: context.craftSurface, child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 24), child: _panel(context)));
    final mapView = _map();
    if (wide) {
      return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(width: 430, child: panel),
        Expanded(child: mapView),
      ]);
    }
    return Column(children: [
      SizedBox(height: MediaQuery.sizeOf(context).height * 0.42, child: mapView),
      Expanded(child: panel),
    ]);
  }

  Widget _map() {
    final dest = pointOf(sim['destino']);
    final branch = pointOf(sim['sucursal']);
    final courier = sim['repartidor'] as Map?;
    final estado = sim['estado'] as String;
    final active = estado != 'entregado' && estado != 'cancelado';
    final routes = <SimRoute>[];
    final couriers = <SimCourierMark>[];
    final focus = <Offset>[dest, branch];
    if (courier != null && active) {
      final pos = pointOf(courier);
      focus.add(pos);
      final route = pointsOf(courier['ruta']);
      if (estado == 'a_sucursal') {
        routes.add(SimRoute(route, color: const Color(0xFF0B6E8C), width: 5, dashed: true));
        routes.add(SimRoute(pointsOf(sim['tramo_pendiente']), color: const Color(0xFF1B8449), width: 4,
          dashed: true, opacity: 0.5));
      } else if (estado == 'cargando') {
        routes.add(SimRoute(pointsOf(sim['tramo_pendiente']), color: const Color(0xFF1B8449), width: 4,
          dashed: true, opacity: 0.6));
      } else {
        routes.add(SimRoute(route, color: const Color(0xFF1B8449), width: 6));
      }
      couriers.add(SimCourierMark(id: courier['id'] as int, pos: pos,
        angle: (courier['angulo'] as num).toDouble(), color: colorOf(courier['color'] as String?),
        label: courier['nombre'] as String?, halo: true));
    }
    return SimMapView(
      data: map, couriers: couriers, routes: routes, focus: focus, minWidth: 260, padding: 70,
      pins: [SimPin(dest, color: CraftPalette.coral, label: 'Tu entrega', pulse: active)],
    );
  }

  Widget _panel(BuildContext context) {
    final estado = sim['estado'] as String;
    final courier = sim['repartidor'] as Map?;
    final codigo = sim['codigo_entrega'] as String?;
    final delivered = estado == 'entregado';
    final cancelled = estado == 'cancelado';
    final searching = estado == 'buscando';
    final eta = sim['eta_min'] as int?;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: delivered
              ? const LinearGradient(colors: [Color(0xFF1FB26B), Color(0xFF128A52)])
              : cancelled ? const LinearGradient(colors: [Color(0xFF6B7B82), Color(0xFF4F5E65)])
              : const LinearGradient(colors: [CraftPalette.petroleum, Color(0xFF0E4E59)]),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('Pedido ${sim['clave']}',
              style: CraftType.label(size: 12, color: CraftPalette.mint, spacing: 1))),
            _StatusChip(sim['estado_texto'] as String? ?? estado),
          ]),
          const SizedBox(height: 10),
          if (delivered) ...[
            const Icon(Icons.check_circle_rounded, color: Colors.white, size: 46),
            const SizedBox(height: 6),
            Text('¡Entregado!', style: CraftType.body(size: 30, weight: FontWeight.w800, color: Colors.white)),
            if (sim['minutos_totales'] != null)
              Text('Tardó ${sim['minutos_totales']} min simulados.',
                style: CraftType.body(size: 14, color: Colors.white.withValues(alpha: 0.85))),
          ] else if (cancelled)
            Text('Pedido cancelado', style: CraftType.body(size: 26, weight: FontWeight.w800, color: Colors.white))
          else if (searching) ...[
            Row(children: [
              const _Radar(),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Buscando repartidor', style: CraftType.body(size: 20, weight: FontWeight.w800, color: Colors.white)),
                const SizedBox(height: 4),
                Text(sim['ofrecido_a'] != null ? 'Ofreciendo tu pedido a ${sim['ofrecido_a']}…'
                    : 'Esperando que un repartidor se conecte…',
                  style: CraftType.body(size: 13.5, color: Colors.white.withValues(alpha: 0.85))),
              ])),
            ]),
          ] else ...[
            Text(estado == 'en_puerta' ? 'Tu repartidor llegó' : 'Llega en aprox.',
              style: CraftType.body(size: 15, color: Colors.white.withValues(alpha: 0.8))),
            Text(estado == 'en_puerta' ? 'Sal a recibirlo' : eta == null ? '—' : eta <= 0 ? 'Llegando' : '$eta min',
              style: CraftType.body(size: 46, weight: FontWeight.w800, color: Colors.white, height: 1.05)),
          ],
          const SizedBox(height: 10),
          Text('${sim['sucursal']?['nombre'] ?? ''} → ${sim['destino']?['etiqueta'] ?? ''}',
            style: CraftType.body(size: 12.5, color: Colors.white.withValues(alpha: 0.8))),
        ]),
      ),
      if (courier != null && !cancelled) ...[
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: context.craftSoft, borderRadius: BorderRadius.circular(18)),
          child: Row(children: [
            CircleAvatar(radius: 23, backgroundColor: colorOf(courier['color'] as String?),
              child: Text((courier['nombre'] as String).characters.first,
                style: CraftType.body(size: 18, weight: FontWeight.w800, color: Colors.white))),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(courier['nombre'] as String,
                style: CraftType.body(size: 16, weight: FontWeight.w800, color: context.craftText)),
              Text('Moto · placa ${courier['placa']} (simulada)',
                style: CraftType.body(size: 12.5, color: context.craftQuiet)),
            ])),
            IconButton(tooltip: 'Actualizar', onPressed: onRefresh,
              icon: Icon(Icons.refresh_rounded, color: context.craftText)),
          ]),
        ),
      ],
      if (codigo != null) ...[
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(18),
            border: Border.all(color: CraftPalette.copper, width: 1.5)),
          child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('CÓDIGO DE ENTREGA', style: CraftType.label(size: 11, color: CraftPalette.copper, spacing: 1)),
              const SizedBox(height: 4),
              Text('Díselo al repartidor cuando llegue.',
                style: CraftType.body(size: 13, color: context.craftQuiet)),
            ])),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(color: CraftPalette.petroleum, borderRadius: BorderRadius.circular(12)),
              child: Text(codigo, style: CraftType.body(size: 28, weight: FontWeight.w800, color: Colors.white)
                .copyWith(letterSpacing: 6)),
            ),
          ]),
        ),
      ],
      const SizedBox(height: 16),
      for (var i = 0; i < _steps.length; i++) _TimelineRow(
        text: _steps[i], done: i < _current, now: i == _current, last: i == _steps.length - 1),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: context.craftLine)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text('Total', style: CraftType.body(size: 15, weight: FontWeight.w700, color: context.craftText)),
            const Spacer(),
            Text(formatMxn((sim['total'] as num).toDouble()),
              style: CraftType.body(size: 17, weight: FontWeight.w800, color: context.craftText)),
          ]),
          const SizedBox(height: 4),
          Text((sim['articulos'] as List? ?? const []).join(' · '),
            style: CraftType.body(size: 12.5, color: context.craftQuiet)),
        ]),
      ),
      if (searching && onCancel != null) ...[
        const SizedBox(height: 14),
        OutlinedButton.icon(
          onPressed: cancelling ? null : onCancel,
          icon: const Icon(Icons.close_rounded),
          label: Text(cancelling ? 'Cancelando…' : 'Cancelar pedido'),
          style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFD64545),
            side: const BorderSide(color: Color(0xFFD64545)), minimumSize: const Size(0, 48)),
        ),
      ],
      const SizedBox(height: 14),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.info_outline_rounded, size: 16, color: context.craftQuiet),
        const SizedBox(width: 6),
        Expanded(child: Text('Simulación: repartidores, motos y rutas son ficticios; no hay GPS. '
          'El pedido, las existencias y cada etapa se guardan en la base de datos real.',
          style: CraftType.body(size: 12, color: context.craftQuiet))),
      ]),
    ]);
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(20)),
    child: Text(text, style: CraftType.label(size: 11, color: Colors.white, spacing: 0.2)),
  );
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({required this.text, required this.done, required this.now, required this.last});
  final String text;
  final bool done, now, last;

  @override
  Widget build(BuildContext context) {
    final color = done ? const Color(0xFF1B8449) : now ? CraftPalette.copper : context.craftLine;
    return IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(width: 26, child: Column(children: [
        Container(
          width: 16, height: 16, margin: const EdgeInsets.only(top: 3),
          decoration: BoxDecoration(
            shape: BoxShape.circle, color: done || now ? color : context.craftSurface,
            border: Border.all(color: color, width: 2),
            boxShadow: now ? [BoxShadow(color: CraftPalette.copper.withValues(alpha: 0.35), blurRadius: 8, spreadRadius: 2)] : null),
          child: done ? const Icon(Icons.check, size: 10, color: Colors.white) : null,
        ),
        if (!last) Expanded(child: Container(width: 2, color: done ? color : context.craftLine)),
      ])),
      const SizedBox(width: 8),
      Expanded(child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(text, style: CraftType.body(size: 14,
          weight: now ? FontWeight.w800 : FontWeight.w600,
          color: done || now ? context.craftText : context.craftQuiet)),
      )),
    ]));
  }
}

class _Radar extends StatefulWidget {
  const _Radar();
  @override
  State<_Radar> createState() => _RadarState();
}

class _RadarState extends State<_Radar> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat();

  @override
  void dispose() { _c.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => SizedBox.square(dimension: 56, child: AnimatedBuilder(
    animation: _c,
    builder: (_, __) => Stack(alignment: Alignment.center, children: [
      Container(width: 24 + 32 * _c.value, height: 24 + 32 * _c.value, decoration: BoxDecoration(
        shape: BoxShape.circle, border: Border.all(color: CraftPalette.mint.withValues(alpha: 1 - _c.value), width: 2))),
      Container(width: 24, height: 24, decoration: const BoxDecoration(color: CraftPalette.mint, shape: BoxShape.circle),
        child: const Icon(Icons.two_wheeler_rounded, size: 14, color: CraftPalette.petroleum)),
    ]),
  ));
}
