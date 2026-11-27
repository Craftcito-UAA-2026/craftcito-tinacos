import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import '../state/app_state.dart';

class RolePanel extends StatefulWidget {
  const RolePanel({super.key, required this.admin});
  final bool admin;
  @override
  State<RolePanel> createState() => _RolePanelState();
}

class _RolePanelState extends State<RolePanel> {
  List<Map<String, dynamic>> orders = [];
  List<Map<String, dynamic>> drivers = [];
  Map<String, dynamic> stats = {};
  String? error;
  bool loading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => refresh());
  }

  List<Map<String, dynamic>> parseRows(dynamic data) =>
    (data as List).map((x) => Map<String, dynamic>.from(x as Map)).toList();

  Future<void> refresh() async {
    final app = context.read<AppState>();
    if (app.token == null) return;
    setState(() { loading = true; error = null; });
    try {
      if (widget.admin) {
        final r = await Future.wait([
          app.api.request('/v1/admin/orders', token: app.token),
          app.api.request('/v1/admin/drivers', token: app.token),
          app.api.request('/v1/admin/overview', token: app.token),
        ]);
        if (mounted) setState(() {
          orders = parseRows(r[0]['orders']);
          drivers = parseRows(r[1]['drivers']);
          stats = Map<String, dynamic>.from(r[2] as Map);
        });
      } else {
        final r = await app.api.request('/v1/driver/orders', token: app.token);
        if (mounted) setState(() => orders = parseRows(r['orders']));
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void message(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text)));
  }

  Future<void> createDriver() async {
    // The dialog owns its controllers and disposes them only when its
    // widget is unmounted, after the closing route animation finishes.
    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _CreateDriverDialog(),
    );
    if (!mounted || created != true) return;
    await refresh();
    message('Cuenta de repartidor creada.');
  }

  Future<void> assign(Map<String, dynamic> order) async {
    if (drivers.isEmpty) {
      message('Crea una cuenta repartidor desde el panel de API.');
      return;
    }
    final driverId = await showDialog<int>(
      context: context, builder: (dialog) => SimpleDialog(
        title: const Text('Selecciona un repartidor'),
        children: [
          for (final driver in drivers) SimpleDialogOption(
            onPressed: () => Navigator.pop(dialog, driver['id'] as int),
            child: ListTile(
              title: Text(driver['nombre'].toString()),
              subtitle: Text(driver['email'].toString()))),
        ],
      ),
    );
    if (driverId == null || !mounted) return;
    try {
      final app = context.read<AppState>();
      await app.api.request(
        '/v1/admin/orders/' + order['zona'].toString() +
            '/' + order['id'].toString() + '/assign',
        method: 'POST', token: app.token,
        body: {'repartidor_usuario_id': driverId});
      await refresh();
    } catch (e) {
      message(e.toString());
    }
  }

  Future<void> attachEvidence(Map<String, dynamic> order) async {
    try {
      final photo = await ImagePicker().pickImage(
        source: ImageSource.gallery, imageQuality: 40, maxWidth: 850);
      if (photo == null || !mounted) return;
      final bytes = await photo.readAsBytes();
      if (bytes.length > 2000000) {
        message('La imagen no puede superar 2 MB.');
        return;
      }
      final app = context.read<AppState>();
      await app.api.uploadEvidence(
        zone: order['zona'].toString(),
        orderId: (order['id'] as num).toInt(),
        token: app.token!,
        bytes: bytes,
        filename: photo.name.toLowerCase().endsWith('.png')
            ? 'entrega.png' : 'entrega.jpg',
      );
      message('Evidencia de entrega guardada.');
    } catch (e) {
      message(e.toString());
    }
  }

  Future<void> advance(Map<String, dynamic> order) async {
    const steps = ['asignado', 'aceptado', 'recogido', 'en_ruta', 'entregado'];
    final current = steps.indexOf(order['estado_entrega'].toString());
    if (current < 0 || current >= steps.length - 1) return;
    try {
      final app = context.read<AppState>();
      await app.api.request(
        '/v1/driver/orders/' + order['zona'].toString() +
            '/' + order['id'].toString() + '/status',
        method: 'POST', token: app.token,
        body: {'estado': steps[current + 1]});
      await refresh();
    } catch (e) {
      message(e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final zones = (stats['zonas'] as Map?) ?? {};
    return ListView(padding: const EdgeInsets.all(16), children: [
      Wrap(spacing: 12, crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(widget.admin ? 'Administración' : 'Mis entregas',
            style: Theme.of(context).textTheme.headlineSmall),
          OutlinedButton.icon(
            onPressed: loading ? null : refresh,
            icon: const Icon(Icons.refresh),
            label: const Text('Actualizar')),
          if (widget.admin) FilledButton.icon(
            onPressed: loading ? null : createDriver,
            icon: const Icon(Icons.person_add_alt_1),
            label: const Text('Crear repartidor')),
        ]),
      if (loading) const LinearProgressIndicator(),
      if (error != null) Text(error!,
        style: const TextStyle(color: Colors.red)),
      if (widget.admin) ...[
        const Text('Resumen del negocio · Operación simulada'),
        Wrap(spacing: 10, children: [
          _metric('Clientes', ((stats['usuarios_por_rol'] as Map?)?['cliente'] ?? 0).toString()),
          _metric('Repartidores', ((stats['usuarios_por_rol'] as Map?)?['repartidor'] ?? 0).toString()),
          for (final zone in zones.entries) ...[
            _metric('Pedidos ' + zone.key.toString(),
              (zone.value as Map)['pedidos'].toString()),
            _metric('Ventas MXN ' + zone.key.toString(),
              ((zone.value as Map)['ventas_simuladas'] as num)
                  .toStringAsFixed(2)),
            _metric('Pendientes ' + zone.key.toString(),
              (zone.value as Map)['entregas_pendientes'].toString()),
            _metric('Productos ' + zone.key.toString(),
              (zone.value as Map)['productos'].toString()),
          ],
        ]),
        const Text('Últimos 50 pedidos por zona; solo administración puede verlos.'),
      ] else
        const Text('Solo pedidos asignados a esta cuenta de repartidor.'),
      if (orders.isEmpty && !loading) const Padding(
        padding: EdgeInsets.all(20), child: Text('Sin pedidos todavía.')),
      for (final order in orders)
        Card(child: Padding(padding: const EdgeInsets.all(12),
          child: Wrap(spacing: 15, runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center, children: [
              const Icon(Icons.inventory_2_outlined),
              Column(mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Pedido #' + order['id'].toString() + ' · ' +
                  order['zona'].toString(),
                  style: const TextStyle(fontWeight: FontWeight.bold)),
                if (widget.admin) ...[
                  Text(order['cliente_nombre']?.toString() ?? ''),
                  Text(order['cliente_email']?.toString() ?? '',
                    style: Theme.of(context).textTheme.bodySmall),
                ],
                Text('Estado: ' + order['estado_entrega'].toString()),
              ]),
              Text((order['total'] as num).toStringAsFixed(2) + ' MXN'),
              if (widget.admin &&
                  order['repartidor_usuario_id'] == null &&
                  order['estado'] == 'confirmado')
                OutlinedButton(
                  onPressed: () => assign(order),
                  child: const Text('Asignar repartidor')),
              if (widget.admin &&
                  order['repartidor_usuario_id'] != null)
                Text('Repartidor #' + order['repartidor_usuario_id'].toString()),
              if (!widget.admin && order['estado_entrega'] != 'entregado')
                FilledButton(
                  onPressed: () => advance(order),
                  child: const Text('Avanzar entrega')),
              if (!widget.admin && order['estado_entrega'] != 'asignado')
                OutlinedButton.icon(
                  onPressed: () => attachEvidence(order),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text('Adjuntar evidencia')),
            ]),
        )),
    ]);
  }

  Widget _metric(String title, String value) => SizedBox(width: 150,
    child: Card(child: Padding(padding: const EdgeInsets.all(12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: const TextStyle(
            fontSize: 24, fontWeight: FontWeight.bold)),
          Text(title),
        ]))));
}


