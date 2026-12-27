import 'package:lemad_engine/lemad_engine.dart';
import 'package:test/test.dart';

import 'formats.dart';

void main() {
  test('dates as an iPhone writes them', () {
    final at = DateTime(2026, 12, 26, 10, 5);
    for (final d in [
      'Dec 26, 2026 at 10:05 AM',
      '26 Dec 2026 at 10:05',
      '26/12/2026 10:05',
      '12/26/2026 10:05',
      '2026-12-26T10:05:00',
    ]) {
      final m = readMessages(
        'From: CBE\nDate: $d\nYour account was credited with ETB 5.00\n---\n',
        banks: const [
          Bank(id: 'cbe', name: 'CBE', senders: ['CBE']),
        ],
        now: DateTime(2027),
      );
      expect(m.map((x) => (x.sender, x.date)), [('CBE', at)], reason: d);
    }
  });

  test('every known format is written by hand once and never twice', () {
    expect(formats.map((f) => f.$2).toSet(), hasLength(formats.length));
  });

  test('an extractor is found again by what a transaction says about it', () {
    final e = Extractor(id: 'x', bank: 'cbe', format: 'Paid {amount}', flow: Flow.outgoing, version: 3);
    expect(e.path, 'cbe/x');
  });
}
