import 'package:lemad_engine/lemad_engine.dart';
import 'package:test/test.dart';

final now = DateTime(2026, 12, 26, 20);
String money(int n) => '${n ~/ 100}';

/// One account at each bank; [l] is its transfers: days ago, birr, fee in santim, name.
Map<String, Account> accounts(Map<String, List<(int, int, int, String)>> l, {Kind kind = Kind.transfer}) {
  final out = Ledger.build(
    [
      for (final MapEntry(key: bank, value: txns) in l.entries)
        for (final (i, (days, birr, fee, party)) in txns.indexed)
          Entry(
            id: '$bank$i',
            bank: bank,
            date: DateTime(2026, 12, 26 - days, 9, i),
            parsed: Parsed(
              flow: Flow.outgoing,
              kind: kind,
              amount: birr * 100,
              fee: fee,
              party: party,
              extractor: '$bank/out',
            ),
            edits: const Edits(),
          ),
    ],
    banks: {
      for (final b in l.keys) b: Bank(id: b, name: b, senders: [b]),
    },
    categorizer: Categorizer(defaultCategories, const []),
  );
  return {for (final a in out.accounts) a.bank.id: a};
}

FeeTip? tip(Map<String, Account> l, [String of = 'cbe']) =>
    feeTip(l[of]!, others: l.values, now: now, nameOf: (a) => a.bank.name);

void main() {
  test('says nothing while little is known, and nothing about payments', () {
    expect(
      tip(
        accounts({
          'cbe': [(3, 100, 200, 'Hana'), (2, 900, 200, 'Abel')],
        }),
      ),
      isNull,
    );
    final three = {
      'cbe': [(4, 100, 200, 'Hana'), (3, 500, 200, 'Abel'), (2, 900, 200, 'Sara')],
    };
    expect(tip(accounts(three)), isNotNull);
    expect(tip(accounts(three, kind: Kind.payment)), isNull);
  });

  test('a fee that stays the same speaks for one large transfer', () {
    final t = tip(
      accounts({
        'cbe': [(4, 100, 200, 'Hana'), (3, 500, 200, 'Abel'), (2, 900, 200, 'Sara')],
      }),
    )!;
    expect((t.tip, t.fee, t.sent, t.to), (Tip.flat, 200, 10000, 90000));
    expect(t.text(money), 'Each one cost you 2, whether it was 100 or 900.');
  });

  test('goes by the new price once it changed', () {
    final old = [(40, 100, 500, 'Hana'), (39, 900, 500, 'Abel')];
    expect(
      tip(
        accounts({
          'cbe': [...old, (4, 100, 200, 'Hana'), (3, 500, 200, 'Abel')],
        }),
      ),
      isNull,
    );
    final t = tip(
      accounts({
        'cbe': [...old, (4, 100, 200, 'Hana'), (3, 500, 200, 'Abel'), (2, 800, 200, 'Sara')],
      }),
    )!;
    expect((t.tip, t.fee, t.to), (Tip.flat, 200, 80000));
  });

  test('several to one name on a day could have been one', () {
    final t = tip(
      accounts({
        'cbe': [(9, 5000, 500, 'Sara'), (3, 1000, 500, 'Hana'), (3, 1500, 500, 'Hana'), (3, 500, 500, 'Hana')],
      }),
    )!;
    expect((t.tip, t.count, t.sent, t.fee, t.to, t.less), (Tip.once, 3, 300000, 1500, 500000, 500));
    // The only larger one went another way, as it was cheaper than each of them.
    final other = tip(
      accounts({
        'cbe': [(9, 5000, 100, 'Sara'), (3, 1000, 500, 'Hana'), (3, 1500, 500, 'Hana'), (3, 500, 500, 'Hana')],
      }),
    );
    expect(other?.tip, isNot(Tip.once));
  });

  test('names another account only if it was cheaper for the same name', () {
    final mine = [(9, 1000, 800, 'Hana'), (5, 1000, 800, 'Hana'), (3, 1000, 800, 'Hana')];
    final l = accounts({
      'cbe': mine,
      'boa': [(8, 2000, 100, 'Hana')],
    });
    final t = tip(l)!;
    expect((t.tip, t.from, t.fee, t.less, t.saved), (Tip.other, 'boa', 800, 100, 2100));
    expect(tip(l, 'boa'), isNull);
    expect(
      tip(
        accounts({
          'cbe': mine,
          'boa': [(8, 2000, 100, 'Abel')],
        }),
      ),
      isNull,
    );
    // For less money, a lower fee says nothing.
    expect(
      tip(
        accounts({
          'cbe': mine,
          'boa': [(8, 200, 100, 'Hana')],
        }),
      ),
      isNull,
    );
  });

  test('a fee by the amount is the same in parts', () {
    final t = tip(
      accounts({
        'cbe': [(9, 1000, 500, 'Hana'), (7, 2000, 1000, 'Abel'), (5, 4000, 2000, 'Sara'), (3, 8000, 4000, 'Dawit')],
      }),
    )!;
    expect((t.tip, t.rate.toStringAsFixed(2)), (Tip.share, '0.50'));
  });

  test('old transfers do not count', () {
    expect(
      tip(
        accounts({
          'cbe': [(300, 100, 200, 'Hana'), (299, 500, 200, 'Abel'), (298, 900, 200, 'Sara')],
        }),
      ),
      isNull,
    );
  });
}
