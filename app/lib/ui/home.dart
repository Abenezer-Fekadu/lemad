import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' hide Flow;
import 'package:lemad_engine/lemad_engine.dart';

import '../data/model.dart';
import 'accounts.dart';
import 'activity.dart';
import 'calendar.dart';
import 'charts.dart';
import 'check.dart';
import 'fees.dart';
import 'live.dart';
import 'icons.dart';
import 'manage/appearance.dart';
import 'manage/categories.dart';
import 'manage/data.dart';
import 'manage/messages.dart';
import 'manage/together.dart';
import 'parts.dart';
import 'theme.dart';
import 'txns.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.onTab});

  /// Goes to another part of the app: 1 is the activity, 2 the insights.
  final ValueChanged<int> onTab;

  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final review = m.toReview.length;
    final list = m.ledger.txns;
    final cards = <String, Widget Function()>{
      'quick': () => const _Quick(),
      'flow': () => _Flow(onMore: () => onTab(2)),
      'accounts': () => const _Accounts(),
      'notes': () => const _Notes(),
      'budget': () => const _Budget(),
      'categories': () => _Categories(onMore: () => onTab(2)),
      'recent': () => _Recent(onMore: () => onTab(1)),
    };
    return RefreshIndicator(
      onRefresh: () => m.catchUp(),
      child: Wide(
        child: ListView(padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 10, 16, 28 + MediaQuery.paddingOf(context).bottom), children: [
          Row(children: [
            const SizedBox(width: 4),
            Expanded(child: Text(_greeting(m.now), style: context.text.headlineSmall)),
            IconButton(
              tooltip: m.settings.hideAmounts ? 'Show amounts' : 'Hide amounts',
              icon: Icon(m.settings.hideAmounts ? Icons.visibility_off_rounded : Icons.visibility_rounded),
              onPressed: () {
                HapticFeedback.selectionClick();
                m.save((s) => s.hideAmounts = !s.hideAmounts);
              },
            ),
            IconButton(tooltip: 'Arrange this page', icon: const Icon(Icons.tune_rounded), onPressed: () => context.go(const HomeLayoutPage())),
          ]),
          const SizedBox(height: 10),
          if (m.settings.demo) const _DemoBar(),
          Enter(child: const _Hero()),
          if (review > 0)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Panel(
                padding: EdgeInsets.zero,
                child: Line(
                    icon: Icons.rule_rounded, title: '$review message${review == 1 ? '' : 's'} to look at', text: 'Lemad is not sure what to make of ${review == 1 ? 'it' : 'them'}.', last: true, onTap: () => context.go(const ReviewPage())),
              ),
            ),
          if (list.isEmpty)
            Empty(Icons.sms_rounded, 'No transactions yet', 'They appear here as soon as your bank sends a message. You can also bring in older ones.', action: 'Bring in messages', onAction: () => context.go(const DataPage()))
          else
            for (final (i, c) in m.settings.cards.indexed) Enter(order: i + 1, child: cards[c]!()),
        ]),
      ),
    );
  }

  static String _greeting(DateTime d) => d.hour < 12 ? 'Good morning' : (d.hour < 18 ? 'Good afternoon' : 'Good evening');
}

class _DemoBar extends StatelessWidget {
  const _DemoBar();
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 4, 6, 4),
          decoration: BoxDecoration(color: context.hues.tint(context.hues.accent), borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            Expanded(child: Text('These are made-up messages.', style: context.text.titleSmall)),
            TextButton(onPressed: () => context.still.leaveDemo(), child: const Text('Use mine')),
          ]),
        ),
      );
}

class _Hero extends StatefulWidget {
  const _Hero();
  @override
  State<_Hero> createState() => _HeroState();
}

class _HeroState extends State<_Hero> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.value == 0) context.moves ? _c.forward() : _c.value = 1;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues, r = m.report(m.thisMonth).totals;
    const white = Color(0xfff4f8f5);
    final faint = white.withValues(alpha: .78);
    final n = m.openAccounts.where((a) => m.counted(a) && a.balance != null).length;
    Widget sum(IconData i, String name, int v) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(i, size: 15, color: faint),
              const SizedBox(width: 4),
              Flexible(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.labelSmall!.copyWith(color: faint))),
            ]),
            const SizedBox(height: 2),
            Amount(v, cents: false, style: context.text.titleMedium!.copyWith(color: white)),
          ]),
        );
    return Press(
      child: ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: Material(
        child: Ink(
          decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [h.hero.$1, h.hero.$2])),
          child: InkWell(
            onTap: () => context.go(const AccountsPage()),
            child: AnimatedBuilder(
              animation: _c,
              builder: (_, child) => CustomPaint(painter: Guilloche(white.withValues(alpha: .13), Curves.easeOutCubic.transform(_c.value)), child: child),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(n == 0 ? 'Available' : 'Available in $n account${n == 1 ? '' : 's'}', style: context.text.titleSmall!.copyWith(color: faint)),
                  const SizedBox(height: 6),
                  Amount(m.total, style: context.text.displayMedium!.copyWith(color: white)),
                  const SizedBox(height: 26),
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    sum(Icons.south_west_rounded, 'In, ${m.thisMonth.name}', r.earned),
                    const SizedBox(width: 12),
                    sum(Icons.north_east_rounded, 'Out', r.spent),
                    const SizedBox(width: 12),
                    sum(Icons.percent_rounded, 'Fees', r.fees),
                  ]),
                ]),
              ),
            ),
          ),
        ),
      ),
    ));
  }
}

