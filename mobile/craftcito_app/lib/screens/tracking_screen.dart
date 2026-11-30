import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../design/design_system.dart';
import '../design/reduced_motion.dart';
import '../sim/order_tracking_sim.dart';
import '../state/app_state.dart';

/// Minutos estimados de entrega con el pedido recién asignado (dato ilustrativo).
const _estimatedMinutes = 45;

/// Etapas visibles para el cliente, en orden.
const _steps = [
  (Icons.search_rounded, 'Buscando'),
  (Icons.person_pin_circle_rounded, 'Asignado'),
  (Icons.warehouse_rounded, 'Al almacén'),
  (Icons.inventory_2_rounded, 'Recogido'),
  (Icons.two_wheeler_rounded, 'En camino'),
  (Icons.home_rounded, 'Entregado'),
];

/// Etapa del API (la marca el repartidor) → paso visible.
int stepIndex(String? stage, double progress) => switch (stage) {
  'sin_asignar' || 'buscando' => 0,
  'asignado' => 1,
  'aceptado' || 'al_almacen' => 2,
  'semaforo' => progress < 0.5 ? 2 : 4,
  'recogido' || 'recogida' => 3,
  'en_ruta' => 4,
  'entregado' => 5,
  _ => 0,
};

/// Minutos restantes estimados según el avance (no es un cálculo de GPS).
int estimatedMinutes(double progress) =>
    (_estimatedMinutes * (1 - progress.clamp(0, 1))).ceil().clamp(1, _estimatedMinutes);

class TrackingScreen extends StatefulWidget {
  const TrackingScreen({super.key});
  @override
  State<TrackingScreen> createState() => _TrackingScreenState();
}

class _TrackingScreenState extends State<TrackingScreen> {
  Timer? timer;
  Map<String, dynamic>? tracking;
  String? statusError;
  bool working = false;
  String? _trackingKey;
  LatLng? _previousDriver;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = context.watch<AppState>();
    final key = '${state.token}/${state.lastOrderZone}/${state.lastOrderId}';
    if (_trackingKey != key) {
      _trackingKey = key;
      tracking = null;
      statusError = null;
      _previousDriver = null;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => fetch());
    // Cada 1.5 s: el mapa interpola entre lecturas para que el movimiento sea continuo.
    timer = Timer.periodic(const Duration(milliseconds: 1500), (_) => fetch());
  }

  Future<void> fetch() async {
    if (!mounted || working) return;
    final state = context.read<AppState>();
    if (state.token == null || state.lastOrderId == null) return;
    final requestedKey = '${state.token}/${state.lastOrderZone}/${state.lastOrderId}';
    working = true;
    try {
      final data = await state.api.request(
        '/v1/orders/${state.lastOrderZone}/${state.lastOrderId}/tracking', token: state.token);
      if (mounted && requestedKey == _trackingKey) {
        setState(() {
          _previousDriver = _driverOf(tracking) ?? _previousDriver;
          tracking = Map<String, dynamic>.from(data as Map);
          statusError = null;
        });
      }
    } catch (e) {
      if (mounted && requestedKey == _trackingKey) setState(() => statusError = e.toString());
    } finally {
      working = false;
    }
  }

  bool _cancelling = false;

  Future<void> _cancel() async {
    final state = context.read<AppState>();
    final ok = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
      title: const Text('¿Cancelar el pedido?'),
      content: const Text('Solo es posible mientras ningún repartidor lo haya aceptado. '
        'Las existencias regresan a la sucursal.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('No')),
        FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Sí, cancelar')),
      ],
    ));
    if (ok != true || !mounted) return;
    setState(() => _cancelling = true);
    try {
      await state.api.request('/v1/orders/${state.lastOrderZone}/${state.lastOrderId}/cancel',
        method: 'POST', token: state.token);
      await state.loadCatalog();
      await fetch();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  static LatLng? _driverOf(Map<String, dynamic>? data) {
    final latitude = (data?['latitude'] as num?)?.toDouble();
    final longitude = (data?['longitude'] as num?)?.toDouble();
    return latitude != null && longitude != null ? LatLng(latitude, longitude) : null;
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    if (state.lastOrderId == null) {
      return const _EmptyTracking(icon: Icons.shopping_bag_outlined,
        text: 'Cuando hagas un pedido, aquí verás al repartidor llegar.');
    }
    if (state.token == null) {
      return const _EmptyTracking(icon: Icons.lock_outline_rounded, text: 'Inicia sesión para seguir tu pedido.');
    }
    final sim = tracking?['sim'];
    if (sim is Map) {
      final map = state.simMap;
      if (map == null) {
        state.ensureSimMap();
      } else {
        return SimOrderTracking(sim: Map<String, dynamic>.from(sim), map: map, onRefresh: fetch,
          onCancel: _cancel, cancelling: _cancelling);
      }
    }
    final route = (tracking?['route'] as List?)?.map((e) {
      final point = Map<String, dynamic>.from(e as Map);
      return LatLng((point['lat'] as num).toDouble(), (point['lon'] as num).toDouble());
    }).toList() ?? <LatLng>[];
    final driver = _driverOf(tracking);
    final progress = (tracking?['progress'] as num?)?.toDouble() ?? 0;
    final stage = tracking?['stage']?.toString();
    final step = stepIndex(stage, progress);
    final delivered = stage == 'entregado';
    final pickup = (tracking?['pickup_index'] as num?)?.toInt() ?? 3;
    final wide = MediaQuery.sizeOf(context).width >= 900;

    final panel = _StatusPanel(
      orderLabel: 'Pedido #${state.lastOrderId} · ${state.lastOrderZone?.toUpperCase() ?? ''}',
      message: tracking?['message']?.toString() ?? 'Conectando con el repartidor ficticio…',
      minutes: estimatedMinutes(progress),
      searching: step == 0,
      delivered: delivered,
      progress: progress,
      step: step,
      error: statusError,
      onRefresh: fetch,
    );
    final map = route.isEmpty
        ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (statusError == null) const CircularProgressIndicator(),
            const SizedBox(height: 12),
            Text(statusError != null ? 'No se pudo cargar el recorrido.' : 'Cargando recorrido…',
              style: CraftType.body(color: context.craftQuiet)),
          ]))
        : _RouteMap(route: route, pickup: pickup, from: _previousDriver ?? driver, to: driver,
            progress: progress, delivered: delivered);

    if (wide) {
      return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(width: 420, child: ColoredBox(color: context.craftSurface,
          child: SingleChildScrollView(child: panel))),
        Expanded(child: ClipRRect(child: map)),
      ]);
    }
    return Column(children: [
      Expanded(child: map),
      ConstrainedBox(constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.55),
        child: SingleChildScrollView(child: panel)),
    ]);
  }
}

