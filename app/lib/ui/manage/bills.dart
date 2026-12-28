import 'package:flutter/services.dart';
import 'package:lemad_engine/lemad_engine.dart';
import 'package:material_ui/material_ui.dart' hide Flow;

import '../../data/model.dart';
import '../charts.dart';
import '../parts.dart';
import '../theme.dart';
import '../txns.dart';
import 'categories.dart';

String everyName(Every e) => switch (e) {
  Every.week => tr('Each week'),
  Every.month => tr('Each month'),
  Every.quarter => tr('Every three months'),
  Every.year => tr('Each year'),
};

/// Something to pay, and when.
class DueLine extends StatelessWidget {
  const DueLine(this.d, {super.key, this.last = false});
  final Due d;
  final bool last;
  @override
  Widget build(BuildContext context) {
    final m = context.model;
    return Line(
      leading: CategoryBadge(d.category),
      title: d.name,
      text: [
        '${dayLabel(d.next, m.settings.calendar)}, ${m.untilDay(d.next)}',
        if (d.every != Every.month) everyName(d.every).toLowerCase(),
      ].join(' · '),
      value: m.money(d.incoming ? d.amount : -d.amount, sign: true, unit: false, cents: false),
      danger: !d.incoming && d.days(m.now) < 0,
      last: last,
      go: false,
      onTap: () => d.incoming ? openTxn(context, d.last!.id) : openDue(context, d.key),
    );
  }
}

/// What has to be paid again and again: found by Lemad, or written down by the user.
class BillsPage extends StatelessWidget {
  const BillsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues, all = m.dues, month = m.thisMonth;
    final left = all.where((d) => d.next.isBefore(month.end)).fold(0, (s, d) => s + d.amount);
    final paid = all.fold(0, (s, d) {
      if (d.paid == null || !month.has(d.paid!)) return s;
      return s + (d.last != null && month.has(d.last!.date) ? d.last!.spent : d.amount);
    });
    final usual = all.fold(0, (s, d) => s + d.every.monthly(d.amount));
    return Page2(
      title: tr('Bills'),
      floating: FloatingActionButton.extended(
        onPressed: () => editBill(context),
        icon: const Icon(Icons.add_rounded),
        label: Text(tr('Add a bill')),
      ),
      children: [
        if (all.isEmpty)
          Empty(
            Icons.event_repeat_rounded,
            tr('No bills yet'),
            tr('What you pay each month appears here by itself after the third time. You can also add one now.'),
          )
        else ...[
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  left == 0 ? tr('All paid in {0}', [month.name]) : tr('Still to pay in {0}', [month.name]),
                  style: context.text.titleSmall!.copyWith(color: h.soft),
                ),
                const SizedBox(height: 4),
                Amount(left == 0 ? paid : left, cents: false, style: context.text.displaySmall!),
                const SizedBox(height: 12),
                Meter(left + paid == 0 ? 0 : paid / (left + paid), h.accent, height: 9),
                const SizedBox(height: 8),
                Text(
                  [
                    if (left > 0) tr('{0} paid.', [m.money(paid, cents: false)]),
                    tr('Bills take about {0} a month.', [m.money(usual, cents: false)]),
                  ].join(' '),
                  style: context.text.bodySmall!.tabular,
                ),
              ],
            ),
          ),
          Head(tr('What comes next')),
          Lines([for (final d in all) DueLine(d, last: d == all.last)]),
        ],
        if (m.plan.hidden.isNotEmpty) ...[
          Head(tr('Not bills')),
          Lines([
            for (final MapEntry(:key, :value) in m.plan.hidden.entries)
              Line(
                title: value,
                last: key == m.plan.hidden.keys.last,
                trailing: TextButton(
                  onPressed: () => m.hideBill(key, value, hide: false),
                  child: Text(tr('It is one')),
                ),
              ),
          ]),
        ],
      ],
    );
  }
}

Future<void> openDue(BuildContext context, String key) => context.sheet<void>(_DueSheet(key));

