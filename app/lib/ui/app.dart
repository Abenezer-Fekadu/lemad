import 'dart:async';

import 'package:lemad_engine/lemad_engine.dart' show language, tr;
import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';
import 'glyphs.dart';

import '../data/groups.dart';
import '../data/language.dart';
import '../data/model.dart';
import '../data/settings.dart';
import '../platform/native.dart';
import '../platform/updates.dart';
import 'activity.dart';
import 'bar.dart';
import 'check.dart';
import 'fees.dart';
import 'home.dart';
import 'insights.dart';
import 'lock.dart';
import 'manage/updates.dart';
import 'manage/appearance.dart';
import 'manage/bills.dart';
import 'manage/budgets.dart';
import 'manage/vault.dart';
import 'manage/extractors.dart';
import 'manage/groups.dart';
import 'manage/manage.dart';
import 'manage/messages.dart';
import 'onboarding.dart';
import 'parts.dart';
import 'theme.dart';
import 'txns.dart';

class LemadApp extends StatefulWidget {
  const LemadApp({super.key, required this.model, required this.updates});
  final AppModel model;
  final Updates updates;
  @override
  State<LemadApp> createState() => _LemadAppState();
}

class _LemadAppState extends State<LemadApp> with WidgetsBindingObserver {
  final _nav = GlobalKey<NavigatorState>();
  final _shell = GlobalKey<_ShellState>();
  AppModel get _m => widget.model;
  DateTime _looked = DateTime(0);
  bool _began = false;

  /// A link that was opened before Lemad was set up.
  String? _later;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _began = _m.settings.onboarded;
    _m
      ..addListener(_begin)
      ..addListener(_paint)
      ..addListener(_speak);
    unawaited(_speak());
    Native.instance
      ..onArrived = _m.takeArrived
      ..onInstalled = widget.updates.installed
      ..onWork = ((task) => task == 'upkeep' ? widget.updates.upkeep(_m) : _m.work(task))
      ..onOpened = _open;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Native.instance.start();
      await _resume();
    });
  }

  /// What came while the first pages were read is taken in as soon as they are done, and the daily alarm is set.
  void _begin() {
    if (_began || !_m.settings.onboarded) return;
    _began = true;
    unawaited(_resume());
    if (_later case final p?) _open(p);
    _later = null;
  }

  /// The widget follows what the app shows, but not each message of a long scan.
  void _paint() {
    if (_m.scan?.finished ?? true) unawaited(_m.showWidget());
  }

  /// Puts everything on the screen into another language when that is chosen, or comes with a backup.
  Future<void> _speak() async {
    if (!await useLanguage(_m.settings.language) || !mounted) return;
    _paint();
    void again(Element e) {
      e
        ..markNeedsBuild()
        ..visitChildren(again);
    }

    setState(() {});
    (context as Element).visitChildren(again);
  }

  @override
  void didChangeLocales(List<Locale>? locales) => unawaited(_speak());

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _m
      ..removeListener(_begin)
      ..removeListener(_paint)
      ..removeListener(_speak);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_resume());
  }

  Future<void> _resume() async {
    if (!_m.settings.onboarded) return;
    unawaited(widget.updates.look());
    await _m.takeActs();
    await _m.takeArrived();
    await _m.catchUp();
    _paint();
    // If the alarm did not get through.
    if (!_m.settings.demo && await Native.instance.dayDue()) await _m.tellDay();
    if (DateTime.now().difference(_looked) < const Duration(hours: 1)) return;
    _looked = DateTime.now();
    await _m.applySchedule();
    unawaited(_m.backUp());
    if (_m.settings.autoExtractors && !_m.settings.demo) await widget.updates.updatePack(_m);
    if (_m.settings.autoUpdate) await widget.updates.check(quiet: true);
  }

  void _open(String payload) {
    // After the first frame, when there is somewhere to go.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _shell.currentContext;
      if (c == null) {
        if (payload.startsWith('link:')) _later = payload;
        return;
      }
      _nav.currentState?.popUntil((r) => r.isFirst);
      if (payload.startsWith('txn:')) {
        openTxn(c, payload.substring(4));
      } else if (payload.startsWith('category:')) {
        if (_m.txn(payload.substring(9)) case final t?) {
          openTxn(c, t.id);
          chooseCategory(c, t);
        }
      } else if (payload.startsWith('link:') && _m.settings.demo) {
        c.say(tr('These are only examples. Start with your own Lemad first, and then open the link again.'));
      } else if (payload.startsWith('link:')) {
        takeCode(c, payload.substring(5), open: true);
      } else if (payload.startsWith('text:')) {
        // Shared from another app: a group, or something about a payment.
        final text = payload.substring(5);
        Group.within(text) ? takeCode(c, text, open: true) : c.go<void>(CheckPage(text: text));
      } else {
        switch (payload) {
          case 'picture':
            c.go<void>(const CheckPage(picture: 'shared'));
          case 'day':
            openDay(c, _m.now);
          case 'cash':
            addCash(c);
          case 'extractors':
            c.go<void>(const HistoryPage());
          case 'review':
            c.go<void>(const ReviewPage());
          case 'budgets':
            c.go<void>(const BudgetsPage());
          case 'bills':
            c.go<void>(const BillsPage());
          case 'vault':
            c.go<void>(const VaultPage());
          case 'update':
            c.go<void>(const UpdatesPage());
        }
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) => Lemad(
    model: _m,
    updates: widget.updates,
    child: Builder(
      builder: (context) {
        final s = context.model.settings;
        return MaterialApp(
          title: 'Lemad',
          navigatorKey: _nav,
          debugShowCheckedModeBanner: false,
          // Flutter has words of its own for Amharic, as in the menu for copying. For the other two they stay English.
          locale: Locale(language == 'am' ? 'am' : 'en'),
          supportedLocales: const [Locale('en'), Locale('am')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          theme: themeOf(s, dark: false),
          darkTheme: themeOf(s, dark: true),
          themeMode: switch (s.look) {
            Look.system => ThemeMode.system,
            Look.light => ThemeMode.light,
            _ => ThemeMode.dark,
          },
          themeAnimationDuration: Duration(milliseconds: s.motion ? 450 : 0),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(MediaQuery.textScalerOf(context).scale(16) / 16 * s.textSize)),
            child: Gate(child: child!),
          ),
          home: AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle.dark,
            child: s.onboarded ? _Shell(key: _shell) : const Onboarding(),
          ),
        );
      },
    ),
  );
}

