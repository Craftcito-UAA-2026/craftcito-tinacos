import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../design/design_system.dart';
import '../design/money.dart';
import '../services/api_client.dart';
import '../state/app_state.dart';
import 'sim_map.dart';

/// Panel del repartidor en el simulador: conexión, ofertas, navegación y entrega con código.
class DriverSimPanel extends StatefulWidget {
  const DriverSimPanel({super.key, this.onDelivered});
  final VoidCallback? onDelivered;

  @override
  State<DriverSimPanel> createState() => _DriverSimPanelState();
}

class _DriverSimPanelState extends State<DriverSimPanel> {
  Timer? _timer;
  Map<String, dynamic>? _state;
  bool _off = false;          // el simulador está apagado en el servidor
  String? _notice;
  String? _error;
  bool _busy = false;
  bool _polling = false;
  bool _unreachable = false;  // el servidor no respondió (se reintenta solo)
  final _pin = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AppState>().ensureSimMap();
      _poll();
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _poll());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pin.dispose();
    super.dispose();
  }

  Future<void> _poll() async {
    if (_polling || !mounted) return;
    final app = context.read<AppState>();
    if (app.token == null) return;
    _polling = true;
    try {
      final data = await app.api.request('/v1/driver/sim', token: app.token);
      if (!mounted) return;
      if (data is! Map || !data.containsKey('en_linea')) {
        setState(() => _off = true);
        return;
      }
      setState(() { _state = Map<String, dynamic>.from(data); _off = false; _notice = null; _unreachable = false; });
    } on ApiFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _off = e.statusCode == 503;
        _notice = e.statusCode == 409 ? e.message : null;
        _unreachable = e.statusCode == null || e.statusCode! >= 500;
      });
    } catch (_) {
      if (mounted) setState(() => _unreachable = true);
    } finally {
      _polling = false;
    }
  }

  Future<void> _post(String path, Map<String, dynamic> body, {String? success}) async {
    final app = context.read<AppState>();
    setState(() { _busy = true; _error = null; });
    try {
      await app.api.request(path, method: 'POST', token: app.token, body: body);
      if (success != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(success)));
      }
      await _poll();
    } on ApiFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deliver() async {
    await _post('/v1/driver/sim/entregar', {'codigo': _pin.text.trim()}, success: 'Entrega confirmada');
    if (_error == null) {
      _pin.clear();
      widget.onDelivered?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_off) return const SizedBox.shrink();
    final map = context.watch<AppState>().simMap;
    final s = _state;
    if (s == null || map == null) {
      return Card(child: Padding(padding: const EdgeInsets.all(18), child: Row(children: [
        _unreachable
            ? const Icon(Icons.cloud_off_rounded, color: CraftPalette.quiet)
            : const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.4)),
        const SizedBox(width: 12),
        Expanded(child: Text(_notice ?? (_unreachable
          ? 'El simulador de entregas no respondió; se reintenta solo.'
          : 'Conectando con el simulador de entregas…'))),
      ])));
    }
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final mapBox = ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(height: wide ? 460 : 300, child: _map(map, s)),
    );
    final side = _side(context, s);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: const EdgeInsets.all(14), child: wide
        ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(flex: 6, child: mapBox), const SizedBox(width: 16), Expanded(flex: 5, child: side)])
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [mapBox, const SizedBox(height: 14), side])),
    );
  }

  Widget _map(SimMapData map, Map<String, dynamic> s) {
    final me = pointOf(s);
    final routes = <SimRoute>[];
    final pins = <SimPin>[];
    final focus = <Offset>[me];
    final job = s['trabajo'] as Map?;
    final offer = s['oferta'] as Map?;
    if (job != null) {
      final order = job['pedido'] as Map;
      final dest = pointOf(order['destino']);
      final branch = pointOf(order['sucursal']);
      final fase = job['fase'];
      if (fase == 'a_sucursal') {
        routes.add(SimRoute(pointsOf(s['ruta']), color: const Color(0xFF0B6E8C)));
        routes.add(SimRoute(pointsOf(order['tramo_pendiente']), color: const Color(0xFF1B8449),
          width: 4, dashed: true, opacity: 0.5));
        focus.addAll([branch, dest]);
      } else {
        routes.add(SimRoute(pointsOf(s['ruta']), color: const Color(0xFF1B8449)));
        focus.add(dest);
      }
      pins.add(SimPin(dest, color: CraftPalette.coral, label: 'Cliente', pulse: true));
    } else if (offer != null) {
      final order = offer['pedido'] as Map;
      routes.add(SimRoute(pointsOf(offer['vista_previa']), color: const Color(0xFF0B6E8C),
        width: 5, dashed: true, opacity: 0.9));
      pins.add(SimPin(pointOf(order['destino']), color: CraftPalette.coral, label: 'Cliente'));
      focus.addAll([pointOf(order['sucursal']), pointOf(order['destino'])]);
    }
    return SimMapView(
      data: map, routes: routes, pins: pins, focus: focus,
      minWidth: job == null && offer == null ? 330 : 240, padding: job == null && offer == null ? 0 : 60,
      couriers: [SimCourierMark(id: s['id'] as int, pos: me, angle: (s['angulo'] as num).toDouble(),
        color: s['en_linea'] == true ? colorOf(s['color'] as String?) : const Color(0xFF9AA9B1),
        label: s['nombre'] as String?, halo: true)],
    );
  }

  Widget _side(BuildContext context, Map<String, dynamic> s) {
    final online = s['en_linea'] == true;
    final job = s['trabajo'] as Map?;
    final offer = s['oferta'] as Map?;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        CircleAvatar(radius: 22, backgroundColor: colorOf(s['color'] as String?),
          child: Text((s['nombre'] as String).characters.first,
            style: CraftType.body(size: 18, weight: FontWeight.w800, color: Colors.white))),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(s['nombre'] as String, style: CraftType.body(size: 17, weight: FontWeight.w800)),
          Text('Moto · ${s['placa']} · ubicación simulada', style: CraftType.body(size: 12.5, color: CraftPalette.quiet)),
        ])),
        _Chip(online ? 'En línea' : 'Desconectado', online ? const Color(0xFF1B8449) : CraftPalette.quiet),
      ]),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: _Kpi('${s['entregas']}', 'entregas hoy')),
        const SizedBox(width: 10),
        Expanded(child: _Kpi(formatMxn((s['ganancia'] as num).toDouble()), 'ganancia simulada')),
      ]),
      const SizedBox(height: 14),
      if (!online) ...[
        _Box(child: Column(children: [
          const Icon(Icons.power_settings_new_rounded, size: 34, color: CraftPalette.quiet),
          const SizedBox(height: 6),
          Text('Estás desconectado', style: CraftType.body(size: 16, weight: FontWeight.w800)),
          Text('Conéctate para recibir pedidos cuando un cliente confirme uno.', textAlign: TextAlign.center,
            style: CraftType.body(size: 13, color: CraftPalette.quiet)),
        ])),
        const SizedBox(height: 12),
        FilledButton.icon(onPressed: _busy ? null : () => _post('/v1/driver/sim/conexion', {'en_linea': true}),
          icon: const Icon(Icons.power_rounded), label: const Text('Conectarme'),
          style: FilledButton.styleFrom(backgroundColor: CraftPalette.copper)),
      ] else if (offer != null)
        _offer(offer)
      else if (job != null)
        _job(job)
      else ...[
        _Box(highlight: true, child: Column(children: [
          const _Pulse(),
          const SizedBox(height: 8),
          Text('Esperando pedidos', style: CraftType.body(size: 16, weight: FontWeight.w800)),
          Text('Te avisamos en cuanto un cliente confirme un pedido cerca de ti.', textAlign: TextAlign.center,
            style: CraftType.body(size: 13, color: CraftPalette.quiet)),
        ])),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: s['auto_aceptar'] == true,
          onChanged: _busy ? null : (v) => _post('/v1/driver/sim/auto', {'activo': v}),
          title: const Text('Aceptar pedidos automáticamente'),
        ),
        OutlinedButton(onPressed: _busy ? null : () => _post('/v1/driver/sim/conexion', {'en_linea': false}),
          child: const Text('Desconectarme')),
      ],
      if (_error != null) ...[
        const SizedBox(height: 10),
        Container(padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: const Color(0xFFFADFDA), borderRadius: BorderRadius.circular(10)),
          child: Text(_error!, style: CraftType.body(size: 13.5, weight: FontWeight.w700, color: const Color(0xFFB8301F)))),
      ],
    ]);
  }

  Widget _offer(Map offer) {
    final order = offer['pedido'] as Map;
    final seconds = offer['segundos'] as int;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Box(highlight: true, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text('NUEVO PEDIDO', style: CraftType.label(size: 12, color: CraftPalette.copperDark, spacing: 1))),
          SizedBox.square(dimension: 46, child: Stack(alignment: Alignment.center, children: [
            CircularProgressIndicator(value: seconds / 20, strokeWidth: 4, color: const Color(0xFFD64545),
              backgroundColor: const Color(0x33D64545)),
            Text('$seconds', style: CraftType.body(size: 16, weight: FontWeight.w800, color: const Color(0xFFD64545))),
          ])),
        ]),
        const SizedBox(height: 6),
        _Line('Recoger en', (order['sucursal'] as Map)['nombre'] as String),
        Text('A ${offer['a_sucursal']} de ti', style: CraftType.body(size: 12.5, color: CraftPalette.quiet)),
        const SizedBox(height: 6),
        _Line('Entregar en', (order['destino'] as Map)['etiqueta'] as String),
        Text('Trayecto con carga: ${offer['con_carga']}', style: CraftType.body(size: 12.5, color: CraftPalette.quiet)),
        const SizedBox(height: 6),
        Text((order['articulos'] as List).join(' · '), style: CraftType.body(size: 13)),
        const Divider(height: 18),
        _Line('Ganancia', formatMxn((offer['ganancia'] as num).toDouble()), big: true),
      ])),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: OutlinedButton(
          onPressed: _busy ? null : () => _post('/v1/driver/sim/oferta', {'aceptar': false}),
          style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFD64545),
            side: const BorderSide(color: Color(0xFFD64545)), minimumSize: const Size(0, 50)),
          child: const Text('Rechazar'))),
        const SizedBox(width: 10),
        Expanded(child: FilledButton(
          onPressed: _busy ? null : () => _post('/v1/driver/sim/oferta', {'aceptar': true}, success: 'Pedido aceptado'),
          style: FilledButton.styleFrom(backgroundColor: CraftPalette.copper, minimumSize: const Size(0, 50)),
          child: const Text('Aceptar'))),
      ]),
    ]);
  }

  Widget _job(Map job) {
    final order = job['pedido'] as Map;
    final fase = job['fase'] as String;
    final nav = job['navegacion'] as Map?;
    final steps = (job['pasos'] as List?) ?? const [];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (nav != null)
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: CraftPalette.petroleum, borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            SizedBox(width: 46, child: Text(nav['icono'] as String, textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 34, color: Colors.white, height: 1))),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(nav['texto'] as String, style: CraftType.body(size: 16.5, weight: FontWeight.w800, color: Colors.white, height: 1.2)),
              Text(nav['distancia'] as String, style: CraftType.body(size: 13, color: const Color(0xFFA9BDC6))),
            ])),
          ]),
        ),
      const SizedBox(height: 12),
      _Box(highlight: fase == 'cargando' || fase == 'en_puerta', child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: switch (fase) {
          'a_sucursal' => [
            Text('PASO 1 DE 2 · RECOGER', style: CraftType.label(size: 11, color: CraftPalette.quiet, spacing: 1)),
            Text((order['sucursal'] as Map)['nombre'] as String, style: CraftType.body(size: 16, weight: FontWeight.w800)),
            Text((order['articulos'] as List).join(' · '), style: CraftType.body(size: 13, color: CraftPalette.quiet)),
          ],
          'cargando' => [
            Text('CARGANDO', style: CraftType.label(size: 11, color: CraftPalette.copperDark, spacing: 1)),
            Text('Subiendo el material a la moto…', style: CraftType.body(size: 16, weight: FontWeight.w800)),
            const SizedBox(height: 8),
            const LinearProgressIndicator(color: CraftPalette.copper),
          ],
          'en_camino' => [
            Text('PASO 2 DE 2 · ENTREGAR', style: CraftType.label(size: 11, color: CraftPalette.quiet, spacing: 1)),
            Text(order['cliente'] as String, style: CraftType.body(size: 16, weight: FontWeight.w800)),
            Text((order['destino'] as Map)['etiqueta'] as String, style: CraftType.body(size: 13, color: CraftPalette.quiet)),
          ],
          _ => [
            Text('LLEGASTE CON EL CLIENTE', style: CraftType.label(size: 11, color: CraftPalette.copperDark, spacing: 1)),
            Text('Pide el código de 4 dígitos', style: CraftType.body(size: 16, weight: FontWeight.w800)),
            const SizedBox(height: 10),
            Row(children: [
              SizedBox(width: 130, child: TextField(
                controller: _pin,
                keyboardType: TextInputType.number,
                maxLength: 4,
                textAlign: TextAlign.center,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: CraftType.body(size: 24, weight: FontWeight.w800).copyWith(letterSpacing: 6),
                decoration: const InputDecoration(counterText: '', hintText: '····'),
                onSubmitted: (_) => _deliver(),
              )),
              const SizedBox(width: 10),
              Expanded(child: FilledButton(
                onPressed: _busy ? null : _deliver,
                style: FilledButton.styleFrom(backgroundColor: CraftPalette.copper, minimumSize: const Size(0, 54)),
                child: const Text('Confirmar entrega'))),
            ]),
            const SizedBox(height: 6),
            Text('El cliente ve el código en su pantalla de seguimiento.',
              style: CraftType.body(size: 12, color: CraftPalette.quiet)),
          ],
        })),
      if (steps.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text('RUTA', style: CraftType.label(size: 11, color: CraftPalette.quiet, spacing: 1)),
        const SizedBox(height: 4),
        for (final (i, step) in steps.indexed)
          Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Text(
            '${i + 1}. ${(step as Map)['texto']} · ${step['distancia']}',
            style: CraftType.body(size: 13, color: i == 0 ? CraftPalette.ink : CraftPalette.quiet,
              weight: i == 0 ? FontWeight.w700 : FontWeight.w500))),
      ],
      const SizedBox(height: 8),
      Text('Termina la entrega para poder desconectarte. Ganancia de este pedido: '
        '${formatMxn((job['ganancia'] as num).toDouble())} (simulada).',
        style: CraftType.body(size: 12, color: CraftPalette.quiet)),
    ]);
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi(this.value, this.label);
  final String value, label;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(border: Border.all(color: CraftPalette.line), borderRadius: BorderRadius.circular(14)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(value, style: CraftType.body(size: 22, weight: FontWeight.w800)),
      Text(label, style: CraftType.body(size: 12, color: CraftPalette.quiet)),
    ]),
  );
}

