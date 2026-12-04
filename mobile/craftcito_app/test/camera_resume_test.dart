import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:craftcito_app/main.dart';
import 'package:craftcito_app/screens/driver_panel.dart';
import 'package:craftcito_app/services/api_client.dart';
import 'package:craftcito_app/services/device_media.dart';
import 'package:craftcito_app/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _CameraApi extends ApiClient {
  final profile = Completer<Map<String, dynamic>>();
  int validations = 0;
  int uploads = 0;

  @override
  Future<dynamic> request(String path,
      {String method = 'GET',
      String? token,
      Map<String, dynamic>? body}) async {
    if (path == '/v1/auth/me') {
      validations++;
      return profile.future;
    }
    if (path == '/v1/driver/orders') {
      return {
        'orders': [
          {
            'id': 8,
            'zona': 'centro',
            'total': 2899,
            'estado_entrega': 'aceptado'
          },
        ]
      };
    }
    throw ApiFailure('Simulador no disponible en esta prueba', statusCode: 503);
  }

  @override
  Future<void> uploadEvidence(
      {required String zone,
      required int orderId,
      required String token,
      required List<int> bytes,
      required String filename}) async {
    expect(zone, 'centro');
    expect(orderId, 8);
    expect(token, 'saved');
    expect(bytes, [0xff, 0xd8, 0xff, 1]);
    uploads++;
  }
}

class _Camera extends DeviceMedia {
  final result = Completer<XFile?>();
  bool opened = false;

  @override
  bool get cameraAvailable => true;

  @override
  Future<CameraAccess> requestCamera() async => CameraAccess.granted;

  @override
  Future<XFile?> pick(ImageSource source) {
    expect(source, ImageSource.camera);
    opened = true;
    return result.future;
  }
}

AppState _driver(ApiClient api) => AppState(api: api)
  ..token = 'saved'
  ..role = 'repartidor'
  ..userName = 'Repartidor de prueba';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(
      {'token': 'saved', 'role': 'repartidor'}));

  testWidgets(
      'al reanudar conserva el panel y el desplazamiento mientras valida',
      (tester) async {
    final api = _CameraApi();
    final state = _driver(api);
    await tester.pumpWidget(ChangeNotifierProvider.value(
        value: state, child: const MaterialApp(home: CraftcitoHome())));
    await tester.pump();
    await tester.pump();
    final panel = tester.state(find.byType(DriverPanel));
    final list = find
        .descendant(
            of: find.byType(DriverPanel), matching: find.byType(ListView))
        .first;
    await tester.drag(list, const Offset(0, -200));
    await tester.pump(const Duration(milliseconds: 300));
    final scrollable =
        find.descendant(of: list, matching: find.byType(Scrollable)).first;
    final position = tester.state<ScrollableState>(scrollable).position;
    final offset = position.pixels;
    expect(offset, greaterThan(0));

    final resumed = state.onAppResumed();
    await tester.pump();
    expect(api.validations, 1);
    expect(state.token, 'saved');
    expect(state.restoringSession, isFalse);
    expect(tester.state(find.byType(DriverPanel)), same(panel));
    expect(position.pixels, offset);

    api.profile
        .complete({'role': 'repartidor', 'nombre': 'Repartidor de prueba'});
    await tester.pump();
    await resumed;
    await tester.pump();
    expect(tester.state(find.byType(DriverPanel)), same(panel));
    expect(position.pixels, offset);
    await tester.pumpWidget(const SizedBox());
    state.dispose();
  });

  testWidgets('la foto se adjunta aunque la revalidación siga pendiente',
      (tester) async {
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = _CameraApi();
    final camera = _Camera();
    final state = _driver(api);
    await tester.pumpWidget(ChangeNotifierProvider.value(
        value: state,
        child: MaterialApp(home: Scaffold(body: DriverPanel(media: camera)))));
    await tester.pump();
    await tester.pump();
    await tester.ensureVisible(find.text('Adjuntar evidencia'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Adjuntar evidencia'));
    // El primer frame inicia la animación de la hoja inferior; esperar
    // a que termine antes de calcular dónde pulsar la opción de cámara.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Tomar foto').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Tomar foto'));
    // La cámara pendiente activa un indicador indeterminado: no usar
    // pumpAndSettle, porque esa animación dura hasta devolver la foto.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(camera.opened, isTrue);

    final resumed = state.onAppResumed();
    await tester.pump();
    camera.result.complete(XFile.fromData(
        // Bytes sintéticos: esta prueba verifica el envío, no un plugin nativo.
        Uint8List.fromList([0xff, 0xd8, 0xff, 1]),
        name: 'foto.jpg'));
    await tester.pump();
    await tester.pump();
    expect(api.uploads, 1);
    expect(find.text('Evidencia de entrega guardada.'), findsOneWidget);
    api.profile
        .complete({'role': 'repartidor', 'nombre': 'Repartidor de prueba'});
    await tester.pump();
    await resumed;
    await tester.pumpWidget(const SizedBox());
    state.dispose();
  });

  for (final status in [401, 403]) {
    test('al reanudar un $status sigue cerrando la sesión', () async {
      final state = _driver(ApiClient(
          client: MockClient((_) async => http.Response(
              jsonEncode({'detail': 'Acceso denegado'}), status))));
      await state.onAppResumed();
      expect(state.token, isNull);
      expect(state.role, isNull);
      expect(state.expiredRole, 'repartidor');
      state.dispose();
    });
  }

  test('fallo de red al reanudar conserva la sesión ya validada', () async {
    final state = _driver(
        ApiClient(client: MockClient((_) async => throw Exception('offline'))));
    await state.onAppResumed();
    expect(state.token, 'saved');
    expect(state.role, 'repartidor');
    expect(state.restoringSession, isFalse);
    expect(state.sessionRestoreError, isNull);
    state.dispose();
  });

  test(
      'una respuesta tardía no restablece otra cuenta y deduplica reanudaciones',
      () async {
    final api = _CameraApi();
    final state = _driver(api);
    final first = state.onAppResumed();
    final second = state.onAppResumed();
    expect(api.validations, 1);
    await state.signOut();
    state.token = 'otra-cuenta';
    state.role = 'cliente';
    state.userName = 'Otra cuenta';
    api.profile.complete({'role': 'admin', 'nombre': 'Respuesta antigua'});
    await Future.wait([first, second]);
    expect(state.token, 'otra-cuenta');
    expect(state.role, 'cliente');
    expect(state.userName, 'Otra cuenta');
    state.dispose();
  });
}