class _Quick extends StatelessWidget {
  const _Quick();
  @override
  Widget build(BuildContext context) {
    final h = context.hues;
    Widget one(IconData icon, String name, Widget page) => Expanded(
          child: Semantics(
            button: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => context.go<void>(page),
              child: Press(
                depth: .09,
                child: Column(children: [
                  Container(width: 54, height: 54, decoration: BoxDecoration(color: h.surface, borderRadius: BorderRadius.circular(19)), child: Icon(icon, color: h.accent, size: 24)),
                  const SizedBox(height: 7),
                  Text(name, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.labelMedium),
                ]),
              ),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        one(Icons.calendar_month_rounded, 'Calendar', const CalendarPage()),
        one(Icons.percent_rounded, 'Fees', const FeesPage()),
        one(Icons.verified_rounded, 'Check', const CheckPage()),
        one(Icons.group_rounded, 'Together', const TogetherPage()),
      ]),
    );
  }
}

/// The days of a month, in and out, for a chart.
({List<String> labels, List<String> names, List<double?> earned, List<double?> spent}) daysOf(AppModel m, MonthReport r) {
  final far = r.daysSoFar(m.now);
  final days = [for (var i = 0; i < r.month.days; i++) DateTime(r.month.start.year, r.month.start.month, r.month.start.day + i)];
  String number(DateTime d) => m.settings.calendar == CalendarKind.gregorian ? '${d.day}' : '${toEthiopian(d).$3}';
  return (
    labels: days.map(number).toList(),
    names: [for (final d in days) dayName(m, d)],
    earned: [for (final (i, d) in r.byDay.indexed) i < far ? d.earned / 100 : null],
    spent: [for (final (i, d) in r.byDay.indexed) i < far ? d.spent / 100 : null],
  );
}

class _Flow extends StatelessWidget {
  const _Flow({required this.onMore});
  final VoidCallback onMore;
  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues, r = m.report(m.thisMonth), d = daysOf(m, r);
    return Column(children: [
      Head('In and out', action: 'Insights', onAction: onMore),
      Panel(
        child: Plot(
          kind: PlotKind.bars,
          height: 180,
          labels: d.labels,
          names: d.names,
          series: [Serie('In', h.inflow, d.earned), Serie('Out', h.outflow, d.spent, below: true)],
          format: (v) => m.money((v * 100).round(), unit: false),
          brief: (v) => m.brief((v * 100).round()),
          onOpen: (i) => openDay(context, DateTime(r.month.start.year, r.month.start.month, r.month.start.day + i)),
        ),
      ),
    ]);
  }
}

class _Accounts extends StatelessWidget {
  const _Accounts();
  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final all = m.openAccounts.take(4).toList();
    return Column(children: [
      Head('Accounts', action: 'All', onAction: () => context.go(const AccountsPage())),
      Lines([for (final a in all) AccountLine(a, last: a == all.last)]),
    ]);
  }
}

class _Notes extends StatelessWidget {
  const _Notes();
  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final notes = describe(m.report(m.thisMonth), m.report(m.thisMonth.plus(-1)), today: m.now, money: (v) => m.money(v, cents: false));
    if (notes.isEmpty) return const SizedBox.shrink();
    return Column(children: [
      Head('What ${m.thisMonth.name} looks like'),
      NoteList(notes.take(4).toList()),
    ]);
  }
}

class NoteList extends StatelessWidget {
  const NoteList(this.notes, {super.key});
  final List<Note> notes;
  @override
  Widget build(BuildContext context) {
    final h = context.hues;
    return Panel(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      child: Column(children: [
        for (final n in notes)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(padding: const EdgeInsets.only(top: 1), child: Icon(iconOf(n.icon), size: 20, color: n.mood > 0 ? h.good : (n.mood < 0 ? h.bad : h.soft))),
              const SizedBox(width: 13),
              Expanded(child: Text(n.text, style: context.text.bodyMedium)),
            ]),
          ),
      ]),
    );
  }
}

class BudgetBar extends StatelessWidget {
  const BudgetBar({super.key, required this.name, required this.spent, required this.budget, this.leading, this.onTap, this.pace});
  final String name;
  final int spent, budget;
  final Widget? leading;
  final VoidCallback? onTap;

