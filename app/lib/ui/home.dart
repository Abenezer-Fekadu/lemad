import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' hide Flow;
import 'package:lemad_engine/lemad_engine.dart';
import 'glyphs.dart';

import '../data/model.dart';
import 'accounts.dart';
import 'activity.dart';
import 'calendar.dart';
import 'charts.dart';
import 'check.dart';
import 'fees.dart';
import 'live.dart';
import 'icons.dart';
import 'manage/about.dart';
import 'manage/appearance.dart';
import 'manage/bills.dart';
import 'manage/budgets.dart';
import 'manage/data.dart';
import 'manage/goals.dart';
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
      'bills': () => const _Bills(),
      'goals': () => const _Goals(),
      'categories': () => _Categories(onMore: () => onTab(2)),
      'recent': () => _Recent(onMore: () => onTab(1)),
    };
    return RefreshIndicator(
      onRefresh: () => m.catchUp(),
      child: Wide(
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            16,
            MediaQuery.paddingOf(context).top + 10,
            16,
            28 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            Row(
              children: [
                const SizedBox(width: 4),
                Expanded(child: Text(_greeting(m.now), style: context.text.headlineSmall)),
                IconButton(
                  tooltip: m.settings.hideAmounts ? tr('Show amounts') : tr('Hide amounts'),
                  icon: Glyph(Icons.visibility_rounded, size: 27, on: m.settings.hideAmounts ? 0 : 1),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    m.save((s) => s.hideAmounts = !s.hideAmounts);
                  },
                ),
                IconButton(
                  tooltip: tr('Arrange this page'),
                  icon: const Glyph(Icons.tune_rounded),
                  onPressed: () => context.go(const HomeLayoutPage()),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (m.settings.demo) const _DemoBar(),
            Enter(child: const _Hero()),
            if (m.settings.missed > 0)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Panel(
                  padding: EdgeInsets.zero,
                  child: Line(
                    icon: Icons.notifications_off_rounded,
                    title: tr('Your phone holds messages back'),
                    text: tr('Lemad only saw {0} of them when you opened it. See how to be told at once.', [
                      m.settings.missed,
                    ]),
                    last: true,
                    onTap: () => context.go(const NotificationsPage()),
                  ),
                ),
              ),
            for (final (t, why) in m.odd.take(2))
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Panel(
                  padding: EdgeInsets.zero,
                  child: Line(
                    icon: Icons.error_outline_rounded,
                    title: '${t.title}, ${m.money(t.p.amount, cents: false)}',
                    text: why.text(t, (n) => m.money(n, cents: false)),
                    last: true,
                    onTap: () => openTxn(context, t.id),
                  ),
                ),
              ),
            if (review > 0)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Panel(
                  padding: EdgeInsets.zero,
                  child: Line(
                    icon: Icons.rule_rounded,
                    title: tr('{0} message{1} to look at', [review, review == 1 ? '' : 's']),
                    text: tr('Lemad is not sure what to make of {0}.', [review == 1 ? tr('it') : tr('them')]),
                    last: true,
                    onTap: () => context.go(const ReviewPage()),
                  ),
                ),
              ),
            if (list.isEmpty)
              Empty(
                Icons.sms_rounded,
                tr('No transactions yet'),
                tr('They appear here as soon as your bank sends a message. You can also bring in older ones.'),
                action: tr('Bring in messages'),
                onAction: () => context.go(const DataPage()),
              )
            else
              for (final (i, c) in m.settings.cards.indexed) Enter(order: i + 1, child: cards[c]!()),
          ],
        ),
      ),
    );
  }

  static String _greeting(DateTime d) =>
      d.hour < 12 ? tr('Good morning') : (d.hour < 18 ? tr('Good afternoon') : tr('Good evening'));
}

