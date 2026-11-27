import 'package:craftcito_app/screens/staff_access_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('el portal de repartidores tiene una entrada propia',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: StaffAccessScreen(role: 'repartidor'),
    ));
    expect(find.text('CRAFTCITO REPARTO'), findsOneWidget);
    expect(find.text('Tu ruta, bajo control.'), findsOneWidget);
    expect(find.text('Entrar a mis entregas'), findsOneWidget);
  });

  testWidgets('administración tiene una entrada distinta',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: StaffAccessScreen(role: 'admin'),
    ));
    expect(find.text('CRAFTCITO OPERACIONES'), findsOneWidget);
    expect(find.text('Tu negocio, en tiempo real.'), findsOneWidget);
    expect(find.text('Entrar a administración'), findsOneWidget);
  });
}
