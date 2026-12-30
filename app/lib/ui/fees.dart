import 'package:lemad_engine/lemad_engine.dart';
import 'package:material_ui/material_ui.dart' hide Flow;

import 'accounts.dart';
import 'activity.dart';
import 'charts.dart';
import 'parts.dart';
import 'theme.dart';
import 'txns.dart';

/// What the banks and the state took, and how it comes about.
class FeesPage extends StatefulWidget {
  const FeesPage({super.key, this.month});
  final Month? month;
  @override
  State<FeesPage> createState() => _FeesPageState();
}

class _FeesPageState extends State<FeesPage> {
  String _span = 'month', _by = 'account';
  Month? _month;

  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues;
    var month = _month ?? widget.month ?? m.thisMonth;
    if (month.kind != m.settings.calendar) month = m.monthOf(month.start);
    final from = switch (_span) {
      'month' => month,
      'year' => m.thisMonth.plus(-11),
      _ => null,
    };
    final txns = [
      for (final t in m.ledger.txns)
        if (!t.excluded && (from == null || (_span == 'month' ? month.has(t.date) : !t.date.isBefore(from.start)))) t,
    ];
    final paid = txns.where((t) => t.fees > 0).toList();
    var vat = 0, levy = 0, all = 0, moved = 0;
    for (final t in txns) {
      all += t.fees;
      vat += t.p.vat;
      levy += t.p.levy;
      if (!t.incoming) moved += t.p.amount;
    }
    final service = all - vat - levy;
    String money(int v) => m.money(v, unit: false);
    final tips = m.feeTips;

    final groups = <String, (String, int, int, Widget?)>{};
    for (final t in paid) {
      final (key, name, badge) = switch (_by) {
        'account' => (
          t.account.id,
          m.nameOf(t.account),
          BankBadge(t.account.bank, size: 36, color: m.colorOf(t.account)) as Widget?,
        ),
        'kind' => (t.p.kind.name, kindName(t.p.kind, t.incoming), null),
        _ => (nameKey(t.title), t.title, null),
      };
      final g = groups[key];
      groups[key] = (name, (g?.$2 ?? 0) + t.fees, (g?.$3 ?? 0) + 1, badge);
    }
    final list = groups.values.toList()..sort((a, b) => b.$2.compareTo(a.$2));
    final dear = [...paid]..sort((a, b) => b.fees.compareTo(a.fees));
    final months = [for (var i = -11; i <= 0; i++) m.report(m.thisMonth.plus(i))];
    // A transaction that says all of it, to show how it is worked out.
    final sample = m.ledger.txns.where((t) => t.p.fee > 0 && t.p.vat > 0 && t.p.kind != Kind.fee).firstOrNull;
    String rate(int part, int of) {
      final r = part / of * 100;
      return '${r.toStringAsFixed((r - r.round()).abs() < .15 ? 0 : 1)}%';
    }