class _DemoBar extends StatelessWidget {
  const _DemoBar();
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Container(
      padding: const EdgeInsets.fromLTRB(16, 4, 6, 4),
      decoration: BoxDecoration(color: context.hues.tint(context.hues.accent), borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          Expanded(child: Text(tr('These are made-up messages.'), style: context.text.titleSmall)),
          TextButton(onPressed: () => context.still.leaveDemo(), child: Text(tr('Use mine'))),
        ],
      ),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(i, size: 15, color: faint),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelSmall!.copyWith(color: faint),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Amount(v, cents: false, style: context.text.titleMedium!.copyWith(color: white)),
        ],
      ),
    );
    return Press(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Material(
          child: Ink(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [h.hero.$1, h.hero.$2],
              ),
            ),
            child: InkWell(
              onTap: () => context.go(const AccountsPage()),
              child: AnimatedBuilder(
                animation: _c,
                builder: (_, child) => CustomPaint(
                  painter: Guilloche(white.withValues(alpha: .13), Curves.easeOutCubic.transform(_c.value)),
                  child: child,
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        n == 0 ? tr('Available') : tr('Available in {0} account{1}', [n, n == 1 ? '' : 's']),
                        style: context.text.titleSmall!.copyWith(color: faint),
                      ),
                      const SizedBox(height: 6),
                      Amount(m.total, style: context.text.displayMedium!.copyWith(color: white)),
                      const SizedBox(height: 26),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          sum(Icons.south_west_rounded, tr('In, {0}', [m.thisMonth.name]), r.earned),
                          const SizedBox(width: 12),
                          sum(Icons.north_east_rounded, tr('Out'), r.spent),
                          const SizedBox(width: 12),
                          sum(Icons.percent_rounded, tr('Fees'), r.fees),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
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
            child: Column(
              children: [
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(color: h.surface, borderRadius: BorderRadius.circular(19)),
                  child: Glyph(icon, color: h.accent, size: 28),
                ),
                const SizedBox(height: 7),
                Text(
                  name,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelMedium,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          one(Icons.calendar_month_rounded, tr('Calendar'), const CalendarPage()),
          one(Icons.percent_rounded, tr('Fees'), const FeesPage()),
          one(Icons.verified_rounded, tr('Check'), const CheckPage()),
          one(Icons.group_rounded, tr('Together'), const TogetherPage()),
        ],
      ),
    );
  }
}

/// The days of a month, in and out, for a chart.
({List<String> labels, List<String> names, List<double?> earned, List<double?> spent}) daysOf(
  AppModel m,
  MonthReport r,
) {
  final far = r.daysSoFar(m.now);
  final days = [
    for (var i = 0; i < r.month.days; i++) DateTime(r.month.start.year, r.month.start.month, r.month.start.day + i),
  ];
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
    return Column(
      children: [
        Head(tr('In and out'), action: tr('Insights'), onAction: onMore),
        Panel(
          child: Plot(
            kind: PlotKind.bars,
            height: 180,
            labels: d.labels,
            names: d.names,
            series: [Serie(tr('In'), h.inflow, d.earned), Serie(tr('Out'), h.outflow, d.spent, below: true)],
            format: (v) => m.money((v * 100).round(), unit: false),
            brief: (v) => m.brief((v * 100).round()),
            onOpen: (i) => openDay(context, DateTime(r.month.start.year, r.month.start.month, r.month.start.day + i)),
          ),
        ),
      ],
    );
  }
}

class _Accounts extends StatelessWidget {
  const _Accounts();
  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final all = m.openAccounts.take(4).toList();
    return Column(
      children: [
        Head(tr('Accounts'), action: tr('All'), onAction: () => context.go(const AccountsPage())),
        Lines([for (final a in all) AccountLine(a, last: a == all.last)]),
      ],
    );
  }
}

