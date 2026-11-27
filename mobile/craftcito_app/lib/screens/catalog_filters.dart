import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/app_state.dart';

const _navy = Color(0xFF102F3F);
const _teal = Color(0xFF008F8B);
const _muted = Color(0xFF667F89);

class CatalogFilters extends StatefulWidget {
  const CatalogFilters({super.key});

  @override
  State<CatalogFilters> createState() => _CatalogFiltersState();
}

class _CatalogFiltersState extends State<CatalogFilters> {
  final search = TextEditingController();
  Timer? debounce;

  @override
  void dispose() {
    debounce?.cancel();
    search.dispose();
    super.dispose();
  }

  void searchLater(String query) {
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) context.read<AppState>().searchProducts(query);
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return LayoutBuilder(builder: (context, bounds) {
      final narrow = bounds.maxWidth < 700;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: narrow ? 162 : 198,
            clipBehavior: Clip.antiAlias,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [_navy, Color(0xFF066C77)]),
            ),
            child: Stack(children: [
              Positioned(
                right: narrow ? -45 : 55,
                top: narrow ? -23 : -20,
                child: Icon(Icons.water_drop_rounded,
                  size: narrow ? 180 : 260,
                  color: const Color(0x1645E6CF)),
              ),
              if (!narrow)
                const Positioned(
                  right: 95, bottom: -31,
                  child: Icon(Icons.plumbing, size: 170,
                    color: Color(0x2163EDE1)),
                ),
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: narrow ? 19 : 42,
                  vertical: narrow ? 15 : 29),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Container(width: 7, height: 7,
                        decoration: const BoxDecoration(
                          color: Color(0xFF6FEDD7),
                          shape: BoxShape.circle)),
                      const SizedBox(width: 8),
                      const Flexible(child: Text(
                        'TU TIENDA DE SUMINISTROS HIDRÁULICOS',
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Color(0xFFA4F0E3),
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.5, fontSize: 10))),
                    ]),
                    const SizedBox(height: 13),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: narrow ? 340 : 680),
                      child: Text('Todo para el agua. Todo en un lugar.',
                        maxLines: 2,
                        style: TextStyle(
                          height: 1.07,
                          fontSize: narrow ? 27 : 37,
                          color: Colors.white,
                          fontWeight: FontWeight.w900)),
                    ),
                    const SizedBox(height: 12),
                    Text('Tinacos, tuberías, bombas, conexiones y más.',
                      style: TextStyle(
                        fontSize: narrow ? 12 : 14,
                        color: const Color(0xFFCFEEEB))),
                    if (!narrow) ...[
                      const SizedBox(height: 15),
                      const Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.verified_outlined, size: 15,
                          color: Color(0xFF8AEAD9)),
                        SizedBox(width: 6),
                        Text('Inventario por zona',
                          style: TextStyle(
                            color: Color(0xFFE3F6F4), fontSize: 12)),
                        SizedBox(width: 19),
                        Icon(Icons.local_shipping_outlined, size: 16,
                          color: Color(0xFF8AEAD9)),
                        SizedBox(width: 6),
                        Text('Entregas simuladas',
                          style: TextStyle(
                            color: Color(0xFFE3F6F4), fontSize: 12)),
                      ]),
                    ],
                  ],
                ),
              ),
              if (!narrow)
                Positioned(right: 30, bottom: 20,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 9),
                    decoration: BoxDecoration(
                      color: const Color(0x382A8888),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0x24FFFFFF))),
                    child: const Text('CATÁLOGO DE DEMOSTRACIÓN',
                      style: TextStyle(
                        color: Colors.white, fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.9)))),
            ]),
          ),
          Container(
            padding: EdgeInsets.fromLTRB(narrow ? 12 : 25, 17,
              narrow ? 12 : 25, 12),
            color: const Color(0xFFF4F8F8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!narrow)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 9),
                    child: Text('¿Qué necesitas para tu proyecto?',
                      style: TextStyle(
                        color: _navy, fontSize: 15,
                        fontWeight: FontWeight.w800)),
                  ),
                Wrap(spacing: 11, runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: narrow ? bounds.maxWidth - 24 : 470,
                      child: TextField(
                        controller: search,
                        onChanged: (value) {
                          setState(() {});
                          searchLater(value);
                        },
                        style: const TextStyle(
                          fontWeight: FontWeight.w500, color: _navy),
                        decoration: InputDecoration(
                          hintText: 'Buscar tinacos, tuberías, SKU...',
                          prefixIcon: const Icon(Icons.search_rounded,
                            color: _teal),
                          suffixIcon: search.text.isEmpty ? null : IconButton(
                            tooltip: 'Limpiar búsqueda',
                            onPressed: () {
                              search.clear();
                              setState(() {});
                              searchLater('');
                            },
                            icon: const Icon(Icons.close_rounded),
                          ),
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: const BorderSide(
                              color: Color(0xFFDFE9E9))),
                        ),
                      ),
                    ),
                    Container(
                      height: 53,
                      padding: const EdgeInsets.symmetric(horizontal: 13),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(
                          color: const Color(0xFFDCE6E8)),
                        borderRadius: BorderRadius.circular(15)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.location_on_outlined,
                          color: _teal),
                        const SizedBox(width: 9),
                        const Text('Zona:', style: TextStyle(
                          color: _muted, fontSize: 12)),
                        const SizedBox(width: 8),
                        DropdownButton<String>(
                          value: state.zone,
                          borderRadius: BorderRadius.circular(12),
                          underline: const SizedBox.shrink(),
                          items: const [
                            DropdownMenuItem(
                              value: 'norte', child: Text('Norte')),
                            DropdownMenuItem(
                              value: 'centro', child: Text('Centro')),
                            DropdownMenuItem(
                              value: 'sur', child: Text('Sur')),
                          ],
                          onChanged: state.loading ? null : (zone) {
                            if (zone == null) return;
                            debounce?.cancel();
                            search.clear();
                            setState(() {});
                            state.setZone(zone);
                          },
                        ),
                      ]),
                    ),
                    OutlinedButton.icon(
                      onPressed: state.loading ? null : state.loadCatalog,
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Actualizar'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _navy,
                        backgroundColor: Colors.white,
                        minimumSize: const Size(118, 53),
                        side: const BorderSide(color: Color(0xFFDCE6E8)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15))),
                    ),
                  ]),
              ],
            ),
          ),
          Container(
            padding: EdgeInsets.fromLTRB(narrow ? 12 : 25, 6,
              narrow ? 12 : 25, 9),
            child: Row(children: [
              const Icon(Icons.grid_view_rounded, size: 20, color: _teal),
              const SizedBox(width: 8),
              const Text('Explorar categorías',
                style: TextStyle(color: _navy,
                  fontWeight: FontWeight.w900, fontSize: 15)),
              const Spacer(),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: Text(
                  state.totalProducts.toString() + ' resultados',
                  key: ValueKey(state.totalProducts),
                  style: const TextStyle(
                    fontSize: 12, color: _muted,
                    fontWeight: FontWeight.w600)),
              ),
            ]),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(
                horizontal: narrow ? 12 : 25),
              children: [
                _categoryChip(state, null, 'Todos los productos'),
                for (final category in state.categories)
                  _categoryChip(state, category, category),
              ],
            ),
          ),
          const SizedBox(height: 5),
        ],
      );
    });
  }

  Widget _categoryChip(AppState app, String? value, String label) {
    final selected = app.selectedCategory == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        selected: selected,
        showCheckmark: false,
        label: Text(label, style: TextStyle(
          fontSize: 12,
          fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
          color: selected ? Colors.white : _navy)),
        selectedColor: _navy,
        backgroundColor: Colors.white,
        side: BorderSide(
          color: selected ? _navy : const Color(0xFFDDE8EA)),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14)),
        onSelected: app.loading ? null : (_) => app.selectCategory(value),
      ),
    );
  }
}
