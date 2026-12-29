import 'package:lemad_engine/lemad_engine.dart';
import 'package:test/test.dart';

final day = DateTime(2026, 12, 26, 12);

List<Txn> txns(List<(String id, int amount, String? ref, String body, DateTime date)> l) => Ledger.build(
  [
    for (final (id, amount, ref, body, date) in l)
      Entry(
        id: id,
        bank: 'cbe',
        date: date,
        body: body,
        parsed: Parsed(flow: Flow.incoming, kind: Kind.transfer, amount: amount, party: 'Hana', ref: ref),
      ),
  ],
  banks: {
    'cbe': const Bank(id: 'cbe', name: 'CBE', senders: ['CBE']),
  },
  categorizer: Categorizer(defaultCategories, const []),
).txns;

void main() {
  final all = txns([
    ('a', 500000, 'FT26360ABCDE', 'Credited with ETB 5,000.00 Ref No FT26360ABCDE', day),
    ('b', 70000, null, 'You received ETB 700.00. Transaction number CLQ7X2M9KA', day),
    ('c', 120000, 'FT26100ZZZZZ', 'Credited with ETB 1,200.00', DateTime(2026, 4, 10)),
  ]);
  Receipt read(String s, {List<String> codes = const [], List<Failed> failed = const []}) =>
      readReceipt(s, all, failed, codes: codes, now: day.add(const Duration(hours: 2)));

  test('finds the payment of a receipt by its reference', () {
    final r = read('''
Commercial Bank of Ethiopia
VAT Invoice / Customer Receipt
Payer HANA BEKELE
Account 1****4821
Payment Date & Time 12/26/2026, 10:00:00 AM
Reference No. (VAT Invoice No) FT26360ABCDE
Transferred Amount 5,000.00 ETB
Commission 0.00 ETB
Total amount debited from customers account 5,000.00 ETB''');
    expect(r.refs.first, 'FT26360ABCDE');
    expect(r.amounts, [500000]);
    expect(r.found.single.txn!.id, 'a');
    expect(r.agrees(r.found.single.txn!), isTrue);
  });

  test('letters that a camera mixes up are no hindrance', () {
    for (final s in ['FT2636OABCDE', 'FT26360A8CDE', 'FTZ6360ABCDE']) {
      expect(read('Ref $s').found.single.txn!.id, 'a', reason: s);
    }
    expect(read('Transaction Number: CLQ7X2M9KA').found.single.txn!.id, 'b');
  });

  test('by the code of the bank, with the account behind the reference', () {
    expect(read('', codes: ['https://apps.cbe.com.et:100/?id=FT26360ABCDE12345678']).found.single.txn!.id, 'a');
    expect(read('', codes: ['x1' * 200]).empty, isTrue);
  });

  test('an amount that was changed is seen', () {
    final r = read('FT26360ABCDE\nAmount: ETB 50,000.00');
    expect(r.agrees(r.found.single.txn!), isFalse);
    expect(r.agrees(all.last), isFalse);
    expect(read('FT26360ABCDE').agrees(all.first), isNull);
  });

  test('a reference that no bank wrote about finds nothing, but tells of the same amount lately', () {
    final r = read('Ref FT26361QWERT Amount 5000.00 Birr');
    expect(r.found, isEmpty);
    expect(r.alike.single.txn!.id, 'a');
    // That one was in April.
    expect(read('ETB 1,200.00').alike, isEmpty);
  });

  test('a payment that failed is told as such', () {
    final r = read(
      'FT26355XXYYZ ETB 90.00',
      failed: [Failed('f', 'Your transfer FT26355XXYYZ could not be completed', day)],
    );
    expect(r.found.single.verdict, Verdict.failed);
  });

  test('dates, phone numbers, words and accounts are neither references nor amounts', () {
    final r = read('26Dec2026 14:22 0911223344 +251911223344 26/12/2026 Bole Branch 2 Acc 1000123456789 iPhone15pro');
    expect(r.refs, isEmpty);
    expect(r.amounts, isEmpty);
    expect(r.empty, isTrue);
  });
}
