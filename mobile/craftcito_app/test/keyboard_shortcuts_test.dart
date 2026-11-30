import 'package:craftcito_app/screens/catalog_filters.dart';
import 'package:craftcito_app/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('Ctrl+K enfoca la búsqueda y Esc la limpia en escritorio', (tester) async {
    tester.view.physicalSize = const Size(1300, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final app = AppState()..categories = ['Tinacos'];
    await tester.pumpWidget(ChangeNotifierProvider.value(value: app,
        child: const MaterialApp(home: Scaffold(body: CatalogFilters()))));
    await tester.pump();

    expect(find.textContaining('Ctrl+K'), findsOneWidget);
    final field = find.byType(TextField);
    expect(tester.widget<TextField>(field).focusNode!.hasFocus, isFalse);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);

    await tester.enterText(field, 'tinaco');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
  });

  testWidgets('en móvil la pista no menciona el teclado', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ChangeNotifierProvider.value(value: AppState(),
        child: const MaterialApp(home: Scaffold(body: CatalogFilters()))));
    await tester.pump();
    expect(find.textContaining('Ctrl+K'), findsNothing);
  });
}
