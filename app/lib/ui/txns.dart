import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' hide Flow;
import 'package:lemad_engine/lemad_engine.dart';

import '../data/model.dart';
import 'manage/groups.dart';
import 'manage/messages.dart';
import 'manage/categories.dart';
import 'check.dart';
import 'split.dart';
import '../platform/native.dart';
import 'parts.dart';
import 'theme.dart';

String clockOf(DateTime d) => '${'${d.hour}'.padLeft(2, '0')}:${'${d.minute}'.padLeft(2, '0')}';

String dayName(AppModel m, DateTime d) {
  final n = daysBetween(d, m.now);
  if (n == 0) return tr('Today');
  if (n == 1) return tr('Yesterday');
  final w = [tr('Mon'), tr('Tue'), tr('Wed'), tr('Thu'), tr('Fri'), tr('Sat'), tr('Sun')];
  final comma = const {'am', 'ti'}.contains(language) ? '፣' : ',';
  return '${w[d.weekday - 1]}$comma ${dayLabel(d, m.settings.calendar, year: d.year != m.now.year)}';
}

class TxnTile extends StatelessWidget {
  const TxnTile(this.t, {super.key, this.showDay = false, this.last = false});
  final Txn t;
  final bool showDay, last;

  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues;
    final quiet = !t.counts;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: () => openTxn(context, t.id),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            border: last ? null : Border(bottom: BorderSide(color: h.line)),
          ),
          child: Row(
            children: [
              WithBank(
                t.account.bank,
                color: m.colorOf(t.account),
                child: t.own ? Badge2(Icons.swap_horiz_rounded, h.soft) : CategoryBadge(t.category),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleMedium!.w(560),
                    ),
                    Text(
                      [
                        showDay ? dayName(m, t.date) : clockOf(t.date),
                        m.nameOf(t.account),
                        if (t.places.length > 1) tr('{0} categories', [t.places.length]),
                        if (t.own) tr('own transfer') else if (t.excluded) tr('not counted'),
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    m.money(t.incoming ? t.p.amount : -t.p.amount, sign: true, unit: false),
                    style: context.text.titleMedium!.tabular.copyWith(
                      color: quiet ? h.soft : (t.incoming ? h.good : h.ink),
                    ),
                  ),
                  if (t.fees > 0 && t.p.kind != Kind.fee)
                    Text(tr('fee {0}', [m.money(t.fees, unit: false)]), style: context.text.bodySmall!.tabular),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Asks where [t] belongs, and whether everything with its name does too.
Future<void> chooseCategory(BuildContext context, Txn t) async {
  final m = context.still;
  final c = await pickCategory(context, t.incoming ? Side.income : Side.expense, chosen: t.category.id);
  if (c == null || !context.mounted) return;
  final same = t.party == null
      ? 0
      : m.ledger.txns.where((o) => o.incoming == t.incoming && nameKey(o.party) == nameKey(t.party)).length;
  var all = false;
  if (same > 1) {
    all = await context.sure(
      tr('All of {0}?', [t.title]),
      tr('Put all {0} transactions with this name in {1}, and those to come?', [same, c.label]),
      tr('All of them'),
    );
  }
  await m.categorize(t, c.id, always: all);
}

Future<void> openTxn(BuildContext context, String id) => context.sheet<void>(_TxnSheet(id));

class _TxnSheet extends StatelessWidget {
  const _TxnSheet(this.id);
  final String id;

  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues;
    final t = m.txn(id);
    if (t == null) return const SizedBox(height: 40);
    final e = t.entry.edits;
    final msg = m.messages[id]!;
    void set({Object? note = _same, Object? excluded = _same, Object? own = _same, Object? party = _same}) => m.edit(
      id,
      e.copyWith(
        note: note == _same ? e.note : note,
        excluded: excluded == _same ? e.excluded : excluded,
        own: own == _same ? e.own : own,
        party: party == _same ? e.party : party,
      ),
    );
    final odd = m.settings.notifyUnusual ? unusual(t, m.ledger.txns) : null;

    final service = t.p.fee + t.hiddenFee;
    final rows = <(String, String)>[
      if (service > 0) (tr('Service fee'), m.money(service)),
      if (t.p.vat > 0) (tr('VAT'), m.money(t.p.vat)),
      if (t.p.levy > 0) (tr('Disaster levy'), m.money(t.p.levy)),
      if (!t.incoming && t.fees > 0) (tr('Total taken'), m.money(t.p.total)),
      if (t.p.balance != null) (tr('Balance after'), m.money(t.p.balance!)),
      (tr('When'), '${dayLabel(t.date, m.settings.calendar, year: true)}, ${clockOf(t.date)}'),
      (tr('Account'), m.nameOf(t.account)),
      if (t.p.partyAccount != null) (t.incoming ? tr('From account') : tr('To account'), t.p.partyAccount!),
    ];
    final x = t.p.extractor == null ? null : m.engine.extractors.where((e) => e.path == t.p.extractor).firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            WithBank(t.account.bank, color: m.colorOf(t.account), child: CategoryBadge(t.category, size: 50)),
            const SizedBox(width: 17),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.title, style: context.text.headlineSmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                  Text(
                    t.own ? tr('Between your accounts') : _kinds[t.p.kind]!(t.incoming),
                    style: context.text.bodySmall,
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: tr('Rename'),
              icon: const Icon(Icons.edit_rounded, size: 20),
              onPressed: () async {
                final n = await context.ask(tr('Name'), value: t.title);
                if (n != null) set(party: n.isEmpty || n == t.p.party ? null : n);
              },
            ),
          ],
        ),
        const SizedBox(height: 16),
        Amount(
          t.incoming ? t.p.amount : -t.p.amount,
          sign: true,
          cents: true,
          style: context.text.displaySmall!.copyWith(color: t.incoming ? h.good : h.ink),
        ),
        if (odd != null)
          Container(
            margin: const EdgeInsets.only(top: 14),
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
            decoration: BoxDecoration(color: h.tint(h.palette[3]), borderRadius: BorderRadius.circular(18)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.error_outline_rounded, size: 21, color: h.ink),
                    const SizedBox(width: 10),
                    Expanded(child: Text(odd.text(t, (n) => m.money(n, cents: false)), style: context.text.bodyMedium)),
                  ],
                ),
                Wrap(
                  alignment: WrapAlignment.end,
                  children: [
                    if (odd.other case final o?)
                      TextButton(onPressed: () => openTxn(context, o.id), child: Text(tr('See the other one'))),
                    TextButton(onPressed: () => m.edit(id, e.copyWith(fine: true)), child: Text(tr('It is right'))),
                  ],
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        for (final (a, b) in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 120,
                  child: Text(a, style: context.text.bodyMedium!.copyWith(color: h.soft)),
                ),
                Expanded(
                  child: Text(b, textAlign: TextAlign.right, style: context.text.bodyMedium!.w(560).tabular),
                ),
              ],
            ),
          ),
        if (t.p.ref != null)
          InkWell(
            onTap: () {
              Clipboard.setData(ClipboardData(text: t.p.ref!));
              context.say(tr('Reference copied.'));
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  SizedBox(
                    width: 120,
                    child: Text(tr('Reference'), style: context.text.bodyMedium!.copyWith(color: h.soft)),
                  ),
                  Expanded(
                    child: Text(t.p.ref!, textAlign: TextAlign.right, style: context.text.bodyMedium!.w(560)),
                  ),
                  const SizedBox(width: 6),
                  Icon(Icons.copy_rounded, size: 16, color: h.soft),
                ],
              ),
            ),
          ),
        if (t.hiddenFee > 0)
          _Remark(
            tr('The bank took {0} more than arrived on the other side. That is counted as its fee.', [
              m.money(t.hiddenFee),
            ]),
          ),
        if (t.gap != 0)
          _Remark(
            tr('The balance had already moved by {0} before this, without a message about it.', [
              m.money(t.gap, sign: true),
            ]),
          ),
        if (t.pair != null)
          _Remark(tr('Matched with {0}. It is neither income nor spending.', [m.nameOf(t.pair!.account)])),
        const SizedBox(height: 14),
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: h.line, width: 1.5),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              children: [
                if (!t.own)
                  Line(
                    title: tr('Category'),
                    value: t.category.label,
                    icon: Icons.sell_rounded,
                    onTap: () => chooseCategory(context, t),
                  ),
                if (!t.incoming && t.counts)
                  Line(
                    title: tr('Split'),
                    text: t.places.length < 2
                        ? null
                        : [
                            for (final (c, n) in t.places) '${c.label} ${m.money(n, unit: false, cents: false)}',
                          ].join(', '),
                    icon: Icons.call_split_rounded,
                    onTap: () => splitTxn(context, t),
                  ),
                if (!t.incoming && !t.own && t.p.amount > 0 && m.groups.isNotEmpty)
                  Line(
                    title: tr('Group'),
                    text: switch ([
                      for (final g in m.groups.values)
                        if (m.isShared(g, t)) g.name,
                    ].join(', ')) {
                      '' => null,
                      final s => s,
                    },
                    icon: Icons.group_rounded,
                    onTap: () => shareOne(context, t),
                  ),
                Line(
                  title: tr('Note'),
                  text: t.note,
                  icon: Icons.notes_rounded,
                  onTap: () async {
                    final n = await context.ask(tr('Note'), value: t.note ?? '', hint: tr('What was it for?'));
                    if (n != null) set(note: n.isEmpty ? null : n);
                  },
                ),
                Toggle(
                  title: tr('Between my accounts'),
                  icon: Icons.swap_horiz_rounded,
                  on: t.own,
                  onChange: (v) => set(own: v),
                ),
                Toggle(
                  title: tr('Leave out of the sums'),
                  icon: Icons.visibility_off_rounded,
                  on: t.excluded,
                  last: true,
                  onChange: (v) => set(excluded: v == t.account.foreign ? null : v),
                ),
              ],
            ),
          ),
        ),
        if (msg.body.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            tr('Message from {0}', [msg.sender.isEmpty ? tr('the bank') : msg.sender]),
            style: context.text.titleSmall,
          ),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: h.raised, borderRadius: BorderRadius.circular(16)),
            child: SelectableText(msg.body, style: context.text.bodyMedium),
          ),
          if (receiptOf(msg.body) case final link?)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => Native.instance.open(link),
                icon: const Icon(Icons.receipt_rounded, size: 18),
                label: Text(tr('Receipt of the bank')),
              ),
            ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  x == null
                      ? tr('Read without an extractor')
                      : tr('Read by {0}, version {1}', [extractorName(x), t.p.extractorVersion]),
                  style: context.text.bodySmall,
                ),
              ),
              TextButton(onPressed: () => context.go(MessagePage(id)), child: Text(tr('Something wrong?'))),
            ],
          ),
        ] else
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: TextButton.icon(
              onPressed: () async {
                if (!await context.sure(
                  tr('Delete this entry?'),
                  tr('It was added by hand and cannot be brought back.'),
                  tr('Delete'),
                )) {
                  return;
                }
                if (context.mounted) Navigator.pop(context);
                await m.removeMessage(id);
              },
              icon: const Icon(Icons.delete_rounded, size: 18),
              label: Text(tr('Delete entry')),
            ),
          ),
      ],
    );
  }
}

