import 'package:craftcito_app/main.dart';
import 'package:craftcito_app/screens/staff_access_screen.dart';
import 'package:craftcito_app/services/api_client.dart';
import 'package:craftcito_app/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _RoleApi extends ApiClient {
  @override
  Future<dynamic> request(String path, {String method = 'GET', String? token, Map<String, dynamic>? body}) async {
    if (path.contains('/driver/orders')) return {'orders': []};
    if (path.endsWith('/orders')) return {'orders': []};
    if (path.endsWith('/drivers')) return {'drivers': []};
    return {'zonas': {}, 'usuarios_por_rol': {}};
  }
}

void main() {
  for (final entry in {'cliente': '¿Qué necesitas hoy? Tinaco, bomba, tubo…', 'admin': 'Operación', 'repartidor': 'Mis entregas'}.entries) {
    testWidgets('la sesión ${entry.key} abre su área', (tester) async {
      final state = AppState(api: _RoleApi())..token = 'sesion'..role = entry.key;
      await tester.pumpWidget(ChangeNotifierProvider.value(value: state,
        child: const MaterialApp(home: CraftcitoHome())));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text(entry.value), findsWidgets);
      await tester.pumpWidget(const SizedBox());
      state.dispose();
    });
  }

  testWidgets('un cliente no puede abrir el acceso de administración', (tester) async {
    final state = AppState(api: _RoleApi())..token = 'sesion'..role = 'cliente';
    await tester.pumpWidget(ChangeNotifierProvider.value(value: state,
      child: const MaterialApp(home: StaffAccessScreen(role: 'admin'))));
    expect(find.text('Tu cuenta no tiene acceso a este portal.'), findsOneWidget);
  });

  testWidgets('un acceso directo con rol válido vuelve al portal', (tester) async {
    final state = AppState(api: _RoleApi())..token = 'sesion'..role = 'admin';
    await tester.pumpWidget(ChangeNotifierProvider.value(value: state,
      child: MaterialApp(home: Scaffold(body: Builder(builder: (context) => TextButton(
        onPressed: () => Navigator.of(context).pushNamed('/administracion'), child: const Text('Inicio')))),
        routes: {'/administracion': (_) => const StaffAccessScreen(role: 'admin')})));
    await tester.tap(find.text('Inicio'));
    await tester.pumpAndSettle();
    expect(find.text('Inicio'), findsOneWidget);
    expect(find.byType(StaffAccessScreen), findsNothing);
  });
}
