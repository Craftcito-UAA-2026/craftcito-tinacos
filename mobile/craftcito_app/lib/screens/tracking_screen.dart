import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import '../state/app_state.dart';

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
    working = true;
    try {
      final data = await state.api.request(
        '/v1/orders/${state.lastOrderZone}/${state.lastOrderId}/tracking', token: state.token);
      if (mounted) setState(() { tracking = Map<String, dynamic>.from(data as Map); statusError = null; });
    } catch (e) {
      if (mounted) setState(() => statusError = e.toString());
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
    }).toList() ?? [const LatLng(21.8814,-102.3031),const LatLng(21.8885,-102.2926)];
    final driver = LatLng((tracking?['latitude'] as num?)?.toDouble() ?? 21.8814,
      (tracking?['longitude'] as num?)?.toDouble() ?? -102.3031);
    return Column(children: [
      Padding(padding: const EdgeInsets.all(12), child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Pedido #${state.lastOrderId} · ${state.lastOrderZone?.toUpperCase()}',
            style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(tracking?['message']?.toString() ?? 'Consultando repartidor ficticio…'),
          const SizedBox(height: 7),
          LinearProgressIndicator(value: (tracking?['progress'] as num?)?.toDouble() ?? 0),
          if (statusError != null) Text(statusError!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
      )),
      Expanded(child: FlutterMap(
        options: const MapOptions(initialCenter: LatLng(21.8844, -102.2976), initialZoom: 15),
        children: [
          TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'mx.uaa.craftcito'),
          PolylineLayer(polylines: [Polyline(points: coordinates,strokeWidth: 5,color: Colors.indigo)]),
          MarkerLayer(markers: [
            Marker(point: coordinates.first, width: 44, height: 44,
              child: const Icon(Icons.location_on, color: Colors.green, size: 38)),
            Marker(point: coordinates[coordinates.length > 3 ? 3 : 0], width: 44, height: 44,
              child: const Icon(Icons.warehouse, color: Colors.orange, size: 30)),
            Marker(point: coordinates.last, width: 44, height: 44,
              child: const Icon(Icons.home, color: Colors.red, size: 35)),
            Marker(point: driver, width: 44, height: 44,
              child: const Icon(Icons.local_shipping, color: Colors.indigo, size: 35)),
          ]),
          RichAttributionWidget(attributions: [TextSourceAttribution('© OpenStreetMap contributors')]),
        ],
      )),
      Padding(padding: const EdgeInsets.all(10), child: Column(children: [
        const Text('SIMULACIÓN: no hay conductor real ni GPS en vivo.'),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          TextButton.icon(onPressed: fetch, icon: const Icon(Icons.refresh),
            label: const Text('Actualizar')),
          const Text('Evidencia: la adjunta el repartidor asignado.'),
        ]),
      ])),
    ]);
  }
}
