import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:lemad_engine/lemad_engine.dart';
import 'package:material_ui/material_ui.dart' hide Flow;

import '../data/model.dart';
import 'charts.dart';
import 'home.dart';
import 'icons.dart';
import 'parts.dart';
import 'theme.dart';
import 'txns.dart';

/// Each day of a month: what came, what went, and what is still to be expected.
class CalendarPage extends StatefulWidget {
  const CalendarPage({super.key});
  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  Month? _month;
  int _way = 1;

  void _go(Month x) {
    final m = context.still;
    if (x.index < m.firstMonth.index || x.index > m.thisMonth.index + 1) return;
    HapticFeedback.selectionClick();
    setState(() {
      _way = x.index >= (_month ?? m.thisMonth).index ? 1 : -1;
      _month = x;
    });
  }

  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues, today = dayOf(m.now);
    var month = _month ?? m.thisMonth;
    if (month.kind != m.settings.calendar) month = m.monthOf(month.start);
    final r = m.report(month), d = daysOf(m, r);
    final due = <DateTime, List<Regular>>{};
    for (final x in regulars(m.ledger.txns, m.now)) {
      (due[dayOf(x.next)] ??= []).add(x);
    }
    final lead = month.start.weekday - 1;
    var most = 1;
    for (final x in r.byDay) {
      most = [most, x.spent, x.earned].reduce((a, b) => a > b ? a : b);
    }
    DateTime at(int i) => DateTime(month.start.year, month.start.month, month.start.day + i);

