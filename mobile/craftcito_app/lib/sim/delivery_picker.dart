import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../design/design_system.dart';
import '../state/app_state.dart';
import 'sim_map.dart';

/// "Entregar en": colonias frecuentes o una esquina elegida tocando el mapa.
class DeliveryPicker extends StatefulWidget {
  const DeliveryPicker({super.key});

  @override
  State<DeliveryPicker> createState() => _DeliveryPickerState();
}

class _DeliveryPickerState extends State<DeliveryPicker> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<AppState>().ensureSimMap());
  }

  Future<void> _openMap(SimMapData map) async {
    final app = context.read<AppState>();
    final chosen = await showDialog<int>(context: context, builder: (_) => _MapDialog(
      map: map, zone: app.zone, initial: app.deliveryNode));
    if (chosen != null) await app.setDelivery(chosen, _label(map, chosen));
  }

  String _label(SimMapData map, int node) {
    final colonia = map.colonias.where((c) => c.node == node).firstOrNull;
    if (colonia != null) return colonia.label;
    final p = map.nodes[node];
    final h = map.streetsH.reduce((a, b) => (a.$2 - p.dy).abs() <= (b.$2 - p.dy).abs() ? a : b).$1;
    final v = map.streetsV.reduce((a, b) => (a.$2 - p.dx).abs() <= (b.$2 - p.dx).abs() ? a : b).$1;
    return '$v y $h';
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final map = app.simMap;
    if (map == null) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: context.craftSoft, borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.location_on_rounded, color: CraftPalette.coral, size: 20),
          const SizedBox(width: 6),
          Text('Entregar en', style: CraftType.label(size: 12, color: context.craftQuiet, spacing: 0.5)),
        ]),
        const SizedBox(height: 4),
        Text(app.deliveryLabel ?? 'Elige una colonia o una esquina en el mapa',
          style: CraftType.body(size: 15, weight: FontWeight.w800, color: context.craftText)),
        const SizedBox(height: 10),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final c in map.colonias)
            ChoiceChip(
              label: Text(c.name),
              selected: app.deliveryNode == c.node,
              onSelected: (_) => app.setDelivery(c.node, c.label),
            ),
          ActionChip(
            avatar: const Icon(Icons.map_outlined, size: 18),
            label: const Text('Elegir en el mapa'),
            onPressed: () => _openMap(map),
          ),
        ]),
        const SizedBox(height: 6),
        Text('Ubicación ilustrativa en el mapa esquemático; no se usa GPS.',
          style: CraftType.body(size: 11.5, color: context.craftQuiet)),
      ]),
    );
  }
}

class _MapDialog extends StatefulWidget {
  const _MapDialog({required this.map, required this.zone, this.initial});
  final SimMapData map;
  final String zone;
  final int? initial;

  @override
  State<_MapDialog> createState() => _MapDialogState();
}

class _MapDialogState extends State<_MapDialog> {
  int? _node;

  @override
  void initState() {
    super.initState();
    _node = widget.initial;
  }

  @override
  Widget build(BuildContext context) {
    final branch = widget.map.branches.firstWhere((b) => b.zone == widget.zone);
    final size = MediaQuery.sizeOf(context);
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: SizedBox(
        width: size.width.clamp(300, 760).toDouble(),
        height: (size.height * 0.78).clamp(380, 620).toDouble(),
        child: Column(children: [
          Expanded(child: SimMapView(
            data: widget.map,
            hint: 'Toca el mapa para elegir tu esquina de entrega',
            pins: [
              if (_node != null)
                SimPin(widget.map.nodes[_node!], color: CraftPalette.coral, label: 'Entrega aquí', pulse: true),
            ],
            focus: SimMapData.city,
            onTapNode: (n) => setState(() => _node = n),
          )),
          Padding(padding: const EdgeInsets.all(14), child: Row(children: [
            Expanded(child: Text('Te surte la ${branch.name} (zona elegida en la tienda).',
              style: CraftType.body(size: 12.5, color: context.craftQuiet))),
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
            const SizedBox(width: 6),
            FilledButton(
              onPressed: _node == null ? null : () => Navigator.pop(context, _node),
              style: FilledButton.styleFrom(backgroundColor: CraftPalette.copper),
              child: const Text('Usar esta esquina'),
            ),
          ])),
        ]),
      ),
    );
  }
}
