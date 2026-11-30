import 'dart:convert';
import 'dart:io';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<Database> _database() async {
  if (Platform.isWindows || Platform.isLinux) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }
  final path = '${await getDatabasesPath()}${Platform.pathSeparator}craftcito_cache.db';
  return openDatabase(path, version: 2,
    onCreate: (db, version) async {
      await db.execute(
        'CREATE TABLE catalogo_cache(zona TEXT PRIMARY KEY, contenido TEXT NOT NULL)');
      await _createCart(db);
    },
    // Migración v1 -> v2: conserva el catálogo guardado y agrega el carrito.
    onUpgrade: (db, oldVersion, newVersion) async {
      if (oldVersion < 2) await _createCart(db);
    });
}

Future<void> _createCart(Database db) => db.execute(
  'CREATE TABLE IF NOT EXISTS carrito(producto_id INTEGER PRIMARY KEY, '
  'zona TEXT NOT NULL, producto TEXT NOT NULL, '
  'cantidad INTEGER NOT NULL CHECK (cantidad > 0))');

Future<void> saveProductCache(String zone, String jsonContent) async {
  final db = await _database();
  try {
    await db.insert('catalogo_cache', {'zona': zone, 'contenido': jsonContent},
      conflictAlgorithm: ConflictAlgorithm.replace);
  } finally {
    await db.close();
  }
}

Future<String?> readProductCache(String zone) async {
  final db = await _database();
  try {
    final records = await db.query('catalogo_cache',
      columns: ['contenido'], where: 'zona = ?', whereArgs: [zone], limit: 1);
    return records.isEmpty ? null : records.first['contenido'] as String;
  } finally {
    await db.close();
  }
}

/// Reemplaza el carrito completo en una transacción: se guarda todo o nada.
Future<void> saveCart(String zone, String jsonLines) async {
  final db = await _database();
  try {
    final lines = (jsonDecode(jsonLines) as List).cast<Map<String, dynamic>>();
    await db.transaction((txn) async {
      await txn.delete('carrito');
      for (final line in lines) {
        final product = Map<String, dynamic>.from(line['product'] as Map);
        await txn.insert('carrito', {
          'producto_id': product['id'], 'zona': zone,
          'producto': jsonEncode(product), 'cantidad': line['quantity'],
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  } finally {
    await db.close();
  }
}

Future<({String zone, String lines})?> readCart() async {
  final db = await _database();
  try {
    final rows = await db.query('carrito', orderBy: 'producto_id');
    if (rows.isEmpty) return null;
    final lines = [
      for (final row in rows)
        {'product': jsonDecode(row['producto'] as String), 'quantity': row['cantidad']},
    ];
    return (zone: rows.first['zona'] as String, lines: jsonEncode(lines));
  } finally {
    await db.close();
  }
}

Future<void> clearCart() async {
  final db = await _database();
  try {
    await db.delete('carrito');
  } finally {
    await db.close();
  }
}
