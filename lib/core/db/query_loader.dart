// STATUS: belum dikompilasi. Format sama dengan yang diuji di test_sql/test_queries_fase4.py.
import 'package:flutter/services.dart' show rootBundle;

class QueryLoader {
  static final Map<String, Map<String, String>> _cache = {};

  static Map<String, String> parse(String text) {
    final out = <String, String>{};
    String? cur;
    final buf = StringBuffer();
    for (final line in text.split('\n')) {
      final m = RegExp(r'^--@@\s*(\w+)\s*$').firstMatch(line);
      if (m != null) {
        if (cur != null) out[cur] = buf.toString().trim();
        cur = m.group(1);
        buf.clear();
      } else if (cur != null) {
        buf.writeln(line);
      }
    }
    if (cur != null) out[cur] = buf.toString().trim();
    return out;
  }

  static Future<String> get(String file, String name) async {
    final map = _cache[file] ??= parse(await rootBundle.loadString('assets/queries/$file'));
    final q = map[name];
    if (q == null) throw StateError('Query $name tidak ada di $file');
    return q;
  }
}
