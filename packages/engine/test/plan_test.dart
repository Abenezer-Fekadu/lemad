import 'dart:convert';
import 'dart:io';

import 'package:lemad_engine/lemad_engine.dart';
import 'package:test/test.dart';

Entry entry(
  String id,
  DateTime d, {
  Flow flow = Flow.outgoing,
  Kind kind = Kind.payment,
  int amount = 100000,
  int fee = 0,
  String? party = 'Shop',
  String? extractor,
  Edits edits = const Edits(),
}) => Entry(
  id: id,
  bank: 'cbe',
  date: d,
  parsed: Parsed(flow: flow, kind: kind, amount: amount, fee: fee, party: party, extractor: extractor),
  edits: edits,
);

List<Txn> ledger(List<Entry> l) => Ledger.build(
  l,
  banks: {
    'cbe': const Bank(id: 'cbe', name: 'CBE', senders: ['CBE']),
  },
  categorizer: Categorizer(defaultCategories, const []),
).txns;

Category cat(String id) => defaultCategories.firstWhere((c) => c.id == id);
String money(int n) => '${n ~/ 100}';

void main() {
  group('a split payment', () {
    List<Txn> one(List<Share> split, {int amount = 100000}) => ledger([
      entry(
        'a',
        DateTime(2026, 12, 3, 12),
        amount: amount,
        fee: 500,
        edits: Edits(category: 'groceries', split: split),
      ),
    ]);
    Map<String, int> sums(List<Txn> l) => {
      for (final s in MonthReport(Month(CalendarKind.gregorian, 2026, 12), l).categories(Side.expense))
        s.of.id: s.amount,
    };
    test('counts in each category, and adds up with the fee', () {
      final l = one([const Share('health', 30000), const Share('home', 20000)]);
      expect(sums(l), {'groceries': 50500, 'health': 30000, 'home': 20000});
      expect((l.single.within('health'), l.single.within('food')), (30000, 0));
    });
    test('never takes more than there is', () {
      expect(sums(one([const Share('health', 30000), const Share('home', 90000)], amount: 40000)), {
        'health': 30000,
        'home': 10500,
      });
    });
    test('leaves out categories that are gone', () {
      expect(sums(one([const Share('gone', 30000)])), {'groceries': 100500});
    });
    test('is kept, and lost by no other change', () {
      const e = Edits(split: [Share('health', 5)], fine: true);
      final back = Edits.fromJson(e.copyWith(note: 'x').toJson());
      expect((back.split.single.category, back.split.single.amount, back.note, back.fine), ('health', 5, 'x', true));
      expect(e.isEmpty, isFalse);
    });
  });

  group('bills', () {
    final now = DateTime(2026, 12, 26);
    final rent = [for (var i = 9; i <= 12; i++) entry('r$i', DateTime(2026, i, 5), party: 'Landlord', amount: 900000)];
    List<Due> of(List<Entry> l, {List<Bill> own = const [], Set<String> hidden = const {}, DateTime? at}) =>
        bills(ledger(l), own: own, hidden: hidden, now: at ?? now, category: cat);

    test('are found, and can be hidden', () {
      final b = of(rent).single;
      expect((b.name, b.next, b.amount), ('Landlord', DateTime(2027, 1, 5), 900000));
      expect(of(rent, hidden: {b.key}), isEmpty);
    });
    test('of the user take the place of those that are found', () {
      final own = Bill(id: 'x', name: 'landlord', amount: 950000, first: DateTime(2026, 12, 5));
      final b = of(rent, own: [own]).single;
      expect((b.own?.id, b.next, b.step), ('x', DateTime(2027, 1, 5), 1));
    });
    test('are paid by a payment a little early, late, or by the word of the user', () {
      Bill bill({int done = 0}) =>
          Bill(id: 'x', name: 'Netflix', amount: 100, first: DateTime(2026, 11, 20), done: done);
      DateTime next(List<DateTime> paid, {int done = 0}) => of(
        [for (final d in paid) entry('$d', d, party: 'Netflix')],
        own: [bill(done: done)],
      ).single.next;
      expect(next([]), DateTime(2026, 11, 20));
      expect(next([DateTime(2026, 10, 25)]), DateTime(2026, 11, 20));
      expect(next([DateTime(2026, 11, 12)]), DateTime(2026, 12, 20));
      expect(next([DateTime(2026, 11, 28)]), DateTime(2026, 12, 20));
      // November was paid in some other way.
      expect(next([DateTime(2026, 12, 19)]), DateTime(2027, 1, 20));
      expect(next([], done: 1), DateTime(2026, 12, 20));
    });
    test('come back when they should', () {
      final d = DateTime(2026, 1, 31);
      expect(Every.month.after(d, 1), DateTime(2026, 2, 28));
      expect(Every.month.after(d, 2), DateTime(2026, 3, 31));
      expect(Every.week.after(d, 2), DateTime(2026, 2, 14));
      expect(Every.quarter.after(d, 1), DateTime(2026, 4, 30));
      expect(Every.year.after(DateTime(2024, 2, 29), 1), DateTime(2025, 2, 28));
      expect(Every.year.monthly(1200), 100);
      final b = Bill(id: 'x', name: 'A', amount: 5, first: d, every: Every.week, done: 2, paid: d);
      expect(Bill.fromJson('x', b.toJson()).toJson(), b.toJson());
    });
  });

  group('a payment stands out', () {
    final day = DateTime(2026, 6, 1, 12);
    DateTime at(int n) => day.add(Duration(days: n * 3));
    Unusual? last(List<Entry> l) {
      final t = ledger(l);
      return unusual(t.first, t);
    }

    List<Entry> usual({int n = 6, int amount = 30000, int fee = 0}) => [
      for (var i = 0; i < n; i++) entry('u$i', at(i), amount: amount + i * 100, fee: fee, extractor: 'cbe/x'),
    ];
    test('if it was paid twice', () {
      final l = [...usual(), entry('a', at(20)), entry('b', at(20).add(const Duration(minutes: 2)))];
      expect(last(l)?.why, Why.twice);
      expect(last([...l.take(l.length - 1), entry('b', at(20).add(const Duration(hours: 2)))])?.why, isNot(Why.twice));
      // The user says that it is right, or does so all the time.
      final again = Duration(minutes: 2);
      expect(
        last([...usual(), entry('a', at(20)), entry('b', at(20).add(again), edits: const Edits(fine: true))]),
        isNull,
      );
      expect(
        last([
          for (final i in [1, 2])
            for (final d in [at(i), at(i).add(again)]) entry('$d', d, amount: 1500),
        ]),
        isNull,
      );
    });
    test('if it is far more than before', () {
      final u = last([...usual(), entry('b', at(20), amount: 200000)]);
      expect((u?.why, u?.usual), (Why.large, 30500));
      expect(u!.text(ledger([entry('b', day)]).single, money), contains('305'));
      expect(last([...usual(), entry('b', at(20), amount: 60000)]), isNull);
      expect(last([...usual(n: 3), entry('b', at(20), amount: 200000)]), isNull);
    });
    test('if the fee is new or higher', () {
      Entry e(int fee, {int amount = 20000}) => entry('b', at(20), amount: amount, fee: fee, extractor: 'cbe/x');
      expect(last([...usual(), e(500)])?.why, Why.fee);
      expect(last([...usual(fee: 1000), e(1500)])?.usual, 1000);
      expect(last([...usual(fee: 1000), e(1050)]), isNull);
      // More money may cost more.
      expect(last([...usual(fee: 1000), e(1500, amount: 50000)]), isNull);
    });
    for (final seed in [7, 8, 9])
      test('and hardly ever if nothing is wrong, $seed', () {
        final now = DateTime(2026, 12, 26, 20);
        final pack = Pack.fromJson((jsonDecode(File('../../app/assets/pack.json').readAsStringSync()) as Map).cast());
        final engine = Engine(banks: pack.banks, extractors: pack.extractors);
        final l = Ledger.build(
          [
            for (final (i, m) in sampleMessages(now, seed: seed).indexed)
              if (engine.process(m) case final o when o.parsed != null && o.status == Status.transaction)
                Entry(id: '$i', bank: o.bank!.id, date: m.date, parsed: o.parsed!, body: m.body),
          ],
          banks: {for (final b in engine.banks) b.id: b},
          categorizer: Categorizer(defaultCategories, const []),
        ).txns;
        final odd = [
          for (final t in l)
            if (unusual(t, l) case final u?) '${t.date} ${t.title} ${t.p.amount} ${u.why}',
        ];
        print('${l.length} transactions: $odd');
        expect(odd.length, lessThan(3));
      });
  });
}
