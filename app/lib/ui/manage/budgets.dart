import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:lemad_engine/lemad_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/model.dart';
import '../charts.dart';
import '../live.dart';
import '../parts.dart';
import '../theme.dart';
import '../txns.dart' show readAmount;

/// The months before this one, the oldest first, from the first that has something in it.
List<Month> _before(AppModel m, int n) {
  final all = m.ledger.txns;
  if (all.isEmpty) return const [];
  final first = all.map((t) => t.date).reduce((a, b) => a.isBefore(b) ? a : b);
  return [
    for (var i = -n; i < 0; i++)
      if (m.thisMonth.plus(i) case final x when x.end.isAfter(first)) x,
  ];
}

int _spent(AppModel m, Month month, Category? c) {
  final r = m.report(month);
  if (c == null) return r.totals.spent;
  for (final s in r.categories(Side.expense)) {
    if (s.of.id == c.id) return s.amount;
  }
  return 0;
}

/// What a budget could be: the average of up to three months before, rounded up to something easy to remember.
int? suggestBudget(AppModel m, Category? c) {
  var months = _before(m, 3);
  // The first month is often only a part of one.
  if (months.length > 1 && m.report(months.first).txns.isNotEmpty) {
    final first = m.report(months.first).txns.map((t) => t.date).reduce((a, b) => a.isBefore(b) ? a : b);
    if (_before(m, 4).length == months.length && daysBetween(months.first.start, first) > 7) months = months.sublist(1);
  }
  if (months.isEmpty) return null;
  final mean = months.fold(0, (n, x) => n + _spent(m, x, c)) / months.length / 100;
  if (mean < 1) return null;
  final step = mean < 500
      ? 50
      : mean < 5000
      ? 100
      : mean < 50000
      ? 500
      : 1000;
  return (mean / step).ceil() * step * 100;
}

/// Fine, close to the end, or over it. Always with a sign, never by colour alone.
(Color, IconData?) budgetMood(Hues h, Color fine, int spent, int budget) => spent > budget
    ? (h.bad, Icons.error_rounded)
    : spent * 10 >= budget * 8
    ? (h.palette[3], Icons.warning_rounded)
    : (fine, null);

/// A category with a ring around it that closes as its budget is spent.
class BudgetRing extends StatelessWidget {
  const BudgetRing(this.c, this.spent, {super.key, this.size = 58});
  final Category c;
  final int spent;
  final double size;
  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues;
    final left = c.budget! - spent;
    final (color, sign) = budgetMood(h, h.palette[c.color], spent, c.budget!);
    return Column(
      children: [
        SizedBox.square(
          dimension: size,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: (spent / c.budget!).clamp(0, 1)),
            duration: context.ms(1000),
            curve: Curves.easeOutCubic,
            builder: (_, t, child) => CustomPaint(
              painter: _DialPainter(t, null, color, h, width: 4.5, sweep: 2 * math.pi),
              child: child,
            ),
            child: Center(child: CategoryBadge(c, size: size - 18)),
          ),
        ),
        const SizedBox(height: 7),
        Text(
          c.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: context.text.labelMedium,
        ),
        Text.rich(
          TextSpan(
            children: [
              if (sign != null)
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 3),
                    child: Icon(sign, size: 12, color: color),
                  ),
                ),
              TextSpan(text: left < 0 ? tr('{0} over', [m.brief(-left)]) : tr('{0} left', [m.brief(left)])),
            ],
          ),
          textAlign: TextAlign.center,
          style: context.text.bodySmall!.tabular,
        ),
      ],
    );
  }
}

class _DialPainter extends CustomPainter {
  _DialPainter(this.share, this.pace, this.color, this.hues, {required this.width, required this.sweep});
  final double share, width, sweep;

