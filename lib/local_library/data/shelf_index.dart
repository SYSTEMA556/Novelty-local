import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:sqlite3/sqlite3.dart';

/// 旧版の JSON から復元できる検索索引。破損時にも原本は変更しない。
Future<String?> indexedWork(String path, String id) =>
    Isolate.run(() => _lookup(path, id));

String? _lookup(String path, String id) {
  final source = File(path);
  if (!source.existsSync()) return null;
  final stat = source.statSync();
  final revision = '${stat.modified.microsecondsSinceEpoch}:${stat.size}';
  try {
    final db = sqlite3.open('$path.sqlite');
    try {
      db
        ..execute('PRAGMA busy_timeout = 3000')
        ..execute('CREATE TABLE IF NOT EXISTS shelf '
            '(id TEXT PRIMARY KEY, data TEXT NOT NULL)')
        ..execute('CREATE TABLE IF NOT EXISTS revision (stamp TEXT)');
      if (db.select('SELECT stamp FROM revision').firstOrNull?['stamp'] !=
          revision) {
        final items = jsonDecode(source.readAsStringSync()) as List;
        db.execute('BEGIN IMMEDIATE');
        try {
          db.execute('DELETE FROM shelf');
          final insert = db.prepare('INSERT INTO shelf VALUES (?, ?)');
          try {
            for (final item in items.cast<Map<String, dynamic>>()) {
              insert.execute([item['id'], jsonEncode(item)]);
            }
          } finally {
            insert.close();
          }
          db
            ..execute('DELETE FROM revision')
            ..execute('INSERT INTO revision VALUES (?)', [revision])
            ..execute('COMMIT');
        } on Object {
          db.execute('ROLLBACK');
          rethrow;
        }
      }
      final row = db.select('SELECT data FROM shelf WHERE id = ?', [id]);
      return row.firstOrNull?['data'] as String?;
    } finally {
      db.close();
    }
  } on Object catch (error) {
    debugPrint('本棚索引を利用できません: $error');
    return null;
  }
}
