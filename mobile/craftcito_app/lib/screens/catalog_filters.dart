import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  final _searchFocus = FocusNode(debugLabel: 'busqueda-catalogo');
  Timer? _debounce;
  String _shownQuery = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // La búsqueda puede venir de la portada: reflejarla en este campo.
    final query = context.watch<AppState>().searchQuery;
    if (query != _shownQuery && !_searchFocus.hasFocus) {
      _shownQuery = query;
      _query.text = query;
    }
  }

  @override
  void dispose() { _debounce?.cancel(); _query.dispose(); _searchFocus.dispose(); super.dispose(); }
  void _clear() { _query.clear(); setState(() {}); search(''); }
  void search(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 320), () {
      if (mounted) context.read<AppState>().searchProducts(text);
    });
  }
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final c = context.craft;
    return LayoutBuilder(builder: (context, constraints) {
      final mobile = constraints.maxWidth < 700;
      final edge = constraints.maxWidth > 1530 ? (constraints.maxWidth - 1460) / 2 : mobile ? 16.0 : 30.0;
      // Teclado en escritorio/web: Ctrl+K o "/" enfoca la búsqueda; Esc la limpia.
      return CallbackShortcuts(bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): _searchFocus.requestFocus,
        const SingleActivator(LogicalKeyboardKey.slash): _searchFocus.requestFocus,
      }, child: Focus(autofocus: !mobile, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(color: c.surface, padding: EdgeInsets.fromLTRB(edge, 10, edge, 10), child: Row(children: [
          Expanded(child: CallbackShortcuts(bindings: {
            const SingleActivator(LogicalKeyboardKey.escape): _clear,
          }, child: TextField(controller: _query, focusNode: _searchFocus, onChanged: (value) { setState(() {}); search(value); }, textInputAction: TextInputAction.search,
            decoration: InputDecoration(hintText: mobile ? 'Buscar producto o SKU' : 'Buscar producto o SKU  (Ctrl+K)', prefixIcon: const Icon(Icons.search),
              suffixIcon: _query.text.isEmpty ? null : IconButton(tooltip: 'Limpiar búsqueda', onPressed: _clear, icon: const Icon(Icons.close)),
              filled: true, fillColor: c.background, isDense: true, contentPadding: const EdgeInsets.symmetric(vertical: 14),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide(color: c.line)))))),
          const SizedBox(width: 8),
          Container(padding: const EdgeInsets.symmetric(horizontal: 8), decoration: BoxDecoration(border: Border.all(color: c.line), borderRadius: BorderRadius.circular(6)),
            child: DropdownButtonHideUnderline(child: DropdownButton<String>(value: app.zone, icon: const Icon(Icons.expand_more),
              dropdownColor: c.surface, style: TextStyle(color: c.text, fontSize: 14),
              items: const [DropdownMenuItem(value: 'norte', child: Text('Norte')), DropdownMenuItem(value: 'centro', child: Text('Centro')), DropdownMenuItem(value: 'sur', child: Text('Sur'))],
              onChanged: app.loading ? null : (value) { if (value == null) return; _debounce?.cancel(); _query.clear(); setState(() {}); app.setZone(value); }))),
        ])),
        Padding(padding: EdgeInsets.fromLTRB(edge, 18, edge, 10), child: Row(children: [
          Expanded(child: Text('COMPRA POR CATEGORÍA', style: TextStyle(color: c.actionText, fontSize: 12, letterSpacing: 1, fontWeight: FontWeight.w900))),
          Text('${app.totalProducts} productos', style: TextStyle(fontSize: 12, color: c.quiet)),
        ])),
        // Filtros del catálogo masivo: descuentos, disponibilidad y orden.
        Padding(padding: EdgeInsets.fromLTRB(edge, 0, edge, 10), child: Wrap(spacing: 8, runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center, children: [
          FilterChip(key: const Key('filtro-promocion'),
            avatar: Icon(Icons.local_offer_outlined, size: 16, color: app.promoOnly ? c.onAction : c.promoText),
            label: const Text('Con descuento'), selected: app.promoOnly, showCheckmark: false,
            onSelected: app.loading ? null : app.setPromoOnly),
          FilterChip(key: const Key('filtro-disponible'),
            avatar: Icon(Icons.inventory_2_outlined, size: 16, color: app.availableOnly ? c.onAction : c.stockOk),
            label: const Text('Solo disponibles'), selected: app.availableOnly, showCheckmark: false,
            onSelected: app.loading ? null : app.setAvailableOnly),
          Container(padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(border: Border.all(color: c.line), borderRadius: BorderRadius.circular(8)),
            child: DropdownButtonHideUnderline(child: DropdownButton<String>(
              key: const Key('orden-catalogo'), value: app.sortOrder, isDense: true,
              icon: const Icon(Icons.sort_rounded, size: 18),
              dropdownColor: c.surface, style: TextStyle(color: c.text, fontSize: 13),
              items: const [
                DropdownMenuItem(value: 'relevancia', child: Text('Más relevantes')),
                DropdownMenuItem(value: 'precio_asc', child: Text('Menor precio')),
                DropdownMenuItem(value: 'precio_desc', child: Text('Mayor precio')),
                DropdownMenuItem(value: 'nombre', child: Text('Nombre A-Z')),
              ],
              onChanged: app.loading ? null : (v) { if (v != null) app.setSortOrder(v); }))),
        ])),
        SizedBox(height: mobile ? 78 : 82, child: ListView(scrollDirection: Axis.horizontal, padding: EdgeInsets.symmetric(horizontal: edge), children: [
          _category(app, null, 'Todos'), for (final name in app.categories) _category(app, name, name),
        ])),
      ])));
    });
  }
  Widget _category(AppState app, String? value, String title) {
    final selected = app.selectedCategory == value;
    final c = context.craft;
    return Padding(padding: const EdgeInsets.only(right: 10), child: Material(color: selected ? c.action : c.surface, borderRadius: BorderRadius.circular(6), child: InkWell(
      borderRadius: BorderRadius.circular(6), onTap: app.loading ? null : () { app.selectCategory(value); },
      child: Container(width: 160, padding: const EdgeInsets.all(7), decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), border: Border.all(color: selected ? c.action : c.line)),
        child: Row(children: [SizedBox(width: 54, height: 60, child: value == null ? ColoredBox(color: c.soft, child: Icon(Icons.grid_view_rounded, color: c.actionText)) : ProductArtwork(category: value)),
          const SizedBox(width: 9), Expanded(child: Text(title, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(color: selected ? c.onAction : c.text, fontWeight: FontWeight.w800, fontSize: 12))),
        ])))));
  }
}