  /// How much of the month has passed.
  final double? pace;
  final Color color;
  final Hues hues;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2 - width / 2;
    final c = Offset(size.width / 2, size.width / 2), box = Rect.fromCircle(center: c, radius: r);
    final from = sweep >= 2 * math.pi ? -math.pi / 2 : -math.pi / 2 - sweep / 2;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(box, from, sweep, false, line..color = hues.raised);
    if (share > 0) {
      canvas.drawArc(
        box,
        from,
        math.max(.02, sweep * share),
        false,
        line
          ..shader = SweepGradient(
            colors: [Color.lerp(color, hues.surface, .4)!, color],
            endAngle: math.max(.05, sweep * share),
            transform: GradientRotation(from - .12),
          ).createShader(box),
      );
    }
    if (pace case final p?) {
      final a = from + sweep * p, d = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(
        c + d * (r - width * .9),
        c + d * (r + width * .5),
        Paint()
          ..color = hues.ink
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_DialPainter o) => o.share != share || o.pace != pace || o.color != color || o.hues != hues;
}

class BudgetsPage extends StatelessWidget {
  const BudgetsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final m = context.model, r = m.report(m.thisMonth);
    final by = {for (final s in r.categories(Side.expense)) s.of.id: s.amount};
    final all = m.categories.where((c) => c.side == Side.expense && !c.hidden).toList();
    double used(Category c) => (by[c.id] ?? 0) / c.budget!;
    final having = all.where((c) => (c.budget ?? 0) > 0).toList()..sort((a, b) => used(b).compareTo(used(a)));
    final without = all.where((c) => (c.budget ?? 0) <= 0).toList()
      ..sort((a, b) => (by[b.id] ?? 0).compareTo(by[a.id] ?? 0));
    final sum = having.fold(0, (n, c) => n + c.budget!), total = m.settings.budget;
    final ideas = {for (final c in without) c: ?suggestBudget(m, c)};
    return Page2(
      title: tr('Budgets'),
      children: [
        if (total != null && total > 0) ...[
          _Dial(r, total),
          const SizedBox(height: 12),
          _Course(r, total),
        ] else
          const _First(),
        if (having.isNotEmpty) ...[
          Head(tr('By category')),
          LayoutBuilder(
            builder: (context, box) {
              final least = 118 + MediaQuery.textScalerOf(context).scale(40);
              final n = (box.maxWidth / least).floor().clamp(1, 4);
              final w = (box.maxWidth - 12 * (n - 1)) / n;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final (i, c) in having.indexed)
                    SizedBox(
                      width: w,
                      child: Pop(order: i, child: _Glass(c, by[c.id] ?? 0, r)),
                    ),
                ],
              );
            },
          ),
          if (total != null && sum > total)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
              child: Text(
                tr('Together they allow {0}, which is {1} more than the budget for everything.', [
                  m.money(sum, cents: false),
                  m.money(sum - total, cents: false),
                ]),
                style: context.text.bodySmall,
              ),
            ),
        ],
        if (without.isNotEmpty) Head(tr('Without a budget')),
        if (ideas.length > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Panel(
              padding: EdgeInsets.zero,
              child: Line(
                icon: Icons.auto_awesome_rounded,
                title: tr('Let Lemad suggest budgets'),
                text: tr('From what you spent in the last months'),
                last: true,
                onTap: () => context.sheet<void>(_Ideas(ideas)),
              ),
            ),
          ),
        if (without.isNotEmpty)
          Lines([
            for (final c in without)
              Line(
                leading: CategoryBadge(c, size: 36),
                title: c.label,
                value: by[c.id] == null ? null : m.money(by[c.id]!, cents: false),
                last: c == without.last,
                onTap: () => editBudget(context, c),
              ),
          ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 0),
          child: Text(tr('You are told at 80% and when a budget is used up.'), style: context.text.bodySmall),
        ),
      ],
    );
  }
}

/// Before there is a budget for everything.
class _First extends StatelessWidget {
  const _First();
  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues, idea = suggestBudget(m, null);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: SizedBox(
              width: 128,
              height: 112,
              child: CustomPaint(
                painter: _DialPainter(.62, .5, h.accent, h, width: 13, sweep: _Dial.sweep),
                child: Center(child: Icon(Icons.track_changes_rounded, size: 36, color: h.accent)),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(tr('How much may a month cost?'), textAlign: TextAlign.center, style: context.text.titleLarge),
          const SizedBox(height: 4),
          Text(
            idea == null
                ? tr('Set an amount, and see each day what is left of it.')
                : tr('Lately it was about {0}. Set an amount, and see each day what is left of it.', [
                    m.money(idea, cents: false),
                  ]),
            textAlign: TextAlign.center,
            style: context.text.bodyMedium!.copyWith(color: h.soft),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: () => editBudget(context, null), child: Text(tr('Set a budget'))),
        ],
      ),
    );
  }
}

