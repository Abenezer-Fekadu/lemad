import 'dart:convert';
import 'dart:io';

import 'package:lemad_engine/lemad_engine.dart';

import '../test/formats.dart';

/// Adds an extractor to the pack for every message in test/formats.dart that it cannot read yet.
/// Run it in packages/engine: dart run tool/pack.dart
void main() {
  final file = File('../../app/assets/pack.json');
  final json = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
  final pack = Pack.fromJson(json);
  final before = pack.extractors.map((e) => e.key).toSet();
  final engine = Engine(
    banks: pack.banks,
    extractors: pack.extractors,
    clock: () => DateTime.utc(2026),
    variants: true,
  );
  for (final (sender, body, _) in formats) {
    final o = engine.process(RawMessage(sender: sender, body: body, date: DateTime.now()));
    if (o.parsed?.extractor == null)
      stderr.writeln('No extractor could be written for:\n  $body\n  ${o.status} ${o.reason}');
  }
  final all = engine.extractors.toList()..sort((a, b) => a.key.compareTo(b.key));
  final added = all.where((e) => !before.contains(e.key)).toList();
  for (final e in added) {
    stdout.writeln('+ ${e.key}\n    ${e.format}');
  }
  if (added.isEmpty) return stdout.writeln('Nothing to add.');
  json['version'] = pack.version + 1;
  json['extractors'] = [
    for (final e in all)
      {
        'id': e.id,
        'bank': e.bank,
        'version': e.version,
        'flow': e.flow.name,
        if (e.kind != null) 'kind': e.kind!.name,
        'format': e.format,
      },
  ];
  file.writeAsStringSync('${const JsonEncoder.withIndent('  ').convert(json)}\n');
}
