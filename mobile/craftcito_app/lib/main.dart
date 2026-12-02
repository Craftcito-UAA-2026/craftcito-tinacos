import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'design/craft_logo.dart';
import 'design/design_system.dart';
import 'design/reduced_motion.dart';
import 'screens/catalog_screen.dart';
import 'screens/account_screen.dart';
import 'screens/admin_workspace.dart';
import 'screens/customer_home.dart';
import 'screens/driver_panel.dart';
import 'screens/login_dialog.dart';
import 'screens/orders_screen.dart';
import 'screens/public_landing.dart';
import 'screens/staff_access_screen.dart';
import 'screens/tracking_screen.dart';
import 'screens/shopping_sheets.dart';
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
    title: 'Craftcito · Todo para el agua',
    debugShowCheckedModeBanner: false,
    theme: craftcitoTheme(),
    darkTheme: craftcitoDarkTheme(),
    themeMode: ThemeMode.system,
    // Los portales de trabajo se mantienen en tema claro (tablas densas).
    routes: {
      '/repartidores': (_) => Theme(data: craftcitoTheme(),
          child: const StaffAccessScreen(role: 'repartidor')),
      '/administracion': (_) => Theme(data: craftcitoTheme(),
          child: const StaffAccessScreen(role: 'admin')),
    },
    home: const CraftcitoHome(),
  );
}

class CraftcitoHome extends StatefulWidget {
  const CraftcitoHome({super.key});

  @override
  State<CraftcitoHome> createState() => _CraftcitoHomeState();
}

