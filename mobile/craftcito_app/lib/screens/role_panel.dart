import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import '../state/app_state.dart';
import '../design/design_system.dart';
import '../design/money.dart';
import 'driver_route_screen.dart';

class RolePanel extends StatefulWidget {
  const RolePanel({super.key, required this.admin, this.section = 'resumen'});
  final bool admin;
  final String section;
  @override
  State<RolePanel> createState() => _RolePanelState();
}

class _RolePanelState extends State<RolePanel> {
  List<Map<String, dynamic>> orders = [];
  List<Map<String, dynamic>> drivers = [];
  Map<String, dynamic> stats = {};
  String? error;
  bool loading = false;
  String _adminQuery = '';
  String _adminZone = 'todas';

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
        if (mounted) {
          setState(() {
            orders = parseRows(r[0]['orders']);
            drivers = parseRows(r[1]['drivers']);
            stats = Map<String, dynamic>.from(r[2] as Map);
          });
        }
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
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(text)));
    }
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
        '/v1/admin/orders/${order['zona']}/${order['id']}/assign',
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
      if (!mounted) {
        return;
      }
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
        '/v1/driver/orders/${order['zona']}/${order['id']}/status',
        method: 'POST', token: app.token,
        body: {'estado': steps[current + 1]});
      await refresh();
    } catch (e) {
      message(e.toString());
    }
  }

  String _stageLabel(String stage) {
    const labels = {
      'sin_asignar': 'Esperando repartidor',
      'asignado': 'Esperando aceptación',
      'aceptado': 'Pedido aceptado',
      'recogido': 'Material recogido',
      'en_ruta': 'En ruta de entrega',
      'entregado': 'Entrega terminada',
    };
    return labels[stage] ?? stage;
  }

  String _nextAction(String stage) {
    const actions = {
      'asignado': 'Aceptar pedido',
      'aceptado': 'Confirmar recogida',
      'recogido': 'Iniciar recorrido',
      'en_ruta': 'Finalizar entrega',
    };
    return actions[stage] ?? 'Consultar';
  }

  Widget _metric(String title, String value, IconData symbol) =>
    Container(width: 172,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: CraftPalette.cream,
        border: Border.all(color: CraftPalette.line),
        borderRadius: BorderRadius.circular(19)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(symbol, size: 22, color: CraftPalette.copperDark),
        const SizedBox(height: 14),
        Text(value, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 24, fontWeight: FontWeight.w900,
            color: CraftPalette.petroleum)),
        const SizedBox(height: 4),
        Text(title, style: const TextStyle(
          fontSize: 12, color: CraftPalette.quiet)),
      ]));

  Widget _adminDashboard() {
    const ink = Color(0xFF0B2E3A);
    const steel = Color(0xFFE3F6F3);
    const quiet = Color(0xFF526C71);
    final zones = (stats['zonas'] as Map?) ?? {};
    final users = (stats['usuarios_por_rol'] as Map?) ?? {};
    final filteredOrders = orders.where((order) {
      final zoneMatches = _adminZone == 'todas' || order['zona'] == _adminZone;
      final text = '${order['id']} ${order['cliente_nombre'] ?? ''} ${order['cliente_email'] ?? ''}'.toLowerCase();
      return zoneMatches && text.contains(_adminQuery.toLowerCase());
    }).toList();
    final pending = filteredOrders.where((order) =>
      order['repartidor_usuario_id'] == null &&
      order['estado'] == 'confirmado').toList();
    final orderCount = zones.values.fold<int>(0, (sum, value) =>
      sum + (((value as Map)['pedidos'] as num?)?.toInt() ?? 0));
    final pendingCount = zones.values.fold<int>(0, (sum, value) =>
      sum + (((value as Map)['entregas_pendientes'] as num?)?.toInt() ?? 0));
    final hasStats = stats.isNotEmpty;
    String number(Object? value) => hasStats ? '${value ?? 0}' : '—';

    Widget summary(String label, String value) => Expanded(child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(color: quiet, fontSize: 12)),
        const SizedBox(height: 5),
        Text(value, style: const TextStyle(color: ink, fontSize: 25,
          fontWeight: FontWeight.w900)),
      ])));

    Widget zoneSection() => Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: ink, borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Operación por zona', style: TextStyle(color: Colors.white,
          fontSize: 21, fontWeight: FontWeight.w900)),
        const SizedBox(height: 5),
        const Text('Norte, Centro y Sur', style: TextStyle(color: Color(0xFFCCE0E2), fontSize: 12)),
        for (final name in const ['norte', 'centro', 'sur']) ...[
          const Divider(height: 25, color: Color(0xFF59818A)),
          Text(name[0].toUpperCase() + name.substring(1), style: const TextStyle(
            color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 9),
          Builder(builder: (_) {
            final data = zones[name] as Map?;
            final sales = (data?['ventas_simuladas'] as num?)?.toDouble();
            return Column(children: [
              Row(children: [
                Expanded(child: Text('Productos  ${number(data?['productos'])}',
                  style: const TextStyle(color: Colors.white, fontSize: 12))),
                Text('Pedidos  ${number(data?['pedidos'])}',
                  style: const TextStyle(color: Colors.white, fontSize: 12)),
              ]),
              const SizedBox(height: 8),
              Wrap(spacing: 12, runSpacing: 4, children: [
                const Text('Ventas simuladas', style: TextStyle(color: Color(0xFFCCE0E2), fontSize: 12)),
                Text(sales == null ? '—' : formatMxn(sales),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
              ]),
              if (data?['descuentos_otorgados'] != null) ...[
                const SizedBox(height: 6),
                Wrap(spacing: 12, runSpacing: 4, children: [
                  const Text('Descuentos otorgados', style: TextStyle(color: Color(0xFFCCE0E2), fontSize: 12)),
                  Text('${formatMxn((data!['descuentos_otorgados'] as num).toDouble())} · '
                      '${number(data['pedidos_con_descuento'])} pedidos',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
                ]),
              ],
            ]);
          }),
        ],
      ]));

    Widget orderRow(Map<String, dynamic> order) {
      final id = order['id'];
      final status = order['estado_entrega']?.toString() ?? 'sin_asignar';
      final total = (order['total'] as num?)?.toDouble();
      final canAssign = order['repartidor_usuario_id'] == null && order['estado'] == 'confirmado';
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 15),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFE2EAEA)))),
        child: LayoutBuilder(builder: (context, constraints) => Wrap(
          alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 16, runSpacing: 10, children: [
            SizedBox(width: constraints.maxWidth < 550 ? constraints.maxWidth : 210,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Pedido #$id · ${order['zona']}', style: const TextStyle(color: ink, fontWeight: FontWeight.w800)),
                if (order['cliente_nombre'] != null) Text(order['cliente_nombre'].toString(),
                  style: const TextStyle(color: quiet, fontSize: 12)),
              ])),
            Text(_stageLabel(status), style: const TextStyle(color: quiet, fontSize: 12)),
            if (total != null) Text(formatMxn(total),
              style: const TextStyle(color: ink, fontWeight: FontWeight.w800)),
            if (canAssign) FilledButton(onPressed: loading ? null : () => assign(order),
              style: FilledButton.styleFrom(backgroundColor: ink, foregroundColor: Colors.white),
              child: const Text('Asignar repartidor'))
            else if (order['repartidor_usuario_id'] != null)
              Text('Repartidor #${order['repartidor_usuario_id']}',
                style: const TextStyle(color: quiet, fontSize: 12)),
          ])));
    }

    Widget orderSections() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFD7E2E2))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [const Expanded(child: Text('Por asignar', style: TextStyle(
            color: ink, fontSize: 22, fontWeight: FontWeight.w900))),
            Text('${pending.length}', style: const TextStyle(color: ink, fontSize: 23, fontWeight: FontWeight.w900))]),
          const SizedBox(height: 8),
          const Text('Pedidos recientes confirmados sin repartidor',
            style: TextStyle(color: quiet, fontSize: 12)),
          if (pending.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 18),
            child: Text(loading ? 'Cargando pedidos...' : error != null && orders.isEmpty
              ? 'No se pudieron consultar los pedidos.' : 'No hay pedidos por asignar.',
              style: const TextStyle(color: quiet)))
          else for (final order in pending) orderRow(order),
        ])),
      const SizedBox(height: 16),
      Container(padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFD7E2E2))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Pedidos recientes', style: TextStyle(color: ink, fontSize: 22, fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          const Text('Últimos 50 pedidos por zona', style: TextStyle(color: quiet, fontSize: 12)),
          if (filteredOrders.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 22),
            child: Text(loading ? 'Cargando pedidos...' : error != null
              ? 'No se pudieron consultar los pedidos.' : 'Sin pedidos por mostrar.',
              style: const TextStyle(color: quiet)))
          else for (final order in filteredOrders) orderRow(order),
        ])),
    ]);

    Widget filters() => Wrap(spacing: 12, runSpacing: 10, children: [
      SizedBox(width: 300, child: TextField(
        onChanged: (value) => setState(() => _adminQuery = value.trim()),
        decoration: const InputDecoration(labelText: 'Buscar pedido o cliente',
          prefixIcon: Icon(Icons.search), isDense: true))),
      DropdownButton<String>(value: _adminZone,
        items: const [
          DropdownMenuItem(value: 'todas', child: Text('Todas las zonas')),
          DropdownMenuItem(value: 'norte', child: Text('Norte')),
          DropdownMenuItem(value: 'centro', child: Text('Centro')),
          DropdownMenuItem(value: 'sur', child: Text('Sur')),
        ], onChanged: (value) { if (value != null) setState(() => _adminZone = value); }),
    ]);

    if (widget.section != 'resumen') {
      final title = switch (widget.section) {
        'pedidos' => 'Pedidos y asignaciones',
        'repartidores' => 'Repartidores',
        'zonas' => 'Operación por zona',
        _ => 'Operación',
      };
      return RefreshIndicator(onRefresh: refresh, child: ListView(
        physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(20), children: [
          Wrap(spacing: 12, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center,
            children: [Text(title, style: const TextStyle(color: ink, fontSize: 30, fontWeight: FontWeight.w900)),
              OutlinedButton.icon(onPressed: loading ? null : refresh, icon: const Icon(Icons.refresh), label: const Text('Actualizar')),
              if (widget.section == 'repartidores') FilledButton.icon(onPressed: loading ? null : createDriver,
                icon: const Icon(Icons.person_add_alt_1_outlined), label: const Text('Nuevo repartidor'))]),
          const SizedBox(height: 16),
          if (loading) const LinearProgressIndicator(),
          if (error != null) Text(error!, style: const TextStyle(color: Color(0xFF9F3D2D))),
          if (widget.section == 'pedidos') ...[filters(), const SizedBox(height: 16), orderSections()],
          if (widget.section == 'zonas') zoneSection(),
          if (widget.section == 'repartidores') ...[
            if (drivers.isEmpty && !loading) const Text('No hay repartidores por mostrar.'),
            for (final driver in drivers) ListTile(
              contentPadding: EdgeInsets.zero, leading: const Icon(Icons.person_outline),
              title: Text(driver['nombre']?.toString() ?? ''),
              subtitle: Text(driver['email']?.toString() ?? '')),
          ],
        ]));
    }

    return LayoutBuilder(builder: (context, constraints) {
      final wide = constraints.maxWidth >= 900;
      final padding = constraints.maxWidth > 1460 ? (constraints.maxWidth - 1396) / 2 : 20.0;
      return RefreshIndicator(onRefresh: refresh, child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(padding, 24, padding, 36), children: [
          Wrap(spacing: 18, runSpacing: 14, alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center, children: [
              const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Operación', style: TextStyle(color: ink, fontSize: 32, fontWeight: FontWeight.w900)),
                Text('Pedidos, entregas y operación por zona.', style: TextStyle(color: quiet)),
              ]),
              Wrap(spacing: 8, children: [
                OutlinedButton.icon(onPressed: loading ? null : refresh,
                  icon: const Icon(Icons.refresh_rounded), label: const Text('Actualizar datos')),
                FilledButton.icon(onPressed: loading ? null : createDriver,
                  style: FilledButton.styleFrom(backgroundColor: ink, foregroundColor: Colors.white),
                  icon: const Icon(Icons.person_add_alt_1_outlined), label: const Text('Nuevo repartidor')),
              ]),
            ]),
          const SizedBox(height: 22),
          if (loading) const LinearProgressIndicator(color: ink),
          if (error != null) Padding(padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(error!, style: const TextStyle(color: Color(0xFF9F3D2D)))),
          Container(color: steel, padding: const EdgeInsets.symmetric(vertical: 10),
            child: wide ? Row(children: [
              summary('Clientes', number(users['cliente'])), summary('Repartidores', number(users['repartidor'])),
              summary('Pedidos', number(orderCount)), summary('Entregas pendientes', number(pendingCount)),
            ]) : Column(children: [
              Row(children: [summary('Clientes', number(users['cliente'])), summary('Repartidores', number(users['repartidor']))]),
              Row(children: [summary('Pedidos', number(orderCount)), summary('Entregas pendientes', number(pendingCount))]),
            ])),
          const SizedBox(height: 18),
          if (wide) Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: orderSections()), const SizedBox(width: 18),
            SizedBox(width: 310, child: zoneSection()),
          ]) else ...[orderSections(), const SizedBox(height: 16), zoneSection()],
        ]));
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.admin) return _adminDashboard();
    const navy = CraftPalette.petroleum;
    const teal = CraftPalette.copperDark;
    const muted = CraftPalette.quiet;
    final zones = (stats['zonas'] as Map?) ?? {};
    final userStats = (stats['usuarios_por_rol'] as Map?) ?? {};
    final totalOrders = zones.values.fold<int>(0,
      (sum, item) => sum + ((item as Map)['pedidos'] as num).toInt());
    final totalPending = zones.values.fold<int>(0,
      (sum, item) => sum +
        ((item as Map)['entregas_pendientes'] as num).toInt());
    final unfinished = orders.where(
      (order) => order['estado_entrega'] != 'entregado').length;

    return RefreshIndicator(
      onRefresh: refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
        children: [
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(25),
              gradient: const LinearGradient(colors: [
                navy, Color(0xFF315A42)])),
            child: Stack(children: [
              const Positioned(right: -45, top: -62,
                child: Icon(Icons.water_drop,
                  size: 235, color: Color(0x126FECD4))),
              Padding(
                padding: const EdgeInsets.all(27),
                child: Wrap(
                  spacing: 18, runSpacing: 20,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    Column(mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.admin
                            ? 'PANEL DE OPERACIONES'
                            : 'PORTAL DE REPARTO',
                          style: const TextStyle(
                            color: CraftPalette.lime,
                            fontSize: 10, fontWeight: FontWeight.w900,
                            letterSpacing: 2)),
                        const SizedBox(height: 9),
                        Text(widget.admin
                          ? 'Controla toda la operación.'
                          : 'Tus entregas, una a una.',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 28, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 9),
                        Text(widget.admin
                          ? 'Pedidos, zonas, equipo e inventario de Craftcito.'
                          : 'Gestiona solamente los pedidos asignados a tu cuenta.',
                          style: const TextStyle(
                            color: CraftPalette.bone, fontSize: 13)),
                      ]),
                    Wrap(spacing: 10, runSpacing: 10, children: [
                      OutlinedButton.icon(
                        onPressed: loading ? null : refresh,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(
                            color: Color(0x70FFFFFF))),
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Actualizar'),
                      ),
                      if (widget.admin) FilledButton.icon(
                        onPressed: loading ? null : createDriver,
                        style: FilledButton.styleFrom(
                          backgroundColor: CraftPalette.lime,
                          foregroundColor: navy),
                        icon: const Icon(Icons.person_add_alt_1_rounded),
                        label: const Text('Nuevo repartidor'),
                      ),
                    ]),
                  ],
                ),
              ),
            ]),
          ),
          if (loading) const Padding(
            padding: EdgeInsets.only(top: 12),
            child: LinearProgressIndicator()),
          if (error != null) Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(error!,
              style: const TextStyle(color: Colors.red))),
          const SizedBox(height: 22),
          Text(widget.admin ? 'Visión general' : 'Resumen de mi ruta',
            style: const TextStyle(
              color: navy, fontSize: 21, fontWeight: FontWeight.w900)),
          const SizedBox(height: 12),
          Wrap(spacing: 11, runSpacing: 11, children: widget.admin
            ? [
                _metric('Clientes', (userStats['cliente'] ?? 0).toString(),
                  Icons.people_outline),
                _metric('Repartidores',
                  (userStats['repartidor'] ?? 0).toString(),
                  Icons.delivery_dining_outlined),
                _metric('Pedidos', totalOrders.toString(),
                  Icons.receipt_long_outlined),
                _metric('Entregas pendientes', totalPending.toString(),
                  Icons.pending_actions_outlined),
              ]
            : [
                _metric('Mis pedidos', orders.length.toString(),
                  Icons.inventory_2_outlined),
                _metric('En proceso', unfinished.toString(),
                  Icons.route_outlined),
                _metric('Terminados', (orders.length - unfinished).toString(),
                  Icons.task_alt_rounded),
              ]),
          if (widget.admin) ...[
            const SizedBox(height: 24),
            const Text('Operación por zona',
              style: TextStyle(
                color: navy, fontSize: 20, fontWeight: FontWeight.w900)),
            const SizedBox(height: 12),
            Wrap(spacing: 12, runSpacing: 12, children: [
              for (final zone in zones.entries)
                Container(
                  width: 315, padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(19),
                    border: Border.all(
                      color: CraftPalette.line)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        const Icon(Icons.location_city_outlined,
                          size: 19, color: teal),
                        const SizedBox(width: 9),
                        Text(zone.key.toString().toUpperCase(),
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1, color: navy)),
                      ]),
                      const SizedBox(height: 14),
                      Text('Ventas simuladas',
                        style: const TextStyle(color: muted, fontSize: 12)),
                      Text('MXN ${((zone.value as Map)['ventas_simuladas'] as num).toStringAsFixed(2)}',
                        style: const TextStyle(
                          color: navy, fontWeight: FontWeight.w900,
                          fontSize: 23)),
                      const Divider(height: 23),
                      Text("${(zone.value as Map)['productos']} productos  ·  ${(zone.value as Map)['pedidos']} pedidos",
                        style: const TextStyle(
                          color: muted, fontSize: 12)),
                      if ((zone.value as Map)['descuentos_otorgados'] != null)
                        Text('Descuentos: ${formatMxn(((zone.value as Map)['descuentos_otorgados'] as num).toDouble())}'
                            ' en ${(zone.value as Map)['pedidos_con_descuento']} pedidos',
                          style: const TextStyle(color: muted, fontSize: 12)),
                    ]),
                ),
            ]),
          ],
          const SizedBox(height: 26),
          Text(widget.admin ? 'Pedidos recientes' : 'Mis entregas',
            style: const TextStyle(
              fontSize: 21, fontWeight: FontWeight.w900,
              color: navy)),
          const SizedBox(height: 7),
          Text(widget.admin
            ? 'Últimos 50 pedidos por zona. Asigna un repartidor cuando estén pendientes.'
            : 'Los cambios se registran en el servidor. El mapa y la posición son simulados.',
            style: const TextStyle(
              fontSize: 12, color: muted)),
          const SizedBox(height: 12),
          if (orders.isEmpty && !loading)
            Container(
              padding: const EdgeInsets.all(30),
              decoration: BoxDecoration(color: CraftPalette.cream,
                borderRadius: BorderRadius.circular(20)),
              child: const Column(children: [
                Icon(Icons.inventory_2_outlined,
                  color: teal, size: 41),
                SizedBox(height: 10),
                Text('Sin pedidos por mostrar.',
                  style: TextStyle(
                    color: navy, fontWeight: FontWeight.w700)),
              ])),
          for (final order in orders)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: CraftPalette.cream,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: CraftPalette.line)),
              child: Wrap(spacing: 16, runSpacing: 11,
                crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Container(
                    height: 54, width: 54,
                    decoration: BoxDecoration(
                      color: CraftPalette.parchment,
                      borderRadius: BorderRadius.circular(16)),
                    child: const Icon(Icons.local_shipping_outlined,
                      size: 27, color: teal)),
                  SizedBox(width: 230, child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text("Pedido #${order['id']}  ·  ${order['zona'].toString().toUpperCase()}",
                        style: const TextStyle(color: navy,
                          fontWeight: FontWeight.w900,
                          fontSize: 15)),
                      if (widget.admin)
                        Text(order['cliente_nombre']?.toString() ?? '',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: muted)),
                      if (widget.admin)
                        Text(order['cliente_email']?.toString() ?? '',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: muted, fontSize: 11)),
                      if (!widget.admin)
                        Text("Importe del pedido: MXN ${(order['total'] as num).toStringAsFixed(2)}",
                          style: const TextStyle(color: muted)),
                    ],
                  )),
                  Chip(
                    avatar: Icon(
                      order['estado_entrega'] == 'entregado'
                        ? Icons.check_circle_outline
                        : Icons.schedule_outlined,
                      color: teal, size: 16),
                    label: Text(_stageLabel(
                      order['estado_entrega']?.toString() ?? 'sin_asignar'),
                      style: const TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w700)),
                    backgroundColor: const Color(0xFFEAF7F3),
                    side: BorderSide.none,
                  ),
                  if (widget.admin)
                    Text("MXN ${(order['total'] as num).toStringAsFixed(2)}",
                      style: const TextStyle(
                        fontWeight: FontWeight.w800, color: navy)),
                  if (widget.admin &&
                      order['repartidor_usuario_id'] == null &&
                      order['estado'] == 'confirmado')
                    FilledButton.icon(
                      onPressed: () => assign(order),
                      icon: const Icon(Icons.person_add_alt_1_outlined,
                        size: 18),
                      label: const Text('Asignar repartidor'),
                    ),
                  if (widget.admin &&
                      order['repartidor_usuario_id'] != null)
                    Text("Repartidor #${order['repartidor_usuario_id']}",
                      style: const TextStyle(color: muted)),
                  if (!widget.admin &&
                      order['estado_entrega'] != 'entregado') ...[
                    FilledButton.icon(
                      onPressed: () => advance(order),
                      icon: const Icon(Icons.arrow_forward_rounded),
                      label: Text(_nextAction(
                        order['estado_entrega']?.toString() ?? '')),
                    ),
                  ],
                  if (!widget.admin)
                    OutlinedButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => DriverRouteScreen(
                            zone: order['zona'].toString(),
                            orderId: (order['id'] as num).toInt(),
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.map_outlined),
                      label: const Text('Ver recorrido'),
                    ),
                  if (!widget.admin &&
                      order['estado_entrega'] != 'asignado')
                    OutlinedButton.icon(
                      onPressed: () => attachEvidence(order),
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: const Text('Adjuntar evidencia'),
                    ),
                ]),
            ),
        ],
      ),
    );
  }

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
