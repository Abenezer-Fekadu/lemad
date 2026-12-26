import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Flow;
import 'package:lemad/data/model.dart';
import 'package:lemad/data/pin.dart';
import 'package:lemad/data/settings.dart';
import 'package:lemad/data/store_memory.dart';
import 'package:lemad/platform/updates.dart';
import 'package:lemad/ui/app.dart';
import 'package:lemad/ui/lock.dart';
import 'package:lemad/ui/manage/about.dart';
import 'package:lemad/ui/manage/appearance.dart';
import 'package:lemad/ui/manage/categories.dart';
import 'package:lemad/ui/manage/data.dart';
import 'package:lemad/ui/manage/extractors.dart';
import 'package:lemad/ui/manage/messages.dart';
import 'package:lemad/ui/manage/phone.dart';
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
    for (final (family, file) in [('Hanken', 'HankenGrotesk'), ('Bricolage', 'BricolageGrotesque')]) {
      await (FontLoader(family)..addFont(rootBundle.load('assets/fonts/$file.ttf'))).load();
    }
  });

  for (final (name, size, text) in [('a small phone with large text', const Size(320, 640), 1.4), ('a phone', const Size(390, 844), 1.0), ('a desk', const Size(1280, 800), 1.0)]) {
    testWidgets('every page fits $name', (t) async {
      final m = await t.runAsync(demo) as AppModel;
      await show(t, m, size: size, text: text);
      Future<void> scroll() async {
        for (var i = 0; i < 5; i++) {
          await t.dragFrom(Offset(size.width * .6, size.height * .6), Offset(0, -size.height * .5));
          await t.pumpAndSettle();
        }
      }

      for (final tab in ['Home', 'Activity', 'Insights', 'Manage']) {
        await t.tap(find.text(tab).last);
        await t.pumpAndSettle();
        await scroll();
      }
      final nav = t.state<NavigatorState>(find.byType(Navigator).first);
      final txn = m.ledger.txns.firstWhere((x) => !x.incoming && x.fees > 0);
      for (final page in <Widget>[
        const AccountsPage(), AccountPage(m.ledger.accounts.first.id), const CategoriesPage(), CategoryPage(category: m.categories.first), const RulesPage(), const BudgetsPage(), //
        const ExtractorsPage(), ExtractorPage(m.engine.extractors.last.key), FormatPage(extractor: m.engine.extractors.last), TeachPage(message: m.messages[txn.id]!), const HistoryPage(), //
        const BanksPage(), const BankPage('cbe'), const MessagesPage(), MessagePage(txn.id), const ReviewPage(), const AppearancePage(), const HomeLayoutPage(), const SecurityPage(), //
        const NotificationsPage(), const UpdatesPage(), const AboutPage(), const DataPage(), const PhonePage(),
      ]) {
        nav.push(MaterialPageRoute<void>(builder: (_) => page));
        await t.pumpAndSettle();
        await scroll();
        expect(t.takeException(), isNull, reason: '$page');
        nav.pop();
        await t.pumpAndSettle();
      }
    });
  }

  testWidgets('all charts in both calendars and all looks', (t) async {
    final m = await t.runAsync(demo) as AppModel;
    await show(t, m);
    await t.tap(find.text('Insights').last);
    for (final cal in CalendarKind.values) {
      for (final look in Look.values) {
        for (final (chart, split) in [('bars', 'donut'), ('lines', 'tiles'), ('area', 'list'), ('map', 'donut')]) {
          await m.save((s) => s
            ..calendar = cal
            ..look = look
            ..chart = chart
            ..split = split);
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
        }
      }
    }
  });

  testWidgets('a transaction gets a category, and its namesakes too', (t) async {
    final m = await t.runAsync(demo) as AppModel;
    await show(t, m);
    await t.tap(find.text('Activity').last);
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
    await t.runAsync(() => m.ingest([RawMessage(sender: 'CBE', body: 'Birr 750.00 left your purse for Selam Books. Balance 1,250.00', date: now)]));
    await show(t, m, size: const Size(390, 2400));
    final x = m.messages.values.single;
    t.state<NavigatorState>(find.byType(Navigator).first).push(MaterialPageRoute<void>(builder: (_) => TeachPage(message: x)));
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
