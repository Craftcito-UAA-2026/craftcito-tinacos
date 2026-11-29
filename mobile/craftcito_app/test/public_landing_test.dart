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
        child: MaterialApp(home: MediaQuery(
          data: MediaQueryData(size: Size(width, 900), disableAnimations: true),
          child: PublicLanding(onShop: () => opened = true)))));
      await tester.pump();
      expect(find.textContaining('a la puerta de tu casa'), findsOneWidget);
      await tester.scrollUntilVisible(find.textContaining('Ver tienda'), 300,
        scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first);
      expect(find.text('Explora por categoría'), findsOneWidget);
      // Deja el enlace por debajo de la barra fija antes de tocarlo.
      await tester.drag(find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first,
        const Offset(0, 160));
      await tester.pump();
      await tester.tap(find.textContaining('Ver tienda'));
      expect(opened, isTrue);
      await tester.scrollUntilVisible(find.text('Soy repartidor'), 400,
        scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first);
      expect(find.text('Soy repartidor'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
