import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'state/app_state.dart';
import 'screens/catalog_screen.dart';
import 'screens/login_dialog.dart';
import 'screens/orders_screen.dart';
import 'screens/tracking_screen.dart';
import 'screens/role_panel.dart';
import 'screens/staff_access_screen.dart';

const craftNavy = Color(0xFF102F3F);
const craftTeal = Color(0xFF008F8B);
const craftMint = Color(0xFF78ECD4);
const craftSurface = Color(0xFFF4F8F8);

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
    theme: ThemeData(
      useMaterial3: true,
      fontFamily: 'Roboto',
      scaffoldBackgroundColor: craftSurface,
      colorScheme: ColorScheme.fromSeed(
        seedColor: craftTeal,
        primary: craftTeal,
        secondary: craftMint,
        surface: Colors.white,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: craftNavy,
        scrolledUnderElevation: 0,
        elevation: 0,
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: Color(0xFFD7F5ED),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16, vertical: 15),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20)),
      ),
    ),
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
    final customer = !admin && !driver;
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
    final selected = index >= pages.length ? 0 : index;
    final desktop = MediaQuery.sizeOf(context).width >= 1100;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: desktop ? 64 : 66,
        titleSpacing: 20,
        title: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            height: 42, width: 42,
            decoration: BoxDecoration(
              color: craftNavy,
              borderRadius: BorderRadius.circular(14)),
            child: const Icon(Icons.water_drop_rounded,
              color: craftMint, size: 26),
          ),
          const SizedBox(width: 11),
          const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('CRAFTCITO', style: TextStyle(
              color: craftNavy, fontSize: 19, letterSpacing: 1.0,
              fontWeight: FontWeight.w900)),
            Text('TODO PARA EL AGUA',
              style: TextStyle(color: craftTeal,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.4, fontSize: 8)),
          ]),
        ]),
        actions: [
          if (desktop && !driver) ...[
            for (var tab = 0; tab < pages.length; tab++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: TextButton(
                  onPressed: () => setState(() => index = tab),
                  style: TextButton.styleFrom(
                    backgroundColor: selected == tab
                      ? const Color(0xFFE8F4EC) : Colors.transparent,
                    foregroundColor: selected == tab
                      ? craftNavy : const Color(0xFF687575),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 15, vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  ),
                  child: Text(admin
                    ? (tab == 0 ? 'Operaciones' : 'Catálogo')
                    : ['Tienda', 'Mis pedidos', 'Seguimiento'][tab],
                    style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 13)),
                ),
              ),
            const SizedBox(width: 12),
          ],
          if (customer && state.token == null) ...[
            if (MediaQuery.sizeOf(context).width > 745)
              TextButton.icon(
                onPressed: () => Navigator.of(context)
                  .pushNamed('/repartidores'),
                icon: const Icon(Icons.delivery_dining_outlined),
                label: const Text('Soy repartidor'),
              ),
            if (MediaQuery.sizeOf(context).width > 480)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: FilledButton(
                  onPressed: () => showLoginDialog(context),
                  child: const Text('Entrar / Registrarme'),
                ),
              )
            else
              IconButton(
                tooltip: 'Entrar o registrarme',
                icon: const Icon(Icons.person_outline),
                onPressed: () => showLoginDialog(context),
              ),
            PopupMenuButton<String>(
              tooltip: 'Más accesos',
              icon: const Icon(Icons.more_vert_rounded),
              onSelected: (value) => Navigator.of(context).pushNamed(value),
              itemBuilder: (_) => [
                if (MediaQuery.sizeOf(context).width <= 745)
                  const PopupMenuItem(
                    value: '/repartidores',
                    child: Text('Portal de repartidores')),
                const PopupMenuItem(
                  value: '/administracion',
                  child: Text('Acceso administrativo')),
              ],
            ),
          ],
          if (state.token != null)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: TextButton.icon(
                onPressed: () => signOut(state),
                icon: const Icon(Icons.logout),
                label: Text(MediaQuery.sizeOf(context).width > 520
                    ? 'Cerrar sesión' : 'Salir'),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: driver
          ? const RolePanel(admin: false)
          : IndexedStack(index: selected, children: pages),
      ),
      bottomNavigationBar: (driver || desktop) ? null : NavigationBar(
        selectedIndex: selected,
        onDestinationSelected: (next) => setState(() => index = next),
        destinations: admin
          ? const [
              NavigationDestination(
                icon: Icon(Icons.dashboard_outlined),
                selectedIcon: Icon(Icons.dashboard_rounded),
                label: 'Administración'),
              NavigationDestination(
                icon: Icon(Icons.storefront_outlined),
                label: 'Catálogo'),
            ]
          : const [
              NavigationDestination(
                icon: Icon(Icons.storefront_outlined),
                selectedIcon: Icon(Icons.storefront_rounded),
                label: 'Tienda'),
              NavigationDestination(
                icon: Icon(Icons.receipt_long_outlined),
                label: 'Mis pedidos'),
              NavigationDestination(
                icon: Icon(Icons.route_outlined),
                label: 'Seguir entrega'),
            ],
      ),
    );
  }
}