const _same = Object();

String extractorName(Extractor e) => _kinds[e.kind ?? readKind(e.format, e.flow)]!(e.flow == Flow.incoming);

/// The words of its format, to tell it from others of the same kind.
String extractorWords(Extractor e) {
  final s = e.format
      .replaceFirst(RegExp(r'^\{\*\}\s*'), '')
      .replaceAll('{*}', '…')
      .replaceAllMapped(RegExp(r'\{(\w+)\}'), (m) => '‹${tr(fieldNames[m[1]] ?? m[1]!)}›');
  return s.length > 90 ? '${s.substring(0, 88)}…' : s;
}

String kindName(Kind k, bool incoming) => _kinds[k]!(incoming);

final _kinds = <Kind, String Function(bool)>{
  Kind.transfer: (i) => i ? tr('Transfer received') : tr('Transfer sent'),
  Kind.payment: (i) => i ? tr('Payment received') : tr('Payment'),
  Kind.purchase: (i) => tr('Purchase'),
  Kind.airtime: (i) => tr('Airtime and data'),
  Kind.withdrawal: (i) => tr('Cash withdrawal'),
  Kind.deposit: (i) => tr('Deposit'),
  Kind.fee: (i) => tr('Fee'),
  Kind.loan: (i) => i ? tr('Loan received') : tr('Loan repaid'),
  Kind.interest: (i) => tr('Interest'),
  Kind.salary: (i) => tr('Salary'),
  Kind.savings: (i) => i ? tr('From savings') : tr('To savings'),
  Kind.reversal: (i) => i ? tr('Refund') : tr('Reversal'),
};