    final scale = MediaQuery.textScalerOf(context), tall = 9 + scale.scale(40);
    Widget cell(int i) {
      if (i < 0 || i >= month.days) return SizedBox(height: tall + 3);
      final day = at(i), x = r.byDay[i], coming = due[day], future = day.isAfter(today);
      // The more money moved, the stronger the colour. A square root, so that a small day can still be seen beside the rent.
      Color? wash(int v, Color c) => v == 0 ? null : h.tint(c, .13 + .3 * math.sqrt(v / most));
      final came = wash(x.earned, h.inflow), went = wash(x.spent, h.outflow);
      final plain = future ? h.surface.withValues(alpha: 0) : h.surface;
      final small = context.text.labelSmall!.tabular.copyWith(
        fontSize: 10.5,
        height: 1.15,
        letterSpacing: 0,
        color: h.ink,
      );
      Widget sum(String text) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(text, maxLines: 1, style: small),
        ),
      );
      return Semantics(
        button: true,
        label:
            '${dayName(m, day)}. ${x.count == 0 ? tr('Nothing') : tr('{0} in, {1} out', [m.money(x.earned), m.money(x.spent)])}${coming == null ? '' : tr('. {0} expected', [coming.map((c) => c.name).join(', ')])}',
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            HapticFeedback.selectionClick();
            context.sheet<void>(DaySheet(day));
          },
          child: Press(
            depth: .1,
            child: AnimatedContainer(
              duration: context.ms(320),
              curve: Curves.easeOutCubic,
              height: tall,
              margin: const EdgeInsets.all(1.5),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  stops: const [.35, .65],
                  colors: [came ?? went ?? plain, went ?? came ?? plain],
                ),
                borderRadius: BorderRadius.circular(11),
                border: Border.all(
                  color: day == today ? h.accent : (future ? h.line.withValues(alpha: .6) : Colors.transparent),
                  width: day == today ? 2 : 1,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    spacing: 4,
                    children: [
                      Text(
                        d.labels[i],
                        style: context.text.labelMedium!.tabular.copyWith(color: future ? h.soft : h.ink, height: 1.2),
                      ),
                      if (coming != null)
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: h.accent, width: 1.6),
                          ),
                        ),
                    ],
                  ),
                  if (x.earned > 0) sum('+${m.brief(x.earned)}'),
                  if (x.spent > 0) sum('−${m.brief(x.spent)}'),
                  if (x.earned == 0 && x.spent == 0 && coming != null)
                    sum('${coming.first.last.incoming ? '+' : '−'}${m.brief(coming.first.amount)}?'),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final later = [for (final l in due.values) ...l]..sort((a, b) => a.next.compareTo(b.next));
    final weeks = ((lead + month.days) / 7).ceil();

    return Page2(
      title: tr('Calendar'),
      actions: [if (month != m.thisMonth) TextButton(onPressed: () => _go(m.thisMonth), child: Text(tr('Today')))],
      children: [
        Row(
          children: [
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () async {
                  final x = await pickMonth(context, month);
                  if (x != null) _go(x);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                  child: Text(month.label, style: context.text.titleLarge),
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.chevron_left_rounded),
              tooltip: tr('Month before'),
              onPressed: month.index > m.firstMonth.index ? () => _go(month.plus(-1)) : null,
            ),
            IconButton(
              icon: const Icon(Icons.chevron_right_rounded),
              tooltip: tr('Next month'),
              onPressed: month.index <= m.thisMonth.index ? () => _go(month.plus(1)) : null,
            ),
          ],
        ),
        GestureDetector(
          onHorizontalDragEnd: (e) {
            final v = e.primaryVelocity ?? 0;
            if (v.abs() > 150) _go(month.plus(v < 0 ? 1 : -1));
          },
          child: Column(
            children: [
              Row(
                children: [
                  for (final x in [tr('Mon'), tr('Tue'), tr('Wed'), tr('Thu'), tr('Fri'), tr('Sat'), tr('Sun')])
                    Expanded(
                      child: Center(child: Text(x, style: context.text.labelSmall)),
                    ),
                ],
              ),
              const SizedBox(height: 3),
              Grow(
                child: AnimatedSwitcher(
                  duration: context.ms(380),
                  switchInCurve: Curves.easeOutQuint,
                  switchOutCurve: Curves.easeInQuint,
                  layoutBuilder: (now, before) => Stack(alignment: Alignment.topCenter, children: [...before, ?now]),
                  transitionBuilder: (child, a) => SlideTransition(
                    position: Tween(
                      begin: Offset((child.key == ValueKey(month) ? 1 : -1) * _way * .35, 0),
                      end: Offset.zero,
                    ).animate(a),
                    child: FadeTransition(opacity: a, child: child),
                  ),
                  child: Column(
                    key: ValueKey(month),
                    children: [
                      for (var w = 0; w < weeks; w++)
                        Row(children: [for (var i = 0; i < 7; i++) Expanded(child: cell(w * 7 + i - lead))]),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Sums(r.totals),
        if (later.isNotEmpty) ...[
          Head(
            tr('Every month'),
            padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
            trailing: Row(
              children: [
                Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: h.accent, width: 1.6),
                  ),
                ),
                const SizedBox(width: 6),
                Text(tr('Expected'), style: context.text.labelSmall),
              ],
            ),
          ),
          Lines([for (final x in later) _Expected(x, last: x == later.last)]),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
            child: Text(
              tr(
                'These came or went at about the same day for three months or more. The next date is a guess from the last one.',
              ),
              style: context.text.bodySmall,
            ),
          ),
        ],
      ],
    );
  }
}

