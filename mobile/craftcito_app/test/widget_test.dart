import 'package:craftcito_app/screens/staff_access_screen.dart';
import 'package:craftcito_app/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('el portal de repartidores tiene una entrada propia',
      (tester) async {
    await tester.pumpWidget(ChangeNotifierProvider(create: (_) => AppState(), child: const MaterialApp(
      home: StaffAccessScreen(role: 'repartidor'),
    )));
    expect(find.text('CRAFTCITO REPARTO'), findsOneWidget);
    expect(find.text('Acceso para repartidores'), findsOneWidget);
    expect(find.text('Entrar a mis entregas'), findsOneWidget);
  });

  testWidgets('administración tiene una entrada distinta',
      (tester) async {
    await tester.pumpWidget(ChangeNotifierProvider(create: (_) => AppState(), child: const MaterialApp(
      home: StaffAccessScreen(role: 'admin'),
    )));
    expect(find.text('CRAFTCITO OPERACIONES'), findsOneWidget);
    expect(find.text('Acceso administrativo'), findsOneWidget);
    expect(find.text('Entrar a administración'), findsOneWidget);
  });
}
