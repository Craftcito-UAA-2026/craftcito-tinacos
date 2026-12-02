import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../sim/driver_sim.dart';

import '../design/money.dart';
import '../services/device_media.dart';
import '../state/app_state.dart';
import 'driver_route_screen.dart';

const _ink = Color(0xFF0B2E3A);
const _steel = Color(0xFFE3F6F3);
const _gold = Color(0xFF7CF0D6);
const _quiet = Color(0xFF526C71);

/// Vista operativa para el repartidor autenticado.
class DriverPanel extends StatefulWidget {
  const DriverPanel({super.key, this.media});
  final DeviceMedia? media;

  @override
  State<DriverPanel> createState() => _DriverPanelState();
}

class _DriverPanelState extends State<DriverPanel> {
  late final DeviceMedia _media;
  static const _steps = [
    'asignado',
    'aceptado',
    'recogido',
    'en_ruta',
    'entregado'
  ];
  static const _labels = {
    'asignado': 'Por aceptar',
    'aceptado': 'Pedido aceptado',
    'recogido': 'Material recogido',
    'en_ruta': 'En ruta',
    'entregado': 'Entregado',
  };
  static const _actions = {
    'asignado': 'Aceptar pedido',
    'aceptado': 'Confirmar recogida',
    'recogido': 'Iniciar recorrido',
    'en_ruta': 'Finalizar entrega',
  };

  List<Map<String, dynamic>> _orders = [];
  bool _loading = true;
  String? _error;
  String? _busyOrder;
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    _media = widget.media ?? DeviceMedia();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  String _key(Map<String, dynamic> order) => '${order['zona']}/${order['id']}';