class _CraftcitoHomeState extends State<CraftcitoHome>
    with WidgetsBindingObserver {
  int index = 0;
  bool browsing = false;
  Timer? _stockRefresh;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Existencias casi en tiempo real: otros clientes compran en la misma sucursal.
    _stockRefresh = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) context.read<AppState>().refreshStock();
    });
  }

  @override
  void dispose() {
    _stockRefresh?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Ciclo de vida en Android, escritorio y web: guarda al salir y
  /// revalida sesión/catálogo al volver.
  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    final state = context.read<AppState>();
    if (lifecycle == AppLifecycleState.resumed) {
      state.onAppResumed();
    } else if (lifecycle == AppLifecycleState.paused ||
        lifecycle == AppLifecycleState.hidden) {
      state.onAppPaused();
    }
  }

  Future<void> signOut(AppState state) async {
    await state.signOut();
    if (mounted) setState(() { index = 0; browsing = false; });
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    if (state.restoringSession) {
      return const _BrandSplash();
    }
    if (state.sessionRestoreError != null) {
      return Scaffold(body: Center(child: Padding(padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(state.sessionRestoreError!, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton(onPressed: state.restoreSession, child: const Text('Reintentar')),
          TextButton(onPressed: () => signOut(state), child: const Text('Cerrar sesión')),
        ]))));
    }
    if (state.token == null && state.expiredRole != null) {
      final expiredRole = state.expiredRole!;
      return Scaffold(body: Center(child: Padding(padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Tu sesión expiró. Inicia sesión de nuevo para continuar.', textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton(onPressed: () => showLoginDialog(context, expectedRole: expiredRole),
            child: const Text('Iniciar sesión')),
          TextButton(onPressed: () { state.dismissExpiredSession(); setState(() { browsing = false; index = 0; }); },
            child: const Text('Ir al inicio')),
        ]))));
    }
    if (state.token == null && !browsing) {
      return PublicLanding(onShop: () => setState(() { browsing = true; index = 1; }));
    }
    final admin = state.role == 'admin';
    final driver = state.role == 'repartidor';
    final visitor = !admin && !driver;
    final width = MediaQuery.sizeOf(context).width;
    final desktop = width >= 1180;
    final mobile = width < 600;
    final reduced = reduceCraftMotion(context);
    final pages = admin
        ? [
            Theme(data: craftcitoTheme(), child: const AdminWorkspace()),
          ]
        : [
            CustomerHome(onCatalog: () => setState(() => index = 1),
              onOrders: () => setState(() => index = 2),
              onTracking: () => setState(() => index = 3)),
            CatalogScreen(onOrdered: () => setState(() => index = 3)),
            const OrdersScreen(),
            const TrackingScreen(),
          ];
    final selected = index < pages.length ? index : 0;

    final barColor = (driver || admin) ? CraftPalette.petroleum : context.craftSurface;
    final barText = (driver || admin) ? Colors.white : context.craftText;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: barColor,
        foregroundColor: barText,
        toolbarHeight: desktop ? 72 : 67,
        titleSpacing: mobile ? 13 : 25,
        title: CraftBrand(compact: mobile, onDark: driver || admin),
        actions: [
          if (visitor)
            IconButton(
              tooltip: 'Carrito (${state.cartCount})',
              onPressed: () => showCartDetails(context, () => setState(() => index = 3)),
              icon: Badge(
                isLabelVisible: state.cartCount > 0,
                label: Text('${state.cartCount}'),
                child: const Icon(Icons.shopping_bag_outlined),
              ),
            ),
          if (visitor && state.token != null)
            IconButton(tooltip: 'Mi cuenta', icon: const Icon(Icons.person_outline),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const AccountScreen()))),
          if (desktop && !driver) ...[
            for (var tab = 0; tab < pages.length; tab++)
              _TopNavigation(
                selected: selected == tab,
                title: admin
                    ? 'Operaciones'
                    : ['Inicio', 'Tienda', 'Mis pedidos', 'Seguimiento'][tab],
                reduced: reduced,
                light: visitor,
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
                  foregroundColor: barText,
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
                    backgroundColor: CraftPalette.copper,
                    foregroundColor: Colors.white,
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
                  foregroundColor: barText,
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: driver
            ? Theme(data: craftcitoTheme(), child: const DriverPanel())
            : IndexedStack(index: selected, children: pages),
      ),
      bottomNavigationBar: (driver || admin || desktop)
          ? null
          : NavigationBar(
              height: 69,
              selectedIndex: selected,
              onDestinationSelected: (next) =>
                  setState(() => index = next),
              destinations: const [
                      NavigationDestination(
                        icon: Icon(Icons.home_outlined),
                        selectedIcon: Icon(Icons.home_rounded),
                        label: 'Inicio',
                      ),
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

/// Pantalla de carga con el logo mientras se valida la sesión.
class _BrandSplash extends StatelessWidget {
  const _BrandSplash();

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: CraftPalette.petroleum,
    body: Center(child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.6, end: 1),
      duration: craftMotion(context, 700),
      curve: Curves.elasticOut,
      builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const CraftLogo(size: 96),
        const SizedBox(height: 18),
        Text('craftcito', style: CraftType.body(size: 34, weight: FontWeight.w800, color: Colors.white)),
        const SizedBox(height: 20),
        const SizedBox(width: 120, child: LinearProgressIndicator(
          color: CraftPalette.mint, backgroundColor: Color(0x33FFFFFF))),
      ]),
    )),
  );
}

class _TopNavigation extends StatefulWidget {
  const _TopNavigation({
    required this.selected,
    required this.title,
    required this.reduced,
    this.light = false,
    required this.onTap,
  });
  final bool selected;
  final String title;
  final bool reduced;
  final bool light;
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
                ? (widget.light ? context.craftSoft : CraftPalette.lime)
                : hovered ? (widget.light ? context.craftSoft.withValues(alpha: 0.6) : const Color(0xFF2B5347)) : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(widget.title, style: CraftType.label(
            size: 12.5, spacing: 0.1,
            color: widget.light
                ? (widget.selected ? CraftPalette.copper : context.craftText)
                : widget.selected ? CraftPalette.ink : CraftPalette.bone,
          )),
        ),
      ),
    ),
  );
}