  /// How much of the month has passed, from 0 to 1.
  final double? pace;

  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues;
    final share = budget == 0 ? 0.0 : spent / budget;
    final over = spent > budget, close = !over && share >= .8;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 18),
        child: Row(children: [
          if (leading != null) Padding(padding: const EdgeInsets.only(right: 12), child: leading),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(name, style: context.text.titleSmall)),
                if (over || close) Padding(padding: const EdgeInsets.only(right: 5), child: Icon(over ? Icons.error_rounded : Icons.warning_rounded, size: 15, color: over ? h.bad : h.palette[3])),
                Text(over ? '${m.money(spent - budget, cents: false)} over' : '${m.money(budget - spent, cents: false)} left', style: context.text.titleSmall!.tabular.copyWith(color: over ? h.bad : null)),
              ]),
              const SizedBox(height: 7),
              Stack(children: [
                Meter(share, over ? h.bad : (close ? h.palette[3] : h.accent), height: 9),
                if (pace != null && pace! < 1) Positioned.fill(child: Align(alignment: Alignment(pace! * 2 - 1, 0), child: Container(width: 2, color: h.ink))),
              ]),
              const SizedBox(height: 4),
              Text('${m.money(spent, cents: false)} of ${m.money(budget, cents: false)}', style: context.text.bodySmall!.tabular),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Budget extends StatelessWidget {
  const _Budget();
  @override
  Widget build(BuildContext context) {
    final m = context.model, r = m.report(m.thisMonth);
    final by = {for (final s in r.categories(Side.expense)) s.of.id: s.amount};
    final set = m.categories.where((c) => c.budget != null && !c.hidden && c.side == Side.expense).toList()
      ..sort((a, b) => ((by[b.id] ?? 0) / b.budget!).compareTo((by[a.id] ?? 0) / a.budget!));
    final pace = r.daysSoFar(m.now) / r.month.days;
    return Column(children: [
      Head('Budget', action: 'Change', onAction: () => context.go(const BudgetsPage())),
      Panel(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: m.settings.budget == null && set.isEmpty
            ? Line(icon: Icons.track_changes_rounded, title: 'Set a budget', text: 'You are told before it runs out.', last: true, onTap: () => context.go(const BudgetsPage()))
            : Column(children: [
                if (m.settings.budget case final b?) Padding(padding: const EdgeInsets.fromLTRB(9, 0, 9, 4), child: _Left(r, b)),
                for (final c in set.take(3)) BudgetBar(name: c.name, leading: CategoryBadge(c, size: 36), spent: by[c.id] ?? 0, budget: c.budget!, pace: pace),
              ]),
      ),
    ]);
  }
}

/// What is left of the budget of the month, as water in a tank.
class _Left extends StatelessWidget {
  const _Left(this.r, this.budget);
  final MonthReport r;
  final int budget;
  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues;
    final left = budget - r.totals.spent, days = r.month.days - r.daysSoFar(m.now) + 1, pace = 1 - r.daysSoFar(m.now) / r.month.days;
    final share = left / budget, over = left < 0;
    final say = over
        ? 'The budget of ${m.money(budget, cents: false)} is used up.'
        : '${m.money(left ~/ days, cents: false)} a day for ${days == 1 ? 'today' : 'the next $days days'}. ${share >= pace ? 'Ahead of an even pace.' : 'Faster than an even pace.'}';
    return Tank(
      level: share,
      pace: pace > 0 && !over ? pace : null,
      color: over ? h.bad : (share < .2 ? h.palette[3] : h.accent),
      height: 104 + MediaQuery.textScalerOf(context).scale(40),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          if (over || share < .2) Padding(padding: const EdgeInsets.only(right: 6), child: Icon(over ? Icons.error_rounded : Icons.warning_rounded, size: 17, color: h.ink)),
          Expanded(child: Text(over ? 'Over the budget by' : 'Left in ${r.month.name}', maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.labelMedium)),
        ]),
        Amount(left.abs(), cents: false, style: context.text.headlineMedium!.copyWith(fontFamily: context.text.bodyLarge!.fontFamily)),
        const Spacer(),
        Text(say, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.bodySmall!.copyWith(color: h.ink)),
      ]),
    );
  }
}

class _Categories extends StatelessWidget {
  const _Categories({required this.onMore});
  final VoidCallback onMore;
  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues, r = m.report(m.thisMonth);
    final all = [for (final s in r.categories(Side.expense)) Part(s.of.name, s.amount, h.palette[s.of.color], icon: iconOf(s.of.icon), id: s.of.id, count: s.count)];
    if (all.isEmpty) return const SizedBox.shrink();
    return Column(children: [
      Head('Where it went', action: 'More', onAction: onMore),
      Panel(child: Ranking(parts: all.take(5).toList(), total: r.totals.spent, money: (v) => m.money(v, unit: false), onOpen: (p) => openFiltered(context, Filter(month: r.month, category: p.id)))),
    ]);
  }
}

class _Recent extends StatelessWidget {
  const _Recent({required this.onMore});
  final VoidCallback onMore;
  @override
  Widget build(BuildContext context) {
    final list = context.model.ledger.txns.take(6).toList();
    return Column(children: [
      Head('Latest', action: 'All activity', onAction: onMore),
      Lines([for (final t in list) TxnTile(t, showDay: true, last: t == list.last)]),
    ]);
  }
}
