import 'package:flutter/material.dart';

import 'admin_inventory.dart';
import 'role_panel.dart';

class AdminWorkspace extends StatefulWidget {
  const AdminWorkspace({super.key});
  @override
  State<AdminWorkspace> createState() => _AdminWorkspaceState();
}

class _AdminWorkspaceState extends State<AdminWorkspace> {
  int selected = 0;
  static const labels = ['Resumen', 'Pedidos', 'Repartidores', 'Zonas', 'Inventario'];
  static const icons = [Icons.dashboard_outlined, Icons.receipt_long_outlined,
    Icons.local_shipping_outlined, Icons.public_outlined, Icons.inventory_2_outlined];
  static const sections = ['resumen', 'pedidos', 'repartidores', 'zonas'];

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 900;
    final page = selected == 4 ? const AdminInventory()
      : RolePanel(key: ValueKey(sections[selected]), admin: true, section: sections[selected]);
    if (desktop) {
      return Row(children: [
        NavigationRail(extended: MediaQuery.sizeOf(context).width >= 1180,
          selectedIndex: selected, onDestinationSelected: (value) => setState(() => selected = value),
          backgroundColor: const Color(0xFFE3F6F3),
          destinations: [for (var i = 0; i < labels.length; i++)
            NavigationRailDestination(icon: Icon(icons[i]), label: Text(labels[i]))]),
        const VerticalDivider(width: 1), Expanded(child: page),
      ]);
    }
    return Column(children: [
      SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
        for (var i = 0; i < labels.length; i++) Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: TextButton.icon(onPressed: () => setState(() => selected = i),
            icon: Icon(icons[i], size: 18), label: Text(labels[i]),
            style: TextButton.styleFrom(foregroundColor: selected == i ? const Color(0xFF00A99D) : const Color(0xFF526B7C))),
        ),
      ])),
      Expanded(child: page),
    ]);
  }
}
