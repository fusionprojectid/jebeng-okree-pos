// STATUS: belum dikompilasi/diuji (Flutter SDK tidak tersedia di workspace audit).
import 'package:flutter/services.dart' show rootBundle;
import 'package:sqflite/sqflite.dart';

/// Menjalankan migration SQL berurutan. Indeks daftar = versi tujuan - 1.
class MigrationRunner {
  static const files = ['assets/migrations/001_initial.sql'];

  /// Memecah file pada baris "--@@" (trigger memuat ';' sehingga tidak bisa dipecah per ';').
  static List<String> splitStatements(String sql) => sql
      .split(RegExp(r'^--@@\s*$', multiLine: true))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();

  static Future<void> migrate(Database db, int from, int to) async {
    for (var v = from; v < to; v++) {
      final sql = await rootBundle.loadString(files[v]);
      for (final stmt in splitStatements(sql)) {
        await db.execute(stmt);
      }
    }
  }
}
