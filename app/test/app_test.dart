import 'package:flutter/foundation.dart' show debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Flow;
import 'package:lemad/data/language.dart';
import 'package:lemad/data/model.dart';
import 'package:lemad/data/pin.dart';
import 'package:lemad/data/settings.dart';
import 'package:lemad/data/store_memory.dart';
import 'package:lemad/platform/updates.dart';
import 'package:lemad/ui/app.dart';
import 'package:lemad/ui/lock.dart';
import 'package:lemad/ui/onboarding.dart';
import 'package:lemad/ui/manage/about.dart';
import 'package:lemad/ui/manage/updates.dart';
import 'package:lemad/ui/manage/appearance.dart';
import 'package:lemad/ui/manage/bills.dart';
import 'package:lemad/ui/manage/budgets.dart';
import 'package:lemad/ui/manage/goals.dart';
import 'package:lemad/ui/manage/vault.dart';
import 'package:lemad/ui/report.dart';
import 'package:lemad/ui/split.dart';
import 'package:lemad/ui/manage/categories.dart';
import 'package:lemad/ui/manage/data.dart';
import 'package:lemad/ui/manage/extractors.dart';
import 'package:lemad/ui/manage/messages.dart';
import 'package:lemad/ui/manage/phone.dart';
import 'package:lemad/ui/manage/publish.dart';
import 'package:lemad/ui/manage/restart.dart';
import 'package:lemad/ui/manage/tips.dart';
import 'package:lemad/data/groups.dart';
import 'package:lemad/ui/manage/groups.dart';
import 'package:lemad/ui/calendar.dart';
import 'package:lemad/ui/parts.dart';
import 'package:lemad/ui/check.dart';
import 'package:lemad/ui/fees.dart';
import 'package:lemad/ui/theme.dart';
import 'package:lemad/ui/txns.dart';
import 'package:lemad/ui/accounts.dart';
import 'package:lemad_engine/lemad_engine.dart';

final now = DateTime(2026, 12, 26, 20);

Future<AppModel> demo() async {
  final m = AppModel(MemoryStore(), clock: () => now);
  await m.load();
  await m.startDemo();
  m.settings.motion = false;
  return m;
}

