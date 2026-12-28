import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/session/apple_sign_in.dart';

void main() {
  test('hashedAppleNonce é SHA-256 hex do nonce cru', () {
    const raw = 'soloforte-apple-nonce';
    expect(hashedAppleNonce(raw), sha256.convert(utf8.encode(raw)).toString());
  });

  test('hashedAppleNonce muda quando o nonce cru muda', () {
    expect(hashedAppleNonce('a'), isNot(hashedAppleNonce('b')));
  });
}
