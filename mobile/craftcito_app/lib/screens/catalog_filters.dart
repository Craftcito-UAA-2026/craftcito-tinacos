import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/app_state.dart';

const azul = Color(0xFF12314A);
const turquesa = Color(0xFF007E89);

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

  void searchLater(String term) {
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 400), () {
      if (mounted) context.read<AppState>().searchProducts(term);
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return LayoutBuilder(builder: (context, constraints) {
      final small = constraints.maxWidth < 680;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          height: small ? 125 : 145,
          padding: EdgeInsets.symmetric(horizontal: small ? 20 : 36),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [azul, Color(0xFF096F7B)])),
          child: Stack(children: [
            const Positioned(right: -15, top: -45,
              child: Icon(Icons.water_drop_rounded, size: 205,
                color: Color(0x2033D0C3))),
            Align(alignment: Alignment.centerLeft, child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('CRAFTCITO  •  SUMINISTROS HIDRÁULICOS',
                  style: TextStyle(color: Color(0xFF9FE9E1),
                    fontWeight: FontWeight.bold, letterSpacing: 1,
                    fontSize: 11)),
                const SizedBox(height: 9),
                Text(small ? 'Todo para el agua'
                    : 'Soluciones para cada gota',
                  style: TextStyle(color: Colors.white,
                    fontWeight: FontWeight.bold, fontSize: small ? 25 : 31)),
                const SizedBox(height: 5),
                const Text('Tinacos, conexiones, tuberías, bombas y más.',
                  style: TextStyle(color: Color(0xFFE0F6F6), fontSize: 12)),
              ],
            )),
          ]),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(small ? 12 : 25, 14,
            small ? 12 : 25, 4),
          child: Wrap(spacing: 10, runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center, children: [
              SizedBox(width: small ? constraints.maxWidth - 24 : 410,
                child: TextField(
                  controller: search,
                  onChanged: (text) {
                    setState(() {});
                    searchLater(text);
                  },
                  decoration: InputDecoration(
                    hintText: 'Buscar producto o SKU...',
                    prefixIcon: const Icon(Icons.search, color: turquesa),
                    suffixIcon: search.text.isEmpty ? null : IconButton(
                      onPressed: () {
                        search.clear();
                        setState(() {});
                        searchLater('');
                      },
                      icon: const Icon(Icons.close),
                    ),
                    fillColor: Colors.white,
                    filled: true,
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14)),
                  ),
                )),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: const Color(0xFFD6E2E8))),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.storefront_outlined, color: turquesa),
                  const SizedBox(width: 8),
                  DropdownButton<String>(
                    value: state.zone,
                    underline: const SizedBox.shrink(),
                    items: const [
                      DropdownMenuItem(value: 'norte', child: Text('Norte')),
                      DropdownMenuItem(value: 'centro', child: Text('Centro')),
                      DropdownMenuItem(value: 'sur', child: Text('Sur')),
                    ],
                    onChanged: state.loading ? null : (z) {
                      if (z == null) return;
                      debounce?.cancel();
                      search.clear();
                      setState(() {});
                      state.setZone(z);
                    },
                  ),
                ]),
              ),
              OutlinedButton.icon(
                onPressed: state.loading ? null : state.loadCatalog,
                icon: const Icon(Icons.refresh),
                label: const Text('Actualizar'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: azul,
                  minimumSize: const Size(100, 48)),
              ),
            ]),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(small ? 12 : 25, 7,
            small ? 12 : 25, 4),
          child: Row(children: [
            const Icon(Icons.category_outlined, size: 18, color: turquesa),
            const SizedBox(width: 7),
            const Text('Categorías',
              style: TextStyle(color: azul, fontWeight: FontWeight.w700)),
            const Spacer(),
            Text('${state.totalProducts} productos',
              style: const TextStyle(fontSize: 12, color: Color(0xFF647D8B))),
          ]),
        ),
        SizedBox(height: 48, child: ListView(
          padding: EdgeInsets.symmetric(horizontal: small ? 12 : 25),
          scrollDirection: Axis.horizontal,
          children: [
            _chip(state, null, 'Todos'),
            for (final category in state.categories)
              _chip(state, category, category),
          ],
        )),
      ]);
    });
  }

  Widget _chip(AppState state, String? value, String label) {
    final chosen = state.selectedCategory == value;
    return Padding(
      padding: const EdgeInsets.only(right: 7),
      child: ChoiceChip(
        selected: chosen,
        showCheckmark: false,
        selectedColor: azul,
        backgroundColor: Colors.white,
        side: const BorderSide(color: Color(0xFFD8E5E8)),
        label: Text(label, style: TextStyle(
          color: chosen ? Colors.white : azul,
          fontSize: 12,
          fontWeight: chosen ? FontWeight.bold : FontWeight.normal)),
        onSelected: state.loading ? null :
          (_) => state.selectCategory(value),
      ),
    );
  }
}