class _EmptyTracking extends StatelessWidget {
  const _EmptyTracking({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Center(child: Padding(
    padding: const EdgeInsets.all(28),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 96, height: 96,
        decoration: const BoxDecoration(gradient: CraftPalette.brandGradient, shape: BoxShape.circle),
        child: const Icon(Icons.delivery_dining_rounded, color: Colors.white, size: 50)),
      const SizedBox(height: 18),
      Icon(icon, color: context.craftQuiet),
      const SizedBox(height: 8),
      Text(text, textAlign: TextAlign.center, style: CraftType.body(size: 16, color: context.craftText)),
    ]),
  ));
}

class _StatusPanel extends StatelessWidget {
  const _StatusPanel({
    required this.orderLabel, required this.message, required this.minutes,
    required this.searching, required this.delivered, required this.progress, required this.step,
    required this.error, required this.onRefresh,
  });
  final String orderLabel, message;
  final int minutes;
  final bool searching;
  final bool delivered;
  final double progress;
  final int step;
  final String? error;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final motion = craftMotion(context, 600);
    return Container(
      color: context.craftSurface,
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Tarjeta principal con la cuenta regresiva.
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: delivered
                ? const LinearGradient(colors: [Color(0xFF1FB26B), Color(0xFF128A52)])
                : const LinearGradient(colors: [CraftPalette.petroleum, Color(0xFF0E4E59)]),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(orderLabel, style: CraftType.label(size: 11, color: CraftPalette.mint, spacing: 1)),
            const SizedBox(height: 8),
            Text(delivered ? '¡Entregado!' : searching ? 'Buscando repartidor' : 'Llega en aprox.',
              style: CraftType.body(size: 15, color: Colors.white.withValues(alpha: 0.8))),
            if (delivered)
              const Icon(Icons.check_circle_rounded, color: Colors.white, size: 56)
            else if (searching)
              const Padding(padding: EdgeInsets.symmetric(vertical: 12),
                child: SizedBox(width: 160, child: LinearProgressIndicator(
                  color: CraftPalette.mint, backgroundColor: Color(0x33FFFFFF))))
            else
              AnimatedSwitcher(
                duration: craftMotion(context, 250),
                transitionBuilder: (child, a) => FadeTransition(opacity: a, child: child),
                child: Text('$minutes min', key: ValueKey(minutes),
                  style: CraftType.body(size: 54, weight: FontWeight.w800, color: Colors.white, height: 1.05)),
              ),
            const SizedBox(height: 6),
            Text(message, style: CraftType.body(size: 15, weight: FontWeight.w700, color: Colors.white)),
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Stack(children: [
                Container(height: 10, color: Colors.white.withValues(alpha: 0.18)),
                TweenAnimationBuilder<double>(
                  tween: Tween(end: progress.clamp(0, 1)),
                  duration: motion,
                  curve: Curves.easeOutCubic,
                  builder: (_, value, __) => FractionallySizedBox(
                    widthFactor: value,
                    child: Container(height: 10, decoration: const BoxDecoration(
                      gradient: LinearGradient(colors: [CraftPalette.mint, CraftPalette.aqua]))),
                  ),
                ),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 18),
        _Stepper(step: step),
        const SizedBox(height: 16),
        // Tarjeta del repartidor ficticio.
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: context.craftSoft, borderRadius: BorderRadius.circular(18)),
          child: Row(children: [
            Container(width: 48, height: 48,
              decoration: const BoxDecoration(color: CraftPalette.sun, shape: BoxShape.circle),
              child: const Icon(Icons.two_wheeler_rounded, color: CraftPalette.petroleum)),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('SIM-001', style: CraftType.body(size: 15, weight: FontWeight.w800, color: context.craftText)),
              Text('Repartidor ficticio · Moto de demostración',
                style: CraftType.body(size: 12.5, color: context.craftQuiet)),
            ])),
            IconButton(tooltip: 'Actualizar', onPressed: onRefresh,
              icon: Icon(Icons.refresh_rounded, color: context.craftText)),
          ]),
        ),
        if (error != null) ...[
          const SizedBox(height: 10),
          Text('No se pudo actualizar: $error', style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
        const SizedBox(height: 12),
        Row(children: [
          Icon(Icons.info_outline_rounded, size: 16, color: context.craftQuiet),
          const SizedBox(width: 6),
          Expanded(child: Text('Simulación: no hay conductor real ni GPS en vivo; el tiempo es una estimación ilustrativa. La evidencia la adjunta el repartidor asignado.',
            style: CraftType.body(size: 12, color: context.craftQuiet))),
        ]),
      ]),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({required this.step});
  final int step;

  @override
  Widget build(BuildContext context) {
    final duration = craftMotion(context, 350);
    return Row(children: [
      for (var i = 0; i < _steps.length; i++) ...[
        Expanded(child: Column(children: [
          AnimatedContainer(
            duration: duration,
            width: i == step ? 44 : 36, height: i == step ? 44 : 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: i <= step ? CraftPalette.brandGradient : null,
              color: i <= step ? null : context.craftSoft,
              boxShadow: i == step
                  ? [BoxShadow(color: CraftPalette.copper.withValues(alpha: 0.45), blurRadius: 14)] : const [],
            ),
            child: Icon(i < step ? Icons.check_rounded : _steps[i].$1, size: i == step ? 22 : 18,
              color: i <= step ? Colors.white : context.craftQuiet),
          ),
          const SizedBox(height: 6),
          Text(_steps[i].$2, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: CraftType.body(size: 10.5, weight: i == step ? FontWeight.w800 : FontWeight.w600,
              color: i <= step ? context.craftText : context.craftQuiet)),
        ])),
      ],
    ]);
  }
}