class _Shell extends StatefulWidget {
  const _Shell({super.key});
  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  int _tab = 0;
  final _seen = {0};
  bool _small = false;
  static List<(IconData, String)> get _tabs => [
    (Icons.home_rounded, tr('Home')),
    (Icons.receipt_long_rounded, tr('Activity')),
    (Icons.insights_rounded, tr('Insights')),
    (Icons.tune_rounded, tr('Manage')),
  ];

  void _go(int i) {
    if (i == _tab) return;
    HapticFeedback.selectionClick();
    setState(() {
      _tab = i;
      _small = false;
      _seen.add(i);
    });
  }

  @override
  Widget build(BuildContext context) {
    final h = context.hues, wide = MediaQuery.sizeOf(context).width >= 900;
    final pages = [HomePage(onTab: _go), const ActivityPage(root: true), const InsightsPage(), const ManagePage()];
    final body = NotificationListener<UserScrollNotification>(
      onNotification: (n) {
        if (n.metrics.axis != Axis.vertical || n.direction == ScrollDirection.idle) return false;
        final small = n.direction == ScrollDirection.reverse;
        if (small != _small) setState(() => _small = small);
        return false;
      },
      child: Stack(
        children: [
          for (var i = 0; i < pages.length; i++)
            if (_seen.contains(i))
              Positioned.fill(
                child: IgnorePointer(
                  ignoring: i != _tab,
                  child: ExcludeSemantics(
                    excluding: i != _tab,
                    child: ExcludeFocus(
                      excluding: i != _tab,
                      child: _Tab(side: (i - _tab).sign, child: pages[i]),
                    ),
                  ),
                ),
              ),
        ],
      ),
    );

    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (did, _) => did ? null : _go(0),
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: (h.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: Colors.transparent,
        ),
        child: Scaffold(
          body: wide
              ? Row(
                  children: [
                    Container(
                      width: 220,
                      padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 24, 16, 24),
                      decoration: BoxDecoration(
                        border: Border(right: BorderSide(color: h.line)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const LemadMark(size: 36),
                              const SizedBox(width: 12),
                              Text('Lemad', style: context.text.headlineSmall),
                            ],
                          ),
                          const SizedBox(height: 28),
                          for (final (i, (icon, name)) in _tabs.indexed)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Material(
                                color: i == _tab ? h.tint(h.accent) : Colors.transparent,
                                borderRadius: BorderRadius.circular(14),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () => _go(i),
                                  child: Padding(
                                    padding: const EdgeInsets.all(13),
                                    child: Row(
                                      children: [
                                        Glyph(
                                          icon,
                                          size: 22,
                                          color: i == _tab ? h.accent : h.soft,
                                          on: i == _tab ? 1 : 0,
                                        ),
                                        const SizedBox(width: 12),
                                        Text(name, style: context.text.titleSmall),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          const Spacer(),
                          FilledButton.icon(
                            onPressed: () => addCash(context),
                            icon: const Icon(Icons.add_rounded),
                            label: Text(tr('Add cash')),
                          ),
                        ],
                      ),
                    ),
                    Expanded(child: body),
                  ],
                )
              : body,
          extendBody: true,
          bottomNavigationBar: wide
              ? null
              : FloatingBar(
                  tab: _tab,
                  onTab: _go,
                  small: _small,
                  style: context.model.settings.bar,
                  items: [
                    for (final (i, (icon, name)) in _tabs.indexed)
                      BarItem(
                        icon,
                        name,
                        () => switch (i) {
                          0 => context.still.save((s) => s.hideAmounts = !s.hideAmounts),
                          1 => addCash(context),
                          2 => context.go<void>(const FeesPage()),
                          _ => context.go<void>(const AppearancePage()),
                        },
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Keeps a page as it was left. It comes in from the side it lies on.
class _Tab extends StatelessWidget {
  const _Tab({required this.side, required this.child});

  /// 0 is the open one, and the others are left or right of it.
  final int side;
  final Widget child;
  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    opacity: side == 0 ? 1 : 0,
    duration: context.ms(side == 0 ? 260 : 120),
    curve: Curves.easeOut,
    child: AnimatedSlide(
      offset: Offset(side * .09, 0),
      duration: context.ms(480),
      curve: Curves.easeOutQuint,
      // Only what is in the page rests: the fade itself has to go on.
      child: TickerMode(enabled: side == 0, child: child),
    ),
  );
}
