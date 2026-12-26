import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/model.dart';
import '../data/settings.dart';
import '../platform/native.dart';
import '../platform/updates.dart';
import 'activity.dart';
import 'home.dart';
import 'insights.dart';
import 'lock.dart';
import 'manage/about.dart';
import 'manage/categories.dart';
import 'manage/extractors.dart';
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Native.instance
      ..onArrived = _m.takeArrived
      ..onOpened = _open;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Native.instance.start();
      await _resume();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_resume());
  }

  Future<void> _resume() async {
    if (!_m.settings.onboarded) return;
    await _m.takeArrived();
    await _m.catchUp();
    if (DateTime.now().difference(_looked) < const Duration(hours: 6)) return;
    _looked = DateTime.now();
    await _m.applySchedule();
    if (_m.settings.autoExtractors && !_m.settings.demo) await widget.updates.updatePack(_m);
    if (_m.settings.autoUpdate) await widget.updates.check(quiet: true);
  }

  void _open(String payload) {
    // After the first frame, when there is somewhere to go.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _shell.currentContext;
      if (c == null) return;
      _nav.currentState?.popUntil((r) => r.isFirst);
      if (payload.startsWith('txn:')) {
        openTxn(c, payload.substring(4));
      } else {
        switch (payload) {
          case 'day':
            openDay(c, _m.now);
          case 'extractors':
            c.go<void>(const HistoryPage());
          case 'review':
            c.go<void>(const ReviewPage());
          case 'budgets':
            c.go<void>(const BudgetsPage());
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
        child: Builder(builder: (context) {
          final s = context.model.settings;
          return MaterialApp(
            title: 'Lemad',
            navigatorKey: _nav,
            debugShowCheckedModeBanner: false,
            theme: themeOf(s, dark: false),
            darkTheme: themeOf(s, dark: true),
            themeMode: switch (s.look) { Look.system => ThemeMode.system, Look.light => ThemeMode.light, _ => ThemeMode.dark },
            themeAnimationDuration: Duration(milliseconds: s.motion ? 250 : 0),
            builder: (context, child) => Gate(child: child!),
            home: AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle.dark,
              child: s.onboarded ? _Shell(key: _shell) : const Onboarding(),
            ),
          );
        }),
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
  static const _tabs = [(Icons.home_rounded, 'Home'), (Icons.receipt_long_rounded, 'Activity'), (Icons.insights_rounded, 'Insights'), (Icons.tune_rounded, 'Manage')];

  void _go(int i) {
    if (i == _tab) return;
    HapticFeedback.selectionClick();
    setState(() {
      _tab = i;
      _seen.add(i);
    });
  }

  @override
  Widget build(BuildContext context) {
    final h = context.hues, wide = MediaQuery.sizeOf(context).width >= 900;
    final pages = [HomePage(onTab: _go), const ActivityPage(root: true), const InsightsPage(), const ManagePage()];
    final body = Stack(children: [
      for (var i = 0; i < pages.length; i++)
        if (_seen.contains(i))
          Positioned.fill(
            child: IgnorePointer(
              ignoring: i != _tab,
              child: ExcludeSemantics(
                excluding: i != _tab,
                child: ExcludeFocus(excluding: i != _tab, child: _Tab(on: i == _tab, child: pages[i])),
              ),
            ),
          ),
    ]);
    final add = FloatingActionButton(onPressed: () => addCash(context), tooltip: 'Add cash', elevation: 0, highlightElevation: 0, backgroundColor: h.accent, foregroundColor: h.onAccent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)), child: const Icon(Icons.add_rounded, size: 28));

    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (did, _) => did ? null : _go(0),
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: (h.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: Colors.transparent),
        child: Scaffold(
          floatingActionButton: _tab == 1 ? add : null,
          body: wide
              ? Row(children: [
                  Container(
                    width: 220,
                    padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 24, 16, 24),
                    decoration: BoxDecoration(border: Border(right: BorderSide(color: h.line))),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Row(children: [const LemadMark(size: 36), const SizedBox(width: 12), Text('Lemad', style: context.text.headlineSmall)]),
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
                                child: Row(children: [Icon(icon, size: 21, color: i == _tab ? h.accent : h.soft), const SizedBox(width: 12), Text(name, style: context.text.titleSmall)]),
                              ),
                            ),
                          ),
                        ),
                      const Spacer(),
                      FilledButton.icon(onPressed: () => addCash(context), icon: const Icon(Icons.add_rounded), label: const Text('Add cash')),
                    ]),
                  ),
                  Expanded(child: body),
                ])
              : body,
          bottomNavigationBar: wide ? null : _Bar(tab: _tab, tabs: _tabs, onTab: _go),
        ),
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.tab, required this.tabs, required this.onTab});
  final int tab;
  final List<(IconData, String)> tabs;
  final ValueChanged<int> onTab;
  @override
  Widget build(BuildContext context) {
    final h = context.hues;
    return Container(
      decoration: BoxDecoration(color: h.surface, border: Border(top: BorderSide(color: h.line))),
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      child: SizedBox(
        height: 64,
        child: LayoutBuilder(builder: (context, box) {
          final w = box.maxWidth / tabs.length;
          return Stack(children: [
            // One marker that travels, instead of four that blink.
            AnimatedPositioned(
              duration: context.ms(320),
              curve: Curves.easeOutCubic,
              left: w * tab + (w - 58) / 2,
              top: 8,
              child: Container(width: 58, height: 30, decoration: BoxDecoration(color: h.tint(h.accent, .18), borderRadius: BorderRadius.circular(12))),
            ),
            Row(children: [
              for (final (i, (icon, name)) in tabs.indexed)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == tab,
                    child: InkResponse(
                      onTap: () => onTab(i),
                      radius: 44,
                      child: Column(children: [
                        const SizedBox(height: 11),
                        Icon(icon, size: 24, color: i == tab ? h.accent : h.soft),
                        const SizedBox(height: 5),
                        Text(name, style: context.text.labelSmall!.w(i == tab ? 650 : 500).copyWith(color: i == tab ? h.ink : h.soft)),
                      ]),
                    ),
                  ),
                ),
            ]),
          ]);
        }),
      ),
    );
  }
}

/// Keeps a page as it was left, and fades it in when it is back.
class _Tab extends StatelessWidget {
  const _Tab({required this.on, required this.child});
  final bool on;
  final Widget child;
  @override
  Widget build(BuildContext context) => AnimatedOpacity(
        opacity: on ? 1 : 0,
        duration: context.ms(on ? 220 : 90),
        curve: Curves.easeOut,
        child: AnimatedSlide(
          offset: Offset(0, on ? 0 : .012),
          duration: context.ms(260),
          curve: Curves.easeOutCubic,
          // Only what is in the page rests: the fade itself has to go on.
          child: TickerMode(enabled: on, child: child),
        ),
      );
}