class _RouteMap extends StatelessWidget {
  const _RouteMap({required this.route, required this.pickup, required this.from, required this.to,
    required this.progress, required this.delivered});
  final List<LatLng> route;
  final int pickup;
  final LatLng? from, to;
  final double progress;
  final bool delivered;

  @override
  Widget build(BuildContext context) {
    final bounds = LatLngBounds.fromPoints(route);
    return FlutterMap(
      options: MapOptions(
        initialCameraFit: CameraFit.bounds(bounds: bounds, padding: const EdgeInsets.all(60)),
        interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
      ),
      children: [
        TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'mx.uaa.craftcito'),
        PolylineLayer(polylines: [
          Polyline(points: route, strokeWidth: 6, color: CraftPalette.petroleum.withValues(alpha: 0.35),
            pattern: const StrokePattern.dotted()),
          if (to != null)
            Polyline(points: _traveled(route, to!), strokeWidth: 7, color: CraftPalette.copper,
              borderStrokeWidth: 2, borderColor: Colors.white),
        ]),
        MarkerLayer(markers: [
          Marker(point: route[pickup.clamp(0, route.length - 1)], width: 46, height: 46,
            child: const _Pin(icon: Icons.warehouse_rounded, color: CraftPalette.sun)),
          Marker(point: route.last, width: 70, height: 70,
            child: _PulsingPin(active: !delivered)),
        ]),
        if (to != null)
          TweenAnimationBuilder<LatLng>(
            tween: _LatLngTween(begin: from ?? to!, end: to!),
            duration: craftMotion(context, 2800),
            curve: Curves.linear,
            builder: (_, position, __) => MarkerLayer(markers: [
              Marker(point: position, width: 56, height: 56, child: const _Rider()),
            ]),
          ),
        const RichAttributionWidget(attributions: [TextSourceAttribution('© OpenStreetMap contributors')]),
      ],
    );
  }

  /// Parte de la ruta ya recorrida: puntos hasta el más cercano al repartidor.
  static List<LatLng> _traveled(List<LatLng> route, LatLng driver) {
    var nearest = 0;
    var best = double.infinity;
    for (var i = 0; i < route.length; i++) {
      final d = (route[i].latitude - driver.latitude).abs() + (route[i].longitude - driver.longitude).abs();
      if (d < best) { best = d; nearest = i; }
    }
    return [...route.take(nearest + 1), driver];
  }
}