class _Remark extends StatelessWidget {
  const _Remark(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(Icons.info_rounded, size: 16, color: context.hues.soft),
        ),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: context.text.bodySmall)),
      ],
    ),
  );
}

/// An amount in birr, typed by a person, in santim.
int? readAmount(String s) {
  final v = double.tryParse(s.replaceAll(RegExp('[, ]'), ''));
  return v == null || !v.isFinite || v < 0 || v > 1e12 ? null : (v * 100).round();
}

Future<void> addCash(BuildContext context) => context.sheet<void>(const _CashSheet());

class _CashSheet extends StatefulWidget {
  const _CashSheet();
  @override
  State<_CashSheet> createState() => _CashSheetState();
}

class _CashSheetState extends State<_CashSheet> {
  final _amount = TextEditingController(), _name = TextEditingController(), _note = TextEditingController();
  Flow _flow = Flow.outgoing;
  String? _category;
  late DateTime _date = context.still.now;
  String? _wrong;

  @override
  void dispose() {
    _amount.dispose();
    _name.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final side = _flow == Flow.incoming ? Side.income : Side.expense;
    final c = m.category(_category ?? (_flow == Flow.incoming ? 'other-in' : 'food'));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(tr('Add cash'), style: context.text.headlineSmall),
        const SizedBox(height: 4),
        Text(
          tr('For what no bank sends a message about.'),
          style: context.text.bodyMedium!.copyWith(color: context.hues.soft),
        ),
        const SizedBox(height: 16),
        Pick(
          value: _flow,
          options: {Flow.outgoing: tr('Spent'), Flow.incoming: tr('Received')},
          onPick: (v) => setState(() {
            _flow = v;
            _category = null;
          }),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _amount,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: context.text.displaySmall!.tabular,
          decoration: InputDecoration(prefixText: '${m.settings.currency} ', hintText: '0', errorText: _wrong),
          onChanged: (_) => _wrong == null ? null : setState(() => _wrong = null),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(hintText: _flow == Flow.incoming ? tr('From whom?') : tr('Where?')),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _note,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(hintText: tr('Note')),
        ),
        const SizedBox(height: 6),
        Line(
          leading: CategoryBadge(c, size: 34),
          title: tr('Category'),
          value: c.label,
          onTap: () async {
            final x = await pickCategory(context, side, chosen: c.id);
            if (x != null) setState(() => _category = x.id);
          },
        ),
        Line(
          icon: Icons.event_rounded,
          title: tr('Day'),
          value: dayName(m, _date),
          last: true,
          onTap: () async {
            final d = await showDatePicker(
              context: context,
              initialDate: _date,
              firstDate: DateTime(2000),
              lastDate: m.now,
            );
            if (d != null) setState(() => _date = DateTime(d.year, d.month, d.day, _date.hour, _date.minute));
          },
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: () async {
            final n = readAmount(_amount.text);
            if (n == null || n == 0) {
              setState(() => _wrong = tr('Enter an amount, like 250 or 99.50'));
              return;
            }
            HapticFeedback.lightImpact();
            final close = Navigator.of(context);
            await m.addCash(
              flow: _flow,
              amount: n,
              name: _name.text.trim(),
              category: c.id,
              date: _date,
              note: _note.text.trim().isEmpty ? null : _note.text.trim(),
            );
            close.pop();
          },
          child: Text(tr('Add')),
        ),
      ],
    );
  }
}
