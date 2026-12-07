// STATUS: belum dikompilasi/diuji.
import 'package:sqflite/sqflite.dart';
import '../core/security/pin_hasher.dart';

enum LoginResult { success, wrongPin, locked, inactive }

class AuthService {
  AuthService(this.db, {DateTime Function()? now}) : _now = now ?? DateTime.now;
  final Database db;
  final DateTime Function() _now;

  static const maxAttempts = 5;
  static const lockDuration = Duration(minutes: 5);
  static const iterations = 50000;

  Future<bool> hasOwner() async =>
      (Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM users')) ?? 0) > 0;

  Future<int?> ownerId() async {
    final r = await db.query('users', columns: ['id'], where: 'is_active = 1', orderBy: 'id', limit: 1);
    return r.isEmpty ? null : r.first['id'] as int;
  }

  /// Dipanggil sekali saat pertama kali aplikasi dipakai. PIN dipilih owner (tidak ada PIN bawaan).
  Future<int> setupOwner(String name, String pin) async {
    if (await hasOwner()) throw StateError('Owner sudah ada');
    if (!RegExp(r'^\d{4,8}$').hasMatch(pin)) throw ArgumentError('PIN harus 4-8 digit');
    final salt = PinHasher.newSalt();
    return db.insert('users', {
      'name': name,
      'role_id': 1,
      'pin_salt': salt,
      'pin_iterations': iterations,
      'pin_hash': PinHasher.hash(pin, salt, iterations),
    });
  }

  Future<LoginResult> login(int userId, String pin) async {
    final rows = await db.query('users', where: 'id = ?', whereArgs: [userId]);
    if (rows.isEmpty) return LoginResult.wrongPin;
    final u = rows.first;
    if (u['is_active'] != 1) return LoginResult.inactive;
    final lockedUntil = u['locked_until'] as String?;
    if (lockedUntil != null && DateTime.parse(lockedUntil).isAfter(_now().toUtc())) {
      return LoginResult.locked;
    }
    final ok = PinHasher.verify(pin, u['pin_salt'] as String, u['pin_iterations'] as int, u['pin_hash'] as String);
    if (ok) {
      await db.update('users', {'failed_attempts': 0, 'locked_until': null}, where: 'id = ?', whereArgs: [userId]);
      await _log(userId, 'login.success');
      return LoginResult.success;
    }
    final failed = (u['failed_attempts'] as int) + 1;
    final lock = failed >= maxAttempts ? _now().toUtc().add(lockDuration).toIso8601String() : null;
    await db.update('users', {'failed_attempts': lock != null ? 0 : failed, 'locked_until': lock},
        where: 'id = ?', whereArgs: [userId]);
    await _log(userId, lock != null ? 'login.locked' : 'login.failed');
    return lock != null ? LoginResult.locked : LoginResult.wrongPin;
  }

  Future<void> _log(int userId, String action) =>
      db.insert('activity_logs', {'user_id': userId, 'action': action, 'entity': 'users', 'entity_id': userId});
}
