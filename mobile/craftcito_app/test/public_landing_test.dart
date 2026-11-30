import 'package:craftcito_app/screens/public_landing.dart';
import 'package:craftcito_app/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('portada pública permite explorar a ${width.toInt()} px', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var opened = false;
      final state = AppState();
      await tester.pumpWidget(ChangeNotifierProvider.value(value: state,
        child: MaterialApp(home: PublicLanding(onShop: () => opened = true))));
      await tester.pump();
      await tester.tap(find.text('Comprar materiales'));
      expect(opened, isTrue);
      expect(find.text('Soy repartidor'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }
}
