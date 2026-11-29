import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/app_state.dart';
import '../design/design_system.dart';
import 'product_artwork.dart';

class CatalogFilters extends StatefulWidget {
  const CatalogFilters({super.key, this.onResultsChanged});
  final VoidCallback? onResultsChanged;
  @override
  State<CatalogFilters> createState() => _CatalogFiltersState();
}

class _CatalogFiltersState extends State<CatalogFilters> {
  final _query = TextEditingController();
  Timer? _debounce;
  @override
  void dispose() { _debounce?.cancel(); _query.dispose(); super.dispose(); }
  void search(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 320), () {
      if (mounted) context.read<AppState>().searchProducts(text);
    });
  }
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return LayoutBuilder(builder: (context, constraints) {
      final mobile = constraints.maxWidth < 700;
      final edge = constraints.maxWidth > 1530 ? (constraints.maxWidth - 1460) / 2 : mobile ? 16.0 : 30.0;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(color: CraftPalette.cream, padding: EdgeInsets.fromLTRB(edge, 10, edge, 10), child: Row(children: [
          Expanded(child: TextField(controller: _query, onChanged: (value) { setState(() {}); search(value); }, textInputAction: TextInputAction.search,
            decoration: InputDecoration(hintText: 'Buscar producto o SKU', prefixIcon: const Icon(Icons.search),
              suffixIcon: _query.text.isEmpty ? null : IconButton(tooltip: 'Limpiar búsqueda', onPressed: () { _query.clear(); setState(() {}); search(''); }, icon: const Icon(Icons.close)),
              filled: true, fillColor: Colors.white, isDense: true, contentPadding: const EdgeInsets.symmetric(vertical: 14),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: CraftPalette.line))))),
          const SizedBox(width: 8),
          Container(padding: const EdgeInsets.symmetric(horizontal: 8), decoration: BoxDecoration(border: Border.all(color: CraftPalette.line), borderRadius: BorderRadius.circular(6)),
            child: DropdownButtonHideUnderline(child: DropdownButton<String>(value: app.zone, icon: const Icon(Icons.expand_more),
              items: const [DropdownMenuItem(value: 'norte', child: Text('Norte')), DropdownMenuItem(value: 'centro', child: Text('Centro')), DropdownMenuItem(value: 'sur', child: Text('Sur'))],
              onChanged: app.loading ? null : (value) { if (value == null) return; _debounce?.cancel(); _query.clear(); setState(() {}); app.setZone(value); }))),
        ])),
        Padding(padding: EdgeInsets.fromLTRB(edge, 18, edge, 10), child: Row(children: [
          const Expanded(child: Text('COMPRA POR CATEGORÍA', style: TextStyle(color: CraftPalette.petroleum, fontSize: 12, letterSpacing: 1, fontWeight: FontWeight.w900))),
          Text('${app.totalProducts} productos', style: const TextStyle(fontSize: 12, color: CraftPalette.quiet)),
        ])),
        SizedBox(height: mobile ? 78 : 82, child: ListView(scrollDirection: Axis.horizontal, padding: EdgeInsets.symmetric(horizontal: edge), children: [
          _category(app, null, 'Todos'), for (final name in app.categories) _category(app, name, name),
        ])),
      ]);
    });
  }
  Widget _category(AppState app, String? value, String title) {
    final selected = app.selectedCategory == value;
    return Padding(padding: const EdgeInsets.only(right: 10), child: Material(color: selected ? CraftPalette.petroleum : CraftPalette.cream, borderRadius: BorderRadius.circular(6), child: InkWell(
      borderRadius: BorderRadius.circular(6), onTap: app.loading ? null : () { app.selectCategory(value); },
      child: Container(width: 160, padding: const EdgeInsets.all(7), decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), border: Border.all(color: selected ? CraftPalette.petroleum : CraftPalette.line)),
        child: Row(children: [SizedBox(width: 54, height: 60, child: value == null ? const ColoredBox(color: CraftPalette.parchment, child: Icon(Icons.grid_view_rounded, color: CraftPalette.petroleum)) : ProductArtwork(category: value)),
          const SizedBox(width: 9), Expanded(child: Text(title, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(color: selected ? CraftPalette.cream : CraftPalette.ink, fontWeight: FontWeight.w800, fontSize: 12))),
        ])))));
  }
}
