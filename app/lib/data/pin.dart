import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

String newSalt() {
  final r = Random.secure();
  return base64Encode([for (var i = 0; i < 16; i++) r.nextInt(256)]);
}

/// PBKDF2 with SHA-256. A PIN has few possibilities, so what protects it most is the wait after wrong ones.
String hashPin(String pin, String salt, {int rounds = 20000}) {
  final mac = Hmac(sha256, utf8.encode(pin));
  var u = mac.convert([...base64Decode(salt), 0, 0, 0, 1]).bytes;
  final out = Uint8List.fromList(u);
  for (var i = 1; i < rounds; i++) {
    u = mac.convert(u).bytes;
    for (var j = 0; j < out.length; j++) {
      out[j] ^= u[j];
    }
  }
  return base64Encode(out);
}

/// How long to wait after so many wrong tries in a row.
Duration waitAfter(int wrong) => wrong < 5 ? Duration.zero : Duration(seconds: min(3600, 30 << min(wrong - 5, 7)));
