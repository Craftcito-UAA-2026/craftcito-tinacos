import 'package:flutter/material.dart';

import '../design/design_system.dart';
import '../sim/admin_fleet.dart';
import 'admin_inventory.dart';
import 'admin_promotions.dart';
import 'role_panel.dart';

class AdminWorkspace extends StatefulWidget {
  const AdminWorkspace({super.key});
  @override
  State<AdminWorkspace> createState() => _AdminWorkspaceState();
}

class _AdminWorkspaceState extends State<AdminWorkspace> {
  int selected = 0;
  static const labels = ['Resumen', 'Flota en vivo', 'Pedidos', 'Repartidores', 'Zonas', 'Inventario', 'Promociones'];
  static const icons = [Icons.dashboard_outlined, Icons.two_wheeler_rounded, Icons.receipt_long_outlined,
    Icons.local_shipping_outlined, Icons.public_outlined, Icons.inventory_2_outlined,
    Icons.local_offer_outlined];
  static const sections = ['resumen', '', 'pedidos', 'repartidores', 'zonas'];

  @override
  Widget build(BuildContext context) {
    final c = context.craft;
    final desktop = MediaQuery.sizeOf(context).width >= 900;
    final page = selected == 6 ? const AdminPromotions()
      : selected == 5 ? const AdminInventory()
      : selected == 1 ? const AdminFleet()
      : RolePanel(key: ValueKey(sections[selected]), admin: true, section: sections[selected]);
    if (desktop) {
      return Row(children: [
        NavigationRail(extended: MediaQuery.sizeOf(context).width >= 1180,
          selectedIndex: selected, onDestinationSelected: (value) => setState(() => selected = value),
          backgroundColor: c.soft,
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
            style: TextButton.styleFrom(foregroundColor: selected == i ? c.actionText : c.quiet)),
        ),
      ])),
      Expanded(child: page),
    ]);
  }
}
