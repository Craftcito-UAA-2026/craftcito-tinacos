import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import '../state/app_state.dart';
import '../design/design_system.dart';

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

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = context.watch<AppState>();
    final key = '${state.token}/${state.lastOrderZone}/${state.lastOrderId}';
    if (_trackingKey != key) {
      _trackingKey = key;
      tracking = null;
      statusError = null;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => fetch());
    timer = Timer.periodic(const Duration(seconds: 3), (_) => fetch());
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
      if (mounted && requestedKey == _trackingKey) setState(() { tracking = Map<String, dynamic>.from(data as Map); statusError = null; });
    } catch (e) {
      if (mounted && requestedKey == _trackingKey) setState(() => statusError = e.toString());
    } finally {
      working = false;
    }
  }


  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    if (state.lastOrderId == null) return const Center(child: Text('Realiza un pedido para ver su recorrido simulado.'));
    if (state.token == null) return const Center(child: Text('Inicia sesión para seguir tu pedido.'));
    final coordinates = (tracking?['route'] as List?)?.map((e) {
      final point = Map<String, dynamic>.from(e as Map);
      return LatLng((point['lat'] as num).toDouble(), (point['lon'] as num).toDouble());
    }).toList() ?? <LatLng>[];
    final latitude = (tracking?['latitude'] as num?)?.toDouble();
    final longitude = (tracking?['longitude'] as num?)?.toDouble();
    final driver = latitude != null && longitude != null ? LatLng(latitude, longitude) : null;
    return Column(children: [
      Container(
        padding: const EdgeInsets.fromLTRB(19, 18, 19, 19),
        color: CraftPalette.petroleum,
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Pedido #${state.lastOrderId} · ${state.lastOrderZone?.toUpperCase()}',
            style: const TextStyle(fontFamily: 'Barlow Condensed',
              fontSize: 30, fontWeight: FontWeight.w800,
              color: CraftPalette.bone)),
          const SizedBox(height: 6),
          Text(tracking?['message']?.toString() ?? 'Consultando repartidor ficticio…',
            style: const TextStyle(color: CraftPalette.bone)),
          const SizedBox(height: 7),
          LinearProgressIndicator(
            value: (tracking?['progress'] as num?)?.toDouble() ?? 0,
            color: CraftPalette.lime,
            backgroundColor: CraftPalette.sage),
          if (statusError != null) Text(statusError!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
      )),
      Expanded(child: coordinates.isEmpty ? Center(child: Text(statusError != null
        ? 'No se pudo cargar el recorrido.' : tracking == null
          ? 'Cargando recorrido...' : 'No hay recorrido disponible.')) : FlutterMap(
        options: MapOptions(initialCenter: coordinates.first, initialZoom: 15),
        children: [
          TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'mx.uaa.craftcito'),
          PolylineLayer(polylines: [Polyline(points: coordinates,strokeWidth: 5,color: CraftPalette.copperDark)]),
          MarkerLayer(markers: [
            Marker(point: coordinates.first, width: 44, height: 44,
              child: const Icon(Icons.location_on, color: Colors.green, size: 38)),
            Marker(point: coordinates[coordinates.length > 3 ? 3 : 0], width: 44, height: 44,
              child: const Icon(Icons.warehouse, color: Colors.orange, size: 30)),
            Marker(point: coordinates.last, width: 44, height: 44,
              child: const Icon(Icons.home, color: Colors.red, size: 35)),
            if (driver != null) Marker(point: driver, width: 44, height: 44,
              child: const Icon(Icons.local_shipping, color: CraftPalette.petroleum, size: 35)),
          ]),
          RichAttributionWidget(attributions: [TextSourceAttribution('© OpenStreetMap contributors')]),
        ],
      )),
      Container(
        color: CraftPalette.cream,
        padding: const EdgeInsets.all(10), child: Column(children: [
        const Text('SIMULACIÓN: no hay conductor real ni GPS en vivo.'),
        Wrap(alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8, children: [
          TextButton.icon(onPressed: fetch, icon: const Icon(Icons.refresh),
            label: const Text('Actualizar')),
          const Text('Evidencia: la adjunta el repartidor asignado.'),
        ]),
      ])),
    ]);
  }
}
