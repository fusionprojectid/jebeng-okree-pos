// STATUS: belum dikompilasi. SQL-nya sudah diuji (test_sql/test_queries_fase4.py); orkestrasi Dart belum.
import 'package:sqflite/sqflite.dart';
import '../core/db/query_loader.dart';
import 'models.dart';

class DashboardRepository {
  DashboardRepository(this.db);
  final Database db;

  static String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<List<Map<String, Object?>>> _q(String name, [List<Object?> args = const []]) async =>
      db.rawQuery(await QueryLoader.get('dashboard.sql', name), args);

  Future<int> _int(String name, [List<Object?> args = const []]) async =>
      (Sqflite.firstIntValue(await _q(name, args))) ?? 0;

  /// Ringkasan satu hari kalender lokal. Batas waktu dikonversi ke UTC (format sama dengan kolom database).
  Future<DashboardSummary> summaryForDay(DateTime day) async {
    final start = DateTime(day.year, day.month, day.day);
    final end = DateTime(day.year, day.month, day.day + 1);
    final range = [start.toUtc().toIso8601String(), end.toUtc().toIso8601String()];
    final sales = {
      for (final r in await _q('sales_by_method', range)) r['method'] as String: r['total'] as int,
    };
    final top = [
      for (final r in await _q('top_products', range)) TopProduct(r['name'] as String, r['qty'] as int),
    ];
    return DashboardSummary(
      salesByMethod: sales,
      transactionCount: await _int('paid_order_count', range),
      openOrders: await _int('open_order_count'),
      cateringActive: await _int('catering_active_count'),
      cateringReceived: await _int('catering_received', range),
      expenses: await _int('expenses_total', [_date(start), _date(start)]),
      topProducts: top,
    );
  }
}
