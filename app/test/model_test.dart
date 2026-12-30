import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lemad/data/model.dart';
import 'package:lemad/data/pin.dart';
import 'package:lemad/data/plan.dart';
import 'package:lemad/data/report.dart';
import 'package:lemad/data/sealed.dart';
import 'package:lemad/data/settings.dart';
import 'package:lemad/data/store.dart';
import 'package:lemad/data/store_memory.dart';
import 'dart:math';
import 'package:lemad/data/groups.dart';
import 'package:lemad/ui/parts.dart' show logos;
import 'package:lemad/platform/updates.dart';
import 'package:lemad_engine/lemad_engine.dart';

final now = DateTime(2026, 12, 26, 20);

Future<AppModel> fresh([MemoryStore? store]) async {
  final m = AppModel(store ?? MemoryStore(), clock: () => now);
  await m.load();
  return m;
}

RawMessage cbe(String body, [DateTime? d]) => RawMessage(sender: 'CBE', body: body, date: d ?? now);
const credit =
    'Dear Sara your Account 1*****4821 has been Credited with ETB 5,000.00 from Hana Bekele, on 26/12/2026 at 10:00:00 with Ref No FT26360ABCDE Your Current Balance is ETB 7,250.00. Thank you for Banking with CBE!';
const debit =
    'Dear Sara, You have transfered ETB 1,000.00 to Abel Tesfaye on 26/12/2026 at 12:00:00 from your account 1*****4821. Your account has been debited with a S.charge of ETB 10.00 and 15% VAT of ETB 1.50, with a total of ETB 1,011.50. Your Current Balance is ETB 6,238.50.';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('takes in messages once, however often they are seen', () async {
    final m = await fresh();
    expect(await m.ingest([cbe(credit), cbe(debit)]), hasLength(2));
    expect(await m.ingest([cbe(credit), cbe(debit, now.add(const Duration(minutes: 3)))]), isEmpty);
    expect(m.total, 623850);
    final t = m.ledger.txns.firstWhere((t) => !t.incoming);
    expect((t.p.amount, t.fees, t.verified), (100000, 1150, true));
  });

  test('what an older version read wrong is put right by the update', () async {
    final store = MemoryStore();
    final a = await fresh(store);
    await a.ingest([
      cbe('You have transferred to 2992913706 ETB 500.00 on 26/12/2026. Your current balance is ETB 827.22.'),
    ]);
    expect(a.ledger.txns.single.p.amount, 50000);

    final MapEntry(key: id, value: doc) = (await store.all(C.messages)).entries.single;
    final wrong = {
      ...doc,
      'parsed': {...doc['parsed']! as Map<String, Object?>, 'amount': 299291370600},
    };
    await store.put(C.messages, {id: jsonDecode(jsonEncode(wrong)) as Map<String, Object?>});
    await store.put(C.extractors, {
      'cbe/old@1': Extractor(
        id: 'old',
        bank: 'cbe',
        format: 'You have transferred to {*} {amount} ETB {*}. Your current balance is ETB {balance}',
        flow: Flow.outgoing,
        origin: Origin.learned,
      ).toJson(),
    });
    expect((await fresh(store)).ledger.txns.single.p.amount, 299291370600);

    await store.delete(C.meta, ['readerVersion']);
    final b = await fresh(store);
    expect(b.ledger.txns.single.p.amount, 50000);
    expect(b.engine.extractors.any((e) => e.id == 'old'), isFalse);
  });

  test('a removed message stays away, until it is brought back', () async {
    final store = MemoryStore();
    final a = await fresh(store);
    await a.ingest([cbe(credit), cbe(debit)]);
    final gone = a.messages.values.firstWhere((m) => m.body == credit);
    await a.removeMessages([gone]);
    expect((a.messages.length, a.removed), (1, 1));
    expect(await a.ingest([cbe(credit), cbe(debit)]), isEmpty);

    // Also after a restart, and in a backup, which says nothing of what was in it.
    final b = await fresh(store);
    expect(await b.ingest([cbe(credit)]), isEmpty);
    final text = await b.backup();
    expect(text, isNot(contains('Hana')));
    final c = await fresh();
    await c.restore(text);
    expect(await c.ingest([cbe(credit)]), isEmpty);
    // The same words weeks later are another message.
    expect(await c.ingest([cbe(credit, now.add(const Duration(days: 20)))]), hasLength(1));

    await b.putBack([gone]);
    expect((b.messages.length, b.removed), (2, 0));
    expect((await fresh(store)).messages, hasLength(2));
    await b.removeMessages([gone]);
    await b.bringBack();
    expect(b.removed, 0);
    expect(await b.ingest([cbe(credit)]), hasLength(1));
  });

  test('accounts stay as the user made them', () async {
    final store = MemoryStore();
    final a = await fresh(store);
    await a.ingest([
      cbe(credit.replaceAll('7,250.00', '7,250.40')),
      cbe(debit.replaceAll('4821', '7001').replaceAll('6,238.50', '6,238.90')),
    ]);
    Account of(AppModel m, String n) => m.ledger.accounts.firstWhere((x) => x.number == n);
    // The balances go on from each other.
    expect(a.openAccounts.single.parts.single.found, isTrue);
    await a.partAccount(a.openAccounts.single.parts.single);
    expect(a.openAccounts, hasLength(2));
    final shop = of(a, '7001');
    await a.putAccount(shop, a.metaOf(shop).copyWith(name: 'Shop', number: '1000999997001', state: 'closed'));
    final b = await fresh(store);
    expect((b.openAccounts.single.number, b.total), ('4821', 725040));
    expect(b.nameOf(b.awayAccounts.single), 'Shop');
    await b.joinAccounts(of(b, '4821'), [of(b, '7001')]);
    expect((b.openAccounts.single.number, b.awayAccounts.length, b.total), ('4821', 0, 623890));
  });

  test('keeps nothing that people write', () async {
    final m = await fresh();
    await m.ingest([
      RawMessage(sender: '+251911000000', body: 'I sent you ETB 500, did it arrive?', date: now),
      RawMessage(sender: 'Mum', body: 'Call me', date: now),
    ]);
    expect(m.messages, isEmpty);
  });

  test('everything is there after a restart', () async {
    final store = MemoryStore();
    final a = await fresh(store);
    await a.ingest([cbe(credit), cbe(debit)]);
    final t = a.ledger.txns.firstWhere((t) => !t.incoming);
    await a.edit(t.id, const Edits(note: 'For the roof'));
    await a.putRule(const NameRule('Abel Tesfaye', 'home'));
    await a.addCash(flow: Flow.outgoing, amount: 5000, name: 'Coffee', category: 'food', date: now);
    final b = await fresh(store);
    expect(b.messages, hasLength(3));
    final u = b.txn(t.id)!;
    expect((u.note, u.category.id), ('For the roof', 'home'));
    expect(b.ledger.txns.where((t) => t.account.bank.id == 'cash'), hasLength(1));
  });

  test('a backup brings everything back, but not the PIN', () async {
    final a = await fresh();
    await a.ingest([cbe(credit), cbe(debit)]);
    await a.save(
      (s) => s
        ..salt = newSalt()
        ..pin = 'secret'
        ..budget = 100000,
    );
    final file = await a.backup();
    expect(file, isNot(contains('secret')));
    final b = await fresh();
    await b.restore(file);
    expect((b.total, b.settings.budget, b.settings.locked), (a.total, 100000, false));
  });

  test('a sealed backup opens with its password only', () async {
    final a = await fresh();
    await a.ingest([cbe(credit), cbe(debit)]);
    final key = await Sealer.make('open sesame', rounds: 50);
    final file = await key.seal(await a.backup());
    expect(Sealer.sealed(file), isTrue);
    expect(Sealer.sealed(utf8.encode(await a.backup())), isFalse);
    expect(latin1.decode(file), isNot(contains('4821')));
    expect(file, isNot(await key.seal(await a.backup())), reason: 'a nonce is never used twice');
    final b = await fresh();
    await b.restore(await Sealer.open(file, 'open sesame'));
    expect(b.total, a.total);

    final wrong = throwsA(isA<FormatException>());
    await expectLater(Sealer.open(file, 'open sesam'), wrong);
    for (final at in [20, file.length ~/ 2, file.length - 1]) {
      final bad = Uint8List.fromList(file)..[at] ^= 1;
      await expectLater(Sealer.open(bad, 'open sesame'), wrong, reason: '$at');
    }
    await expectLater(Sealer.open(Uint8List.sublistView(file, 0, 60), 'open sesame'), wrong);
  });

  test('a split stays when something else is changed', () async {
    final m = await fresh();
    await m.ingest([cbe(debit)]);
    final id = m.ledger.txns.single.id;
    Txn t() => m.txn(id)!;
    await m.edit(id, t().entry.edits.copyWith(split: [const Share('food', 40000)]));
    await m.edit(id, t().entry.edits.copyWith(note: 'Market'));
    await m.categorize(t(), 'transport');
    expect({for (final (c, n) in t().places) c.id: n}, {'transport': 61150, 'food': 40000});
    expect(m.csv(), contains(' + '));
    final b = await fresh();
    await b.restore(await m.backup());
    expect((b.txn(id)!.places.length, b.txn(id)!.note), (2, 'Market'));
  });

  test('a goal counts what was put aside, or follows an account', () async {
    final m = await fresh();
    await m.ingest([cbe(credit)]);
    Goal goal(String id, {DateTime? by, String? account, List<(DateTime, int)> moves = const []}) =>
        Goal(id: id, name: id, target: 1000000, start: now, by: by, account: account, moves: moves);
    await m.putGoal(goal('a', by: DateTime(2027, 3, 26), moves: [(now, 200000), (now, -50000)]));
    await m.putGoal(goal('b', account: m.ledger.accounts.single.id));
    await m.putGoal(goal('c', by: DateTime(2026, 12, 1)));
    final by = {for (final p in m.goals) p.goal.id: p};
    expect((by['a']!.saved, by['a']!.months, by['a']!.monthly), (150000, 3, 283400));
    expect((by['b']!.saved, by['b']!.monthly), (725000, null));
    expect((by['c']!.months, by['c']!.monthly), (0, null));
    final b = await fresh();
    await b.restore(await m.backup());
    expect([for (final p in b.goals) (p.goal.id, p.saved)], [for (final p in m.goals) (p.goal.id, p.saved)]);
  });

  test('a report is made for a month with and without anything in it', () async {
    final m = AppModel(MemoryStore(), clock: () => now);
    await m.load();
    await m.startDemo();
    const inks = Inks(accent: 0xff0f5c45, spent: 0xfff07030, palette: [0xff2a78d6, 0xff1baa7a]);
    for (final month in [m.thisMonth, m.thisMonth.plus(-40)]) {
      for (final every in [false, true]) {
        expect(ascii.decode((await monthReport(m, month, inks, every: every)).sublist(0, 5)), '%PDF-');
      }
    }
  });

  test('a damaged backup changes nothing', () async {
    final m = await fresh();
    await m.ingest([cbe(credit)]);
    for (final bad in [
      'nonsense',
      '{}',
      '{"lemad":2}',
      '{"lemad":1,"messages":{"x":{"sender":1}}}',
      '{"lemad":1,"messages":[]}',
    ]) {
      await expectLater(m.restore(bad), throwsFormatException, reason: bad);
    }
    expect(m.messages, hasLength(1));
  });

  test('a message that changed gets a new extractor, and says so', () async {
    final m = await fresh();
    await m.ingest([cbe(debit)]);
    final before = m.engine.extractors.length;
    await m.ingest([
      cbe(
        debit
            .replaceFirst('1,000.00 to', '2,000.00 to')
            .replaceFirst('with a total', 'and Disaster Response fund of ETB 0.50, with a total')
            .replaceFirst('1,011.50', '2,012.00'),
      ),
    ]);
    expect(m.engine.extractors.length, before + 1);
    expect(m.events.first.kind, 'changed');
    expect(m.ledger.txns.where((t) => t.p.levy == 50), hasLength(1));
    // And it is still there next time.
    await m.relearn();
    expect(m.engine.extractors.length, before + 1);
  });

  test('what the user decides stays decided', () async {
    final m = await fresh();
    await m.ingest([cbe(credit)]);
    await m.decide(m.messages.values.single, null);
    expect(m.ledger.txns, isEmpty);
    await m.relearn();
    expect(m.ledger.txns, isEmpty);
    await m.undecide(m.messages.values.single);
    expect(m.ledger.txns, hasLength(1));
  });

  test('newer extractors are used and older ones are not', () async {
    final m = await fresh();
    expect(await m.usePack({'schema': 1, 'version': 0, 'banks': [], 'extractors': []}), isFalse);
    final pack = {
      'schema': 1,
      'version': m.packVersion + 1,
      'banks': [
        const Bank(id: 'cbe', name: 'CBE', senders: ['CBE']).toJson(),
      ],
      'extractors': [Extractor(id: 'x', bank: 'cbe', format: 'Paid {amount} birr{*}', flow: Flow.outgoing).toJson()],
    };
    expect(await m.usePack(pack), isTrue);
    expect(m.engine.extractors, hasLength(1));
  });

  test('budgets are told once, when they are passed', () async {
    final m = await fresh();
    await m.save((s) => s.budget = 120000);
    final before = m.ledger;
    await m.ingest([cbe(debit)]);
    expect(m.budgetNews(before).single.$1, 'Your budget is almost used up');
    expect(m.budgetNews(m.ledger), isEmpty);
  });

  test('the table is safe to open', () async {
    final m = await fresh();
    await m.addCash(flow: Flow.outgoing, amount: 100, name: '=HYPERLINK("x"),"y"', category: 'food', date: now);
    expect(m.csv(), contains('"\'=HYPERLINK(""x""),""y"""'));
    expect(m.csv().split('\n'), hasLength(2));
  });

  test('money', () async {
    final m = await fresh();
    expect(m.money(-123456789, sign: true, unit: false), '−1,234,567.89');
    expect(m.money(5, unit: false), '0.05');
    expect((m.brief(1290000), m.brief(150000000), m.brief(50000)), ('12.9K', '1.5M', '500'));
    m.settings.hideAmounts = true;
    expect(m.money(500), isNot(contains('5')));
  });

  test('a format can be put right without a new version', () async {
    final m = await fresh();
    await m.ingest([cbe('Dear Sara, ETB 40.00 was swallowed by Abel Tesfaye. Your Current Balance is ETB 60.00.')]);
    expect(m.ledger.txns, isEmpty);
    final pack = (jsonDecode(m.packWith({})) as Map).cast<String, Object?>();
    pack['extractors'] = [
      ...pack['extractors'] as List,
      {
        'id': 'swallow',
        'bank': 'cbe',
        'version': 1,
        'flow': 'outgoing',
        'format': '{*}ETB {amount} was swallowed by {party}. Your Current Balance is ETB {balance}.',
      },
    ];
    expect(pack['version'], m.packVersion);
    expect(await m.usePack(pack), isTrue);
    expect((m.ledger.txns.single.p.amount, m.ledger.txns.single.p.party), (4000, 'Abel Tesfaye'));
    expect(await m.usePack(pack), isFalse);
    await expectLater(m.usePack({'version': 99}), throwsA(anything));
    expect(m.ledger.txns, hasLength(1));
  });

  test('what this phone learned can be given to others', () async {
    final a = await fresh();
    await a.ingest([
      cbe(
        debit
            .replaceFirst('with a total', 'and Disaster Response fund of ETB 0.50, with a total')
            .replaceFirst('1,011.50', '1,012.00'),
      ),
    ]);
    expect(a.own, hasLength(1));
    final text = a.packWith({a.own.single.key});
    expect(text, isNot(contains('Sara')));
    expect(text, isNot(contains('Abel')));
    final b = await fresh();
    expect(await b.usePack((jsonDecode(text) as Map).cast()), isTrue);
    await b.ingest([
      cbe(
        debit
            .replaceFirst('with a total', 'and Disaster Response fund of ETB 0.50, with a total')
            .replaceFirst('1,011.50', '1,012.00'),
      ),
    ]);
    expect((b.own.length, b.ledger.txns.single.p.levy), (0, 50));
  });

  test('starting over keeps what the user did', () async {
    final m = await fresh();
    await m.ingest([cbe(credit), cbe(debit)]);
    final t = m.ledger.txns.first;
    await m.edit(t.id, const Edits(note: 'Mine'));
    final r = await m.startOver();
    expect((r.before, r.after, r.messages, m.txn(t.id)!.note), (2, 2, 2, 'Mine'));
  });

  group('groups', () {
    Shared item(Group g, String title, int amount, {String? by, List<String>? among}) => Shared(
      id: Group.newId(),
      title: title,
      amount: amount,
      date: DateTime(2026, 12, 20),
      by: by ?? g.me,
      among: among ?? [for (final p in g.people) p.id],
      category: 'Food & drink',
      at: now,
    );
    Future<(AppModel, AppModel, String)> two({GroupKind kind = GroupKind.costs}) async {
      final a = await fresh(), b = await fresh();
      final g = await a.newGroup(
        kind: kind,
        name: 'Trip',
        icon: 'travel',
        myName: 'Sara',
        others: ['Hana', ' ', 'Abel'],
      );
      final x = Group.read(g.codes().single);
      await b.joinGroup(x, as: x.people.firstWhere((p) => p.name == 'Hana').id);
      await a.tellGroup(a.groups[g.id]!);
      return (a, b, g.id);
    }

    Future<int> pass(AppModel from, AppModel to, String id, {bool all = false}) async {
      final n = await to.takeGroup(
        Group.read('Here:\n\n${from.groups[id]!.codes(all: all).join('\n\n')}\n\nSent from my phone'),
      );
      await from.tellGroup(from.groups[id]!);
      return n;
    }

    test('only chosen payments are told, and nothing else of the message', () async {
      final (a, b, id) = await two();
      await a.ingest([cbe(credit), cbe(debit)]);
      final out = a.ledger.txns.firstWhere((t) => !t.incoming);
      expect(a.shareable(a.groups[id]!).map((t) => t.id), [out.id]);
      expect(await pass(a, b, id), 0);
      await a.shareTxns(a.groups[id]!, [out]);
      // Not twice.
      await a.shareTxns(a.groups[id]!, [out]);
      expect(a.groups[id]!.open, hasLength(1));
      expect(a.shareable(a.groups[id]!), isEmpty);
      final wire = jsonEncode(a.groups[id]!.toJson()['all']);
      for (final secret in ['4821', '6238', '623850', out.id, 'CBE']) {
        expect(wire, isNot(contains(secret)));
      }
      expect(await pass(a, b, id), 1);
      final got = b.groups[id]!.open.single;
      expect((got.title, got.amount, got.date), ('Abel Tesfaye', 101150, DateTime(2026, 12, 26)));
      expect(b.groups[id]!.members[got.by]!.name, 'Sara');
      // 1,011.50 for three, of whom Sara paid all.
      expect(b.groups[id]!.balances.values.reduce((x, y) => x + y), 0);
      expect(b.groups[id]!.balances[got.by], 101150 - a.groups[id]!.open.single.parts[got.by]!);
      // Taking it in once more changes nothing.
      expect(await pass(a, b, id), 0);
      expect(b.groups[id]!.open, hasLength(1));
    });

    test('are kept, and come back with a backup', () async {
      final store = MemoryStore(), m = await fresh(store);
      var g = await m.newGroup(kind: GroupKind.budget, name: 'ቤት', icon: 'home', myName: 'ሳራ', budget: 500000);
      await m.putGroup(g.put([item(g, 'ዳቦ', 3050)], now));
      g = m.groups.values.single;
      final again = (await fresh(store)).groups.values.single;
      expect(jsonEncode(again.toJson()), jsonEncode(g.toJson()));
      expect((again.name, again.open.single.title, again.budget, again.me), ('ቤት', 'ዳቦ', 500000, g.me));
      final other = await fresh();
      await other.restore(await m.backup());
      expect(jsonEncode(other.groups.values.single.toJson()), jsonEncode(g.toJson()));
    });

    test('who owes whom', () async {
      final (a, _, id) = await two();
      var g = a.groups[id]!;
      final [me, x, y] = [for (final p in g.people) p.id];
      g = g.put([
        item(g, 'Hotel', 100000),
        item(g, 'Taxi', 30000, by: x, among: [me, x]),
      ], now);
      expect(g.balances.values.reduce((p, q) => p + q), 0);
      final pay = g.settle;
      expect(pay, hasLength(2));
      for (final (from, to, n) in pay) {
        g = g.put([
          Shared(id: Group.newId(), title: '', amount: n, date: now, by: from, among: [to], back: true, at: now),
        ], now);
      }
      expect(g.balances.values.toSet(), {0});
      expect(g.settle, isEmpty);
      expect(g.uses(y), isTrue);
    });

    test('the last change wins on both phones, also when their clocks disagree', () async {
      final (a, b, id) = await two();
      var g = a.groups[id]!;
      // The clock of Sara is a year ahead.
      final x = item(g, 'Dinner', 90000);
      await a.putGroup(g = g.put([x], now.add(const Duration(days: 1))));
      await pass(a, b, id);
      final h = b.groups[id]!;
      await b.putGroup(h.put([h.items[x.id]!.copyWith(amount: 95000)], now));
      await pass(b, a, id);
      expect(a.groups[id]!.items[x.id]!.amount, 95000);
      await a.putGroup(a.groups[id]!.put([a.groups[id]!.items[x.id]!.copyWith(gone: true)], now));
      await pass(a, b, id);
      expect(b.groups[id]!.open, isEmpty);
      // An old code does not bring it back.
      await b.takeGroup(Group.read(g.codes().single));
      expect(b.groups[id]!.open, isEmpty);
    });

    test('a large one sends only what is new, and notices what got lost', () async {
      final (a, b, id) = await two();
      final r = Random(1);
      String word() => String.fromCharCodes([for (var i = 0; i < 9; i++) 97 + r.nextInt(26)]);
      Future<void> add(int n) async {
        final g = a.groups[id]!;
        await a.putGroup(g.put([for (var i = 0; i < n; i++) item(g, word(), 100 + r.nextInt(900000))], now));
      }

      await add(300);
      final many = a.groups[id]!.codes();
      expect(many.length, greaterThan(3));
      for (final c in many) {
        expect(c.length, lessThan(2600));
      }
      // In any order, one by one.
      for (final c in [...many]..shuffle(r)) {
        await b.takeGroup(Group.read(c));
      }
      expect(b.groups[id]!.open, hasLength(300));
      expect(b.groups[id]!.missing, isEmpty);
      await a.tellGroup(a.groups[id]!);

      // Hana joined and sends hers, so that Sara knows of her, and everything goes out once more for her.
      await pass(b, a, id, all: true);
      expect(a.groups[id]!.whole, isTrue);
      await a.tellGroup(a.groups[id]!);

      await add(2);
      final lost = a.groups[id]!.codes();
      expect(lost, hasLength(1));
      expect(lost.single.length, lessThan(700));
      await a.tellGroup(a.groups[id]!);
      await add(1);
      await pass(a, b, id);
      expect(b.groups[id]!.open, hasLength(301));
      expect(b.groups[id]!.missing.single.name, 'Sara');
      await b.takeGroup(Group.read(lost.single));
      expect(b.groups[id]!.open, hasLength(303));
      expect(b.groups[id]!.missing, isEmpty);
    });

    test('phones that all changed things end up the same, whatever way the codes went', () async {
      for (var seed = 0; seed < 25; seed++) {
        final r = Random(seed);
        final (a, b, id) = await two();
        final c = await fresh();
        await c.joinGroup(Group.read(b.groups[id]!.codes(all: true).join(' ')), name: 'Lily');
        final all = [a, b, c];
        for (var step = 0; step < 40; step++) {
          final m = all[r.nextInt(3)], g = m.groups[id]!, at = now.add(Duration(minutes: r.nextInt(600) - 300));
          final open = g.open;
          switch (r.nextInt(5)) {
            case 0 || 1:
              await m.putGroup(g.put([item(g, 'x$step', r.nextInt(9999) + 1)], at));
            case 2 when open.isNotEmpty:
              await m.putGroup(g.put([open[r.nextInt(open.length)].copyWith(amount: step + 1)], at));
            case 3 when open.isNotEmpty:
              await m.putGroup(g.put([open[r.nextInt(open.length)].copyWith(gone: true)], at));
            default:
              await pass(m, all[r.nextInt(3)], id);
          }
        }
        for (var i = 0; i < 2; i++) {
          for (final x in all) {
            for (final y in all) {
              if (x != y) await pass(x, y, id, all: true);
            }
          }
        }
        String of(AppModel m) => jsonEncode(m.groups[id]!.toJson()['all']);
        expect(of(b), of(a), reason: '$seed');
        expect(of(c), of(a), reason: '$seed');
        for (final m in all) {
          expect(m.groups[id]!.missing, isEmpty, reason: '$seed');
          expect(m.groups[id]!.balances.values.fold(0, (x, y) => x + y), 0);
        }
      }
    });

    test('later payments of the same name are offered', () async {
      final (a, _, id) = await two();
      await a.ingest([cbe(debit)]);
      expect(a.alike(a.groups[id]!), isEmpty);
      await a.shareTxns(a.groups[id]!, a.ledger.txns);
      expect(a.alike(a.groups[id]!), isEmpty);
      await a.putGroup(a.groups[id]!.copyWith(looked: DateTime(2026, 12, 1)));
      await a.ingest([
        cbe(
          'Dear Sara, You have transfered ETB 300.00 to Abel Tesfaye on 26/12/2026 at 15:00:00 from your account 1*****4821. Your Current Balance is ETB 5,938.50.',
        ),
      ]);
      expect(a.alike(a.groups[id]!).single.p.amount, 30000);
    });

    test('codes that are broken, old or made up do no harm', () async {
      final (a, _, id) = await two();
      final code = a.groups[id]!.codes().single;
      for (final bad in ['', 'hello', 'lemad1:abc', code.substring(0, code.length - 9), '${Group.site}#2.AAAA']) {
        expect(() => Group.read(bad), throwsFormatException);
      }
      expect(Group.within('look: $code!'), isTrue);
    });

    test('the shared budget of before becomes the same group on both phones', () async {
      Future<AppModel> old(String me, String other) async {
        final store = MemoryStore();
        await store.put(C.meta, {
          'settings': {'shareName': me, 'shareId': 'id-$me', 'shareBudget': 1200000},
          'people': {
            'all': [
              {
                'v': 1,
                'id': 'id-$other',
                'name': other,
                'sent': now.millisecondsSinceEpoch,
                'days': {
                  '2500': {'Food': 5},
                },
              },
            ],
          },
        });
        return fresh(store);
      }

      final a = await old('Sara', 'Hana'), b = await old('Hana', 'Sara');
      final id = a.groups.keys.single;
      expect(b.groups.keys.single, id);
      expect((a.groups[id]!.budget, a.groups[id]!.people.map((p) => p.name).join(' ')), (1200000, 'Sara Hana'));
      await a.putGroup(a.groups[id]!.put([item(a.groups[id]!, 'Bread', 5000)], now));
      expect(await pass(a, b, id), 1);
    });
  });

  test('every logo is there, and belongs to a bank', () {
    final files = {
      for (final f in Directory('assets/banks').listSync()) f.uri.pathSegments.last.replaceFirst('.png', ''),
    };
    expect(files, logos);
    final banks = {
      for (final b in (jsonDecode(File('assets/pack.json').readAsStringSync()) as Map)['banks'] as List)
        (b as Map)['id'],
    };
    expect(logos.difference(banks.cast()), {'kacha'});
  });

  test('settings survive being written', () {
    final s = Settings()
      ..font = 'soft'
      ..textSize = 1.12
      ..bar = 'colour';
    final r = Settings((jsonDecode(jsonEncode(s.toJson())) as Map).cast());
    expect(r.toJson(), s.toJson());
  });

  test('what was spent in a day', () async {
    final m = await fresh();
    await m.ingest([cbe(credit), cbe(debit)]);
    final (title, line, more) = m.daySummary(now);
    expect(title, 'Spent today: ETB\u00a01,011.50');
    expect(line, '2 transactions · ETB\u00a05,000.00 came in · ETB\u00a011.50 in fees');
    expect(more.split('\n'), contains('Sent to people: ETB\u00a01,011.50'));
    expect(m.daySummary(now.add(const Duration(days: 1))).$1, 'Nothing spent today');
    expect(m.daySummary(now.add(const Duration(days: 1))).$3, contains('Yesterday: ETB\u00a01,011.50'));
  });

  group('notifications', () {
    late List<MethodCall> calls;
    late Map<String, Object?> answers;
    setUp(() {
      calls = [];
      answers = {'canReadSms': true};
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('lemad/native'),
        (c) async {
          calls.add(c);
          return answers[c.method];
        },
      );
    });
    tearDown(() => debugDefaultTargetPlatformOverride = null);
    List<Map<Object?, Object?>> shown() => [
      for (final c in calls)
        if (c.method == 'notify' && (c.arguments as Map)['channel'] != 'extractors') (c.arguments as Map).cast(),
    ];
    Map<String, Object?> raw(String body, DateTime d) => {
      'sender': 'CBE',
      'body': body,
      'date': d.millisecondsSinceEpoch,
    };
    Future<AppModel> ready() async {
      final m = await fresh();
      await m.save((s) => s.onboarded = true);
      return m;
    }

    test('a new version goes on where it was', () async {
      final dir = Directory.systemTemp.createTempSync();
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/lemad.apk')..writeAsStringSync('app');
      final r = Release(
        '9.0.0',
        '- New: yes',
        Uri.parse('https://example.com/a.apk'),
        3,
        '${sha256.convert(utf8.encode('app'))}',
        '',
      );
      Map<String, Object?> at(String state, int got) => {
        'state': state,
        'about': r.toJson(),
        'path': file.path,
        'got': got,
        'total': 3,
      };
      int count(String method) => calls.where((c) => c.method == method).length;

      // Lemad was closed while Android went on.
      answers['fetched'] = at('running', 1);
      final u = Updates();
      addTearDown(u.dispose);
      await u.look();
      expect((u.state, u.release!.version, (u.progress * 3).round()), (UpdateState.downloading, '9.0.0', 1));
      await u.install();
      expect(count('fetch'), 0);
      answers['fetched'] = at('done', 3);
      await u.look();
      expect(u.state, UpdateState.ready);
      // It was not asked for in this run, so nothing pops up.
      expect(count('install'), 0);
      answers['canInstall'] = false;
      await u.install();
      expect((count('askInstall'), count('install')), (1, 0));
      answers['canInstall'] = true;
      await u.look();
      await pumpEventQueue();
      expect((count('install'), count('fetch')), (1, 0));

      // One that was changed on the way is not installed.
      file.writeAsStringSync('bad');
      final v = Updates();
      addTearDown(v.dispose);
      await v.look();
      expect((v.state, count('unfetch')), (UpdateState.failed, 1));
      await pumpEventQueue();
      expect(count('install'), 1);
    });

    test('a message that arrives is told, with what can be done', () async {
      final m = await ready();
      answers['drain'] = [raw(debit, now)];
      await m.work('messages');
      final n = shown().single;
      expect(n['title'], contains('Abel Tesfaye'));
      expect(n['more'], contains('Spent today: ETB\u00a01,011.50'));
      final actions = (n['actions']! as List).cast<Map<Object?, Object?>>();
      expect([for (final a in actions) a['title']], ['Eating out', 'Transport', 'Add a note']);

      // One of them is pressed, and then a note is written.
      answers['drain'] = null;
      answers['drainActs'] = [
        {'act': actions[0]['act'], 'text': ''},
        {'act': actions[2]['act'], 'text': 'Lunch'},
      ];
      calls.clear();
      await m.work('messages');
      final t = m.ledger.txns.single;
      expect((t.category.id, t.note), ('food', 'Lunch'));
      expect(shown(), hasLength(2));
      expect(shown().last, allOf(containsPair('quiet', true), containsPair('id', n['id'])));
      expect(shown().last['more'], contains('Note: Lunch'));
    });

    test('what Android held back is told when it is found, and once', () async {
      final m = await ready();
      await m.catchUp(everything: true);
      answers['readInbox'] = [raw(debit, now.subtract(const Duration(hours: 1)))];
      await m.work('look');
      expect(shown(), hasLength(1));
      await m.work('look');
      expect(shown(), hasLength(1));
      expect(m.settings.missed, 0);
    });

    test('what only the open app finds is counted, and not told', () async {
      final m = await ready();
      answers['readInbox'] = [raw(credit, now.subtract(const Duration(days: 3)))];
      await m.catchUp();
      expect(m.settings.missed, 0, reason: 'the first look');
      answers['readInbox'] = [raw(debit, now.subtract(const Duration(hours: 1)))];
      await m.catchUp();
      expect((m.settings.missed, shown().length), (1, 0));
    });

    test('a payment that stands out is told even when the others are not', () async {
      final m = await ready();
      await m.save((s) => s.notifyTransactions = false);
      answers['drain'] = [raw(debit, now)];
      await m.work('messages');
      expect(shown(), isEmpty);
      final again = debit.replaceFirst('12:00:00', '12:04:00').replaceFirst('6,238.50', '5,227.00');
      answers['drain'] = [raw(again, now.add(const Duration(minutes: 4)))];
      await m.work('messages');
      expect(shown().single['body'], contains('Did you pay twice?'));
      expect(m.odd, hasLength(1));
      final (t, _) = m.odd.single;
      await m.edit(t.id, t.entry.edits.copyWith(fine: true));
      expect(m.odd, isEmpty);
    });

    test('a bill is told once, two days before', () async {
      final m = await ready();
      Bill bill(String id, int day) =>
          Bill(id: id, name: id, amount: 90000, first: DateTime(2026, 12, day), category: 'home');
      await m.putBill(bill('Rent', 28));
      await m.putBill(bill('Water', 30));
      answers['dayDue'] = true;
      await m.save((s) => s.notifyDaily = false);
      await m.work('day');
      expect(shown().single, containsPair('title', 'Rent is due in 2 days'));
      await m.work('day');
      expect(shown(), hasLength(1));
      await m.payBill(m.dues.firstWhere((d) => d.name == 'Rent'));
      expect(m.dues.firstWhere((d) => d.name == 'Rent').next, DateTime(2027, 1, 28));
    });

    test('the widget shows no amounts when there is a PIN, unless it may', () async {
      final m = await ready();
      await m.ingest([cbe(debit)]);
      await m.save((s) => s.budget = 100000);
      expect((m.widget['amount'], m.widget['share'], m.widget['over']), ('ETB\u00a01,012', 100, true));
      await m.save(
        (s) => s
          ..salt = newSalt()
          ..pin = 'x',
      );
      expect('${m.widget}', isNot(matches(RegExp(r'\d,\d'))));
      await m.save((s) => s.widgetAmounts = true);
      expect(m.widget['amount'], 'ETB\u00a01,012');
      calls.clear();
      await m.showWidget();
      await m.showWidget();
      expect(calls.where((c) => c.method == 'widget'), hasLength(1));
    });

    test('backups go to the folder when it is time, and a problem is told once', () async {
      var at = now;
      final m = AppModel(MemoryStore(), clock: () => at);
      await m.load();
      await m.save((s) => s.onboarded = true);
      await m.ingest([cbe(credit)]);
      int kept() => calls.where((c) => c.method == 'keep').length;
      final key = await Sealer.make('open sesame', rounds: 50);
      const to = Vault(folder: 'content://x', name: 'Backups');

      answers['keep'] = false;
      expect(await m.openVault(to, key), isFalse);
      expect(m.vault, isNull);

      answers['keep'] = true;
      expect(await m.openVault(to, key), isTrue);
      final file = (calls.last.arguments as Map)['bytes'] as Uint8List;
      final text = await Sealer.open(file, 'open sesame');
      expect(text, isNot(contains('content://x')), reason: 'the folder and its key stay on this phone');
      calls.clear();
      await m.backUp();
      expect(kept(), 0);
      at = at.add(const Duration(days: 1));
      await m.backUp();
      expect((kept(), m.vault!.last), (1, at));

      answers['keep'] = false;
      at = at.add(const Duration(days: 1));
      await m.backUp();
      await m.backUp();
      expect((m.vault!.problem, shown().length), (true, 1));

      // Bringing one back does not stop the backups.
      await m.restore(text);
      expect((m.vault!.name, m.total), ('Backups', 725000));
      await m.closeVault();
      expect(m.vault, isNull);
    });

    test('old messages are not told', () async {
      final m = await ready();
      answers['drain'] = [raw(debit, now.subtract(const Duration(days: 2)))];
      await m.work('messages');
      expect((m.ledger.txns.length, shown().length), (1, 0));
    });

    test('the day is told when it is due, and only then', () async {
      final m = await ready();
      await m.work('day');
      expect(shown(), isEmpty);
      answers['dayDue'] = true;
      await m.work('day');
      expect(shown().single, containsPair('channel', 'daily'));
      expect(calls.map((c) => c.method), contains('dayTold'));
      await m.save((s) => s.notifyDaily = false);
      await m.work('day');
      expect(shown(), hasLength(1));
    });
  });

  test('PINs', () {
    final s = newSalt();
    expect(hashPin('1234', s), hashPin('1234', s));
    expect(hashPin('1234', s), isNot(hashPin('1235', s)));
    expect(hashPin('1234', s), isNot(hashPin('1234', newSalt())));
    // A known answer of PBKDF2-HMAC-SHA256.
    expect(
      base64Decode(
        hashPin('password', base64Encode(utf8.encode('salt')), rounds: 1),
      ).map((b) => b.toRadixString(16).padLeft(2, '0')).join(),
      '120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b',
    );
    expect(
      (waitAfter(4), waitAfter(5), waitAfter(6), waitAfter(100)),
      (Duration.zero, const Duration(seconds: 30), const Duration(minutes: 1), const Duration(hours: 1)),
    );
  });

  test('versions', () {
    expect(compareVersions('v1.10.0', '1.9.9'), greaterThan(0));
    expect(compareVersions('1.0.0', '1.0.0+4'), 0);
    final r = Updates.readRelease({
      'tag_name': 'v1.2.0',
      'body': 'New',
      'assets': [
        {'name': 'lemad.ipa', 'browser_download_url': 'https://x/i', 'size': 1},
        {'name': 'lemad.apk', 'browser_download_url': 'https://x/a', 'size': 9, 'digest': 'sha256:ab'},
      ],
    });
    expect((r.version, '${r.apk}', r.size, r.sha256), ('1.2.0', 'https://x/a', 9, 'ab'));
  });

  test('a phone gets the small file that fits it, or the one for all', () {
    Map<String, Object?> file(String name) => {'name': name, 'browser_download_url': 'https://x/$name', 'size': 1};
    final all = [
      file('lemad-arm64-v8a-1.7.0.apk'),
      file('lemad-1.7.0.ipa'),
      file('lemad-1.7.0.apk'),
      file('lemad-x86_64-1.7.0.apk'),
    ];
    String? of(String? processor, List<Object?> files) =>
        Updates.readRelease({'tag_name': 'v1.7.0', 'assets': files}, processor: processor).apk?.pathSegments.last;
    expect(of('arm64-v8a', all), 'lemad-arm64-v8a-1.7.0.apk');
    expect(of('x86_64', all), 'lemad-x86_64-1.7.0.apk');
    expect(of('armeabi-v7a', all), 'lemad-1.7.0.apk');
    expect(of(null, all), 'lemad-1.7.0.apk');
    expect(of('x86_64', [all.first]), isNull);
    // Older versions take the first by name or by time, which is the one for all.
    expect('lemad-1.7.0.apk'.compareTo('lemad-arm64-v8a-1.7.0.apk'), lessThan(0));
  });
}
