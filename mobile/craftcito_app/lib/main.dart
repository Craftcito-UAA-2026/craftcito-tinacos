import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'state/app_state.dart';
import 'screens/catalog_screen.dart';
import 'screens/login_dialog.dart';
import 'screens/orders_screen.dart';
import 'screens/tracking_screen.dart';
import 'screens/role_panel.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(ChangeNotifierProvider(create: (_) => AppState()..initialize(),
    child: const CraftcitoApp()));
}

class CraftcitoApp extends StatelessWidget {
  const CraftcitoApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Craftcito · Tienda hidráulica',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorSchemeSeed: const Color(0xFF007E89),
      scaffoldBackgroundColor: const Color(0xFFF3F7FA),
      useMaterial3: true,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: Color(0xFF12314A),
        elevation: 0,
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: Color(0xFFD5F3F0),
      ),
    ),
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
  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final admin = state.role == 'admin';
    final driver = state.role == 'repartidor';
    final pages = admin
      ? [const RolePanel(admin: true),
         CatalogScreen(onOrdered: () => setState(() => index = 0))]
      : [CatalogScreen(onOrdered: () => setState(() => index = 2)),
         const OrdersScreen(), const TrackingScreen()];
    final selected = index >= pages.length ? 0 : index;
    return Scaffold(
      appBar: AppBar(
        title: const Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.water_drop_rounded, color: Color(0xFF007E89)),
          SizedBox(width: 7),
          Text('CRAFTCITO', style: TextStyle(
            fontWeight: FontWeight.w800, letterSpacing: 1.3, fontSize: 19)),
        ]),
        actions: [
        if (state.token == null)
          TextButton.icon(onPressed: () => showLoginDialog(context),
            icon: const Icon(Icons.login), label: const Text('Entrar'))
        else
          TextButton.icon(onPressed: () async {
            await state.signOut();
            if (mounted) setState(() => index = 0);
          }, icon: const Icon(Icons.logout), label: const Text('Salir')),
      ]),
      body: SafeArea(child: driver
        ? const RolePanel(admin: false)
        : IndexedStack(index: selected, children: pages)),
      bottomNavigationBar: driver ? null : NavigationBar(
        selectedIndex: selected,
        onDestinationSelected: (next) => setState(() => index = next),
        destinations: admin ? const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), label: 'Administración'),
          NavigationDestination(icon: Icon(Icons.storefront_outlined), label: 'Catálogo'),
        ] : const [
          NavigationDestination(icon: Icon(Icons.storefront_outlined), label: 'Catálogo'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), label: 'Pedidos'),
          NavigationDestination(icon: Icon(Icons.map_outlined), label: 'Seguimiento'),
        ]),
    );
  }
}
