import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../design/design_system.dart';
import '../design/price_tag.dart';
import '../services/api_client.dart';
import '../state/app_state.dart';

/// Gestión de promociones (solo administradores; la API valida el rol en cada llamada).
///
/// Crear, editar, activar y desactivar. Las reglas (0 < % ≤ 90, fin posterior al inicio,
/// categoría o SKU existentes, sin promociones duplicadas) las aplica la API: aquí solo se
/// validan los campos para avisar antes de enviar.
class AdminPromotions extends StatefulWidget {
  const AdminPromotions({super.key});
  @override
  State<AdminPromotions> createState() => _AdminPromotionsState();
}

class _AdminPromotionsState extends State<AdminPromotions> {
  List<Map<String, dynamic>> promotions = [];
  Map<String, dynamic>? alignment;   // comparación de las tres zonas
  bool loading = false;
  String? error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => load());
  }

  Future<void> load() async {
    final app = context.read<AppState>();
    setState(() { loading = true; error = null; });
    try {
      final data = await app.api.request('/v1/admin/promotions', token: app.token) as Map;
      if (!mounted) return;
      setState(() {
        promotions = [for (final p in data['promotions'] as List) Map<String, dynamic>.from(p as Map)];
        final a = data['alineacion'];
        alignment = a is Map ? Map<String, dynamic>.from(a) : null;
      });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> reconcile() async {
    final app = context.read<AppState>();
    setState(() { loading = true; error = null; });
    try {
      await app.api.request('/v1/admin/promotions/reconciliar', method: 'POST', token: app.token, body: const {});
      await load();
    } catch (e) {
      if (mounted) setState(() { error = e.toString(); loading = false; });
    }
  }

  Future<void> toggle(Map<String, dynamic> promo, bool active) async {
    final app = context.read<AppState>();
    setState(() { loading = true; error = null; });
    try {
      await app.api.request('/v1/admin/promotions/${promo['codigo']}', method: 'PATCH',
        token: app.token, body: {'activa': active});
      await load();
      await app.loadPromotions();
      await app.loadCatalog();
    } catch (e) {
      if (mounted) setState(() { error = e.toString(); loading = false; });
    }
  }

  Future<void> edit([Map<String, dynamic>? promo]) async {
    final saved = await showDialog<bool>(context: context,
      builder: (_) => _PromotionDialog(promo: promo));
    if (saved == true && mounted) {
      await load();
      if (!mounted) return;
      final app = context.read<AppState>();
      await app.loadPromotions();
      await app.loadCatalog();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.craft;
    return ListView(padding: const EdgeInsets.all(22), children: [
      Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12, runSpacing: 10, children: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text('Promociones', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: c.text)),
          Text('Se aplican en las tres zonas. Un producto recibe solo el mayor descuento vigente.',
            style: TextStyle(color: c.quiet, fontSize: 12)),
        ]),
        Wrap(spacing: 8, children: [
          OutlinedButton.icon(onPressed: loading ? null : load,
            icon: const Icon(Icons.refresh_rounded), label: const Text('Actualizar')),
          FilledButton.icon(key: const Key('nueva-promocion'), onPressed: loading ? null : () => edit(),
            icon: const Icon(Icons.add_rounded), label: const Text('Nueva promoción')),
        ]),
      ]),
      const SizedBox(height: 14),
      if (loading) const LinearProgressIndicator(),
      if (error != null) Padding(padding: const EdgeInsets.symmetric(vertical: 10),
        child: Text(error!, style: TextStyle(color: c.error))),
      if (alignment != null && alignment!['alineadas'] != true)
        _Misaligned(data: alignment!, onReconcile: loading ? null : reconcile),
      if (!loading && promotions.isEmpty && error == null)
        Padding(padding: const EdgeInsets.all(20), child: Text('No hay promociones registradas.',
          style: TextStyle(color: c.quiet))),
      for (final p in promotions) Card(child: Padding(padding: const EdgeInsets.all(14), child: Wrap(
        alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 14, runSpacing: 8, children: [
          SizedBox(width: 360, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              DiscountBadge(pct: (p['porcentaje'] as num).toDouble(), compact: true),
              const SizedBox(width: 8),
              Flexible(child: Text('${p['nombre']}', style: TextStyle(color: c.text, fontWeight: FontWeight.w800))),
            ]),
            const SizedBox(height: 4),
            Text('${p['codigo']} · ${p['categoria'] ?? 'SKU ${p['sku']}'}',
              style: TextStyle(color: c.quiet, fontSize: 12)),
            Text('${_day(p['inicio'])} → ${_day(p['fin'])}', style: TextStyle(color: c.quiet, fontSize: 12)),
          ])),
          _State(promo: p),
          Row(mainAxisSize: MainAxisSize.min, children: [
            Text(p['activa'] == true ? 'Activa' : 'Inactiva', style: TextStyle(color: c.text, fontSize: 12)),
            Switch(value: p['activa'] == true, onChanged: loading ? null : (v) => toggle(p, v)),
            IconButton(tooltip: 'Editar', onPressed: loading ? null : () => edit(p),
              icon: const Icon(Icons.edit_outlined)),
          ]),
        ]))),
    ]);
  }
}

