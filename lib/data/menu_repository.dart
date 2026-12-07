// STATUS: belum dikompilasi. SQL list/riwayat sudah diuji; logika simpan/hapus belum.
import 'package:sqflite/sqflite.dart';
import '../core/db/query_loader.dart';
import 'models.dart';

enum DeleteOutcome { deleted, deactivated }

class MenuException implements Exception {
  MenuException(this.message);
  final String message;
  @override
  String toString() => message;
}

class MenuRepository {
  MenuRepository(this.db);
  final Database db;

  Future<List<Category>> categories() async => [
        for (final r in await db.query('categories', where: 'is_active = 1', orderBy: 'sort_order, name'))
          Category(r['id'] as int, r['name'] as String),
      ];

  Future<int> addCategory(String name) async {
    final n = name.trim();
    if (n.isEmpty) throw MenuException('Nama kategori wajib diisi');
    try {
      return await db.insert('categories', {'name': n});
    } on DatabaseException catch (e) {
      if (e.isUniqueConstraintError()) throw MenuException('Kategori sudah ada');
      rethrow;
    }
  }

  Future<List<Product>> list({int? categoryId, String? search}) async {
    final s = (search ?? '').trim();
    final rows = await db.rawQuery(await QueryLoader.get('menu.sql', 'list_products'), [categoryId, s.isEmpty ? null : s]);
    return rows.map(Product.fromRow).toList();
  }

  Future<int> save(Product p) async {
    final name = p.name.trim();
    if (name.isEmpty) throw MenuException('Nama menu wajib diisi');
    if (p.price < 0) throw MenuException('Harga tidak boleh negatif');
    final now = DateTime.now().toUtc().toIso8601String();
    final values = {
      'category_id': p.categoryId,
      'name': name,
      'price': p.price,
      'photo_path': p.photoPath,
      'is_available': p.isAvailable ? 1 : 0,
      'is_catering_package': p.isCateringPackage ? 1 : 0,
      'updated_at': now,
    };
    try {
      if (p.id == null) return await db.insert('products', values);
      await db.update('products', values, where: 'id = ?', whereArgs: [p.id]);
      return p.id!;
    } on DatabaseException catch (e) {
      if (e.isUniqueConstraintError()) throw MenuException('Menu dengan nama itu sudah ada di kategori ini');
      rethrow;
    }
  }

  Future<void> setAvailable(int id, bool available) =>
      db.update('products', {'is_available': available ? 1 : 0}, where: 'id = ?', whereArgs: [id]);

  /// Dihapus hanya jika belum pernah dipakai transaksi/katering; selain itu dinonaktifkan (riwayat aman).
  Future<DeleteOutcome> deleteOrDeactivate(int id) async {
    return db.transaction((txn) async {
      final has = Sqflite.firstIntValue(
              await txn.rawQuery(await QueryLoader.get('menu.sql', 'product_has_history'), [id])) ==
          1;
      if (has) {
        await txn.update('products', {'is_active': 0}, where: 'id = ?', whereArgs: [id]);
        return DeleteOutcome.deactivated;
      }
      await txn.delete('product_variants', where: 'product_id = ?', whereArgs: [id]);
      await txn.delete('products', where: 'id = ?', whereArgs: [id]);
      return DeleteOutcome.deleted;
    });
  }
}