/// Looks for things that do not fit, in the smallest phone with large text, and on a desk.
Future<void> show(WidgetTester t, AppModel m, {Size size = const Size(390, 844), double text = 1}) async {
  t.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  await t.pumpWidget(LemadApp(model: m, updates: Updates()));
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final (family, file) in [
      ('Hanken', 'HankenGrotesk'),
      ('Bricolage', 'BricolageGrotesque'),
      ('Nunito', 'Nunito'),
      ('Fraunces', 'Fraunces'),
      ('SpaceGrotesk', 'SpaceGrotesk'),
      ('Sora', 'Sora'),
      ('Ethiopic', 'NotoSansEthiopic'),
    ]) {
      await (FontLoader(family)..addFont(rootBundle.load('assets/fonts/$file.ttf'))).load();
    }
  });

  for (final (name, size, text, lang) in [
    ('a small phone with large text', const Size(320, 640), 1.4, 'en'),
    ('a phone', const Size(390, 844), 1.0, 'en'),
    ('a desk', const Size(1280, 800), 1.0, 'en'), //
    for (final l in languages.keys.skip(1))
      ('a small phone with large text in ${languages[l]}', const Size(320, 640), 1.4, l),
  ]) {
    testWidgets('every page fits $name', (t) async {
      final m = await t.runAsync(demo) as AppModel;
      m.settings.language = lang;
      await t.runAsync(() => useLanguage(lang));
      addTearDown(() => useLanguage('en'));
      untranslated.clear();
      await show(t, m, size: size, text: text);
      Future<void> scroll() async {
        for (var i = 0; i < 5; i++) {
          await t.dragFrom(Offset(size.width * .6, size.height * .6), Offset(0, -size.height * .5));
          await t.pumpAndSettle();
        }
      }

      for (final tab in ['Home', 'Activity', 'Insights', 'Manage']) {
        await t.tap(find.bySemanticsLabel(tr(tab)).last);
        await t.pumpAndSettle();
        await scroll();
        expect(t.takeException(), isNull, reason: tab);
      }
      final nav = t.state<NavigatorState>(find.byType(Navigator).first);
      final txn = m.ledger.txns.firstWhere((x) => !x.incoming && x.fees > 0);
      final home =
          await t.runAsync(() async {
                final g = await m.newGroup(
                  kind: GroupKind.budget,
                  name: 'Home of all of us in Addis Ababa',
                  icon: 'home',
                  myName: 'Abebe Bikila Demissie',
                  others: ['Hana'],
                  budget: 1000000,
                );
                await m.shareTxns(g, m.shareable(g).take(8));
                return m.groups[g.id]!;
              })
              as Group;
      final trip = m.groups['demo']!;
      final other = Group(
        id: 'other',
        kind: GroupKind.costs,
        name: 'Football on Saturdays',
        icon: 'sport',
        at: now,
        members: {'a': Member('a', 'Hana', now, here: true), 'b': Member('b', 'Abel', now)},
      ).codes().single;
      for (final page in <Widget>[
        const AccountsPage(),
        AccountPage(m.ledger.accounts.first.id),
        const CategoriesPage(),
        CategoryPage(category: m.categories.first),
        const RulesPage(),
        const BudgetsPage(), //
        const BillsPage(),
        const GoalsPage(),
        const VaultPage(),
        const ExtractorsPage(),
        ExtractorPage(m.engine.extractors.last.key),
        FormatPage(extractor: m.engine.extractors.last),
        TeachPage(message: m.messages[txn.id]!),
        const HistoryPage(), //
        const BanksPage(),
        const BankPage('cbe'),
        const MessagesPage(),
        MessagePage(txn.id),
        const ReviewPage(),
        const AppearancePage(),
        const HomeLayoutPage(),
        const SecurityPage(), //
        const NotificationsPage(), const UpdatesPage(), const AboutPage(), const DataPage(), const PhonePage(), //
        const FeesPage(),
        const CalendarPage(),
        const CheckPage(),
        const RestartPage(),
        const PublishPage(),
        const TipsPage(),
        const GroupsPage(),
        const GroupPage('demo'),
        GroupPage(home.id),
        PaymentsPage(home.id),
        const PaymentsPage('demo', alike: true),
        const GroupSettingsPage('demo'),
        GroupSettingsPage(home.id),
      ]) {
        nav.push(MaterialPageRoute<void>(builder: (_) => page));
        await t.pumpAndSettle();
        await scroll();
        expect(t.takeException(), isNull, reason: '$page');
        nav.pop();
        await t.pumpAndSettle();
      }
      final (cost, goal) = (m.ledger.txns.firstWhere((x) => !x.incoming && x.counts), m.goals.first);
      for (final (name, open) in <(String, void Function(BuildContext))>[
        ('bill', (c) => openDue(c, m.dues.first.key)),
        ('new bill', editBill),
        ('goal', (c) => openGoal(c, goal.goal.id)),
        ('new goal', editGoal),
        ('put aside', (c) => putAside(c, goal)),
        ('report', (c) => openReport(c, m.thisMonth)),
        ('backup', backUpNow),
        ('split', (c) => splitTxn(c, cost)),
        ('share', (c) => shareOne(c, cost)),
        ('shared', (c) => editShared(c, trip, trip.open.first)),
        ('new shared', (c) => editShared(c, trip, null)),
        ('code', askCode),
        ('join', (c) => takeCode(c, other)),
      ]) {
        open(t.element(find.byType(Scaffold).first));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: name);
        await scroll();
        expect(t.takeException(), isNull, reason: name);
        nav.popUntil((r) => r.isFirst);
        await t.pumpAndSettle();
      }
      // Names stay as they are.
      expect(untranslated.difference({'Lemad', for (final b in m.engine.banks) b.name}), isEmpty);
    });
  }

  testWidgets('another language is there at once', (t) async {
    final m = await t.runAsync(demo) as AppModel;
    await show(t, m);
    addTearDown(() => useLanguage('en'));
    expect(find.bySemanticsLabel('Activity'), findsWidgets);
    for (final (lang, word) in [('am', 'እንቅስቃሴ'), ('om', 'Sochii'), ('ti', 'ምንቅስቓስ'), ('en', 'Activity')]) {
      await t.runAsync(() async {
        await m.save((s) => s.language = lang);
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await t.pumpAndSettle();
      expect(find.bySemanticsLabel(word), findsWidgets, reason: lang);
    }
  });

  testWidgets('all charts in both calendars and all looks', (t) async {
    final m = await t.runAsync(demo) as AppModel;
    await show(t, m);
    await t.tap(find.bySemanticsLabel('Insights').last);
    for (final cal in CalendarKind.values) {
      for (final look in Look.values) {
        for (final (chart, split) in [
          ('bars', 'donut'),
          ('lines', 'tiles'),
          ('area', 'list'),
          ('map', 'river'),
          ('bars', 'bubbles'),
        ]) {
          await m.save(
            (s) => s
              ..calendar = cal
              ..look = look
              ..chart = chart
              ..split = split,
          );
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
        }
      }
    }
  });

  testWidgets('every theme, typeface, size and bar', (t) async {
    final m = await t.runAsync(demo) as AppModel;
    await show(t, m, size: const Size(340, 740));
    final all = [
      for (final a in accents.keys) (a, 'lemad', 1.0, 'glass'),
      for (final f in typefaces.keys) ('nile', f, 1.25, 'solid'),
      ('rose', 'soft', .9, 'colour'),
    ];
    for (final (accent, font, size, bar) in all) {
      await m.save(
        (s) => s
          ..accent = accent
          ..font = font
          ..textSize = size
          ..bar = bar,
      );
      await t.pumpAndSettle();
      for (final tab in ['Activity', 'Insights', 'Manage', 'Home']) {
        await t.tap(find.bySemanticsLabel(tab).last);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: '$accent $font $size $tab');
      }
    }
  });

  testWidgets('with motion, the bar can be hurried', (t) async {
    final m = await t.runAsync(demo) as AppModel;
    m.settings.motion = true;
    await show(t, m);
    for (final tab in ['Manage', 'Home', 'Insights', 'Activity', 'Manage']) {
      await t.tap(find.bySemanticsLabel(tab).last);
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 16));
        expect(t.takeException(), isNull);
      }
    }
    await t.pumpAndSettle();
    expect(find.text('Good to know'), findsOneWidget);
    // Each form of the charts, looked at while it moves.
    await m.save((s) => s.budget = 2500000);
    await t.tap(find.bySemanticsLabel('Insights').last);
    await t.pumpAndSettle();
    for (final (chart, split) in [
      ('lines', 'river'),
      ('area', 'bubbles'),
      ('map', 'tiles'),
      ('bars', 'list'),
      ('lines', 'donut'),
    ]) {
      await m.save(
        (s) => s
          ..chart = chart
          ..split = split,
      );
      for (var y = 0; y < 5; y++) {
        await t.dragFrom(const Offset(190, 420), Offset(0, y == 4 ? 2000 : -300));
        for (var i = 0; i < 5; i++) {
          await t.pump(const Duration(milliseconds: 90));
          expect(t.takeException(), isNull, reason: '$chart $split');
        }
      }
    }
    await t.pumpAndSettle();
  });

  testWidgets('what arrived while Lemad was set up is there when that is done', (t) async {
    final m =
        await t.runAsync(() async {
              final m = AppModel(MemoryStore(), clock: () => now);
              await m.load();
              m.settings
                ..motion = false
                ..autoUpdate = false
                ..autoExtractors = false;
              return m;
            })
            as AppModel;
    const channel = MethodChannel('lemad/native');
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (c) async => c.method == 'drain'
          ? [
              {
                'sender': 'CBE',
                'date': now.millisecondsSinceEpoch,
                'body':
                    'Dear Sara your Account 1*****4821 has been Credited with ETB 5,000.00 from Hana Bekele, on 26/12/2026 at 10:00:00 with Ref No FT26360ABCDE Your Current Balance is ETB 7,250.00. Thank you for Banking with CBE!',
              },
            ]
          : null,
    );
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    await show(t, m);
    expect(m.ledger.txns, isEmpty);
    await m.save((s) => s.onboarded = true);
    for (var i = 0; i < 20 && m.ledger.txns.isEmpty; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await t.pump(const Duration(milliseconds: 20));
    }
    await t.pumpAndSettle();
    expect(m.ledger.txns.single.p.amount, 500000);
  });

  testWidgets('it says what it does with messages before Android asks', (t) async {
    const channel = MethodChannel('lemad/native');
    final calls = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (c) async {
      calls.add(c.method);
      return const {'canReadSms', 'askSms'}.contains(c.method) ? false : null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    final m =
        await t.runAsync(() async {
              final m = AppModel(MemoryStore(), clock: () => now);
              await m.load();
              m.settings.motion = false;
              return m;
            })
            as AppModel;
    await show(t, m, size: const Size(320, 640), text: 1.4);
    await t.tap(find.text('Start'));
    await t.pumpAndSettle();
    expect(find.byType(InboxUse), findsOneWidget);
    expect(find.textContaining('also when Lemad is closed'), findsOneWidget);
    expect(find.text('Privacy policy'), findsOneWidget);
    expect(calls, isNot(contains('askSms')));
    await t.tap(find.text('Allow reading messages'));
    await t.pumpAndSettle();
    expect(calls, contains('askSms'));
    expect(find.textContaining('restricted settings'), play ? findsNothing : findsOneWidget);
  });

  testWidgets('the build for Google Play leaves new versions to it', (t) async {
    final m = await t.runAsync(demo) as AppModel;
    await show(t, m);
    t
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(MaterialPageRoute<void>(builder: (_) => const UpdatesPage()));
    await t.pumpAndSettle();
    expect(find.text('Look for a new version'), play ? findsNothing : findsOneWidget);
    expect(find.text('Look for new versions'), play ? findsNothing : findsOneWidget);
  });

  testWidgets('what is no transaction can be removed', (t) async {
    final m = await t.runAsync(demo) as AppModel;
    await t.runAsync(
      () => m.ingest([
        for (var i = 0; i < 3; i++)
          RawMessage(
            sender: 'CBE',
            body: 'Dear customer, your transfer of ETB ${i + 5}00.00 failed because of insufficient balance.',
            date: now.subtract(Duration(hours: i + 1)),
          ),
      ]),
    );
    final n = m.messages.length;
    final some = m.messages.values.where((x) => x.body.contains('failed because of insufficient')).toList();
    expect(some, hasLength(3));
    expect(some.where((x) => x.status == Status.transaction), isEmpty);
    await show(t, m);
    t
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(MaterialPageRoute<void>(builder: (_) => MessagePage(some.first.id)));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Remove this message'));
    await t.pumpAndSettle();
    await t.tap(find.text('Remove this message'));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await t.pumpAndSettle();
    expect(m.messages, hasLength(n - 1));
    expect(find.text('1 message removed'), findsOneWidget);
    await t.tap(find.text('Undo'));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await t.pumpAndSettle();
    expect(m.messages, hasLength(n));
  });

  testWidgets('a budget is set with a suggestion', (t) async {
    final m = await t.runAsync(demo) as AppModel;
    for (final (size, text) in const [(Size(320, 640), 1.6), (Size(412, 900), 1.0)]) {
      await show(t, m, size: size, text: text);
      final c = m.categories.firstWhere((c) => c.id == 'transport');
      editBudget(t.element(find.byType(Scaffold).first), c);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.ensureVisible(find.textContaining('Usual:'));
      await t.pumpAndSettle();
      await t.tap(find.textContaining('Usual:'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Save'));
      await t.pumpAndSettle();
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      expect(m.categories.firstWhere((c) => c.id == 'transport').budget, suggestBudget(m, c));
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a payment is split and put together again', (t) async {
    final m = await t.runAsync(demo) as AppModel;
    await show(t, m, size: const Size(412, 900));
    final x = m.ledger.txns.firstWhere((x) => !x.incoming && x.counts && x.category.id != 'health' && x.spent > 20000);
    Txn now() => m.txn(x.id)!;
    splitTxn(t.element(find.byType(Scaffold).first), x);
    await t.pumpAndSettle();
    final health = m.category('health').label;
    await t.ensureVisible(find.text(health).last);
    await t.pumpAndSettle();
    await t.tap(find.text(health).last);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, '99999999');
    await t.pumpAndSettle();
    expect(find.textContaining('more than was paid'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, '100');
    await t.pumpAndSettle();
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect({for (final (c, n) in now().places) c.id: n}, {x.category.id: x.spent - 10000, 'health': 10000});
    splitTxn(t.element(find.byType(Scaffold).first), now());
    await t.pumpAndSettle();
    await t.tap(find.text('Do not split'));
    await t.pumpAndSettle();
    expect(now().places, hasLength(1));
    expect(t.takeException(), isNull);
  });

  testWidgets('a group is made, payments chosen, sent, and joined on another phone', (t) async {
    final m = await t.runAsync(demo) as AppModel;
    String? copied;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('lemad/native'), (_) async => null);
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'Clipboard.setData') copied = (c.arguments as Map)['text'] as String;
      return null;
    });
    await show(t, m, size: const Size(412, 900));
    BuildContext at() => t.element(find.byType(Scaffold).last);
    at().go<void>(const GroupsPage());
    await t.pumpAndSettle();
    await t.tap(find.text('New group'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).at(0), 'Flat');
    await t.enterText(find.byType(TextField).at(1), 'Sara');
    await t.enterText(find.byType(TextField).at(2), 'Hana, Abel');
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Create'));
    await t.tap(find.text('Create'));
    await t.pumpAndSettle();
    final id = m.groups.values.firstWhere((g) => g.name == 'Flat').id;
    expect(m.groups[id]!.people.map((p) => p.name), ['Sara', 'Abel', 'Hana']);

    await t.tap(find.text('Add payments'));
    await t.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      await t.tap(find.byIcon(Icons.circle_outlined).first);
      await t.pumpAndSettle();
    }
    await t.tap(find.textContaining('Add 2'));
    await t.pumpAndSettle();
    expect(m.groups[id]!.open, hasLength(2));
    await t.tap(find.text('Send 2 new'));
    await t.pumpAndSettle();
    expect(copied, contains(Group.site));
    expect(m.groups[id]!.waiting, 0);

    final o = await t.runAsync(demo) as AppModel;
    await t.pumpWidget(const SizedBox());
    await show(t, o, size: const Size(412, 900));
    takeCode(at(), copied!);
    await t.pumpAndSettle();
    await t.tap(find.text('Hana'));
    await t.pumpAndSettle();
    await t.tap(find.text('Join'));
    await t.pumpAndSettle();
    expect(find.text('Flat'), findsOneWidget);
    expect(o.groups[id]!.open, hasLength(2));
    expect(o.groups[id]!.members[o.groups[id]!.me]!.name, 'Hana');
    expect(o.groups[id]!.balances[o.groups[id]!.me], lessThan(0));
    await t.tap(find.text('Paid').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Yes, paid'));
    await t.pumpAndSettle();
    expect(o.groups[id]!.open.where((c) => c.back), hasLength(1));
    // The same link once more does not open the page twice.
    takeCode(at(), copied!);
    await t.pumpAndSettle();
    expect(find.byType(GroupPage), findsOneWidget);
    expect(find.textContaining('is up to date'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('a picture of a receipt is held against the messages', (t) async {
    final m = await t.runAsync(demo) as AppModel;
    final x = m.ledger.txns.firstWhere((x) => x.p.ref != null && x.p.ref!.length > 8);
    Object? answer = {'text': 'Ref No ${x.p.ref}\nTotal ETB 987,654.00', 'codes': <String>[]};
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('lemad/native'), (c) async {
      if (c.method != 'readPicture') return null;
      if (answer is String) throw PlatformException(code: 'failed');
      return answer;
    });
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      await show(t, m, size: const Size(412, 900));
      t.element(find.byType(Scaffold).first).go<void>(const CheckPage(picture: 'shared'));
      await t.pumpAndSettle();
      expect(find.text('The amount is not the same'), findsOneWidget);
      expect(find.text('Details'), findsOneWidget);
      answer = {'text': 'Reference FT99999QQQQQ', 'codes': <String>[]};
      await t.tap(find.text('Choose a picture'));
      await t.pumpAndSettle();
      expect(find.text('No bank wrote about it'), findsOneWidget);
      await t.tap(find.text('Correct the reference'));
      await t.pumpAndSettle();
      expect(find.text('FT99999QQQQQ'), findsOneWidget);
      answer = 'broken';
      await t.tap(find.text('Take a photo'));
      await t.pumpAndSettle();
      expect(find.text('That did not work'), findsOneWidget);
      answer = null;
      await t.tap(find.text('Take a photo'));
      await t.pumpAndSettle();
      expect(find.text('FT99999QQQQQ'), findsOneWidget);
      expect(t.takeException(), isNull);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('a day of the calendar opens', (t) async {
    final m = await t.runAsync(demo) as AppModel;
    for (final size in const [Size(320, 640), Size(1280, 800)]) {
      await show(t, m, size: size);
      t
          .state<NavigatorState>(find.byType(Navigator).first)
          .push(MaterialPageRoute<void>(builder: (_) => const CalendarPage()));
      await t.pumpAndSettle();
      await t.tap(find.bySemanticsLabel(RegExp('^Today')).first);
      await t.pumpAndSettle();
      expect(find.byType(DaySheet), findsOneWidget);
      expect(find.byType(TxnTile), findsWidgets);
      for (final way in ['Day before', 'Day before', 'Next day', 'Next day', 'Next day', 'Next day']) {
        await t.tap(find.byTooltip(way));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      }
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('accounts are named, joined and put away', (t) async {
    final m = await t.runAsync(demo) as AppModel;
    String msg(String n, String balance) =>
        'Dear Sara your Account 1*****$n has been credited with ETB 10.00. Your Current Balance is ETB $balance.';
    await t.runAsync(
      () => m.ingest([
        for (final (n, b) in [('7001', '510.00'), ('7002', '90.00')])
          RawMessage(sender: 'CBE', body: msg(n, b), date: m.now),
      ]),
    );
    final total = m.total;
    await show(t, m);
    t
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(MaterialPageRoute<void>(builder: (_) => const AccountsPage()));
    await t.pumpAndSettle();
    Account of(String n) => m.ledger.accounts.firstWhere((a) => a.number == n);

    await t.ensureVisible(find.byTooltip('Change CBE ·· 7001'));
    await t.tap(find.byTooltip('Change CBE ·· 7001'));
    await t.pumpAndSettle();
    await t.tap(find.text('Name'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Salary');
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    await t.tap(find.text('Account number'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '1000123457001');
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect((m.nameOf(of('7001')), m.metaOf(of('7001')).number), ('Salary', '1000123457001'));

    await t.tap(find.text('The same as another one'));
    await t.pumpAndSettle();
    await t.tap(find.text('CBE ·· 7002').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Put 2 together'));
    await t.pumpAndSettle();
    expect(of('7001').parts.single.number, '7002');
    // The balance is the one that was told last.
    expect(m.total, total - (of('7001').balance == 9000 ? 51000 : 9000));

    await t.ensureVisible(find.text('It is not mine'));
    await t.tap(find.text('It is not mine'));
    await t.pumpAndSettle();
    expect((m.total, m.awayAccounts.single.number), (total - 60000, '7001'));
    expect(of('7001').txns.every((x) => x.excluded), isTrue);
    expect(t.takeException(), isNull);
  });

  testWidgets('typing offers accounts and categories', (t) async {
    final m = await t.runAsync(demo) as AppModel;
    await show(t, m);
    await t.tap(find.bySemanticsLabel('Activity').last);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'teleb');
    await t.pumpAndSettle();
    await t.tap(find.textContaining('In telebirr').first);
    await t.pumpAndSettle();
    // The categories of that account.
    expect(find.textContaining('Transport  '), findsOneWidget);
  });

  testWidgets('a transaction gets a category, and its namesakes too', (t) async {
    final m = await t.runAsync(demo) as AppModel;
    await show(t, m);
    await t.tap(find.bySemanticsLabel('Activity').last);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'feres');
    await t.pumpAndSettle();
    await t.tap(find.text('Feres Transport').hitTestable().first);
    await t.pumpAndSettle();
    await t.tap(find.text('Category').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Health'));
    await t.pumpAndSettle();
    await t.tap(find.text('All of them'));
    await t.pumpAndSettle();
    expect(m.ledger.txns.where((x) => x.title == 'Feres Transport').every((x) => x.category.id == 'health'), isTrue);
  });

  testWidgets('the lock keeps out who does not know the PIN', (t) async {
    final m = await t.runAsync(demo) as AppModel;
    m.settings
      ..salt = newSalt()
      ..pin = hashPin('2468', m.settings.salt = newSalt());
    await show(t, m);
    expect(find.byType(LockScreen), findsOneWidget);
    Future<void> type(String pin) async {
      for (final d in pin.split('')) {
        await t.tap(find.descendant(of: find.byType(PinPad), matching: find.text(d)));
        await t.pump(const Duration(milliseconds: 20));
      }
      await t.pump(const Duration(milliseconds: 120));
      await t.pumpAndSettle();
    }

    await type('1111');
    expect(find.text('That is not it'), findsOneWidget);
    await type('2468');
    expect(find.byType(LockScreen), findsNothing);
  });

  testWidgets('a message is taught by tapping its words', (t) async {
    final m = AppModel(MemoryStore(), clock: () => now);
    await t.runAsync(m.load);
    m.settings
      ..onboarded = true
      ..motion = false;
    await t.runAsync(
      () => m.ingest([
        RawMessage(sender: 'CBE', body: 'Birr 750.00 left your purse for Selam Books. Balance 1,250.00', date: now),
      ]),
    );
    await show(t, m, size: const Size(390, 2400));
    final x = m.messages.values.single;
    t
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(MaterialPageRoute<void>(builder: (_) => TeachPage(message: x)));
    await t.pumpAndSettle();
    for (final (field, word) in [('amount', '750.00'), ('name', 'Selam'), ('name', 'Books'), ('balance', '1,250.00')]) {
      await t.ensureVisible(find.text(field).first);
      await t.pumpAndSettle();
      await t.tap(find.text(field).first);
      await t.pumpAndSettle();
      final w = find.descendant(of: find.byType(Wrap), matching: find.text(word)).first;
      await t.ensureVisible(w);
      await t.tap(w);
      await t.pumpAndSettle();
    }
    await t.scrollUntilVisible(find.text('Save extractor'), 200, scrollable: find.byType(Scrollable).first);
    await t.tap(find.text('Save extractor'));
    // The queue began outside the clock of the test.
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await t.pumpAndSettle();
    final p = m.ledger.txns.single.p;
    expect((p.amount, p.party, p.balance), (75000, 'Selam Books', 125000));
  });
}
