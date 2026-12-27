import 'package:lemad_engine/lemad_engine.dart';
import 'package:test/test.dart';

final _start = DateTime(2026, 9, 1, 9);
Entry entry(
  String id,
  DateTime d, {
  Flow flow = Flow.outgoing,
  Kind kind = Kind.transfer,
  int amount = 100000,
  int? balance,
  String? party = 'Abel',
  String? ref,
  String body = '',
}) => Entry(
  id: id,
  bank: 'cbe',
  date: d,
  body: body,
  parsed: Parsed(flow: flow, kind: kind, amount: amount, balance: balance, party: party, ref: ref),
);

List<Txn> ledger(List<Entry> l) => Ledger.build(
  l,
  banks: {
    'cbe': const Bank(id: 'cbe', name: 'CBE', senders: ['CBE']),
  },
  categorizer: Categorizer(defaultCategories, const []),
).txns;

void main() {
  group('a payment', () {
    final txns = ledger([
      entry('a', _start, balance: 500000, ref: 'FT26001AAAA'),
      entry(
        'b',
        _start.add(const Duration(days: 1)),
        balance: 400000,
        ref: 'FT26002BBBB',
        body: 'You sent ETB 1,000.00 to Abel, ref FT26002BBBB',
      ),
      entry('c', _start.add(const Duration(days: 2)), amount: 77700, balance: 322300, ref: 'FT26003CCCC'),
      entry(
        'd',
        _start.add(const Duration(days: 3)),
        amount: 77700,
        balance: 400000,
        flow: Flow.incoming,
        kind: Kind.reversal,
        party: null,
      ),
      entry('e', _start.add(const Duration(days: 4)), amount: 5000, balance: 300000, party: 'Hana'),
    ]);
    final failed = [Failed('x', 'Your transfer of ETB 250.00 with ref FT26009XXXX has failed', _start)];
    List<Verdict> of(String q) => [for (final c in checkPayment(q, txns, failed)) c.verdict];

    test('is found by its reference, however it is written', () {
      expect(of('FT26002BBBB'), [Verdict.confirmed]);
      expect(of('Paid! see https://bank/?id=ft26002bbbb thanks'), [Verdict.confirmed]);
      expect(of('FT26001AAAA'), [Verdict.written]);
    });
    test('that came back says so', () => expect(of('FT26003CCCC'), [Verdict.returned]));
    test('that failed says so', () {
      expect(of('FT26009XXXX'), [Verdict.failed]);
      expect(of('250'), [Verdict.failed]);
    });
    test('that does not agree with the balance is unclear', () => expect(of('Hana'), [Verdict.unclear]));
    test('that nobody wrote about is not found, whatever its amount', () {
      expect(of('Receipt FT26111ZZZZ ETB 1,000.00'), isEmpty);
      expect(of('9,999'), isEmpty);
      expect(of(''), isEmpty);
    });
    test(
      'is found by amount and name, the newest first',
      () => expect([for (final c in checkPayment('1,000 abel', txns, failed)) c.txn!.id], ['b', 'a']),
    );
  });

  group('what comes every month', () {
    final now = DateTime(2026, 12, 26);
    test('is found, with its next day', () {
      final l = ledger([
        for (var i = 9; i <= 12; i++)
          entry('r$i', DateTime(2026, i, i == 10 ? 6 : 5), party: 'Landlord', amount: 900000),
      ]);
      final r = regulars(l, now).single;
      expect((r.name, r.months, r.amount, r.next), ('Landlord', 4, 900000, DateTime(2027, 1, 5)));
    });
    test('stays in short months', () {
      final l = ledger([
        for (final d in [DateTime(2026, 10, 31), DateTime(2026, 11, 30), DateTime(2026, 12, 31), DateTime(2027, 1, 31)])
          entry('$d', d, party: 'Rent'),
      ]);
      expect(regulars(l, DateTime(2027, 2, 3)).single.next, DateTime(2027, 2, 28));
    });
    test('is not what comes each week, only twice, or no more', () {
      expect(
        regulars(
          ledger([for (var i = 0; i < 12; i++) entry('w$i', now.subtract(Duration(days: 7 * i)), party: 'Cafe')]),
          now,
        ),
        isEmpty,
      );
      expect(regulars(ledger([entry('1', DateTime(2026, 11, 5)), entry('2', DateTime(2026, 12, 5))]), now), isEmpty);
      expect(regulars(ledger([for (var i = 5; i <= 8; i++) entry('o$i', DateTime(2026, i, 5))]), now), isEmpty);
    });
  });
}
