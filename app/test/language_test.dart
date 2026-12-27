import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lemad/data/language.dart';

/// Keeps the dictionaries whole: what is written in the code is in each of them, and nothing else has crept in.
void main() {
  final all = {
    for (final l in languages.keys.where((l) => l != 'en'))
      l: (jsonDecode(File('assets/lang/$l.json').readAsStringSync()) as Map).cast<String, String>(),
  };
  final sources = [
    for (final d in ['lib', '../packages/engine/lib'])
      ...Directory(d).listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart')),
  ];

  test('every text in the code is in every language', () {
    final literal = RegExp(r"""\btr\(\s*(?:'((?:[^'\\]|\\.)*)'|"((?:[^"\\]|\\.)*)")""");
    final used = {
      for (final f in sources)
        for (final m in literal.allMatches(f.readAsStringSync()))
          (m[1] ?? m[2]!).replaceAll(r"\'", "'").replaceAll(r'\n', '\n').replaceAll(r'\$', r'$'),
    };
    expect(used.length, greaterThan(500));
    for (final MapEntry(key: l, value: d) in all.entries) {
      expect(used.where((k) => !d.containsKey(k)), isEmpty, reason: l);
    }
  });

  test('all languages have the same texts, and none is empty', () {
    for (final MapEntry(key: l, value: d) in all.entries) {
      expect(d.keys.toSet(), all.values.first.keys.toSet(), reason: l);
      expect(d.entries.where((e) => e.value.trim().isEmpty), isEmpty, reason: l);
    }
  });

  test('nothing that is filled in gets lost', () {
    final part = RegExp(r'\{[\d*]\}');
    // The one that only makes an English plural may go: "{0} transaction{1}".
    final plural = RegExp(r'[a-z](\{\d\})');
    for (final MapEntry(key: l, value: d) in all.entries) {
      for (final MapEntry(key: en, value: t) in d.entries) {
        final want = {for (final m in part.allMatches(en)) m[0]!}, have = {for (final m in part.allMatches(t)) m[0]!};
        expect(have.difference(want), isEmpty, reason: '$l: $en');
        expect(
          want.difference(have).difference({for (final m in plural.allMatches(en)) m[1]!}),
          isEmpty,
          reason: '$l: $en',
        );
      }
    }
  });
}