class _Box extends StatelessWidget {
  const _Box({required this.child, this.highlight = false});
  final Widget child;
  final bool highlight;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: highlight ? CraftPalette.parchment : Colors.white,
      border: Border.all(color: highlight ? CraftPalette.copper : CraftPalette.line),
      borderRadius: BorderRadius.circular(16)),
    child: child,
  );
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value, {this.big = false});
  final String label, value;
  final bool big;
  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(label, style: CraftType.body(size: big ? 16 : 14, weight: big ? FontWeight.w800 : FontWeight.w500)),
    const SizedBox(width: 10),
    Expanded(child: Text(value, textAlign: TextAlign.right,
      style: CraftType.body(size: big ? 18 : 14, weight: FontWeight.w800))),
  ]);
}

class _Chip extends StatelessWidget {
  const _Chip(this.text, this.color);
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
    child: Text(text, style: CraftType.label(size: 11.5, color: color, spacing: 0.2)),
  );
}

class _Pulse extends StatefulWidget {
  const _Pulse();
  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat();
  @override
  void dispose() { _c.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => SizedBox.square(dimension: 64, child: AnimatedBuilder(
    animation: _c,
    builder: (_, __) => Stack(alignment: Alignment.center, children: [
      Container(width: 30 + 34 * _c.value, height: 30 + 34 * _c.value, decoration: BoxDecoration(shape: BoxShape.circle,
        border: Border.all(color: CraftPalette.copper.withValues(alpha: 1 - _c.value), width: 2))),
      Container(width: 30, height: 30, decoration: const BoxDecoration(color: CraftPalette.copper, shape: BoxShape.circle),
        child: const Icon(Icons.two_wheeler_rounded, size: 18, color: Colors.white)),
    ]),
  ));
}
