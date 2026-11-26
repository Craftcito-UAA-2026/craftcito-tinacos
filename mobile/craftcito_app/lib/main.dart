import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'state/app_state.dart';
import 'screens/catalog_screen.dart';
import 'screens/login_dialog.dart';
import 'screens/orders_screen.dart';
import 'screens/tracking_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(ChangeNotifierProvider(create: (_) => AppState()..initialize(),
    child: const CraftcitoApp()));
}

class CraftcitoApp extends StatelessWidget {
  const CraftcitoApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Craftcito · Tinacos',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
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
    final pages = [CatalogScreen(onOrdered: () => setState(() => index=2)),
      const OrdersScreen(),const TrackingScreen()];
    return Scaffold(
      appBar: AppBar(title: const Text('Craftcito | Tinacos'),actions: [
        if (state.token == null)
          TextButton.icon(onPressed: () => showLoginDialog(context),
            icon: const Icon(Icons.login), label: const Text('Entrar'))
        else
          TextButton.icon(onPressed: state.signOut,
            icon: const Icon(Icons.logout),label: const Text('Salir')),
      ]),
      body: SafeArea(child: IndexedStack(index: index, children: pages)),
      bottomNavigationBar: NavigationBar(selectedIndex: index,
        onDestinationSelected: (next) => setState(() => index=next),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.storefront_outlined), label: 'Catálogo'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), label: 'Pedidos'),
          NavigationDestination(icon: Icon(Icons.map_outlined), label: 'Seguimiento'),
        ]),
    );
  }
}
