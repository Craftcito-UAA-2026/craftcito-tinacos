import 'dart:convert';
import 'dart:io';

import 'package:craftcito_app/services/cache_native.dart' as cache;
import 'package:craftcito_app/services/device_media.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Map<String, dynamic> _product(int id, {int stock = 9}) => {
      'id': id, 'sku': 'SKU-$id', 'nombre': 'Producto $id', 'categoria': 'Tinacos',
      'precio': 100.0 * id, 'existencias': stock, 'sucursal_id': 1,
    };

void main() {
  late Directory temp;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    temp = await Directory.systemTemp.createTemp('craftcito_cache_test');
    await databaseFactory.setDatabasesPath(temp.path);
  });

  tearDownAll(() => temp.delete(recursive: true));

  test('el carrito sobrevive al cierre y no duplica productos', () async {
    await cache.saveCart('centro', jsonEncode([
      {'product': _product(1), 'quantity': 2},
      {'product': _product(2), 'quantity': 1},
    ]));
    // Segundo guardado con el mismo producto: reemplaza, no duplica.
    await cache.saveCart('centro', jsonEncode([
      {'product': _product(1), 'quantity': 3},
    ]));

    final restored = await cache.readCart();
    expect(restored, isNotNull);
    expect(restored!.zone, 'centro');
    final lines = jsonDecode(restored.lines) as List;
    expect(lines, hasLength(1));
    expect(lines.single['quantity'], 3);
    expect(lines.single['product']['sku'], 'SKU-1');

    await cache.clearCart();
    expect(await cache.readCart(), isNull);
  });

  test('el catálogo guardado se recupera sin conexión', () async {
    await cache.saveProductCache('sur', jsonEncode([_product(7)]));
    final saved = await cache.readProductCache('sur');
    expect(jsonDecode(saved!) as List, hasLength(1));
    expect(await cache.readProductCache('norte'), isNull);
  });

  test('sin cámara nativa se ofrece selector de archivos', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    final media = DeviceMedia();
    expect(media.cameraAvailable, isFalse);
    expect(media.galleryLabel, 'Elegir archivo de imagen');
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(DeviceMedia().cameraAvailable, isTrue);
    debugDefaultTargetPlatformOverride = null;
  });

  test('sin cámara nativa la solicitud de permiso no bloquea', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    expect(await DeviceMedia().requestCamera(), CameraAccess.unsupported);
    debugDefaultTargetPlatformOverride = null;
  });
}