/// The month as a dial: how far the budget is used, with a mark for how far the month is.
class _Dial extends StatelessWidget {
  const _Dial(this.r, this.budget);
  final MonthReport r;
  final int budget;
  static const sweep = math.pi * 1.5;

  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues;
    final spent = r.totals.spent, left = budget - spent, over = left < 0;
    final day = r.daysSoFar(m.now), days = r.month.days - day + 1, pace = day / r.month.days;
    final (color, sign) = budgetMood(h, h.accent, spent, budget);
    final size = (190 + MediaQuery.textScalerOf(context).scale(40)).clamp(0.0, 290.0);
    final fact = [
      (tr('Spent'), m.money(spent, cents: false)),
      (tr('For each day'), over ? '–' : m.money(left ~/ days, cents: false)),
      (tr('Days to go'), '$days'),
    ];
    return Panel(
      onTap: () => editBudget(context, null),
      child: Column(
        children: [
          SizedBox(
            width: size,
            // The open part of the dial needs no room.
            height: size * .9,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: (spent / budget).clamp(0, 1)),
              duration: context.ms(1300),
              curve: Curves.easeOutCubic,
              builder: (_, t, child) => CustomPaint(
                painter: _DialPainter(t, pace < 1 ? pace : null, color, h, width: 17, sweep: sweep),
                child: child,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(32, 34, 32, 8),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    children: [
                      Text(
                        over ? tr('Over the budget by') : tr('Left in {0}', [r.month.name]),
                        style: context.text.labelMedium!.copyWith(color: h.soft),
                      ),
                      Amount(
                        left.abs(),
                        cents: false,
                        style: context.text.headlineLarge!.copyWith(fontFamily: context.text.bodyLarge!.fontFamily),
                      ),
                      Text(tr('of {0}', [m.money(budget, cents: false)]), style: context.text.bodySmall!.tabular),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            sign ?? (spent / budget <= pace ? Icons.check_circle_rounded : Icons.speed_rounded),
                            size: 16,
                            color: sign == null ? h.soft : color,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            over
                                ? tr('Used up')
                                : spent / budget <= pace
                                ? tr('On track')
                                : tr('A bit fast'),
                            style: context.text.labelLarge,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, f) in fact.indexed) ...[
                if (i > 0) const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(f.$2, style: context.text.titleMedium!.tabular),
                      ),
                      Text(f.$1, textAlign: TextAlign.center, style: context.text.bodySmall),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// How the spending of the month grew, next to a line that would use the budget evenly.
class _Course extends StatelessWidget {
  const _Course(this.r, this.budget);
  final MonthReport r;
  final int budget;

  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues, n = r.month.days, day = r.daysSoFar(m.now);
    var sum = 0;
    final so = [for (var i = 0; i < n; i++) i < day ? (sum += r.byDay[i].spent) / 100 : null];
    // The first days say nothing about the others.
    final end = day < 5 || day >= n ? null : expectedSpending(r, m.report(r.month.plus(-1)), day);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('How the month runs'), style: context.text.titleMedium),
          if (end != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                end <= budget
                    ? tr('If the rest goes as usual, {0} ends at about {1}. That is within the budget.', [
                        r.month.name,
                        m.brief(end),
                      ])
                    : tr('If the rest goes as usual, {0} ends at about {1}. That is {2} too much.', [
                        r.month.name,
                        m.brief(end),
                        m.brief(end - budget),
                      ]),
                style: context.text.bodyMedium!.copyWith(color: h.soft),
              ),
            ),
          const SizedBox(height: 14),
          Plot(
            kind: PlotKind.area,
            height: 170,
            every: 5,
            labels: [for (var i = 0; i < n; i++) '${i + 1}'],
            names: [
              for (var i = 0; i < n; i++)
                dayLabel(DateTime(r.month.start.year, r.month.start.month, r.month.start.day + i), m.settings.calendar),
            ],
            series: [
              Serie(tr('Spent'), h.accent, so),
              Serie(tr('Even pace'), h.soft, [for (var i = 0; i < n; i++) budget * (i + 1) / n / 100], dashed: true),
            ],
            format: (v) => m.money((v * 100).round(), unit: false, cents: false),
            brief: (v) => m.brief((v * 100).round()),
          ),
        ],
      ),
    );
  }
}

