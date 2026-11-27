import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'design/design_system.dart';
import 'design/reduced_motion.dart';
import 'screens/catalog_screen.dart';
import 'screens/login_dialog.dart';
import 'screens/orders_screen.dart';
import 'screens/role_panel.dart';
import 'screens/staff_access_screen.dart';
import 'screens/tracking_screen.dart';
import 'state/app_state.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(ChangeNotifierProvider(
    create: (_) => AppState()..initialize(),
    child: const CraftcitoApp(),
  ));
}

class CraftcitoApp extends StatelessWidget {
  const CraftcitoApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Craftcito · Materiales hidráulicos a domicilio',
    debugShowCheckedModeBanner: false,
    theme: craftcitoTheme(),
    routes: {
      '/repartidores': (_) => const StaffAccessScreen(role: 'repartidor'),
      '/administracion': (_) => const StaffAccessScreen(role: 'admin'),
    },
    home: const CraftcitoHome(),
  );
}

class CraftcitoHome extends StatefulWidget {
  const CraftcitoHome({super.key});

  @override
  State<CraftcitoHome> createState() => _CraftcitoHomeState();
}

class _CraftcitoHomeState extends State<CraftcitoHome> {
  int index = 0;

  Future<void> signOut(AppState state) async {
    await state.signOut();
    if (mounted) setState(() => index = 0);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final admin = state.role == 'admin';
    final driver = state.role == 'repartidor';
    final visitor = !admin && !driver;
    final width = MediaQuery.sizeOf(context).width;
    final desktop = width >= 1180;
    final mobile = width < 600;
    final reduced = reduceCraftMotion(context);
    final pages = admin
        ? [
            const RolePanel(admin: true),
            CatalogScreen(onOrdered: () => setState(() => index = 0)),
          ]
        : [
            CatalogScreen(onOrdered: () => setState(() => index = 2)),
            const OrdersScreen(),
            const TrackingScreen(),
          ];
    final selected = index < pages.length ? index : 0;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: desktop ? 72 : 67,
        titleSpacing: mobile ? 13 : 25,
        title: _BrandLockup(compact: mobile),
        actions: [
          if (desktop && !driver) ...[
            for (var tab = 0; tab < pages.length; tab++)
              _TopNavigation(
                selected: selected == tab,
                title: admin
                    ? (tab == 0 ? 'Operaciones' : 'Catálogo')
                    : ['Tienda', 'Mis pedidos', 'Seguimiento'][tab],
                reduced: reduced,
                onTap: () => setState(() => index = tab),
              ),
            const SizedBox(width: 13),
          ],
          if (visitor && state.token == null) ...[
            if (width >= 880)
              TextButton.icon(
                onPressed: () =>
                    Navigator.of(context).pushNamed('/repartidores'),
                icon: const Icon(Icons.delivery_dining_outlined, size: 20),
                label: const Text('Soy repartidor'),
                style: TextButton.styleFrom(
                  foregroundColor: CraftPalette.bone,
                  textStyle: CraftType.label(
                    size: 12, color: CraftPalette.bone),
                ),
              ),
            if (width >= 570)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: FilledButton(
                  onPressed: () => showLoginDialog(context),
                  style: FilledButton.styleFrom(
                    backgroundColor: CraftPalette.lime,
                    foregroundColor: CraftPalette.ink,
                    minimumSize: const Size(150, 43),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(30)),
                  ),
                  child: const Text('Entrar / Registrarme'),
                ),
              )
            else
              IconButton(
                tooltip: 'Entrar o registrarme',
                onPressed: () => showLoginDialog(context),
                icon: const Icon(Icons.person_outline),
              ),
            PopupMenuButton<String>(
              tooltip: 'Más accesos',
              icon: const Icon(Icons.more_horiz_rounded),
              color: CraftPalette.cream,
              onSelected: (value) =>
                  Navigator.of(context).pushNamed(value),
              itemBuilder: (_) => [
                if (width < 880)
                  const PopupMenuItem(
                    value: '/repartidores',
                    child: Text('Portal de repartidores'),
                  ),
                const PopupMenuItem(
                  value: '/administracion',
                  child: Text('Acceso administrativo'),
                ),
              ],
            ),
          ],
          if (state.token != null)
            Padding(
              padding: const EdgeInsets.only(right: 13),
              child: TextButton.icon(
                onPressed: () => signOut(state),
                icon: const Icon(Icons.logout_rounded, size: 20),
                label: Text(width > 550 ? 'Cerrar sesión' : 'Salir'),
                style: TextButton.styleFrom(
                  foregroundColor: CraftPalette.bone,
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: driver
            ? const RolePanel(admin: false)
            : IndexedStack(index: selected, children: pages),
      ),
      bottomNavigationBar: (driver || desktop)
          ? null
          : NavigationBar(
              height: 69,
              selectedIndex: selected,
              onDestinationSelected: (next) =>
                  setState(() => index = next),
              destinations: admin
                  ? const [
                      NavigationDestination(
                        icon: Icon(Icons.dashboard_outlined),
                        selectedIcon: Icon(Icons.dashboard_rounded),
                        label: 'Administración',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.storefront_outlined),
                        selectedIcon: Icon(Icons.storefront_rounded),
                        label: 'Catálogo',
                      ),
                    ]
                  : const [
                      NavigationDestination(
                        icon: Icon(Icons.storefront_outlined),
                        selectedIcon: Icon(Icons.storefront_rounded),
                        label: 'Tienda',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.receipt_long_outlined),
                        label: 'Mis pedidos',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.route_outlined),
                        label: 'Seguir entrega',
                      ),
                    ],
            ),
    );
  }
}

class _BrandLockup extends StatelessWidget {
  const _BrandLockup({required this.compact});
  final bool compact;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: CraftPalette.copper,
          borderRadius: BorderRadius.circular(13),
        ),
        child: const Icon(
          Icons.water_drop_rounded,
          color: CraftPalette.bone,
          size: 24,
        ),
      ),
      const SizedBox(width: 11),
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('CRAFTCITO', style: CraftType.display(
            size: compact ? 24 : 30, color: CraftPalette.bone)),
          Text('TODO PARA EL AGUA', style: CraftType.label(
            size: 8, spacing: 2.0, color: CraftPalette.lime)),
        ],
      ),
    ],
  );
}

class _TopNavigation extends StatefulWidget {
  const _TopNavigation({
    required this.selected,
    required this.title,
    required this.reduced,
    required this.onTap,
  });
  final bool selected;
  final String title;
  final bool reduced;
  final VoidCallback onTap;

  @override
  State<_TopNavigation> createState() => _TopNavigationState();
}

class _TopNavigationState extends State<_TopNavigation> {
  bool hovered = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => hovered = true),
    onExit: (_) => setState(() => hovered = false),
    child: Semantics(
      button: true,
      selected: widget.selected,
      label: widget.title,
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: widget.reduced ? Duration.zero :
              const Duration(milliseconds: 170),
          margin: const EdgeInsets.symmetric(horizontal: 3),
          padding: const EdgeInsets.symmetric(
            horizontal: 19, vertical: 14),
          decoration: BoxDecoration(
            color: widget.selected
                ? CraftPalette.lime
                : hovered ? const Color(0xFF2B5347) : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Text(widget.title, style: CraftType.label(
            size: 12, spacing: 0.1,
            color: widget.selected
                ? CraftPalette.ink : CraftPalette.bone,
          )),
        ),
      ),
    ),
  );
}
