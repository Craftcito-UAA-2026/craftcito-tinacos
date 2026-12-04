import 'dart:convert';
import 'dart:io';

import 'package:craftcito_app/main.dart';
import 'package:craftcito_app/screens/admin_workspace.dart';
import 'package:craftcito_app/screens/driver_panel.dart';
import 'package:craftcito_app/screens/driver_route_screen.dart';
import 'package:craftcito_app/screens/staff_access_screen.dart';
import 'package:craftcito_app/services/api_client.dart';
import 'package:craftcito_app/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _destino = {'x': 520.0, 'y': 300.0, 'etiqueta': 'Colonia del Valle'};
const _sucursal = {'x': 420.0, 'y': 260.0, 'nombre': 'Sucursal Centro'};
const _pedido = {
  'clave': 'C-8', 'estado': 'en_camino', 'estado_texto': 'En camino', 'cliente': 'Cliente de prueba',
  'destino': _destino, 'sucursal': _sucursal, 'articulos': ['1 × Bomba de agua 1/2 HP'],
  'tramo_pendiente': [[420.0, 260.0], [520.0, 300.0]], 'total': 1439.1, 'eta_min': 12,
  'repartidor': {'nombre': 'Rosa'}, 'ofrecido_a': null,
};

Map<String, dynamic> _courier({bool online = true}) => {
  'id': 1, 'nombre': 'Rosa', 'placa': 'SIM-001', 'color': '#0B6E8C', 'x': 430.0, 'y': 270.0, 'angulo': 0.0,
  'en_linea': online, 'bot': false, 'fase': null, 'ruta': [[430.0, 270.0], [520.0, 300.0]], 'pedido': null,
  'estado': online ? 'disponible' : 'desconectado', 'entregas': 3, 'ganancia': 120.5,
};

/// Respuestas de administración, reparto y simulador.
class _StaffApi extends ApiClient {
  _StaffApi({this.sim});
  Map<String, dynamic>? sim;
  bool fail = false;
  bool aligned = false;
  final posts = <String>[];
  static final _map = jsonDecode(File('test/support/mapa_simulador.json').readAsStringSync());

  @override
  Future<dynamic> request(String path, {String method = 'GET', String? token, Map<String, dynamic>? body}) async {
    if (method != 'GET') {
      posts.add(path);
      if (path.endsWith('/reconciliar')) aligned = true;
      return <String, dynamic>{};
    }
    if (path == '/v1/sim/mapa') return _map;
    if (path == '/v1/driver/sim') return sim ?? (throw ApiFailure('apagado', statusCode: 503));
    if (fail) throw ApiFailure('Sin conexión con el servidor');
    if (path == '/v1/sim/flota') {
      return {
        'hora': '10:20', 'factor': 60, 'bots_aceptan': true, 'pedidos_automaticos': false, 'cerrados': [],
        'indicadores': {'pedidos_activos': 1, 'entregados': 2, 'en_linea': 1, 'repartidores': 2,
          'tiempo_promedio_min': 31, 'ventas': 2878.2},
        'repartidores': [_courier(), {..._courier(online: false), 'id': 2, 'nombre': 'Iván'}],
        'pedidos': [for (final (i, e) in const ['buscando', 'cargando', 'en_camino', 'cancelado', 'entregado'].indexed)
          {..._pedido, 'clave': 'C-$i', 'estado': e, 'estado_texto': e}],
        'bitacora': [{'hora': '10:19', 'mensaje': 'Rosa aceptó el pedido C-8'}], 'error': null,
      };
    }
    if (path == '/v1/admin/orders' || path == '/v1/driver/orders') {
      return {'orders': [
        {'id': 8, 'zona': 'centro', 'total': 1439.1, 'estado': 'confirmado', 'estado_entrega': 'en_ruta',
          'repartidor_usuario_id': 3, 'cliente_nombre': 'Ana'},
        {'id': 9, 'zona': 'sur', 'total': 179, 'estado': 'confirmado', 'estado_entrega': 'sin_asignar',
          'repartidor_usuario_id': null, 'cliente_nombre': 'Luis'},
      ]};
    }
    if (path == '/v1/admin/drivers') {
      return {'drivers': [{'id': 3, 'nombre': 'Rosa', 'email': 'rosa@example.com'}]};
    }
    if (path == '/v1/admin/promotions') {
      return {
        'promotions': [for (final (codigo, activa, vigente, inicio) in const [
            ('bombas-10', true, true, '2026-12-01'), ('apagada', false, false, '2026-12-01'),
            ('futura', true, false, '2099-01-01'), ('vencida', true, false, '2020-01-01')])
          {'codigo': codigo, 'nombre': 'Promoción $codigo', 'porcentaje': 10.0, 'categoria': 'Bombas de agua', 'sku': null,
            'inicio': '${inicio}T06:00:00+00:00', 'fin': '2099-02-01T06:00:00+00:00', 'activa': activa, 'vigente': vigente}],
        'alineacion': aligned ? {'alineadas': true} : {'alineadas': false, 'sin_respuesta': ['norte'], 'diferencias': [
          {'codigo': 'bombas-10', 'fuente': 'centro', 'atrasadas': ['sur']},
          {'codigo': 'apagada', 'fuente': null, 'atrasadas': ['centro', 'sur']}]},
      };
    }
    if (path.startsWith('/v1/products')) {
      return {'products': [{'id': 1, 'sku': 'BOM-05', 'nombre': 'Bomba de agua 1/2 HP', 'categoria': 'Bombas de agua',
        'precio': 1599, 'existencias': 5, 'sucursal_id': 1}], 'pagination': {'total_pages': 2}};
    }
    if (path.endsWith('/tracking')) return {'message': 'En camino', 'progress': 0.4, 'route': []};
    return {
      'usuarios_por_rol': {'cliente': 12, 'repartidor': 3},
      'zonas': {for (final z in const ['norte', 'centro', 'sur']) z: {'pedidos': 4, 'productos': 1000,
        'entregas_pendientes': 1, 'ventas_simuladas': 5400.5, 'descuentos_otorgados': 319.8, 'pedidos_con_descuento': 2}},
    };
  }
}