/// What is left for a category, as water in a glass.
class _Glass extends StatelessWidget {
  const _Glass(this.c, this.spent, this.r);
  final Category c;
  final int spent;
  final MonthReport r;

  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues, budget = c.budget!, left = budget - spent;
    final (color, sign) = budgetMood(h, h.palette[c.color], spent, budget);
    final pace = 1 - r.daysSoFar(m.now) / r.month.days;
    final say = left < 0
        ? tr('{0} over', [m.money(-left, cents: false)])
        : tr('{0} left', [m.money(left, cents: false)]);
    final of = tr('of {0}', [m.money(budget, cents: false)]);
    return Press(
      child: Semantics(
        button: true,
        child: ColoredBox(
          color: Colors.transparent,
          child: Tank(
            level: left / budget,
            pace: pace > 0 && left > 0 ? pace : null,
            color: color,
            height: 88 + MediaQuery.textScalerOf(context).scale(66),
            onTap: () => editBudget(context, c),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CategoryBadge(c, size: 34),
                    const Spacer(),
                    if (sign != null) Icon(sign, size: 19, color: h.ink),
                  ],
                ),
                const Spacer(),
                Text(c.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.labelLarge),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(say, style: context.text.titleMedium!.tabular),
                ),
                Text(
                  of,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall!.tabular.copyWith(color: h.ink.withValues(alpha: .75)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Sets the budget of a category, or the one for everything if [c] is null.
Future<void> editBudget(BuildContext context, Category? c) => context.sheet<void>(_Edit(c));

class _Edit extends StatefulWidget {
  const _Edit(this.c);
  final Category? c;
  @override
  State<_Edit> createState() => _EditState();
}

class _EditState extends State<_Edit> {
  late final int? _old = widget.c == null ? context.still.settings.budget : widget.c!.budget;
  late final _text = TextEditingController(text: _old == null ? '' : _digits(_old));
  static String _digits(int v) => AppModel.digits(v, cents: v % 100 != 0);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save(int? v) async {
    final m = context.still, c = widget.c;
    Navigator.pop(context);
    if (c == null) {
      await m.save((s) => s.budget = v);
    } else {
      await m.putCategory(v == null ? c.copyWith(noBudget: true) : c.copyWith(budget: v));
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues, c = widget.c;
    final typed = readAmount(_text.text.isEmpty ? '0' : _text.text);
    final ok = typed != null && typed > 0;
    final months = [..._before(m, 5), m.thisMonth];
    final idea = suggestBudget(m, c);
    final last = months.length < 2 ? 0 : _spent(m, months[months.length - 2], c);
    final offers = {
      ?idea: tr('Usual: {0}', [m.brief(idea)]),
      if (idea != null && idea >= 100000)
        (idea * .9 / 5000).round() * 5000: tr('Save a tenth: {0}', [m.brief((idea * .9 / 5000).round() * 5000)]),
      if (last > 0) (last / 100).ceil() * 100: tr('Last month: {0}', [m.brief(last)]),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (c != null) ...[CategoryBadge(c), const SizedBox(width: 12)],
            Expanded(
              child: Text(
                c == null ? tr('Budget for everything') : tr('Budget for {0}', [c.label]),
                style: context.text.headlineSmall,
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        _Months(
          labels: [for (final x in months) x.short],
          values: [for (final x in months) _spent(m, x, c)],
          budget: ok ? typed : null,
          color: c == null ? h.accent : h.palette[c.color],
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _text,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: context.text.headlineSmall!.tabular,
          decoration: InputDecoration(hintText: tr('Amount for a month')),
          onChanged: (_) => setState(() {}),
        ),
        if (offers.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final MapEntry(key: v, value: name) in offers.entries)
                  Pill(
                    name,
                    on: typed == v,
                    ground: h.raised,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _text.text = _digits(v));
                    },
                  ),
              ],
            ),
          ),
        const SizedBox(height: 20),
        Row(
          spacing: 10,
          children: [
            if (_old != null)
              Expanded(
                child: OutlinedButton(onPressed: () => _save(null), child: Text(tr('No budget'))),
              ),
            Expanded(
              child: FilledButton(onPressed: ok ? () => _save(typed) : null, child: Text(tr('Save'))),
            ),
          ],
        ),
      ],
    );
  }
}

/// What the last months cost, with the budget as a line that moves while it is typed.
class _Months extends StatelessWidget {
  const _Months({required this.labels, required this.values, required this.budget, required this.color});
  final List<String> labels;
  final List<int> values;
  final int? budget;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues;
    const high = 104.0;
    final top = math.max(1, math.max(values.reduce(math.max), budget ?? 0));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (final v in values)
              Expanded(
                child: Text(
                  v == 0 ? '–' : m.brief(v),
                  maxLines: 1,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.fade,
                  softWrap: false,
                  style: context.text.labelSmall!.tabular.copyWith(color: h.soft),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: high,
          child: Stack(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final v in values)
                    Expanded(
                      child: Center(
                        heightFactor: 1,
                        child: AnimatedContainer(
                          duration: context.ms(380),
                          curve: Curves.easeOutCubic,
                          width: 22,
                          height: math.max(3, high * v / top),
                          decoration: BoxDecoration(
                            color: budget != null && v > budget! ? h.bad : color,
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              if (budget != null)
                AnimatedPositioned(
                  duration: context.ms(380),
                  curve: Curves.easeOutCubic,
                  left: 0,
                  right: 0,
                  bottom: (high * budget! / top).clamp(0, high - 2),
                  child: Container(height: 2, color: h.ink.withValues(alpha: .7)),
                ),
            ],
          ),
        ),
        Container(height: 1, color: h.line),
        const SizedBox(height: 5),
        Row(
          children: [
            for (final l in labels)
              Expanded(
                child: Text(
                  l,
                  textAlign: TextAlign.center,
                  style: context.text.labelSmall!.copyWith(color: h.soft),
                ),
              ),
          ],
        ),
        if (budget != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(switch ((values.length - 1, values.take(values.length - 1).where((v) => v <= budget!).length)) {
              (0, _) => tr('The line is your budget.'),
              (final n, final k) => tr(
                'The line is your budget. It would have been enough in {0} of {1} months before.',
                [k, n],
              ),
            }, style: context.text.bodySmall),
          ),
      ],
    );
  }
}

/// Amounts for several categories, to be taken at once.
class _Ideas extends StatefulWidget {
  const _Ideas(this.all);
  final Map<Category, int> all;
  @override
  State<_Ideas> createState() => _IdeasState();
}

class _IdeasState extends State<_Ideas> {
  late final _on = {...widget.all.keys};

  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(tr('Suggested budgets'), style: context.text.headlineSmall),
        const SizedBox(height: 4),
        Text(
          tr('A little above what you spent in a usual month. You can change each one later.'),
          style: context.text.bodyMedium!.copyWith(color: h.soft),
        ),
        const SizedBox(height: 10),
        for (final MapEntry(key: c, value: v) in widget.all.entries)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _on.contains(c),
            onChanged: (on) => setState(() => on! ? _on.add(c) : _on.remove(c)),
            secondary: CategoryBadge(c, size: 36),
            title: Text(c.label, style: context.text.titleSmall),
            subtitle: Text(m.money(v, cents: false), style: context.text.bodyMedium!.tabular),
          ),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: _on.isEmpty
              ? null
              : () async {
                  Navigator.pop(context);
                  for (final c in _on) {
                    await m.putCategory(c.copyWith(budget: widget.all[c]));
                  }
                },
          child: Text(tr('Use {0}', [_on.length])),
        ),
      ],
    );
  }
}
