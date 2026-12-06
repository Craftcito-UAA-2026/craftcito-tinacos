import 'package:craftcito_app/design/back_navigation.dart';
import 'package:craftcito_app/design/design_system.dart';
import 'package:craftcito_app/main.dart';
import 'package:craftcito_app/models/product.dart';
import 'package:craftcito_app/screens/public_landing.dart';
import 'package:craftcito_app/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_api.dart';

Future<AppState> _pumpApp(WidgetTester tester, {String? role, Size size = const Size(1280, 900)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final app = AppState(api: FakeApi().client);
  if (role != null) { app.token = 'sesion'; app.role = role; app.userName = 'Ana Prueba'; }
  await tester.pumpWidget(ChangeNotifierProvider.value(value: app, child: const CraftcitoApp()));
  await tester.pump();
  return app;
}

/// Avanza varios cuadros (la portada tiene animaciones continuas: no hay "settle").
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 120));
  }
}

Brightness _brightness(WidgetTester tester) =>
    Theme.of(tester.element(find.byType(Scaffold).first)).brightness;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('tema', () {
    test('la elección de tema se guarda y se restaura al iniciar', () async {
      final app = AppState(api: FakeApi().client);
      await app.setThemeMode(ThemeMode.dark);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('theme'), 'dark');
      final next = AppState(api: FakeApi().client);
      await next.initialize();
      expect(next.themeMode, ThemeMode.dark);
    });

    test('un valor guardado desconocido vuelve al tema del sistema', () async {
      SharedPreferences.setMockInitialValues({'theme': 'morado'});
      final app = AppState(api: FakeApi().client);
      await app.initialize();
      expect(app.themeMode, ThemeMode.system);
    });

    testWidgets('el botón de tema alterna sistema → claro → oscuro y la app cambia', (tester) async {
      final app = await _pumpApp(tester, role: 'cliente');
      expect(app.themeMode, ThemeMode.system);
      await tester.tap(find.byKey(const Key('cambiar-tema')));
      await _frames(tester);
      expect(app.themeMode, ThemeMode.light);
      expect(_brightness(tester), Brightness.light);
      await tester.tap(find.byKey(const Key('cambiar-tema')));
      await _frames(tester);
      expect(app.themeMode, ThemeMode.dark);
      expect(_brightness(tester), Brightness.dark);
      expect(tester.takeException(), isNull);
    });

    testWidgets('el visitante puede cambiar el tema desde la portada', (tester) async {
      final app = await _pumpApp(tester);
      expect(find.byType(PublicLanding), findsOneWidget);
      await tester.tap(find.byKey(const Key('cambiar-tema')));
      await _frames(tester);
      expect(app.themeMode, ThemeMode.light);
      expect(find.byType(PublicLanding), findsOneWidget, reason: 'cambiar el tema no saca de la portada');
    });

    test('los temas registran colores semánticos para claro y oscuro', () {
      expect(craftcitoTheme().extension<CraftColorsTheme>(), CraftColorsTheme.light);
      expect(craftcitoDarkTheme().extension<CraftColorsTheme>(), CraftColorsTheme.dark);
      // Texto principal y de apoyo distinguibles del fondo en ambos modos (4.5:1).
      for (final c in [CraftColorsTheme.light, CraftColorsTheme.dark]) {
        for (final pair in [(c.text, c.background), (c.text, c.surface), (c.quiet, c.surface),
            (c.onAction, c.action), (c.onPromo, c.promo), (c.promoText, c.surface),
            (c.success, c.surface), (c.error, c.surface), (c.actionText, c.surface)]) {
          expect(_contrast(pair.$1, pair.$2), greaterThanOrEqualTo(4.5),
            reason: '${pair.$1} sobre ${pair.$2}');
        }
      }
    });
  });

  group('navegación', () {
    testWidgets('el logo vuelve al inicio sin cerrar sesión ni vaciar el carrito', (tester) async {
      final app = await _pumpApp(tester, role: 'cliente');
      await tester.runAsync(() async {
        app.addToCart(Product.fromJson(productJson()));
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      app.setHomeTab(2);
      await _frames(tester);
      await tester.tap(find.byKey(const Key('logo-inicio')));
      await _frames(tester);
      expect(app.homeTab, 0);
      expect(app.token, 'sesion');
      expect(app.cartCount, 1);
    });

    testWidgets('el logo cierra pantallas secundarias abiertas encima', (tester) async {
      final app = await _pumpApp(tester, role: 'cliente');
      await tester.tap(find.byTooltip('Mi cuenta'));
      await _frames(tester);
      expect(find.text('Mi cuenta'), findsWidgets);
      await tester.tap(find.byKey(const Key('regresar')));
      await _frames(tester);
      expect(find.byKey(const Key('logo-inicio')), findsOneWidget);
      expect(app.token, 'sesion');
    });

    testWidgets('atrás del sistema regresa a Inicio y luego a la portada (visitante)', (tester) async {
      final app = await _pumpApp(tester);
      expect(find.byType(PublicLanding), findsOneWidget);
      app.startBrowsing(tab: 1);
      await _frames(tester);
      expect(find.byType(PublicLanding), findsNothing);
      await tester.binding.handlePopRoute();
      await _frames(tester);
      expect(app.homeTab, 0);
      expect(app.browsing, isTrue);
      await tester.binding.handlePopRoute();
      await _frames(tester);
      expect(app.browsing, isFalse);
      expect(find.byType(PublicLanding), findsOneWidget);
    });

    testWidgets('los filtros y el carrito se conservan al cambiar de pestaña', (tester) async {
      final app = await _pumpApp(tester, role: 'cliente');
      await tester.runAsync(() async {
        app.addToCart(Product.fromJson(productJson()));
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.runAsync(() => app.setPromoOnly(true));
      app.setHomeTab(1);
      await _frames(tester);
      app.setHomeTab(2);
      await _frames(tester);
      app.setHomeTab(1);
      await _frames(tester);
      expect(app.promoOnly, isTrue);
      expect(app.cartCount, 1);
    });

    testWidgets('sin historial (enlace directo) la flecha lleva al inicio', (tester) async {
      await tester.pumpWidget(MaterialApp(
        initialRoute: '/secundaria',
        routes: {
          '/': (_) => const Scaffold(body: Text('INICIO')),
          '/secundaria': (_) => Scaffold(appBar: AppBar(leading: const CraftBackButton())),
        },
        onGenerateInitialRoutes: (name) => [MaterialPageRoute(
          settings: RouteSettings(name: name),
          builder: (_) => Scaffold(appBar: AppBar(leading: const CraftBackButton())))],
      ));
      expect(Navigator.of(tester.element(find.byType(CraftBackButton))).canPop(), isFalse);
      await tester.tap(find.byKey(const Key('regresar')));
      await tester.pumpAndSettle();
      expect(find.text('INICIO'), findsOneWidget);
    });
  });

  group('responsivo', () {
    // Anchos de teléfono, tableta y ventanas de Windows/web (incluye 1180–1360, donde
    // antes se encimaban las pestañas superiores con los accesos).
    for (final size in const [Size(360, 740), Size(390, 844), Size(768, 1024), Size(1024, 768),
        Size(1200, 800), Size(1280, 800), Size(1366, 768), Size(1440, 900), Size(1920, 1080)]) {
      for (final dark in [false, true]) {
        testWidgets('sin desbordes a ${size.width.toInt()}×${size.height.toInt()} (oscuro=$dark)', (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          for (final role in [null, 'cliente']) {
            for (final tab in [0, 1, 2]) {
              final app = AppState(api: FakeApi().client)
                ..themeMode = dark ? ThemeMode.dark : ThemeMode.light
                ..products = [for (var i = 1; i <= 6; i++) Product.fromJson(productJson(id: i,
                    name: 'Bomba periférica de prueba con nombre largo $i', promo: i.isOdd, stock: i * 2))]
                ..totalProducts = 6
                ..promotions = [{'codigo': 'bombas-10', 'nombre': 'Bombas de agua -10 %', 'porcentaje': 10.0,
                    'categoria': 'Bombas de agua', 'fin': '2027-02-01T06:00:00+00:00'}]
                ..browsing = true
                ..homeTab = tab;
              if (role != null) { app.token = 'sesion'; app.role = role; app.userName = 'Ana'; }
              await tester.runAsync(() async {
                app.addToCart(app.products.first);   // se guarda en SQLite (E/S real)
                await Future<void>.delayed(const Duration(milliseconds: 200));
              });
              await tester.pumpWidget(ChangeNotifierProvider.value(value: app, child: const CraftcitoApp()));
              await _frames(tester);
              expect(tester.takeException(), isNull, reason: 'rol=$role pestaña=$tab');
              await tester.pumpWidget(const SizedBox());
            }
          }
        });
      }
    }
  });
}

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}