Future<void> _frames(WidgetTester tester, [int n = 8]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

/// Abre la app completa con el rol y el tema indicados (como la ve el personal).
Future<AppState> _app(WidgetTester tester, String role, ThemeMode mode, _StaffApi api,
    {Size size = const Size(1300, 1900)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final app = AppState(api: api)..token = 'sesion'..role = role..userName = 'Personal'..themeMode = mode;
  await tester.pumpWidget(ChangeNotifierProvider.value(value: app, child: const CraftcitoApp()));
  await _frames(tester);
  return app;
}

Future<void> _aa(WidgetTester tester, String donde) async {
  expect(tester.takeException(), isNull, reason: donde);
  await expectLater(tester, meetsGuideline(textContrastGuideline), reason: donde);
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());   // detiene los temporizadores de las pantallas
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    final brightness = mode == ThemeMode.dark ? Brightness.dark : Brightness.light;

    testWidgets('administración sigue el tema y cumple contraste AA en todas sus secciones (${mode.name})', (tester) async {
      final handle = tester.ensureSemantics();
      await _app(tester, 'admin', mode, _StaffApi());
      expect(Theme.of(tester.element(find.byType(AdminWorkspace))).brightness, brightness);
      for (final section in const ['Resumen', 'Flota en vivo', 'Pedidos', 'Repartidores', 'Zonas', 'Inventario', 'Promociones']) {
        await tester.tap(find.descendant(of: find.byType(NavigationRail), matching: find.text(section)));
        await _frames(tester);
        await _aa(tester, section);
      }
      await tester.tap(find.byKey(const Key('nueva-promocion')));
      await _frames(tester);
      await _aa(tester, 'diálogo de promoción');
      handle.dispose();
      await _close(tester);
    });

    testWidgets('reparto sigue el tema y cumple contraste AA en cada estado (${mode.name})', (tester) async {
      final handle = tester.ensureSemantics();
      final online = {..._courier(), 'auto_aceptar': false, 'oferta': null, 'trabajo': null};
      final job = {'pedido': _pedido, 'ganancia': 40.0, 'pasos': [{'texto': 'Sigue derecho', 'distancia': '200 m'},
        {'texto': 'Gira a la derecha', 'distancia': '80 m'}], 'navegacion': {'icono': '↑', 'texto': 'Sigue derecho', 'distancia': 'en 200 m'}};
      final states = {
        'desconectado': {...online, 'en_linea': false},
        'esperando': online,
        'oferta': {...online, 'oferta': {'pedido': _pedido, 'segundos': 12, 'a_sucursal': '300 m', 'con_carga': '1.2 km',
          'ganancia': 40.0, 'vista_previa': [[430.0, 270.0], [520.0, 300.0]]}},
        for (final fase in const ['a_sucursal', 'cargando', 'en_camino', 'en_puerta']) fase: {...online, 'trabajo': {...job, 'fase': fase}},
      };
      for (final entry in states.entries) {
        await _app(tester, 'repartidor', mode, _StaffApi(sim: entry.value));
        expect(Theme.of(tester.element(find.byType(DriverPanel))).brightness, brightness);
        await _aa(tester, entry.key);
        await _close(tester);
      }
      await _app(tester, 'repartidor', mode, _StaffApi()..fail = true);
      expect(find.text('Reintentar'), findsOneWidget);
      await _aa(tester, 'error');
      handle.dispose();
      await _close(tester);
    });

    testWidgets('acceso del personal y recorrido cumplen contraste AA (${mode.name})', (tester) async {
      final handle = tester.ensureSemantics();
      final app = await _app(tester, 'repartidor', mode, _StaffApi());
      final navigator = Navigator.of(tester.element(find.byType(DriverPanel)));
      navigator.push(MaterialPageRoute<void>(builder: (_) => const DriverRouteScreen(zone: 'centro', orderId: 8)));
      await _frames(tester);
      expect(find.text('En camino'), findsOneWidget);
      await _aa(tester, 'recorrido');
      await tester.tap(find.byKey(const Key('regresar')));
      await _frames(tester);
      app..token = null..role = null;
      for (final role in const ['admin', 'repartidor']) {
        navigator.push(MaterialPageRoute<void>(builder: (_) => StaffAccessScreen(role: role)));
        await _frames(tester);
        await _aa(tester, 'acceso $role');
        navigator.pop();
        await _frames(tester);
      }
      handle.dispose();
      await _close(tester);
    });
  }

  testWidgets('el personal cambia el tema sin perder la sesión y se recuerda', (tester) async {
    final app = await _app(tester, 'admin', ThemeMode.light, _StaffApi());
    await tester.tap(find.byKey(const Key('cambiar-tema')));
    await _frames(tester);
    expect(app.themeMode, ThemeMode.dark);
    expect(app.token, 'sesion');
    expect((await SharedPreferences.getInstance()).getString('theme'), 'dark');
    expect(Theme.of(tester.element(find.byType(AdminWorkspace))).brightness, Brightness.dark);
    await _close(tester);
  });

  testWidgets('el panel avisa de promociones desalineadas y permite alinearlas', (tester) async {
    final api = _StaffApi();
    await _app(tester, 'admin', ThemeMode.light, api);
    await tester.tap(find.text('Promociones'));
    await _frames(tester);
    expect(find.byKey(const Key('promociones-desalineadas')), findsOneWidget);
    expect(find.textContaining('falta actualizar sur'), findsOneWidget);
    expect(find.textContaining('versiones en conflicto'), findsOneWidget);
    await tester.tap(find.text('Alinear ahora'));
    await _frames(tester);
    expect(api.posts, ['/v1/admin/promotions/reconciliar']);
    expect(find.byKey(const Key('promociones-desalineadas')), findsNothing);
    await _close(tester);
  });

  for (final width in [360.0, 768.0, 1024.0, 1280.0]) {
    testWidgets('áreas de trabajo sin desbordes a ${width.toInt()} px', (tester) async {
      for (final role in const ['admin', 'repartidor']) {
        await _app(tester, role, ThemeMode.dark,
          _StaffApi(sim: {..._courier(), 'auto_aceptar': false, 'oferta': null, 'trabajo': null}), size: Size(width, 800));
        expect(tester.takeException(), isNull, reason: role);
        await _close(tester);
      }
    });
  }
}
