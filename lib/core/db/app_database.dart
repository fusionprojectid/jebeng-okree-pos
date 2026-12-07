// STATUS: belum dikompilasi/diuji.
import 'package:sqflite/sqflite.dart';
import 'migration_runner.dart';

class AppDatabase {
  static const version = 1; // harus sama dengan PRAGMA user_version di migration terakhir

  static Future<Database> open(String path) => openDatabase(
        path,
        version: version,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
          await db.rawQuery('PRAGMA journal_mode = WAL');
        },
        onCreate: (db, v) => MigrationRunner.migrate(db, 0, v),
        onUpgrade: (db, from, to) => MigrationRunner.migrate(db, from, to),
      );
}