  Future<void> _refresh() async {
    final app = context.read<AppState>();
    if (app.token == null) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Inicia sesión para consultar tus entregas.';
        });
      }
      return;
    }
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data =
          await app.api.request('/v1/driver/orders', token: app.token) as Map;
      final orders = (data['orders'] as List)
          .map((row) => Map<String, dynamic>.from(row as Map))
          .toList();
      if (mounted) setState(() => _orders = orders);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _advance(Map<String, dynamic> order) async {
    if (_busyOrder != null) return;
    final stage = order['estado_entrega']?.toString() ?? '';
    final index = _steps.indexOf(stage);
    if (index < 0 || index >= _steps.length - 1) return;
    final app = context.read<AppState>();
    if (app.token == null) return;
    setState(() => _busyOrder = _key(order));
    try {
      await app.api.request(
          '/v1/driver/orders/${order['zona']}/${order['id']}/status',
          method: 'POST',
          token: app.token,
          body: {'estado': _steps[index + 1]});
      await _refresh();
      _message('Estado de entrega actualizado.');
    } catch (error) {
      _message(error.toString());
      // Actualiza el estado tras un posible conflicto o una respuesta perdida.
      await _refresh();
    } finally {
      if (mounted) setState(() => _busyOrder = null);
    }
  }

  Future<void> _evidence(Map<String, dynamic> order) async {
    if (_busyOrder != null) return;
    final media = _media;
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (sheetContext) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
        const ListTile(title: Text('Adjuntar evidencia')),
        if (media.cameraAvailable)
          ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Tomar foto'),
              onTap: () => Navigator.pop(sheetContext, ImageSource.camera))
        else
          const ListTile(
              enabled: false,
              leading: Icon(Icons.no_photography_outlined),
              title: Text('Cámara no disponible en esta plataforma'),
              subtitle: Text('Adjunta una imagen guardada en el equipo.')),
        ListTile(
            leading: const Icon(Icons.photo_outlined),
            title: Text(media.galleryLabel),
            onTap: () => Navigator.pop(sheetContext, ImageSource.gallery)),
      ])),
    );
    if (source == null || !mounted) return;
    if (source == ImageSource.camera) {
      final access = await media.requestCamera();
      if (!mounted) return;
      if (access == CameraAccess.denied) {
        _message('Permiso de cámara rechazado. Puedes elegir una foto de la galería.');
        return;
      }
      if (access == CameraAccess.permanentlyDenied) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: const Text('La cámara está bloqueada para Craftcito.'),
          action: SnackBarAction(label: 'Ajustes', onPressed: media.openSettings),
        ));
        return;
      }
    }
    setState(() => _busyOrder = _key(order));
    try {
      final photo = await media.pick(source);
      if (photo == null || !mounted) return;
      final bytes = await photo.readAsBytes();
      if (bytes.length > 2000000) {
        _message('La imagen no puede superar 2 MB.');
        return;
      }
      if (!mounted) return;
      final app = context.read<AppState>();
      if (app.token == null) return;
      await app.api.uploadEvidence(
          zone: order['zona'].toString(),
          orderId: (order['id'] as num).toInt(),
          token: app.token!,
          bytes: bytes,
          filename: photo.name.toLowerCase().endsWith('.png')
              ? 'entrega.png'
              : 'entrega.jpg');
      _message('Evidencia de entrega guardada.');
    } catch (error) {
      _message(error.toString());
    } finally {
      if (mounted) setState(() => _busyOrder = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final active =
        _orders.where((o) => o['estado_entrega'] != 'entregado').toList();
    final finished =
        _orders.where((o) => o['estado_entrega'] == 'entregado').toList();
    final visible = _completed ? finished : active;
    final width = MediaQuery.sizeOf(context).width;
    return ColoredBox(
      color: const Color(0xFFF5F7F6),
      child: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(width > 900 ? (width - 850) / 2 : 16, 24,
              width > 900 ? (width - 850) / 2 : 16, 40),
          children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    const Text('Mis entregas',
                        style: TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w900,
                            color: _ink,
                            height: 1.1)),
                    const SizedBox(height: 7),
                    Text('Tus pedidos asignados, en un solo lugar.',
                        style: TextStyle(color: _quiet, fontSize: 13)),
                  ])),
              IconButton.outlined(
                  onPressed: _loading ? null : _refresh,
                  tooltip: 'Actualizar entregas',
                  icon: const Icon(Icons.refresh_rounded, color: _ink)),
            ]),
            const SizedBox(height: 22),
            // Simulador: conexión, ofertas, navegación y entrega con código.
            DriverSimPanel(onDelivered: _refresh),
            const SizedBox(height: 18),
            Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
                decoration: BoxDecoration(
                    color: _ink, borderRadius: BorderRadius.circular(16)),
                child: Row(children: [
                  const Icon(Icons.local_shipping_outlined,
                      color: _gold, size: 29),
                  const SizedBox(width: 15),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text(
                            '${active.length} ${active.length == 1 ? 'entrega activa' : 'entregas activas'}',
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 19,
                                fontWeight: FontWeight.w800)),
                        const SizedBox(height: 3),
                        Text(
                            '${finished.length} ${finished.length == 1 ? 'entrega terminada' : 'entregas terminadas'}',
                            style: const TextStyle(
                                color: Color(0xFFCCE0E2), fontSize: 12)),
                      ])),
                ])),
            const SizedBox(height: 20),
            if (_loading) const LinearProgressIndicator(color: _ink),
            if (_error != null)
              Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Material(
                      color: const Color(0xFFFFEDE8),
                      borderRadius: BorderRadius.circular(10),
                      child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(children: [
                            const Icon(Icons.error_outline,
                                color: Color(0xFF9F3D2D)),
                            const SizedBox(width: 10),
                            Expanded(
                                child: Text(_error!,
                                    style: const TextStyle(
                                        color: Color(0xFF813223)))),
                            TextButton(
                                onPressed: _loading ? null : _refresh,
                                child: const Text('Reintentar')),
                          ])))),
            Row(children: [
              _tab('Activas', active.length, !_completed,
                  () => setState(() => _completed = false)),
              const SizedBox(width: 8),
              _tab('Terminadas', finished.length, _completed,
                  () => setState(() => _completed = true)),
            ]),
            const SizedBox(height: 18),
            if (visible.isEmpty && !_loading && _error == null)
              _emptyState(_completed),
            for (final order in visible) ...[
              _delivery(order),
              const SizedBox(height: 12),
            ],
            const SizedBox(height: 10),
            const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.info_outline, size: 18, color: _quiet),
              SizedBox(width: 8),
              Expanded(
                  child: Text(
                      'El recorrido y la posición del mapa son simulados. Los cambios de estado se guardan en el servidor.',
                      style:
                          TextStyle(color: _quiet, fontSize: 12, height: 1.4))),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _tab(String label, int count, bool selected, VoidCallback onTap) =>
      Expanded(
          child: OutlinedButton(
              onPressed: onTap,
              style: OutlinedButton.styleFrom(
                  backgroundColor: selected ? _ink : Colors.white,
                  foregroundColor: selected ? Colors.white : _ink,
                  minimumSize: const Size(0, 48),
                  side: BorderSide(
                      color: selected ? _ink : const Color(0xFFC7D7D8))),
              child: Text('$label  $count', maxLines: 1)));

  Widget _emptyState(bool completed) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 34),
      decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: const Color(0xFFD9E3E3)),
          borderRadius: BorderRadius.circular(14)),
      child: Column(children: [
        const Icon(Icons.inventory_2_outlined, size: 34, color: _ink),
        const SizedBox(height: 12),
        Text(
            completed
                ? 'Aún no hay entregas terminadas'
                : 'No tienes entregas activas',
            textAlign: TextAlign.center,
            style: const TextStyle(
                color: _ink, fontWeight: FontWeight.w800, fontSize: 16)),
        const SizedBox(height: 6),
        Text(
            completed
                ? 'Las entregas finalizadas aparecerán aquí.'
                : 'Los pedidos que te asignen aparecerán aquí.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: _quiet, fontSize: 13)),
      ]));

  Widget _delivery(Map<String, dynamic> order) {
    final stage = order['estado_entrega']?.toString() ?? '';
    final step = _steps.indexOf(stage);
    final busy = _busyOrder == _key(order);
    final total = (order['total'] as num?)?.toDouble();
    return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFD7E2E2))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text('Pedido #${order['id']}',
                      style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: _ink)),
                  const SizedBox(height: 4),
                  Text('Zona ${order['zona']}',
                      style: const TextStyle(color: _quiet, fontSize: 13)),
                ])),
            Flexible(
                child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                    decoration: BoxDecoration(
                        color: _steel, borderRadius: BorderRadius.circular(30)),
                    child: Text(_labels[stage] ?? 'Estado: $stage',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: _ink,
                            fontWeight: FontWeight.w700,
                            fontSize: 12)))),
          ]),
          const SizedBox(height: 18),
          if (step >= 0) ...[
            Row(children: [
              for (var i = 0; i < _steps.length; i++)
                Expanded(
                    child: Container(
                        height: 5,
                        margin: EdgeInsets.only(
                            right: i == _steps.length - 1 ? 0 : 4),
                        decoration: BoxDecoration(
                            color: i <= step ? _ink : _steel,
                            borderRadius: BorderRadius.circular(4))))
            ]),
            const SizedBox(height: 8),
            Text('Etapa ${step + 1} de ${_steps.length}',
                style: const TextStyle(color: _quiet, fontSize: 12)),
          ],
          if (total != null) ...[
            const SizedBox(height: 14),
            Text('Importe del pedido  ·  ${formatMxn(total)}',
                style:
                    const TextStyle(color: _ink, fontWeight: FontWeight.w600))
          ],
          const SizedBox(height: 18),
          if (_actions.containsKey(stage))
            SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                    onPressed:
                        _busyOrder == null ? () => _advance(order) : null,
                    style: FilledButton.styleFrom(
                        backgroundColor: _ink,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 48)),
                    icon: busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.arrow_forward_rounded),
                    label: Text(_actions[stage]!))),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 2, children: [
            TextButton.icon(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => DriverRouteScreen(
                        zone: order['zona'].toString(),
                        orderId: (order['id'] as num).toInt()))),
                icon: const Icon(Icons.map_outlined),
                label: const Text('Ver recorrido')),
            if (stage != 'asignado')
              TextButton.icon(
                  onPressed: _busyOrder == null ? () => _evidence(order) : null,
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text('Adjuntar evidencia')),
          ]),
        ]));
  }
}