class _Notes extends StatelessWidget {
  const _Notes();
  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final notes = describe(
      m.report(m.thisMonth),
      m.report(m.thisMonth.plus(-1)),
      today: m.now,
      money: (v) => m.money(v, cents: false),
    );
    if (notes.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        Head(tr('What {0} looks like', [m.thisMonth.name])),
        NoteList(notes.take(4).toList()),
      ],
    );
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
      child: Column(
        children: [
          for (final n in notes)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Glyph(iconOf(n.icon), size: 21, color: n.mood > 0 ? h.good : (n.mood < 0 ? h.bad : h.soft)),
                  ),
                  const SizedBox(width: 13),
                  Expanded(child: Text(n.text, style: context.text.bodyMedium)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class BudgetBar extends StatelessWidget {
  const BudgetBar({
    super.key,
    required this.name,
    required this.spent,
    required this.budget,
    this.leading,
    this.onTap,
    this.pace,
  });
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
        child: Row(
          children: [
            if (leading != null) Padding(padding: const EdgeInsets.only(right: 12), child: leading),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(name, style: context.text.titleSmall)),
                      if (over || close)
                        Padding(
                          padding: const EdgeInsets.only(right: 5),
                          child: Icon(
                            over ? Icons.error_rounded : Icons.warning_rounded,
                            size: 15,
                            color: over ? h.bad : h.palette[3],
                          ),
                        ),
                      Text(
                        over
                            ? tr('{0} over', [m.money(spent - budget, cents: false)])
                            : tr('{0} left', [m.money(budget - spent, cents: false)]),
                        style: context.text.titleSmall!.tabular.copyWith(color: over ? h.bad : null),
                      ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  Stack(
                    children: [
                      Meter(share, over ? h.bad : (close ? h.palette[3] : h.accent), height: 9),
                      if (pace != null && pace! < 1)
                        Positioned.fill(
                          child: Align(
                            alignment: Alignment(pace! * 2 - 1, 0),
                            child: Container(width: 2, color: h.ink),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    tr('{0} of {1}', [m.money(spent, cents: false), m.money(budget, cents: false)]),
                    style: context.text.bodySmall!.tabular,
                  ),
                ],
              ),
            ),
          ],
        ),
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
    final set = m.categories.where((c) => (c.budget ?? 0) > 0 && !c.hidden && c.side == Side.expense).toList()
      ..sort((a, b) => ((by[b.id] ?? 0) / b.budget!).compareTo((by[a.id] ?? 0) / a.budget!));
    return Column(
      children: [
        Head(tr('Budget'), action: tr('Change'), onAction: () => context.go(const BudgetsPage())),
        Panel(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: m.settings.budget == null && set.isEmpty
              ? Line(
                  icon: Icons.track_changes_rounded,
                  title: tr('Set a budget'),
                  text: tr('You are told before it runs out.'),
                  last: true,
                  onTap: () => context.go(const BudgetsPage()),
                )
              : Column(
                  children: [
                    if (m.settings.budget case final b?)
                      Padding(padding: const EdgeInsets.fromLTRB(9, 0, 9, 4), child: _Left(r, b)),
                    if (set.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(9, 12, 9, 9),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final c in set.take(MediaQuery.textScalerOf(context).scale(1) > 1.3 ? 3 : 4))
                              Expanded(
                                child: Press(
                                  child: Semantics(
                                    button: true,
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () => editBudget(context, c),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 3),
                                        child: BudgetRing(c, by[c.id] ?? 0),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

/// What has to be paid within a week. There is nothing to see while nothing is due.
class _Bills extends StatelessWidget {
  const _Bills();
  @override
  Widget build(BuildContext context) {
    final m = context.model, soon = m.dues.where((d) => d.days(m.now) <= 7).take(3).toList();
    if (soon.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        Head(tr('Bills soon'), action: tr('All'), onAction: () => context.go(const BillsPage())),
        Lines([for (final d in soon) DueLine(d, last: d == soon.last)]),
      ],
    );
  }
}

/// The nearest goals, if there are any.
class _Goals extends StatelessWidget {
  const _Goals();
  @override
  Widget build(BuildContext context) {
    final open = context.model.goals.where((p) => !p.done).take(2).toList();
    if (open.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        Head(tr('Goals'), action: tr('All'), onAction: () => context.go(const GoalsPage())),
        Lines([for (final p in open) GoalTile(p, last: p == open.last)]),
      ],
    );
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
    final left = budget - r.totals.spent,
        days = r.month.days - r.daysSoFar(m.now) + 1,
        pace = 1 - r.daysSoFar(m.now) / r.month.days;
    final share = left / budget, over = left < 0;
    final say = over
        ? tr('The budget of {0} is used up.', [m.money(budget, cents: false)])
        : tr('{0} a day for {1}. {2}', [
            m.money(left ~/ days, cents: false),
            days == 1 ? tr('today') : tr('the next {0} days', [days]),
            share >= pace ? tr('Ahead of an even pace.') : tr('Faster than an even pace.'),
          ]);
    return Tank(
      level: share,
      pace: pace > 0 && !over ? pace : null,
      color: over ? h.bad : (share < .2 ? h.palette[3] : h.accent),
      height: 104 + MediaQuery.textScalerOf(context).scale(40),
      onTap: () => context.go(const BudgetsPage()),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (over || share < .2)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Icon(over ? Icons.error_rounded : Icons.warning_rounded, size: 17, color: h.ink),
                ),
              Expanded(
                child: Text(
                  over ? tr('Over the budget by') : tr('Left in {0}', [r.month.name]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelMedium,
                ),
              ),
            ],
          ),
          Amount(
            left.abs(),
            cents: false,
            style: context.text.headlineMedium!.copyWith(fontFamily: context.text.bodyLarge!.fontFamily),
          ),
          const Spacer(),
          Text(
            say,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.text.bodySmall!.copyWith(color: h.ink),
          ),
        ],
      ),
    );
  }
}

class _Categories extends StatelessWidget {
  const _Categories({required this.onMore});
  final VoidCallback onMore;
  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues, r = m.report(m.thisMonth);
    final all = [
      for (final s in r.categories(Side.expense))
        Part(s.of.label, s.amount, h.palette[s.of.color], icon: iconOf(s.of.icon), id: s.of.id, count: s.count),
    ];
    if (all.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        Head(tr('Where it went'), action: tr('More'), onAction: onMore),
        Panel(
          child: Ranking(
            parts: all.take(5).toList(),
            total: r.totals.spent,
            money: (v) => m.money(v, unit: false),
            onOpen: (p) => openFiltered(context, Filter(month: r.month, category: p.id)),
          ),
        ),
      ],
    );
  }
}

class _Recent extends StatelessWidget {
  const _Recent({required this.onMore});
  final VoidCallback onMore;
  @override
  Widget build(BuildContext context) {
    final list = context.model.ledger.txns.take(6).toList();
    return Column(
      children: [
        Head(tr('Latest'), action: tr('All activity'), onAction: onMore),
        Lines([for (final t in list) TxnTile(t, showDay: true, last: t == list.last)]),
      ],
    );
  }
}
