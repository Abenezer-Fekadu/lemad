import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:lemad_engine/lemad_engine.dart';

/// A backup that only opens with its password.
///
/// The file begins with a line of JSON that says how the key is made from the password, and with which nonce it was
/// used. After that comes the backup, packed with gzip and encrypted with AES-256-GCM, whose tag also covers that line.
class Sealer {
  const Sealer(this.key, this.salt, this.rounds);
  final Uint8List key, salt;
  final int rounds;

  /// How often the password is hashed, so that trying many of them takes long.
  static const work = 310000;
  static const _mark = '{"lemad-sealed":';

  static Uint8List _random(int n) {
    final r = Random.secure();
    return Uint8List.fromList([for (var i = 0; i < n; i++) r.nextInt(256)]);
  }

  /// Makes the key once. It is kept on the phone, so that backups are written without asking for the password.
  static Future<Sealer> make(String password, {int rounds = work}) async {
    final salt = _random(16);
    return Sealer(await compute(_derive, (password, salt, rounds)), salt, rounds);
  }

  static bool sealed(List<int> file) =>
      file.length > _mark.length && ascii.decode(file.sublist(0, _mark.length), allowInvalid: true) == _mark;

  Future<Uint8List> seal(String text) => compute(_seal, (key, salt, rounds, _random(12), text));

  /// What is in [file], or a [FormatException] if it is damaged or the password is wrong: nobody can tell which.
  static Future<String> open(Uint8List file, String password) async {
    final wrong = FormatException(tr('The password is wrong, or the file is damaged.'));
    final end = file.indexOf(10);
    final Uint8List salt, nonce;
    final int rounds;
    try {
      final j = jsonDecode(utf8.decode(file.sublist(0, end))) as Map;
      if ((j['lemad-sealed'] as num) > 1) {
        throw FormatException(tr('This backup is from a newer version of Lemad.'), 'newer');
      }
      salt = base64Decode(j['salt'] as String);
      nonce = base64Decode(j['nonce'] as String);
      rounds = (j['rounds'] as num).round();
      // Someone could have made a file that never stops being opened.
      if (rounds < 1 || rounds > 5000000) throw wrong;
    } on FormatException catch (e) {
      throw e.source == 'newer' ? e : wrong;
    } on Object {
      throw wrong;
    }
    try {
      return await compute(_open, (password, salt, rounds, nonce, file, end));
    } on Object {
      throw wrong;
    }
  }

  Map<String, Object?> toJson() => {'key': base64Encode(key), 'salt': base64Encode(salt), 'rounds': rounds};
  factory Sealer.fromJson(Map<String, Object?> j) =>
      Sealer(base64Decode(j['key'] as String), base64Decode(j['salt'] as String), (j['rounds'] as num).round());
}

Future<Uint8List> _derive((String, Uint8List, int) a) async {
  final (password, salt, rounds) = a;
  final key = await Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: rounds,
    bits: 256,
  ).deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);
  return Uint8List.fromList(await key.extractBytes());
}

Future<Uint8List> _seal((Uint8List, Uint8List, int, Uint8List, String) a) async {
  final (key, salt, rounds, nonce, text) = a;
  final head = utf8.encode(
    '${jsonEncode({'lemad-sealed': 1, 'cipher': 'aes-256-gcm', 'packed': 'gzip', 'kdf': 'pbkdf2-hmac-sha256', 'rounds': rounds, 'salt': base64Encode(salt), 'nonce': base64Encode(nonce)})}\n',
  );
  final box = await AesGcm.with256bits().encrypt(
    GZipEncoder().encodeBytes(utf8.encode(text)),
    secretKey: SecretKey(key),
    nonce: nonce,
    aad: head,
  );
  return (BytesBuilder(copy: false)
        ..add(head)
        ..add(box.cipherText)
        ..add(box.mac.bytes))
      .toBytes();
}

Future<String> _open((String, Uint8List, int, Uint8List, Uint8List, int) a) async {
  final (password, salt, rounds, nonce, file, end) = a;
  final key = await _derive((password, salt, rounds));
  final plain = await AesGcm.with256bits().decrypt(
    SecretBox(
      Uint8List.sublistView(file, end + 1, file.length - 16),
      nonce: nonce,
      mac: Mac(Uint8List.sublistView(file, file.length - 16)),
    ),
    secretKey: SecretKey(key),
    aad: Uint8List.sublistView(file, 0, end + 1),
  );
  return utf8.decode(GZipDecoder().decodeBytes(plain));
}
