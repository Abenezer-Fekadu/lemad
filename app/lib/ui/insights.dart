import 'package:material_ui/material_ui.dart' hide Flow;
import 'package:lemad_engine/lemad_engine.dart';

import 'activity.dart';
import 'charts.dart';
import 'fees.dart';
import 'home.dart';
import 'icons.dart';
import 'live.dart';
import 'parts.dart';
import 'report.dart';
import 'theme.dart';

class InsightsPage extends StatefulWidget {
  const InsightsPage({super.key});
  @override
  State<InsightsPage> createState() => _InsightsPageState();
}

class _InsightsPageState extends State<InsightsPage> {
  Month? _month;
  Side _side = Side.expense;
  String _long = 'bars', _habit = 'days';

  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues;
    var month = _month ?? m.thisMonth;
    if (month.kind != m.settings.calendar) month = m.monthOf(month.start);
    final r = m.report(month), before = m.report(month.plus(-1));
    final far = r.daysSoFar(m.now);

    Widget head = Padding(
      padding: EdgeInsets.fromLTRB(0, MediaQuery.paddingOf(context).top + 8, 0, 4),
      child: MonthBar(month: month, onMonth: (x) => setState(() => _month = x)),
    );
    if (m.ledger.txns.isEmpty) {
      return Wide(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          children: [
            head,
            Empty(
              Icons.insights_rounded,
              tr('Nothing to show yet'),
              tr('Your habits appear here once there are transactions.'),
            ),
          ],
        ),
      );
    }

    String change(int now, int was) {
      if (was == 0) return '';
      final p = ((now - was) / was * 100).round();
      return p == 0
          ? tr('as in {0}', [before.month.name])
          : tr('{0}{1}% on {2}', [p > 0 ? '+' : '−', p.abs(), before.month.name]);
    }

    // Of the month before, only as many days as this one has had.
    final cut = month.has(m.now) ? far : before.month.days;
    int until(int Function(Totals) f) => before.byDay.take(cut).fold(0, (s, d) => s + f(d));
    Widget tile(String name, int v, Color c, String note, {Filter? open, Widget? go}) => Expanded(
      child: Panel(
        padding: const EdgeInsets.all(14),
        onTap: go != null ? () => context.go<void>(go) : (open == null ? null : () => openFiltered(context, open)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3)),
                ),
                const SizedBox(width: 6),
                Text(name, style: context.text.labelSmall),
              ],
            ),
            const SizedBox(height: 5),
            Amount(
              v,
              cents: false,
              style: context.text.titleLarge!.copyWith(fontFamily: context.text.bodyLarge!.fontFamily),
            ),
            Text(
              note.isEmpty ? ' ' : note,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: context.text.labelSmall,
            ),
          ],
        ),
      ),
    );

    final slices = r.categories(_side);
    final parts = [
      for (final s in slices)
        Part(s.of.label, s.amount, h.palette[s.of.color], icon: iconOf(s.of.icon), id: s.of.id, count: s.count),
    ];
    final notes = describe(r, before, today: m.now, money: (v) => m.money(v, cents: false));
    // Money that came in has no river of its own: it is where the river begins.
    final split = _side == Side.income && m.settings.split == 'river' ? 'donut' : m.settings.split;
    final came = [
      for (final s in r.categories(Side.income))
        Part(s.of.label, s.amount, h.palette[s.of.color], icon: iconOf(s.of.icon), id: s.of.id),
    ];
    final kept = r.totals.earned - r.totals.spent;
    final from = [...partsOf(came, h, most: 4), if (kept < 0) Part(tr('From before'), -kept, h.soft)];
    final to = [...partsOf(parts, h), if (kept > 0) Part(tr('Kept'), kept, h.good)];
    void openPart(Part p) => openFiltered(context, Filter(month: month, category: p.id));
    final parties = r.parties(_side).take(8).toList();
    final feeAccounts = r.feesByAccount();

    return Wide(
      child: ListView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 32 + MediaQuery.paddingOf(context).bottom),
        children: [
          head,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              tile(
                tr('In'),
                r.totals.earned,
                h.inflow,
                change(r.totals.earned, until((d) => d.earned)),
                open: Filter(month: month, flow: Flow.incoming),
              ),
              tile(
                tr('Out'),
                r.totals.spent,
                h.outflow,
                change(r.totals.spent, until((d) => d.spent)),
                open: Filter(month: month, flow: Flow.outgoing),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              tile(
                tr('Fees'),
                r.totals.fees,
                h.fees,
                r.totals.spent == 0
                    ? ''
                    : tr('{0}% of what went out', [(r.totals.fees / r.totals.spent * 100).toStringAsFixed(1)]),
                go: FeesPage(month: month),
              ),
              tile(
                r.totals.net >= 0 ? tr('Kept') : tr('Overspent'),
                r.totals.net.abs(),
                r.totals.net >= 0 ? h.good : h.bad,
                r.totals.earned == 0
                    ? ''
                    : tr('{0}% of what came in', [(r.totals.net.abs() / r.totals.earned * 100).round()]),
              ),
            ],
          ),
          _DayPanel(r, before),
          if (notes.isNotEmpty) ...[Head(tr('Your habits')), NoteList(notes)],

          Head(
            tr('By category'),
            padding: const EdgeInsets.fromLTRB(4, 26, 4, 10),
            trailing: Pick(
              dense: true,
              value: _side,
              options: {Side.expense: tr('Out'), Side.income: tr('In')},
              onPick: (v) => setState(() => _side = v),
            ),
          ),
          Panel(
            child: parts.isEmpty
                ? Text(
                    _side == Side.expense ? tr('Nothing went out.') : tr('Nothing came in.'),
                    style: context.text.bodyMedium,
                  )
                : Column(
                    children: [
                      Align(
                        alignment: Alignment.centerRight,
                        child: Pick(
                          dense: true,
                          value: split,
                          options: {
                            'donut': (Icons.donut_large_rounded, tr('Ring')),
                            if (_side == Side.expense) 'river': (Icons.water_rounded, tr('River')),
                            'bubbles': (Icons.bubble_chart_rounded, tr('Bubbles')),
                            'tiles': (Icons.dashboard_rounded, tr('Tiles')),
                            'list': (Icons.format_list_bulleted_rounded, tr('List')),
                          },
                          onPick: (v) => m.save((s) => s.split = v),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Swap(
                        (split, _side),
                        child: Column(
                          children: [
                            if (split == 'donut') ...[
                              Donut(
                                parts: partsOf(parts, h),
                                money: (v) => m.money(v, unit: false, cents: false),
                                label: _side == Side.expense ? tr('Out') : tr('In'),
                              ),
                              const SizedBox(height: 14),
                              Ranking(
                                parts: partsOf(parts, h),
                                money: (v) => m.money(v, unit: false, cents: false),
                                onOpen: openPart,
                              ),
                            ] else if (split == 'river')
                              River(
                                from: from,
                                to: to,
                                money: (v) => m.money(v, unit: false, cents: false),
                                onOpen: openPart,
                              )
                            else if (split == 'bubbles')
                              Bubbles(parts: partsOf(parts, h, most: 12), money: (v) => m.brief(v), onOpen: openPart)
                            else if (split == 'tiles')
                              Tiles(
                                parts: partsOf(parts, h, most: 9),
                                money: (v) => m.money(v, unit: false, cents: false),
                                onOpen: openPart,
                              )
                            else
                              Ranking(
                                parts: parts,
                                money: (v) => m.money(v, unit: false, cents: false),
                                onOpen: openPart,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
          if (parties.isNotEmpty) ...[
            Head(_side == Side.expense ? tr('Who got it') : tr('Who it came from')),
            Lines([
              for (final p in parties)
                Line(
                  title: p.of,
                  text: tr('{0} time{1}', [p.count, p.count == 1 ? '' : 's']),
                  value: m.money(p.amount, unit: false, cents: false),
                  last: p == parties.last,
                  onTap: () => openFiltered(context, Filter(month: month, party: p.of)),
                ),
            ]),
          ],

          Head(
            tr('When you spend'),
            trailing: Pick(
              dense: true,
              value: _habit,
              options: {'days': tr('Weekday'), 'hours': tr('Hour')},
              onPick: (v) => setState(() => _habit = v),
            ),
          ),
          Panel(
            child: _habit == 'days'
                ? Plot(
                    kind: PlotKind.bars,
                    height: 170,
                    labels: [tr('Mon'), tr('Tue'), tr('Wed'), tr('Thu'), tr('Fri'), tr('Sat'), tr('Sun')],
                    series: [
                      Serie(tr('Spent'), h.outflow, [for (final d in r.byWeekday) d.spent / 100]),
                    ],
                    format: (v) => m.money((v * 100).round(), unit: false),
                    brief: (v) => m.brief((v * 100).round()),
                  )
                : Plot(
                    kind: PlotKind.bars,
                    height: 170,
                    every: 4,
                    labels: [for (var i = 0; i < 24; i++) '$i'.padLeft(2, '0')],
                    names: [
                      for (var i = 0; i < 24; i++)
                        tr('{0}:00 to {1}:00', ['$i'.padLeft(2, '0'), '${i + 1}'.padLeft(2, '0')]),
                    ],
                    series: [
                      Serie(tr('Spent'), h.outflow, [for (final d in r.byHour) d.spent / 100]),
                    ],
                    format: (v) => m.money((v * 100).round(), unit: false),
                    brief: (v) => m.brief((v * 100).round()),
                  ),
          ),

          Head(
            tr('What the banks took'),
            action: tr('All fees'),
            onAction: () => context.go<void>(FeesPage(month: month)),
          ),
          Panel(
            child: r.totals.fees == 0
                ? Text(tr('No fees in {0}.', [month.name]), style: context.text.bodyMedium)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Ranking(
                        total: r.totals.fees,
                        money: (v) => m.money(v, unit: false),
                        parts: [
                          Part(tr('Service fees'), r.service, h.fees),
                          if (r.vat > 0) Part(tr('VAT'), r.vat, h.palette[6]),
                          if (r.levy > 0) Part(tr('Disaster levy'), r.levy, h.palette[3]),
                        ],
                      ),
                      if (feeAccounts.length > 1) ...[
                        const Divider(height: 26),
                        for (final a in feeAccounts)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 5),
                            child: Row(
                              children: [
                                BankBadge(a.of.bank, size: 28, color: m.colorOf(a.of)),
                                const SizedBox(width: 10),
                                Expanded(child: Text(m.nameOf(a.of), style: context.text.bodyMedium)),
                                Text('${a.count}×  ', style: context.text.bodySmall),
                                Text(m.money(a.amount, unit: false), style: context.text.titleSmall!.tabular),
                              ],
                            ),
                          ),
                      ],
                    ],
                  ),
          ),

          Head(
            tr('Twelve months'),
            trailing: Pick(
              dense: true,
              value: _long,
              options: {
                'bars': (Icons.bar_chart_rounded, tr('Bars')),
                'lines': (Icons.show_chart_rounded, tr('Lines')),
                'fees': (Icons.percent_rounded, tr('Fees')),
              },
              onPick: (v) => setState(() => _long = v),
            ),
          ),
          Panel(
            child: () {
              final all = [for (var i = -11; i <= 0; i++) m.report(m.thisMonth.plus(i))];
              return Plot(
                kind: _long == 'lines' ? PlotKind.lines : PlotKind.bars,
                labels: [for (final x in all) x.month.name.substring(0, 1)],
                names: [for (final x in all) x.month.label],
                series: _long == 'fees'
                    ? [
                        Serie(tr('Fees'), h.fees, [for (final x in all) x.totals.fees / 100]),
                      ]
                    : [
                        Serie(tr('In'), h.inflow, [for (final x in all) x.totals.earned / 100]),
                        Serie(tr('Out'), h.outflow, [for (final x in all) x.totals.spent / 100]),
                      ],
                format: (v) => m.money((v * 100).round(), unit: false, cents: false),
                brief: (v) => m.brief((v * 100).round()),
                onOpen: (i) => setState(() => _month = all[i].month),
              );
            }(),
          ),
          const SizedBox(height: 16),
          Panel(
            padding: EdgeInsets.zero,
            child: Line(
              icon: Icons.picture_as_pdf_rounded,
              title: tr('{0} as a PDF', [month.name]),
              text: tr('A report to keep or to share'),
              last: true,
              onTap: () => openReport(context, month),
            ),
          ),
        ],
      ),
    );
  }
}