/// In, out and fees, each on its colour.
class Sums extends StatelessWidget {
  const Sums(this.t, {super.key});
  final Totals t;
  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues;
    return Row(
      spacing: 8,
      children: [
        for (final (name, v, c) in [
          (tr('In'), t.earned, h.inflow),
          (tr('Out'), t.spent, h.outflow),
          (tr('Fees'), t.fees, h.fees),
        ])
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(color: h.tint(c, v == 0 ? .06 : .2), borderRadius: BorderRadius.circular(14)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: context.text.labelMedium),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      m.money(v, unit: false, cents: v < 100000 ? null : false),
                      style: context.text.titleMedium!.w(650).tabular,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// One day: its sums, where the money went, and each transaction.
class DaySheet extends StatefulWidget {
  const DaySheet(this.day, {super.key});
  final DateTime day;
  @override
  State<DaySheet> createState() => _DaySheetState();
}

class _DaySheetState extends State<DaySheet> {
  late DateTime _day = widget.day;

  void _move(int by) {
    HapticFeedback.selectionClick();
    setState(() => _day = DateTime(_day.year, _day.month, _day.day + by));
  }

  /// What the day was like beside the other days of its month.
  String _about(AppModel m, Totals t, DateTime today) {
    if (_day.isAfter(today)) return tr('Still to come.');
    if (t.count == 0) return tr('No money moved on this day.');
    if (t.spent == 0) {
      return t.earned > 0 ? tr('Money came in and none went out.') : tr('Only moves between your own accounts.');
    }
    final month = m.monthOf(_day), all = m.report(month).byDay;
    final days = [
      for (var i = 0; i < all.length; i++)
        if (!DateTime(month.start.year, month.start.month, month.start.day + i).isAfter(today)) all[i].spent,
    ]..sort();
    if (days.length >= 5 && t.spent == days.last) return tr('The day you spent the most in {0}.', [month.name]);
    final mean = days.fold(0, (a, b) => a + b) ~/ days.length;
    if (mean == 0) return '';
    final x = t.spent / mean;
    return tr('Your average day in {0} is {1}. This one was {2}.', [
      month.name,
      m.money(mean, cents: false),
      x >= 1.95
          ? tr('{0} times that', [x.toStringAsFixed(x >= 10 ? 0 : 1)])
          : (x > 1.1
                ? tr('{0}% more', [((x - 1) * 100).round()])
                : (x < .9 ? tr('{0}% less', [((1 - x) * 100).round()]) : tr('about the same'))),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues, today = dayOf(m.now);
    final list = m.ledger.txns.where((t) => dayOf(t.date) == _day).toList();
    final sums = Totals();
    list.forEach(sums.add);
    final coming = regulars(m.ledger.txns, m.now).where((x) => dayOf(x.next) == _day).toList();
    final by = <Category, int>{};
    for (final t in list.where((t) => t.counts && t.spent > 0)) {
      by.update(t.category, (v) => v + t.spent, ifAbsent: () => t.spent);
    }
    final cats = by.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final about = _about(m, sums, today);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(dayName(m, _day), style: context.text.headlineSmall)),
            IconButton(
              icon: const Icon(Icons.chevron_left_rounded),
              tooltip: tr('Day before'),
              onPressed: _day.isAfter(m.firstMonth.start) ? () => _move(-1) : null,
            ),
            IconButton(
              icon: const Icon(Icons.chevron_right_rounded),
              tooltip: tr('Next day'),
              onPressed: daysBetween(today, _day) < 40 ? () => _move(1) : null,
            ),
          ],
        ),
        Grow(
          child: Column(
            key: ValueKey(_day),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (about.isNotEmpty) Text(about, style: context.text.bodyMedium!.copyWith(color: h.soft)),
              const SizedBox(height: 14),
              if (list.isNotEmpty) Sums(sums),
              for (final x in coming) _Expected(x, last: true),
              if (cats.length > 1) ...[
                Head(tr('Where it went'), padding: EdgeInsets.fromLTRB(0, 20, 0, 10)),
                Ranking(
                  parts: [
                    for (final MapEntry(key: c, value: v) in cats)
                      Part(c.label, v, h.palette[c.color], icon: iconOf(c.icon), id: c.id),
                  ],
                  money: (v) => m.money(v, unit: false, cents: false),
                ),
              ],
              if (list.isNotEmpty) ...[
                Head(
                  tr('{0} transaction{1}', [list.length, list.length == 1 ? '' : 's']),
                  padding: const EdgeInsets.fromLTRB(0, 20, 0, 4),
                ),
                for (final t in list) TxnTile(t, last: t == list.last),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Expected extends StatelessWidget {
  const _Expected(this.x, {this.last = false});
  final Regular x;
  final bool last;
  @override
  Widget build(BuildContext context) {
    final m = context.model, days = daysBetween(m.now, x.next);
    final when = days == 0
        ? tr('today')
        : (days == 1
              ? tr('tomorrow')
              : (days > 0 ? tr('in {0} days', [days]) : tr('{0} day{1} late', [-days, days == -1 ? '' : 's'])));
    return Line(
      leading: CategoryBadge(x.last.category),
      title: x.name,
      text: tr('{0}, {1}. {2} months in a row.', [dayLabel(x.next, m.settings.calendar), when, x.months]),
      value: m.money(x.last.incoming ? x.amount : -x.amount, sign: true, unit: false, cents: false),
      last: last,
      onTap: () => openTxn(context, x.last.id),
    );
  }
}