class _LatLngTween extends Tween<LatLng> {
  _LatLngTween({required LatLng begin, required LatLng end}) : super(begin: begin, end: end);
  @override
  LatLng lerp(double t) => LatLng(
    begin!.latitude + (end!.latitude - begin!.latitude) * t,
    begin!.longitude + (end!.longitude - begin!.longitude) * t);
}

class _Rider extends StatelessWidget {
  const _Rider();
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: Colors.white, shape: BoxShape.circle,
      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.3), blurRadius: 10, offset: const Offset(0, 4))],
    ),
    padding: const EdgeInsets.all(4),
    child: Container(
      decoration: const BoxDecoration(gradient: CraftPalette.brandGradient, shape: BoxShape.circle),
      child: const Icon(Icons.two_wheeler_rounded, color: Colors.white, size: 26),
    ),
  );
}

class _Pin extends StatelessWidget {
  const _Pin({required this.icon, required this.color});
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(color: color, shape: BoxShape.circle,
      border: Border.all(color: Colors.white, width: 3),
      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 8)]),
    child: Icon(icon, color: CraftPalette.petroleum, size: 22),
  );
}

/// Destino con un anillo que late mientras el pedido viene en camino.
class _PulsingPin extends StatefulWidget {
  const _PulsingPin({required this.active});
  final bool active;
  @override
  State<_PulsingPin> createState() => _PulsingPinState();
}

class _PulsingPinState extends State<_PulsingPin> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.active && !reduceCraftMotion(context)) {
      if (!_c.isAnimating) _c.repeat();
    } else {
      _c.stop();
    }
  }

  @override
  void dispose() { _c.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, child) => Stack(alignment: Alignment.center, children: [
      if (widget.active)
        Container(
          width: 24 + 46 * _c.value, height: 24 + 46 * _c.value,
          decoration: BoxDecoration(shape: BoxShape.circle,
            color: CraftPalette.coral.withValues(alpha: 0.35 * (1 - _c.value))),
        ),
      child!,
    ]),
    child: const _Pin(icon: Icons.home_rounded, color: CraftPalette.coral),
  );
}