/// Aviso cuando una zona quedó con otra versión de una promoción (precios distintos).
class _Misaligned extends StatelessWidget {
  const _Misaligned({required this.data, required this.onReconcile});
  final Map<String, dynamic> data;
  final VoidCallback? onReconcile;

  @override
  Widget build(BuildContext context) {
    final c = context.craft;
    final differences = (data['diferencias'] as List? ?? const []).cast<Map>();
    final silent = (data['sin_respuesta'] as List? ?? const []).join(', ');
    return Container(
      key: const Key('promociones-desalineadas'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(border: Border.all(color: c.warning, width: 1.5), borderRadius: BorderRadius.circular(12)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.sync_problem_rounded, color: c.warning),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Las zonas no tienen las mismas promociones',
            style: TextStyle(color: c.text, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          for (final d in differences) Text(d['fuente'] == null
              ? '${d['codigo']}: versiones en conflicto. Edítala y guárdala de nuevo para decidir cuál vale.'
              : '${d['codigo']}: falta actualizar ${(d['atrasadas'] as List).join(', ')}.',
            style: TextStyle(color: c.text, fontSize: 13)),
          if (silent.isNotEmpty) Text('Sin respuesta: $silent.', style: TextStyle(color: c.text, fontSize: 13)),
          const SizedBox(height: 4),
          Text('El servidor lo corrige solo cada minuto.', style: TextStyle(color: c.quiet, fontSize: 12)),
          const SizedBox(height: 8),
          OutlinedButton.icon(onPressed: onReconcile, icon: const Icon(Icons.sync_rounded), label: const Text('Alinear ahora')),
        ])),
      ]),
    );
  }
}

String _day(Object? iso) {
  final d = DateTime.tryParse('$iso')?.toLocal();
  if (d == null) return '—';
  String two(int v) => v.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
}

class _State extends StatelessWidget {
  const _State({required this.promo});
  final Map<String, dynamic> promo;

  @override
  Widget build(BuildContext context) {
    final c = context.craft;
    final now = DateTime.now();
    final start = DateTime.tryParse('${promo['inicio']}');
    final (label, color, icon) = promo['vigente'] == true
        ? ('Vigente', c.success, Icons.check_circle_outline)
        : promo['activa'] != true
            ? ('Desactivada', c.quiet, Icons.pause_circle_outline)
            : start != null && start.isAfter(now)
                ? ('Programada', c.warning, Icons.schedule_rounded)
                : ('Vencida', c.error, Icons.event_busy_outlined);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 16, color: color),
      const SizedBox(width: 4),
      Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w700)),
    ]);
  }
}

class _PromotionDialog extends StatefulWidget {
  const _PromotionDialog({this.promo});
  final Map<String, dynamic>? promo;
  @override
  State<_PromotionDialog> createState() => _PromotionDialogState();
}

class _PromotionDialogState extends State<_PromotionDialog> {
  final _form = GlobalKey<FormState>();
  late final code = TextEditingController(text: widget.promo?['codigo']?.toString() ?? '');
  late final name = TextEditingController(text: widget.promo?['nombre']?.toString() ?? '');
  late final pct = TextEditingController(text: widget.promo == null ? '' : '${widget.promo!['porcentaje']}');
  late final target = TextEditingController(
    text: (widget.promo?['categoria'] ?? widget.promo?['sku'] ?? '').toString());
  late bool bySku = widget.promo?['sku'] != null;
  late bool active = widget.promo?['activa'] != false;
  late DateTimeRange range = DateTimeRange(
    start: DateTime.tryParse('${widget.promo?['inicio']}')?.toLocal() ?? DateTime.now(),
    end: DateTime.tryParse('${widget.promo?['fin']}')?.toLocal() ?? DateTime.now().add(const Duration(days: 30)));
  bool saving = false;
  String? error;
  bool get _editing => widget.promo != null;