    Widget sum(String a, String b, {bool strong = false, String? note}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text.rich(
              TextSpan(
                text: a,
                children: [if (note != null) TextSpan(text: '  $note', style: context.text.bodySmall)],
              ),
              style: strong ? context.text.titleSmall : context.text.bodyMedium,
            ),
          ),
          Text(b, style: (strong ? context.text.titleMedium! : context.text.bodyMedium!.w(560)).tabular),
        ],
      ),
    );

    return Page2(
      title: tr('Fees and VAT'),
      children: [
        Pick(
          value: _span,
          options: {'month': tr('Month'), 'year': tr('Twelve months'), 'all': tr('All')},
          onPick: (v) => setState(() => _span = v),
        ),
        if (_span == 'month')
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: MonthBar(month: month, onMonth: (x) => setState(() => _month = x)),
          ),
        const SizedBox(height: 12),
        Panel(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr('Taken from you'), style: context.text.titleSmall!.copyWith(color: h.soft)),
              Amount(all, style: context.text.displayMedium),
              Text(
                all == 0
                    ? tr('No fees in this time.')
                    : tr('{0} of {1} transactions cost something, {2} on average.{3}', [
                        paid.length,
                        txns.length,
                        m.money(all ~/ paid.length),
                        moved == 0
                            ? ''
                            : tr(' That is {0} for every {1} that you moved.', [
                                m.money((all / moved * 10000).round()),
                                m.money(10000, cents: false),
                              ]),
                      ]),
                style: context.text.bodyMedium!.copyWith(color: h.soft),
              ),
              if (all > 0) ...[
                const SizedBox(height: 18),
                ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: context.ms(900),
                    curve: Curves.easeOutQuint,
                    builder: (_, t, child) => Align(alignment: Alignment.centerLeft, widthFactor: t, child: child),
                    child: SizedBox(
                      height: 18,
                      child: Row(
                        spacing: 2,
                        children: [
                          for (final (v, c) in [(service, h.fees), (vat, h.palette[6]), (levy, h.palette[3])])
                            if (v > 0)
                              Expanded(
                                flex: (v / all * 1000).ceil(),
                                child: ColoredBox(color: c, child: const SizedBox.expand()),
                              ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                for (final (name, text, v, c) in [
                  (tr('Service fee'), tr('Kept by the bank or the wallet'), service, h.fees),
                  (tr('VAT'), tr('Tax on the service fee, passed on to the state'), vat, h.palette[6]),
                  (tr('Disaster levy'), tr('For the disaster fund, also on the service fee'), levy, h.palette[3]),
                ])
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          margin: const EdgeInsets.only(top: 5, right: 11),
                          width: 11,
                          height: 11,
                          decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(4)),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(name, style: context.text.titleSmall),
                              Text(text, style: context.text.bodySmall),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(money(v), style: context.text.titleSmall!.tabular),
                            Text(rate(v, all), style: context.text.bodySmall!.tabular),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
        if (tips.isNotEmpty) ...[
          Head(tr('Your next transfer')),
          Lines([
            for (final (a, t) in tips)
              Line(
                leading: BankBadge(a.bank, size: 36, color: m.colorOf(a)),
                title: m.nameOf(a),
                text: '${t.title}. ${t.text(m.short)}',
                last: a == tips.last.$1,
                onTap: () => context.go(AccountPage(a.id)),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Text(
              tr(
                'From what you were charged in the last six months. A fee can differ by where the money goes, so look at the one that your bank shows before you send.',
              ),
              style: context.text.bodySmall,
            ),
          ),
        ],
        if (sample != null) ...[
          Head(tr('How it comes about')),
          Panel(
            onTap: () => openTxn(context, sample.id),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('Your last one, {0}:', [sample.title]), style: context.text.bodySmall),
                const SizedBox(height: 6),
                sum(sample.incoming ? tr('Received') : tr('Sent'), money(sample.p.amount)),
                sum(
                  tr('Service fee'),
                  '+ ${money(sample.p.fee)}',
                  note: sample.p.amount == 0
                      ? null
                      : tr('{0}% of it', [(sample.p.fee / sample.p.amount * 100).toStringAsFixed(2)]),
                ),
                sum(
                  tr('VAT'),
                  '+ ${money(sample.p.vat)}',
                  note: tr('{0} of the fee', [rate(sample.p.vat, sample.p.fee)]),
                ),
                if (sample.p.levy > 0)
                  sum(
                    tr('Disaster levy'),
                    '+ ${money(sample.p.levy)}',
                    note: tr('{0} of the fee', [rate(sample.p.levy, sample.p.fee)]),
                  ),
                Divider(height: 14, color: h.line),
                sum(tr('Left your account'), m.money(sample.p.amount + sample.p.charges), strong: true),
              ],
            ),
          ),
        ],
        Head(tr('Month by month')),
        Panel(
          child: Plot(
            kind: PlotKind.bars,
            height: 180,
            labels: [for (final x in months) x.month.name.substring(0, 1)],
            names: [for (final x in months) x.month.label],
            series: [
              Serie(tr('Fees'), h.fees, [for (final x in months) x.totals.fees / 100]),
            ],
            format: (v) => money((v * 100).round()),
            brief: (v) => m.brief((v * 100).round()),
            onOpen: (i) => setState(() {
              _span = 'month';
              _month = months[i].month;
            }),
          ),
        ),
        if (list.isNotEmpty) ...[
          Head(
            tr('Who took it'),
            trailing: Pick(
              dense: true,
              value: _by,
              options: {'account': tr('Account'), 'kind': tr('Kind'), 'name': tr('Name')},
              onPick: (v) => setState(() => _by = v),
            ),
          ),
          Lines([
            for (final (i, (name, v, n, badge)) in list.take(8).indexed)
              Line(
                leading: badge,
                title: name,
                text: tr('{0} time{1}, {2} each', [n, n == 1 ? '' : 's', money(v ~/ n)]),
                value: '${money(v)}\n${rate(v, all)}',
                last: i == (list.length > 8 ? 7 : list.length - 1),
              ),
          ]),
          Head(
            tr('The dearest'),
            action: tr('All {0}', [paid.length]),
            onAction: () => openFiltered(context, Filter(feesOnly: true, month: _span == 'month' ? month : null)),
          ),
          Lines([
            for (final (i, t) in dear.take(5).indexed)
              Line(
                leading: CategoryBadge(t.category),
                title: t.title,
                text: tr('{0}, on {1}', [dayLabel(t.date, m.settings.calendar), money(t.p.amount)]),
                value: money(t.fees),
                last: i == 4 || i == dear.length - 1,
                onTap: () => openTxn(context, t.id),
              ),
          ]),
        ],
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            tr(
              'Only what your banks wrote is counted. If one takes its fee without a word, the balance gives it away, and it is counted as a service fee.',
            ),
            style: context.text.bodySmall,
          ),
        ),
      ],
    );
  }
}
