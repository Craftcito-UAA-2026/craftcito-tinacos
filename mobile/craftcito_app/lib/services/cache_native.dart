import 'dart:io';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<Database> _database() async {
  if (Platform.isWindows || Platform.isLinux) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }
  final path = '${await getDatabasesPath()}${Platform.pathSeparator}craftcito_cache.db';
  return openDatabase(path, version: 1,
    onCreate: (db, version) async => db.execute(
      'CREATE TABLE catalogo_cache(zona TEXT PRIMARY KEY, contenido TEXT NOT NULL)'));
}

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