  @override
  void dispose() { code.dispose(); name.dispose(); pct.dispose(); target.dispose(); super.dispose(); }

  Future<void> _pickDates() async {
    final picked = await showDateRangePicker(context: context, initialDateRange: range,
      firstDate: DateTime(2024), lastDate: DateTime(2030));
    if (picked != null) {
      setState(() => range = DateTimeRange(start: picked.start,
        end: DateTime(picked.end.year, picked.end.month, picked.end.day, 23, 59)));
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final app = context.read<AppState>();
    setState(() { saving = true; error = null; });
    final body = {
      'codigo': code.text.trim(), 'nombre': name.text.trim(),
      // Texto decimal exacto: la API lo convierte a Decimal (no se envían flotantes).
      'porcentaje': pct.text.trim(),
      if (bySku) 'sku': target.text.trim() else 'categoria': target.text.trim(),
      'inicio': range.start.toUtc().toIso8601String(), 'fin': range.end.toUtc().toIso8601String(),
      'activa': active,
    };
    try {
      await app.api.request(_editing ? '/v1/admin/promotions/${code.text.trim()}' : '/v1/admin/promotions',
        method: _editing ? 'PUT' : 'POST', token: app.token, body: body);
      if (mounted) Navigator.of(context).pop(true);
    } on ApiFailure catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: AlertDialog(
      title: Text(_editing ? 'Editar promoción' : 'Nueva promoción'),
      content: SizedBox(width: 440, child: Form(key: _form, child: SingleChildScrollView(child: Column(
        mainAxisSize: MainAxisSize.min, children: [
          TextFormField(controller: code, enabled: !_editing,
            decoration: const InputDecoration(labelText: 'Código (p. ej. bombas-10)'),
            validator: (v) => RegExp(r'^[a-z0-9][a-z0-9-]{2,40}$').hasMatch(v?.trim() ?? '')
                ? null : 'Minúsculas, números y guiones (3 a 41)'),
          const SizedBox(height: 10),
          TextFormField(controller: name, decoration: const InputDecoration(labelText: 'Nombre visible'),
            validator: (v) => (v?.trim().length ?? 0) >= 3 ? null : 'Mínimo 3 caracteres'),
          const SizedBox(height: 10),
          TextFormField(controller: pct, keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Descuento (%)', suffixText: '%'),
            validator: (v) {
              final s = v?.trim() ?? '';
              final n = double.tryParse(s);
              if (!RegExp(r'^\d{1,2}(\.\d{1,2})?$').hasMatch(s) || n == null || n <= 0 || n > 90) {
                return 'Entre 0.01 y 90, máximo 2 decimales';
              }
              return null;
            }),
          const SizedBox(height: 10),
          SegmentedButton<bool>(segments: const [
            ButtonSegment(value: false, label: Text('Categoría')),
            ButtonSegment(value: true, label: Text('Producto (SKU)')),
          ], selected: {bySku}, onSelectionChanged: (s) => setState(() => bySku = s.first)),
          const SizedBox(height: 10),
          TextFormField(controller: target,
            decoration: InputDecoration(labelText: bySku ? 'SKU' : 'Categoría (p. ej. Bombas de agua)'),
            validator: (v) => (v?.trim().length ?? 0) >= 2 ? null : 'Obligatorio'),
          const SizedBox(height: 10),
          ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.date_range_outlined),
            title: Text('${_day(range.start.toIso8601String())} → ${_day(range.end.toIso8601String())}'),
            subtitle: const Text('Vigencia (hora local)'),
            trailing: TextButton(onPressed: saving ? null : _pickDates, child: const Text('Cambiar'))),
          SwitchListTile(contentPadding: EdgeInsets.zero, value: active, title: const Text('Activa'),
            onChanged: saving ? null : (v) => setState(() => active = v)),
          if (error != null) Text(error!, style: TextStyle(color: context.craft.error)),
        ])))),
      actions: [
        TextButton(onPressed: saving ? null : () => Navigator.of(context).pop(false), child: const Text('Cancelar')),
        FilledButton(onPressed: saving ? null : _save, child: Text(saving ? 'Guardando...' : 'Guardar')),
      ],
    ),
  );
}
