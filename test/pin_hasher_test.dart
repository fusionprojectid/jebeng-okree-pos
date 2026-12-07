// STATUS: belum dijalankan. Vektor uji dihitung dengan Python hashlib.pbkdf2_hmac.
import 'package:flutter_test/flutter_test.dart';
import 'package:jebeng_okree_pos/core/security/pin_hasher.dart';

void main() {
  const salt = 'AAECAwQFBgcICQoLDA0ODw==';
  const expected = 'bjhJERvo0wcGNCIGZuk8Vdv9dekj8001cWgFRkwKfq8=';
  test('PBKDF2 cocok dengan vektor referensi', () {
    expect(PinHasher.hash('123456', salt, 1000), expected);
  });
  test('verify menolak PIN salah', () {
    expect(PinHasher.verify('123456', salt, 1000, expected), isTrue);
    expect(PinHasher.verify('654321', salt, 1000, expected), isFalse);
  });
}
