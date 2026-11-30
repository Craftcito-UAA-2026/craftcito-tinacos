import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../design/design_system.dart';
import '../design/money.dart';
import '../services/api_client.dart';
import '../state/app_state.dart';
import 'sim_map.dart';

/// Administración: flota en vivo, indicadores, controles del simulador y bitácora.
class AdminFleet extends StatefulWidget {
  const AdminFleet({super.key});

  @override
  State<AdminFleet> createState() => _AdminFleetState();
}

class _AdminFleetState extends State<AdminFleet> {
  Timer? _timer;
  Map<String, dynamic>? _data;
  String? _error;
  bool _off = false;
  bool _polling = false;
  bool _busy = false;
  String? _selected;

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
    super.dispose();
  }

  Future<void> _poll() async {
    if (_polling || !mounted) return;
    final app = context.read<AppState>();
    _polling = true;
    try {
      final data = await app.api.request('/v1/sim/flota', token: app.token);
      if (mounted && data is Map && data.containsKey('indicadores')) {
        setState(() { _data = Map<String, dynamic>.from(data); _off = false; _error = null; });
      }
    } on ApiFailure catch (e) {
      if (mounted) setState(() { _off = e.statusCode == 503; _error = e.message; });
    } catch (_) {
      // reintento en el siguiente segundo
    } finally {
      _polling = false;
    }
  }

  Future<void> _control(String accion, [Object? valor]) async {
    final app = context.read<AppState>();
    setState(() => _busy = true);
    try {
      final r = await app.api.request('/v1/sim/control', method: 'POST', token: app.token,
        body: {'accion': accion, if (valor != null) 'valor': valor});
      if (mounted && accion == 'cerrar_calle') {
        final calle = (r as Map)['cerrada'];
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
          calle == null ? 'No hay una calle que se pueda cerrar sin aislar el mapa' : 'Obra en $calle: se recalculan las rutas')));
      }
      if (accion == 'generar_pedido') await app.loadCatalog();
      await _poll();
    } on ApiFailure catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final map = context.watch<AppState>().simMap;
    if (_off) {
      return const Center(child: Padding(padding: EdgeInsets.all(24), child: Text(
        'El simulador de entregas está apagado en el servidor (SIM_ACTIVO=1 para activarlo).',
        textAlign: TextAlign.center)));
    }
    final d = _data;
    if (d == null || map == null) {
      return Center(child: _error != null ? Text(_error!) : const CircularProgressIndicator());
    }
    final wide = MediaQuery.sizeOf(context).width >= 1100;
    final mapBox = ClipRRect(borderRadius: BorderRadius.circular(18),
      child: SizedBox(height: wide ? 560 : 380, child: _map(map, d)));
    final side = _side(d);
    return ListView(padding: const EdgeInsets.all(18), children: [
      Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Flota en vivo', style: CraftType.body(size: 28, weight: FontWeight.w800)),
          Text('Pedidos reales de las tres zonas atendidos por repartidores ficticios.',
            style: CraftType.body(size: 13, color: CraftPalette.quiet)),
        ])),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(color: CraftPalette.petroleum, borderRadius: BorderRadius.circular(12)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text('Hora simulada ', style: CraftType.body(size: 12, color: const Color(0xFFA9BDC6))),
            Text('${d['hora']}', style: CraftType.body(size: 18, weight: FontWeight.w800, color: Colors.white)),
          ]),
        ),
      ]),
      if (d['error'] != null) ...[
        const SizedBox(height: 10),
        Text('Aviso de base de datos: ${d['error']}', style: const TextStyle(color: Color(0xFFB8301F))),
      ],
      const SizedBox(height: 14),
      if (wide)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 3, child: mapBox), const SizedBox(width: 16), Expanded(flex: 2, child: side)])
      else ...[mapBox, const SizedBox(height: 14), side],
      const SizedBox(height: 18),
      Wrap(spacing: 16, runSpacing: 16, children: [
        _section('Pedidos', _ordersTable(d), wide ? 760 : double.infinity),
        _section('Repartidores', _couriersTable(d), wide ? 470 : double.infinity),
        _section('Bitácora de eventos', _log(d), wide ? 470 : double.infinity),
      ]),
    ]);
  }

  Widget _map(SimMapData map, Map<String, dynamic> d) {
    final couriers = <SimCourierMark>[];
    final routes = <SimRoute>[];
    for (final c in (d['repartidores'] as List).cast<Map>()) {
      final color = colorOf(c['color'] as String?);
      final selected = _selected != null && c['pedido'] != null && _keyOf(c['pedido'] as String) == _selected;
      if (c['ruta'] != null) {
        routes.add(SimRoute(pointsOf(c['ruta']), color: color, width: selected ? 7 : 4,
          dashed: c['fase'] == 'a_sucursal', opacity: selected ? 1 : 0.75));
      }
      couriers.add(SimCourierMark(id: c['id'] as int, pos: pointOf(c), angle: (c['angulo'] as num).toDouble(),
        color: c['en_linea'] == true ? color : const Color(0xFF9AA9B1), label: c['nombre'] as String?,
        faded: c['en_linea'] != true, halo: c['fase'] != null));
    }
    final pins = <SimPin>[];
    for (final p in (d['pedidos'] as List).cast<Map>()) {
      if (!const {'buscando', 'a_sucursal', 'cargando', 'en_camino', 'en_puerta'}.contains(p['estado'])) continue;
      final selected = p['clave'] == _selected;
      pins.add(SimPin(pointOf(p['destino']), color: selected ? const Color(0xFFB8301F) : const Color(0xFFD26A5E),
        label: p['clave'] as String, small: !selected, pulse: selected));
    }
    return SimMapView(data: map, zones: true, couriers: couriers, routes: routes, pins: pins,
      closed: {for (final k in d['cerrados'] as List) k as int}, focus: SimMapData.city, minWidth: 900, padding: 0);
  }

  // "centro-90007" (repartidor) → "C-90007" (pedido)
  String _keyOf(String raw) {
    final parts = raw.split('-');
    return '${parts.first.substring(0, 1).toUpperCase()}-${parts.last}';
  }

  Widget _side(Map<String, dynamic> d) {
    final k = d['indicadores'] as Map;
    final closed = (d['cerrados'] as List).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      LayoutBuilder(builder: (context, c) => GridView.count(
        crossAxisCount: c.maxWidth >= 560 ? 4 : 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 8, crossAxisSpacing: 8,
        // Altura fija de ~74 px sin importar el ancho disponible.
        childAspectRatio: ((c.maxWidth - (c.maxWidth >= 560 ? 24 : 8)) / (c.maxWidth >= 560 ? 4 : 2)) / 74,
        children: [
          _Kpi('${k['pedidos_activos']}', 'pedidos activos'),
          _Kpi('${k['entregados']}', 'entregados'),
          _Kpi('${k['en_linea']}/${k['repartidores']}', 'repartidores en línea'),
          _Kpi(k['tiempo_promedio_min'] == null ? '—' : '${k['tiempo_promedio_min']} min', 'tiempo promedio'),
        ],
      )),
      const SizedBox(height: 8),
      _Kpi(formatMxn((k['ventas'] as num).toDouble()), 'ventas de los pedidos en la simulación'),
      const SizedBox(height: 12),
      Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('SIMULACIÓN', style: CraftType.label(size: 11, color: CraftPalette.quiet, spacing: 1)),
          Row(children: [
            const Text('Velocidad'),
            const SizedBox(width: 12),
            DropdownButton<int>(
              value: d['factor'] as int,
              items: const [
                DropdownMenuItem(value: 30, child: Text('×30')),
                DropdownMenuItem(value: 60, child: Text('×60')),
                DropdownMenuItem(value: 120, child: Text('×120')),
              ],
              onChanged: _busy ? null : (v) => _control('velocidad', v),
            ),
          ]),
          SwitchListTile(dense: true, contentPadding: EdgeInsets.zero,
            value: d['bots_aceptan'] == true, onChanged: _busy ? null : (v) => _control('bots_aceptan', v),
            title: const Text('Los repartidores simulados aceptan pedidos')),
          SwitchListTile(dense: true, contentPadding: EdgeInsets.zero,
            value: d['pedidos_automaticos'] == true, onChanged: _busy ? null : (v) => _control('pedidos_automaticos', v),
            title: const Text('Llegan pedidos automáticos (cliente demo)')),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(onPressed: _busy ? null : () => _control('generar_pedido'),
              icon: const Icon(Icons.add_shopping_cart_rounded, size: 18), label: const Text('Generar pedido'),
              style: FilledButton.styleFrom(backgroundColor: CraftPalette.copper)),
            OutlinedButton.icon(onPressed: _busy ? null : () => _control('cerrar_calle'),
              icon: const Icon(Icons.construction_rounded, size: 18), label: const Text('Cerrar una calle')),
            OutlinedButton(onPressed: _busy || closed == 0 ? null : () => _control('abrir_calles'),
              child: Text(closed == 0 ? 'Abrir calles' : 'Abrir calles ($closed)')),
          ]),
        ]))),
      const SizedBox(height: 8),
      Wrap(spacing: 12, runSpacing: 6, children: [
        _legend(CraftPalette.coral, 'Destino del pedido'),
        _legend(const Color(0xFF9AA9B1), 'Desconectado'),
        _legend(const Color(0xFFD64545), 'Calle cerrada'),
        for (final z in zoneColors.entries) _legend(z.value.withValues(alpha: 0.5), 'Zona ${z.key}'),
      ]),
      const SizedBox(height: 6),
      Text('Los pedidos generados son reales (cliente demo) y descuentan existencias.',
        style: CraftType.body(size: 12, color: CraftPalette.quiet)),
    ]);
  }

  Widget _legend(Color color, String text) => Row(mainAxisSize: MainAxisSize.min, children: [
    Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
    const SizedBox(width: 5),
    Text(text, style: CraftType.body(size: 12, color: CraftPalette.quiet)),
  ]);

  Widget _section(String title, Widget child, double width) => SizedBox(
    width: width == double.infinity ? null : width,
    child: Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title.toUpperCase(), style: CraftType.label(size: 11, color: CraftPalette.quiet, spacing: 1)),
        const SizedBox(height: 8),
        child,
      ]))),
  );

  Widget _ordersTable(Map<String, dynamic> d) {
    final orders = (d['pedidos'] as List).cast<Map>();
    if (orders.isEmpty) return const Text('Sin pedidos recientes. Genera uno o compra desde la tienda.');
    return SingleChildScrollView(scrollDirection: Axis.horizontal, child: DataTable(
      showCheckboxColumn: false, headingRowHeight: 34, dataRowMinHeight: 44, dataRowMaxHeight: 54,
      columns: const [DataColumn(label: Text('Pedido')), DataColumn(label: Text('Estado')),
        DataColumn(label: Text('Repartidor')), DataColumn(label: Text('Llega en')), DataColumn(label: Text('Total'))],
      rows: [for (final o in orders) DataRow(
        selected: o['clave'] == _selected,
        onSelectChanged: (_) => setState(() => _selected = _selected == o['clave'] ? null : o['clave'] as String),
        cells: [
          DataCell(Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(o['clave'] as String, style: const TextStyle(fontWeight: FontWeight.w800)),
            Text(o['cliente'] as String, style: CraftType.body(size: 11.5, color: CraftPalette.quiet)),
          ])),
          DataCell(_StateChip(o['estado'] as String, o['estado_texto'] as String)),
          DataCell(Text((o['repartidor'] as Map?)?['nombre'] as String? ?? (o['ofrecido_a'] != null ? '→ ${o['ofrecido_a']}' : '—'))),
          DataCell(Text(o['eta_min'] == null ? '—' : '${o['eta_min']} min')),
          DataCell(Text(formatMxn((o['total'] as num).toDouble()))),
        ])],
    ));
  }

  Widget _couriersTable(Map<String, dynamic> d) {
    final rows = (d['repartidores'] as List).cast<Map>();
    const texts = {'desconectado': 'Desconectado', 'en_entrega': 'En entrega', 'con_oferta': 'Con oferta', 'disponible': 'Disponible'};
    return Column(children: [
      for (final c in rows) ListTile(
        dense: true, contentPadding: EdgeInsets.zero,
        leading: CircleAvatar(radius: 14, backgroundColor: c['en_linea'] == true ? colorOf(c['color'] as String?) : const Color(0xFF9AA9B1),
          child: Text((c['nombre'] as String).characters.first, style: const TextStyle(color: Colors.white, fontSize: 12))),
        title: Text('${c['nombre']}${c['bot'] == true ? ' · simulado' : ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text('${texts[c['estado']] ?? c['estado']}${c['pedido'] != null ? ' · ${_keyOf(c['pedido'] as String)}' : ''}'),
        trailing: Text('${c['entregas']} entregas'),
      ),
    ]);
  }

  Widget _log(Map<String, dynamic> d) {
    final lines = (d['bitacora'] as List).cast<Map>();
    if (lines.isEmpty) return const Text('Sin eventos todavía.');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final l in lines.take(14))
        Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Text.rich(TextSpan(children: [
          TextSpan(text: '${l['hora']}  ', style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF07566E))),
          TextSpan(text: l['mensaje'] as String),
        ]), style: CraftType.body(size: 13))),
    ]);
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi(this.value, this.label);
  final String value, label;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(color: Colors.white, border: Border.all(color: CraftPalette.line),
      borderRadius: BorderRadius.circular(14)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
      FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
        child: Text(value, style: CraftType.body(size: 22, weight: FontWeight.w800))),
      Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: CraftType.body(size: 12, color: CraftPalette.quiet)),
    ]),
  );
}

class _StateChip extends StatelessWidget {
  const _StateChip(this.state, this.text);
  final String state, text;
  @override
  Widget build(BuildContext context) {
    final color = switch (state) {
      'buscando' => const Color(0xFF8A5D00),
      'a_sucursal' || 'cargando' => const Color(0xFF07566E),
      'en_camino' || 'en_puerta' => const Color(0xFF1B8449),
      'cancelado' => const Color(0xFFB8301F),
      _ => CraftPalette.quiet,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
      child: Text(text, style: CraftType.label(size: 11, color: color, spacing: 0.1)),
    );
  }
}
