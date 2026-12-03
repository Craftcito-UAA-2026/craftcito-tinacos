import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../design/back_navigation.dart';
import '../design/design_system.dart';
import '../state/app_state.dart';

/// Mapa de entrega académica: coordenadas simuladas, nunca GPS real.
class DriverRouteScreen extends StatefulWidget {
  const DriverRouteScreen({
    super.key,
    required this.zone,
    required this.orderId,
  });

  final String zone;
  final int orderId;

  @override
  State<DriverRouteScreen> createState() => _DriverRouteScreenState();
}

class _DriverRouteScreenState extends State<DriverRouteScreen> {
  Timer? _timer;
  bool _busy = false;
  String? _failure;
  Map<String, dynamic>? _tracking;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (!mounted || _busy) return;
    final app = context.read<AppState>();
    if (app.token == null) return;
    _busy = true;
    try {
      final result = await app.api.request(
          '/v1/orders/${widget.zone}/${widget.orderId}/tracking',
          token: app.token);
      if (mounted) {
        setState(() {
          _tracking = Map<String, dynamic>.from(result as Map);
          _failure = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _failure = e.toString());
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<AppState>();
    if (session.token == null || session.role != 'repartidor') {
      return Scaffold(appBar: AppBar(leading: const CraftBackButton()), body: const Center(
        child: Text('Inicia sesión como repartidor para consultar el recorrido.')));
    }
    final c = context.craft;
    const navy = CraftPalette.petroleum;
    const teal = Color(0xFF00A99D);
    final route = (_tracking?['route'] as List?)?.map((entry) {
          final item = Map<String, dynamic>.from(entry as Map);
          return LatLng(
              (item['lat'] as num).toDouble(), (item['lon'] as num).toDouble());
        }).toList() ??
        <LatLng>[];
    final latitude = (_tracking?['latitude'] as num?)?.toDouble();
    final longitude = (_tracking?['longitude'] as num?)?.toDouble();
    final vehicle = latitude != null && longitude != null
        ? LatLng(latitude, longitude)
        : null;
    final fraction = (_tracking?['progress'] as num?)?.toDouble() ?? 0.0;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        leading: const CraftBackButton(),
        backgroundColor: navy,
        foregroundColor: Colors.white,
        title: Text('Pedido #${widget.orderId} · ${widget.zone.toUpperCase()}',
            style: const TextStyle(fontWeight: FontWeight.w900)),
        actions: [
          IconButton(
              tooltip: 'Actualizar recorrido',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: _refresh),
        ],
      ),
      body: Column(children: [
        Container(
          padding: const EdgeInsets.all(20),
          color: navy,
          width: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('RUTA DE ENTREGA · SIMULACIÓN',
                  style: TextStyle(
                      fontSize: 11,
                      color: Color(0xFF7CF0D6),
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1)),
              const SizedBox(height: 10),
              Text(
                  _tracking?['message']?.toString() ??
                      (_failure != null ? 'No se pudo consultar la entrega.'
                          : 'Consultando estado de la entrega...'),
                  style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: Colors.white)),
              const SizedBox(height: 12),
              LinearProgressIndicator(
                  value: fraction.clamp(0.0, 1.0).toDouble(),
                  backgroundColor: const Color(0xFF315965),
                  color: const Color(0xFF7CF0D6),
                  minHeight: 7,
                  borderRadius: BorderRadius.circular(10)),
              if (_failure != null)
                Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(_failure!,
                        style: const TextStyle(color: Colors.orangeAccent))),
            ],
          ),
        ),
        Expanded(
            child: route.isEmpty
                ? Center(
                    child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                            _failure != null
                                ? 'No se pudo cargar el recorrido. Intenta actualizar.'
                                : _tracking == null
                                    ? 'Cargando recorrido...'
                                    : 'No hay recorrido disponible para este pedido.',
                            textAlign: TextAlign.center)))
                : FlutterMap(
                    options:
                        MapOptions(initialCenter: route.first, initialZoom: 15),
                    children: [
                      TileLayer(
                          urlTemplate:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'mx.uaa.craftcito'),
                      PolylineLayer(
                        polylines: [
                          Polyline(points: route, strokeWidth: 6, color: teal)
                        ],
                      ),
                      MarkerLayer(markers: [
                        Marker(
                            point: route.first,
                            width: 44,
                            height: 44,
                            child: const Icon(Icons.location_on,
                                color: Colors.green, size: 37)),
                        Marker(
                            point: route[route.length > 3 ? 3 : 0],
                            width: 44,
                            height: 44,
                            child: const Icon(Icons.warehouse,
                                color: Colors.orange, size: 32)),
                        Marker(
                            point: route.last,
                            width: 44,
                            height: 44,
                            child: const Icon(Icons.home,
                                color: Colors.red, size: 36)),
                        if (vehicle != null)
                          Marker(
                              point: vehicle,
                              width: 46,
                              height: 46,
                              child: const CircleAvatar(
                                  backgroundColor: Colors.white,
                                  child: Icon(Icons.local_shipping_rounded,
                                      color: teal, size: 27))),
                      ]),
                      RichAttributionWidget(attributions: [
                        TextSourceAttribution('© OpenStreetMap contributors'),
                      ]),
                    ],
                  )),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 15),
          color: c.surface,
          child: Row(children: [
            Icon(Icons.info_outline, color: c.actionText, size: 20),
            SizedBox(width: 10),
            Expanded(
                child: Text(
                    'Mapa de demostración. Las rutas, paradas y posiciones '
                    'son ficticias; no se obtiene GPS real.',
                    style: TextStyle(fontSize: 12, color: c.text))),
          ]),
        ),
      ]),
    );
  }
}
