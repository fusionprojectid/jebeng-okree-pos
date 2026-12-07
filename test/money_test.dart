// STATUS: belum dijalankan.
import 'package:flutter_test/flutter_test.dart';
import 'package:jebeng_okree_pos/core/money.dart';

void main() {
  test('formatRupiah', () {
    expect(formatRupiah(0), 'Rp 0');
    expect(formatRupiah(999), 'Rp 999');
    expect(formatRupiah(1000), 'Rp 1.000');
    expect(formatRupiah(1250000), 'Rp 1.250.000');
    expect(formatRupiah(-5000), '-Rp 5.000');
  });
  test('parseRupiah', () {
    expect(parseRupiah('Rp 25.000'), 25000);
    expect(parseRupiah('abc'), isNull);
    expect(parseRupiah(''), isNull);
  });
}
