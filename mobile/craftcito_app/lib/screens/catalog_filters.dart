import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/app_state.dart';

const _ink = Color(0xFF172C2C);
const _muted = Color(0xFF687575);
const _mint = Color(0xFF9BF3D7);
const _soft = Color(0xFFF2F4F1);

class CatalogFilters extends StatefulWidget {
  const CatalogFilters({super.key, this.onResultsChanged});
  final VoidCallback? onResultsChanged;

  @override
  State<CatalogFilters> createState() => _CatalogFiltersState();
}

class _CatalogFiltersState extends State<CatalogFilters> {
  final TextEditingController _query = TextEditingController();
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _searchLater(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 320), () {
      if (mounted) {
        widget.onResultsChanged?.call();
        context.read<AppState>().searchProducts(text);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return LayoutBuilder(builder: (context, bounds) {
      final mobile = bounds.maxWidth < 700;
      final edge = bounds.maxWidth > 1500
          ? (bounds.maxWidth - 1440) / 2 : (mobile ? 16.0 : 30.0);
      return ColoredBox(
        color: Colors.white,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(edge, 12, edge, 0),
              child: Container(
                height: mobile ? 88 : 105,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: _ink,
                  borderRadius: BorderRadius.circular(17)),
                child: Stack(children: [
                  const Positioned(
                    right: -17, top: -64,
                    child: Icon(Icons.water_drop,
                      size: 216, color: Color(0x1254FFC2))),
                  const Positioned(
                    right: 55, bottom: -50,
                    child: Icon(Icons.plumbing,
                      size: 149, color: Color(0x1445FFD2))),
                  Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: mobile ? 18 : 27, vertical: 11),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text('CRAFTCITO  /  TIENDA HIDRÁULICA',
                          style: TextStyle(color: _mint, fontSize: 10,
                            fontWeight: FontWeight.w900, letterSpacing: 1.1)),
                        const SizedBox(height: 7),
                        Text('Todo para el agua.',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: mobile ? 26 : 31,
                            fontWeight: FontWeight.w900)),
                        if (!mobile) const Text(
                          'Tinacos, conexiones, tuberías y mucho más.',
                          style: TextStyle(color: Color(0xFFD8ECE6),
                            fontSize: 12)),
                      ],
                    ),
                  ),
                ]),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(edge, 13, edge, 7),
              child: Wrap(
                spacing: 10, runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: mobile
                        ? bounds.maxWidth - edge * 2
                        : bounds.maxWidth < 1100 ? 460 : 620,
                    child: TextField(
                      controller: _query,
                      textInputAction: TextInputAction.search,
                      onChanged: (value) {
                        setState(() {});
                        _searchLater(value);
                      },
                      decoration: InputDecoration(
                        hintText: 'Busca productos, marcas o SKU',
                        hintStyle: const TextStyle(
                          color: _muted, fontSize: 14),
                        prefixIcon: const Icon(Icons.search_rounded,
                          color: _ink, size: 24),
                        suffixIcon: _query.text.isEmpty ? null : IconButton(
                          tooltip: 'Limpiar búsqueda',
                          onPressed: () {
                            _query.clear();
                            setState(() {});
                            _searchLater('');
                          },
                          icon: const Icon(Icons.close, size: 18)),
                        filled: true, fillColor: _soft,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(13),
                          borderSide: BorderSide.none),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 17),
                      ),
                    ),
                  ),
                  Container(
                    height: 54,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: _soft,
                      borderRadius: BorderRadius.circular(13)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.location_on_outlined,
                        color: _ink, size: 21),
                      const SizedBox(width: 6),
                      const Text('Zona', style: TextStyle(
                        fontSize: 12, color: _muted)),
                      const SizedBox(width: 9),
                      DropdownButton<String>(
                        value: app.zone,
                        underline: const SizedBox.shrink(),
                        style: const TextStyle(
                          color: _ink, fontWeight: FontWeight.w800),
                        items: const [
                          DropdownMenuItem(value: 'norte',
                            child: Text('Norte')),
                          DropdownMenuItem(value: 'centro',
                            child: Text('Centro')),
                          DropdownMenuItem(value: 'sur',
                            child: Text('Sur')),
                        ],
                        onChanged: app.loading ? null : (value) {
                          if (value == null) return;
                          _debounce?.cancel();
                          _query.clear();
                          setState(() {});
                          widget.onResultsChanged?.call();
                          app.setZone(value);
                        },
                      ),
                    ]),
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(edge, 5, edge, 5),
              child: Row(children: [
                const Text('Categorías',
                  style: TextStyle(color: _ink,
                    fontSize: 14, fontWeight: FontWeight.w900)),
                const Spacer(),
                Text('${app.totalProducts} resultados',
                  style: const TextStyle(
                    color: _muted, fontSize: 12)),
              ]),
            ),
            SizedBox(height: 46, child: ListView(
              padding: EdgeInsets.symmetric(horizontal: edge),
              scrollDirection: Axis.horizontal,
              children: [
                _category(app, null, 'Todos'),
                for (final name in app.categories)
                  _category(app, name, name),
              ],
            )),
            const SizedBox(height: 5),
          ],
        ),
      );
    });
  }

  Widget _category(AppState app, String? value, String title) {
    final chosen = app.selectedCategory == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        selected: chosen,
        showCheckmark: false,
        side: BorderSide.none,
        backgroundColor: _soft,
        selectedColor: _ink,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12)),
        label: Text(title, style: TextStyle(
          fontSize: 12,
          fontWeight: chosen ? FontWeight.w800 : FontWeight.w600,
          color: chosen ? Colors.white : _ink)),
        onSelected: app.loading ? null : (_) {
          widget.onResultsChanged?.call();
          app.selectCategory(value);
        },
      ),
    );
  }
}