class _DueSheet extends StatelessWidget {
  const _DueSheet(this.id);
  final String id;

  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues;
    final d = m.dues.where((x) => x.key == id).firstOrNull;
    if (d == null) return const SizedBox(height: 40);
    final name = nameKey(d.name);
    final past = m.ledger.txns.where((t) => !t.incoming && t.counts && nameKey(t.title) == name).take(4).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            CategoryBadge(d.category, size: 50),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(d.name, style: context.text.headlineSmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                  Text(
                    d.own == null
                        ? tr('Found by Lemad, {0} months in a row', [d.months])
                        : '${everyName(d.every)} · ${d.category.label}',
                    style: context.text.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Amount(d.amount, cents: false, style: context.text.displaySmall!),
        const SizedBox(height: 4),
        Text(
          tr('Due on {0}, {1}', [dayLabel(d.next, m.settings.calendar), m.untilDay(d.next)]),
          style: context.text.bodyMedium!.copyWith(color: d.days(m.now) < 0 ? h.bad : h.soft),
        ),
        if (past.isNotEmpty) ...[
          Head(tr('Paid before'), padding: const EdgeInsets.fromLTRB(0, 20, 0, 4)),
          for (final t in past) TxnTile(t, showDay: true, last: t == past.last),
        ],
        const SizedBox(height: 18),
        Row(
          spacing: 10,
          children: [
            Expanded(
              child: OutlinedButton(onPressed: () => editBill(context, d), child: Text(tr('Change'))),
            ),
            Expanded(
              child: d.own == null
                  ? OutlinedButton(
                      onPressed: () {
                        Navigator.pop(context);
                        m.hideBill(d.key, d.name);
                        context.say(
                          tr('{0} is not shown as a bill any more.', [d.name]),
                          action: tr('Undo'),
                          onAction: () => m.hideBill(d.key, d.name, hide: false),
                        );
                      },
                      child: Text(tr('Not a bill')),
                    )
                  : FilledButton(
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        m.payBill(d);
                      },
                      child: Text(tr('It is paid')),
                    ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Writes down a bill, or changes [d]. One that Lemad found becomes the user's own by that.
Future<void> editBill(BuildContext context, [Due? d]) => context.sheet<void>(_Edit(d));

class _Edit extends StatefulWidget {
  const _Edit(this.d);
  final Due? d;
  @override
  State<_Edit> createState() => _EditState();
}

class _EditState extends State<_Edit> {
  late final _name = TextEditingController(text: widget.d?.name);
  late final _amount = TextEditingController(
    text: switch (widget.d?.amount) {
      final a? => AppModel.digits(a, cents: a % 100 != 0),
      _ => '',
    },
  );
  late Every _every = widget.d?.every ?? Every.month;
  late String _category = widget.d?.category.id ?? 'bills';
  late DateTime _next = widget.d?.next ?? dayOf(context.still.now);

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  /// Names that money went to, so that Lemad sees when the bill is paid.
  List<Txn> _names(AppModel m) {
    final q = nameKey(_name.text), seen = <String>{};
    if (q.length < 2) return const [];
    return [
      for (final t in m.ledger.txns)
        if (!t.incoming && t.counts && t.party != null)
          if (nameKey(t.party) case final k when k.contains(q) && k != q && seen.length < 4 && seen.add(k)) t,
    ];
  }

  Future<void> _save(int amount) async {
    final m = context.still, own = widget.d?.own;
    final same = own != null && _every == own.every && _next == widget.d!.next;
    final nav = Navigator.of(context)..pop();
    // The sheet of what Lemad found is behind this one, and speaks of something that is the user's own from now on.
    if (widget.d != null && own == null) nav.pop();
    await m.putBill(
      Bill(
        id: own?.id ?? 'bill-${m.now.microsecondsSinceEpoch}',
        name: _name.text.trim(),
        amount: amount,
        first: same ? own.first : _next,
        every: _every,
        category: _category,
        done: same ? own.done : 0,
        paid: own?.paid,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues, own = widget.d?.own;
    final amount = readAmount(_amount.text) ?? 0, c = m.category(_category), names = _names(m);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.d == null ? tr('Add a bill') : tr('Change the bill'), style: context.text.headlineSmall),
        const SizedBox(height: 16),
        TextField(
          controller: _name,
          autofocus: widget.d == null,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(hintText: tr('Who gets the money?')),
          onChanged: (_) => setState(() {}),
        ),
        Grow(
          child: names.isEmpty
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final t in names)
                        Pill(
                          t.title,
                          on: false,
                          ground: h.raised,
                          onTap: () => setState(() {
                            _name.text = t.title;
                            _category = t.category.id;
                            if (_amount.text.isEmpty) {
                              _amount.text = AppModel.digits(t.p.amount, cents: t.p.amount % 100 != 0);
                            }
                          }),
                        ),
                    ],
                  ),
                ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: context.text.headlineSmall!.tabular,
          decoration: InputDecoration(prefixText: '${m.settings.currency} ', hintText: '0'),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 6),
        Line(
          icon: Icons.event_rounded,
          title: tr('Next on'),
          value: dayLabel(_next, m.settings.calendar, year: true),
          onTap: () async {
            final d = await showDatePicker(
              context: context,
              initialDate: _next,
              firstDate: DateTime(m.now.year - 1),
              lastDate: DateTime(m.now.year + 5),
            );
            if (d != null) setState(() => _next = dayOf(d));
          },
        ),
        Line(
          icon: Icons.repeat_rounded,
          title: tr('How often'),
          value: everyName(_every),
          onTap: () async {
            final e = await context.sheet<Every>(
              Builder(
                builder: (c) => Column(
                  children: [
                    for (final e in Every.values)
                      Line(
                        title: everyName(e),
                        go: false,
                        last: e == Every.values.last,
                        trailing: e == _every ? Icon(Icons.check_rounded, color: h.accent) : null,
                        onTap: () => Navigator.pop(c, e),
                      ),
                  ],
                ),
              ),
            );
            if (e != null) setState(() => _every = e);
          },
        ),
        Line(
          leading: CategoryBadge(c, size: 26),
          title: tr('Category'),
          value: c.label,
          last: true,
          onTap: () async {
            final x = await pickCategory(context, Side.expense, chosen: c.id);
            if (x != null) setState(() => _category = x.id);
          },
        ),
        const SizedBox(height: 14),
        Row(
          spacing: 10,
          children: [
            if (own != null)
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    // The sheet of the bill is behind this one.
                    Navigator.of(context)
                      ..pop()
                      ..pop();
                    m.removeBill(own);
                    context.say(tr('The bill is removed.'), action: tr('Undo'), onAction: () => m.putBill(own));
                  },
                  child: Text(tr('Remove')),
                ),
              ),
            Expanded(
              child: FilledButton(
                onPressed: amount > 0 && _name.text.trim().isNotEmpty ? () => _save(amount) : null,
                child: Text(tr('Save')),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
