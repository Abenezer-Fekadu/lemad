import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:lemad_engine/lemad_engine.dart';
import 'package:test/test.dart';

import 'formats.dart';

final pack = Pack.fromJson(jsonDecode(File('../../app/assets/pack.json').readAsStringSync()) as Map<String, Object?>);
final now = DateTime(2026, 12, 26, 20);
Engine fresh({bool extractors = true}) =>
    Engine(banks: pack.banks, extractors: extractors ? pack.extractors : const [], clock: () => now);
RawMessage msg(String sender, String body, [DateTime? at]) => RawMessage(sender: sender, body: body, date: at ?? now);

void expectParsed(Parsed p, (String, String, num, num, num?, String?, String?, String?) want, String why) {
  final (flow, kind, amount, charges, balance, account, party, ref) = want;
  int c(num n) => (n * 100).round();
  expect(
    (
      p.flow == Flow.incoming ? 'in' : 'out',
      p.kind.name,
      p.amount,
      p.charges,
      p.balance,
      accountKey(p.account),
      p.party?.replaceFirst('the ', ''),
      p.ref,
    ),
    (flow, kind, c(amount), c(charges), balance == null ? null : c(balance), account, party, ref),
    reason: why,
  );
}

Ledger ledgerOf(
  Engine e,
  List<RawMessage> all, {
  List<NameRule> rules = const [],
  List<Category> categories = defaultCategories,
  AccountRules accounts = const AccountRules(),
}) => Ledger.build(
  [
    for (final (i, m) in all.indexed)
      if (e.process(m) case Outcome(status: Status.transaction, :final bank?, :final parsed?))
        Entry(id: '$i', bank: bank.id, date: m.date, parsed: parsed, body: m.body),
  ],
  banks: {for (final b in e.banks) b.id: b},
  categorizer: Categorizer(categories, rules),
  rules: accounts,
);

