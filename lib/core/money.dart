// STATUS: belum dikompilasi/diuji (lihat test/money_test.dart).
/// 1250000 -> "Rp 1.250.000". Uang selalu int rupiah.
String formatRupiah(int v) {
  final s = v.abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return '${v < 0 ? '-' : ''}Rp $b';
}

/// "25.000" / "Rp 25000" -> 25000. Kosong -> null.
int? parseRupiah(String input) {
  final digits = input.replaceAll(RegExp(r'[^0-9]'), '');
  return digits.isEmpty ? null : int.tryParse(digits);
}