class _DayPanel extends StatelessWidget {
  const _DayPanel(this.r, this.before);
  final MonthReport r, before;

  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues, d = daysOf(m, r);
    final kind = m.settings.chart;
    List<double?> add(List<double?> l) {
      var s = 0.0;
      return [for (final v in l) v == null ? null : s += v];
    }

    void open(int i) => openDay(context, DateTime(r.month.start.year, r.month.start.month, r.month.start.day + i));
    String full(double v) => m.money((v * 100).round(), unit: false);
    String brief(double v) => m.brief((v * 100).round());
    final old = add([for (final x in before.byDay) x.spent / 100]);
    return Column(
      children: [
        Head(
          switch (kind) {
            'lines' => tr('Adding up'),
            'area' => tr('Spending against {0}', [before.month.name]),
            'map' => tr('Spending by day'),
            _ => tr('Day by day'),
          },
          trailing: Pick(
            dense: true,
            value: kind,
            options: {
              'bars': (Icons.bar_chart_rounded, tr('Bars')),
              'lines': (Icons.show_chart_rounded, tr('Lines')),
              'area': (Icons.area_chart_rounded, tr('Against the month before')),
              'map': (Icons.calendar_view_month_rounded, tr('Calendar')),
            },
            onPick: (v) => m.save((s) => s.chart = v),
          ),
        ),
        Panel(
          child: Swap(
            kind,
            child: switch (kind) {
              'map' => DayMap(
                start: r.month.start,
                values: [for (final (i, x) in r.byDay.indexed) i < r.daysSoFar(m.now) ? x.spent : null],
                numbers: d.labels,
                color: h.outflow,
                format: (v) => m.money(v),
                onDay: open,
              ),
              'lines' => Plot(
                kind: PlotKind.lines,
                labels: d.labels,
                names: d.names,
                series: [Serie(tr('In'), h.inflow, add(d.earned)), Serie(tr('Out'), h.outflow, add(d.spent))],
                format: full,
                brief: brief,
                onOpen: open,
              ),
              'area' => Plot(
                kind: PlotKind.area,
                labels: d.labels,
                names: d.names,
                series: [
                  Serie(r.month.name, h.outflow, add(d.spent)),
                  Serie(before.month.name, h.soft, [
                    for (var i = 0; i < r.month.days; i++) i < old.length ? old[i] : old.last,
                  ], dashed: true),
                ],
                format: full,
                brief: brief,
                onOpen: open,
              ),
              _ => Plot(
                kind: PlotKind.bars,
                labels: d.labels,
                names: d.names,
                series: [Serie(tr('In'), h.inflow, d.earned), Serie(tr('Out'), h.outflow, d.spent, below: true)],
                format: full,
                brief: brief,
                onOpen: open,
              ),
            },
          ),
        ),
      ],
    );
  }
}