void main() {
  group('formats', () {
    for (final (i, (sender, body, want)) in formats.indexed) {
      test('$i $sender ${want.$2} is read by the pack', () {
        final o = fresh().process(msg(sender, body));
        expect(o.status, Status.transaction);
        expect(o.learned, isNull, reason: 'the pack has no extractor for it: run tool/pack.dart\n$body');
        expectParsed(o.parsed!, want, body);
      });
      test('$i $sender ${want.$2} is read without any extractor', () {
        final o = fresh(extractors: false).process(msg(sender, body));
        expect(o.status, Status.transaction);
        expectParsed(o.parsed!, want, body);
      });
      test('$i $sender ${want.$2} gets an extractor that works', () {
        final e = fresh(extractors: false);
        final first = e.process(msg(sender, body));
        expect(first.learned, isNotNull, reason: body);
        final again = e.process(msg(sender, body));
        expect(again.learned, isNull);
        expectParsed(again.parsed!, want, first.learned!.format);
      });
    }
    for (final (sender, body) in others) {
      test(
        'no transaction: ${body.substring(0, 40)}',
        () => expect(fresh().process(msg(sender, body)).status, isNot(Status.transaction)),
      );
    }
    test('every extractor of the pack is sound', () {
      for (final e in pack.extractors) {
        expect(e.problem, isNull, reason: e.format);
        expect(pack.banks.any((b) => b.id == e.bank), isTrue);
      }
      expect(pack.extractors.map((e) => e.key).toSet().length, pack.extractors.length);
    });
  });

  group('learning', () {
    const old =
        'Dear Hana, your account 1*****1111 was debited with ETB 100.00 for transfer to Musa Ali. Your balance is ETB 900.00. Ref NB123456';
    const neu =
        'Dear Hana, your account 1*****1111 was debited with ETB 100.00 for transfer to Musa Ali. Service charge of ETB 2.00 and VAT(15%) of ETB 0.30. Your balance is ETB 797.70. Ref NB123457';
    test('a changed format becomes a new version, and the old one keeps working', () {
      final e = fresh(extractors: false);
      final a = e.process(msg('Nib Bank', old));
      final b = e.process(msg('Nib Bank', neu));
      expect(b.replaced?.id, a.learned!.id);
      expect(b.learned!.version, a.learned!.version + 1);
      expect(b.learned!.note, contains('service fee'));
      expect(b.parsed!.charges, 230);
      expect(e.process(msg('Nib Bank', old)).parsed!.extractorVersion, 1);
      expect(e.process(msg('Nib Bank', neu)).parsed!.extractorVersion, 2);
    });
    test('an extractor that misses what a message says is not trusted with it', () {
      final e = Engine(
        banks: pack.banks,
        extractors: [
          Extractor(
            id: 'x',
            bank: 'nib',
            flow: Flow.outgoing,
            format:
                '{*}your account {account} was debited with ETB {amount} for transfer to {party}. {*}balance is ETB {balance}. Ref {ref}',
          ),
        ],
      );
      final o = e.process(msg('Nib Bank', neu));
      expect(o.parsed!.charges, 230);
      expect(o.replaced!.id, 'x');
      expect(o.learned!.version, 2);
    });
    test('formats that differ in a word are widened into one', () {
      final e = fresh(extractors: false);
      String m(String branch, int n) =>
          'Dear Customer, Birr $n.00 was deposited to your account 1000***4455 at our lovely $branch counter window today. Balance is Birr ${n + 500}.00. Ref NN10000$n';
      e.process(msg('Nib Bank', m('Piassa', 10)));
      e.process(msg('Nib Bank', m('Mexico', 20)));
      final o = e.process(msg('Nib Bank', m('Sarbet', 30)));
      expect(o.learned, isNull);
      expect(o.parsed!.amount, 3000);
      expect(e.extractors.where((x) => x.bank == 'nib').length, 1);
    });
    test('a new bank is found by its messages, but people and phone companies are not', () {
      final e = fresh();
      final o = e.process(msg('Rammis Bank', old));
      expect((o.status, o.newBank?.id), (Status.transaction, 'rammisbank'));
      expect(e.process(msg('+251911223344', old)).status, Status.unknown);
      expect(e.process(msg('994', old)).status, Status.unknown);
      expect(
        e.process(msg('Some Shop', 'Sale! Shoes from ETB 900. You have received a voucher.')).status,
        Status.unknown,
      );
    });
    test('a format of the user goes before all others', () {
      final e = fresh();
      e.put(
        Extractor(
          id: 'mine',
          bank: 'cbe',
          flow: Flow.outgoing,
          origin: Origin.user,
          format: 'Loan installment of ETB {amount} was collected. Balance ETB {balance}',
        ),
      );
      final p = e.process(msg('CBE', 'Loan installment of ETB 50.00 was collected. Balance ETB 10.00')).parsed!;
      expect((p.amount, p.balance, p.extractor), (5000, 1000, 'cbe/mine'));
    });
    test('extractors survive being saved', () {
      final e = pack.extractors.first.copyWith(note: 'x', created: now, enabled: false);
      expect(
        jsonEncode(Extractor.fromJson((jsonDecode(jsonEncode(e)) as Map).cast()).toJson()),
        jsonEncode(e.toJson()),
      );
    });
  });

  group('ledger', () {
    test('half a year adds up to the santim', () {
      final all = sampleMessages(now);
      final e = fresh();
      final l = ledgerOf(e, all);
      expect(l.txns.length, greaterThan(200));
      expect(l.verified, l.checked);
      expect(l.accounts.map((a) => a.id).toSet(), {'cbe:4821', 'boa:27', 'telebirr:main'});
      final pairs = l.txns.where((t) => t.pair != null).length;
      expect(pairs, greaterThan(30));
      final report = MonthReport(Month(CalendarKind.gregorian, 2026, 11), l.txns);
      expect(
        report.totals.earned,
        l.txns.where((t) => t.incoming && !t.own && t.date.month == 11).fold(0, (a, t) => a + t.p.amount),
      );
      expect(report.categories(Side.expense).fold(0, (a, s) => a + s.amount), report.totals.spent);
      expect(report.byDay.fold(0, (a, d) => a + d.spent), report.totals.spent);
      expect(report.service + report.vat + report.levy, report.totals.fees);
      expect(describe(report, MonthReport(report.month.plus(-1), l.txns), today: now, money: (n) => '$n'), isNotEmpty);
    });
    const a = 'Dear Hana your Account 1*****1111 has been debited with ETB 100.00. Your Current Balance is ETB 900.00.';
    test('a transaction told twice counts once', () {
      final l = ledgerOf(fresh(), [
        msg('CBE', a),
        msg('CBE', a.replaceAll('1*****1111', '1********1111'), now.add(const Duration(seconds: 5))),
      ]);
      expect((l.txns.length, l.duplicates, l.accounts.length), (1, 1, 1));
    });
    test('money that moved without a message is noticed', () {
      final l = ledgerOf(fresh(), [
        msg('CBE', a),
        msg('CBE', a.replaceAll('900.00', '750.00'), now.add(const Duration(days: 1))),
      ]);
      expect(l.txns.first.verified, isFalse);
      expect(l.txns.first.gap, -5000);
    });
    // Balances that go on from one message to the next, each about the account that [of] says.
    List<RawMessage> run(List<(String, int)> of, [Map<String, int> start = const {}, String Function(String)? same]) {
      final balance = <String, int>{...start};
      return [
        for (final (i, (n, by)) in of.indexed)
          msg(
            'CBE',
            'Dear Hana your Account ${n.isEmpty ? '' : '1*****$n '}has been ${by < 0 ? 'debited' : 'credited'} with ETB ${by.abs()}.00. Your Current Balance is ETB ${balance.update(same?.call(n) ?? n, (b) => b + by, ifAbsent: () => 3000 + by)}.35.',
            now.add(Duration(hours: i)),
          ),
      ];
    }

    test('numbers whose balances go on from each other are one account', () {
      final all = run(
        [
          ('1111', -100),
          ('2222', -50),
          ('3333', 700),
          ('1111', -30),
          ('3333', -20),
          ('2222', 90),
          ('9999', 55),
          ('1111', -5),
          ('9999', -10),
          ('3333', -40),
        ],
        {'9999': 8000},
        (n) => n == '9999' ? n : 'one',
      );
      final l = ledgerOf(fresh(), all);
      expect({for (final a in l.accounts) a.txns.length: a.parts.length}, {8: 2, 2: 0});
      expect(l.accounts.expand((a) => a.txns).every((t) => t.verified != false), isTrue);
      // Unless the user wants them apart.
      final apart = ledgerOf(fresh(), all, accounts: const AccountRules(apart: {'cbe:1111', 'cbe:2222', 'cbe:3333'}));
      expect(apart.accounts, hasLength(4));
    });
    test('accounts with balances of their own stay apart', () {
      final l = ledgerOf(
        fresh(),
        run(
          [for (var i = 0; i < 30; i++) (i % 3 == 0 ? '1111' : '2222', i.isEven ? 100 : -70)],
          {'1111': 500, '2222': 500},
        ),
      );
      expect(l.accounts, hasLength(2));
      expect(l.txns.where((t) => t.verified == false), isEmpty);
    });
    test('accounts are joined, and those of others left out, as the user says', () {
      final all = run([('1111', -100), ('2222', -50), ('3333', -7)]);
      final l = ledgerOf(
        fresh(),
        all,
        accounts: const AccountRules(into: {'cbe:1111': 'cbe:2222'}, foreign: {'cbe:3333'}),
      );
      expect({for (final a in l.accounts) a.id: a.txns.length}, {'cbe:2222': 2, 'cbe:3333': 1});
      expect(l.accounts.firstWhere((a) => a.id == 'cbe:2222').parts.single.found, isFalse);
      expect(l.txns.fold(0, (s, t) => s + t.spent), 15000);
    });
    test('a message without a number goes to the account that its balance fits', () {
      final all = run(
        [('1111', -100), ('1111', -1), ('2222', -50), ('', -7)],
        {'2222': 900},
        (n) => n.isEmpty ? '2222' : n,
      );
      final l = ledgerOf(fresh(), all);
      expect({for (final a in l.accounts) a.number: a.txns.length}, {'1111': 2, '2222': 2});
    });
    test('names keep the category they were given', () {
      final all = [
        msg(
          '127',
          'Dear Hana You have transferred ETB 70.00 to Musa Ali (2519****6605) on 24/11/2026 08:53:37. Your transaction number is DKO8AB3C03.',
        ),
      ];
      expect(ledgerOf(fresh(), all).txns.single.category.id, 'people');
      expect(ledgerOf(fresh(), all, rules: [const NameRule('musa ali', 'home')]).txns.single.category.id, 'home');
      const mine = Category(
        id: 'c1',
        name: 'Gym',
        side: Side.expense,
        icon: 'health',
        color: 1,
        custom: true,
        words: ['musa'],
      );
      expect(ledgerOf(fresh(), all, categories: [...defaultCategories, mine]).txns.single.category.id, 'c1');
    });
  });

  test('calendars', () {
    expect(toEthiopian(DateTime(2026, 9, 11)), (2019, 1, 1));
    expect(toEthiopian(DateTime(2023, 9, 12)), (2016, 1, 1));
    expect(toEthiopian(DateTime(2026, 1, 7)), (2018, 4, 29));
    for (var d = DateTime(2019); d.isBefore(DateTime(2032)); d = DateTime(d.year, d.month, d.day + 1)) {
      final (y, m, day) = toEthiopian(d);
      expect(fromEthiopian(y, m, day), d);
      expect(Month.of(d, CalendarKind.ethiopian).has(d), isTrue);
    }
    for (final k in CalendarKind.values) {
      final m = Month.of(now, k);
      expect(m.plus(1).start, m.end);
      expect(m.plus(-13).plus(13), m);
    }
  });

  group('importing', () {
    List<RawMessage> of(String t) => readMessages(t, banks: pack.banks, now: now);
    test('pasted messages', () {
      final l = of('${formats[0].$2}\n\n${formats[15].$2.replaceAll('\n', ' ')}');
      expect(l.map((m) => m.sender), ['CBE', '127']);
      expect(l.last.date, DateTime(2026, 12, 17, 9, 39, 29));
    });
    test('what the shortcut collects', () {
      final l = of(
        'From: CBE\nDate: 2026-12-01T10:00:00+03:00\n${formats[0].$2}\n---\nFrom: +251 911 000 000\n${formats[14].$2}\n---\n',
      );
      expect(l.map((m) => m.sender), ['CBE', '127']);
      expect(l.first.date.toUtc(), DateTime.utc(2026, 12, 1, 7));
      expect(l.last.body, contains('service fee'));
    });
    test('a file of SMS Backup & Restore', () {
      final l = of(
        '<?xml version="1.0"?>\n<smses count="2"><sms protocol="0" address="CBE" date="1790000000000" type="1" body="A &amp; B &lt;x&gt;&#10;ETB 5 > 4" read="1" />'
        '<sms address="CBE" date="1790000000000" type="2" body="sent by me" /></smses>',
      );
      expect(l.single.body, 'A & B <x>\nETB 5 > 4');
    });
  });

  test('odd input neither breaks nor stalls it', () {
    final e = fresh();
    final r = Random(1);
    final bits = [
      'ETB ',
      '1,000.00',
      ' to ',
      'from ',
      '(',
      ')',
      'account ',
      '1****234 ',
      'your ',
      'debited ',
      'credited ',
      '. ',
      '- ',
      'balance ',
      'Dear ',
      'ሰላም ',
      '\u0000',
      '🎉',
      '9' * 30,
      '*' * 20,
      'https://x.y/?id=',
    ];
    final sw = Stopwatch()..start();
    for (var i = 0; i < 1500; i++) {
      e.process(msg('CBE', List.generate(1 + r.nextInt(60), (_) => bits[r.nextInt(bits.length)]).join()));
    }
    for (final s in ['to ' * 600, 'from a (' * 300, 'ETB 1 for ' * 200, 'a' * 5000, 'debited to ETB 5 ' * 200]) {
      final one = Stopwatch()..start();
      e.process(msg('CBE', s));
      expect(one.elapsedMilliseconds, lessThan(1500), reason: s.substring(0, 20));
    }
    expect(sw.elapsed, lessThan(const Duration(seconds: 30)));
  });

  test('a number of an account or a phone is never the amount', () {
    Parsed of(String s) => (read(s) as Reading).parsed;
    for (final n in ['2992913706', '0929913706', '500123']) {
      final p = of('You have transferred to $n ETB 500.00 on 04/12/2026. Your current balance is ETB 827.22.');
      expect((p.amount, p.balance), (50000, 82722), reason: n);
      final after = of('You have sent 500.00 ETB to $n on 04/12/2026. Your current balance is 827.22 ETB.');
      expect((after.amount, after.balance), (50000, 82722), reason: n);
    }
    expect(of('You have paid 100.00 ETB 04/12/2026 to Hana. Balance 50.00 ETB').amount, 10000);
    expect(
      read('Your account 1*****4821 was debited with ETB 2992913706. Your balance is ETB 827.22'),
      isA<NotTransaction>(),
    );
    final e = of(
      '[-EBIRR-COOPay-]\n With Ref No:2990001116 ETB3,150,Charges: ETB1.5 with VAT: ETB0.23 sent to HANA BEKELE(911223344) '
      'at 05/12/26 12:34:32, Your balance is ETB202.86. https://receipt.ebirr.com/coopay/hAb0xdCP3JsMQtjsWjjSQ',
    );
    expect((e.amount, e.fees, e.balance, e.party, e.ref), (315000, 173, 20286, 'Hana Bekele', '2990001116'));
    expect(parseMoney('12,345,678.90'), 1234567890);
    expect(parseMoney('2,992,913,706.00'), isNull);
  });

  test('an extractor that finds such a number does not fit', () {
    final e = Extractor(
      id: 'x',
      bank: 'cbe',
      format: 'You have transferred to {amount} ETB {*}. Your current balance is ETB {balance}',
      flow: Flow.outgoing,
    );
    expect(e.parse('You have transferred to 2992913706 ETB 500.00. Your current balance is ETB 827.22'), isNull);
  });
}