class _CreateDriverDialog extends StatefulWidget {
  const _CreateDriverDialog();

  @override
  State<_CreateDriverDialog> createState() => _CreateDriverDialogState();
}

class _CreateDriverDialogState extends State<_CreateDriverDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _saving = false;
  String? _failure;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving || _formKey.currentState?.validate() != true) return;
    setState(() {
      _saving = true;
      _failure = null;
    });

    try {
      final app = context.read<AppState>();
      await app.api.request(
        '/v1/admin/drivers',
        method: 'POST',
        token: app.token,
        body: {
          'nombre': _name.text.trim(),
          'email': _email.text.trim(),
          'password': _password.text,
        },
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _failure = error.toString();
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      title: const Text('Crear cuenta de repartidor'),
      content: SizedBox(
        width: 350,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                enabled: !_saving,
                decoration: const InputDecoration(labelText: 'Nombre'),
                validator: (v) => (v?.trim().length ?? 0) < 2
                    ? 'Escribe el nombre' : null,
              ),
              TextFormField(
                controller: _email,
                enabled: !_saving,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Correo'),
                validator: (v) => v?.contains('@') != true
                    ? 'Correo inválido' : null,
              ),
              TextFormField(
                controller: _password,
                enabled: !_saving,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Contraseña (mínimo 10 caracteres)',
                ),
                validator: (v) => (v?.length ?? 0) < 10
                    ? 'Mínimo 10 caracteres' : null,
              ),
              if (_failure != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    _failure!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: Text(_saving ? 'Guardando...' : 'Guardar'),
        ),
      ],
    ),
  );
}
