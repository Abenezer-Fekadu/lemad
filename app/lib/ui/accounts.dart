import 'package:material_ui/material_ui.dart' hide Flow;
import 'package:lemad_engine/lemad_engine.dart';

import '../data/model.dart';
import 'activity.dart';
import 'charts.dart';
import 'fees.dart';
import 'icons.dart';
import 'parts.dart';
import 'theme.dart';
import 'txns.dart';

class AccountLine extends StatelessWidget {
  const AccountLine(this.a, {super.key, this.last = false, this.full = false});
  final Account a;

  /// With how much is known of it, and a way to change it.
  final bool last, full;
  @override
  Widget build(BuildContext context) {
    final m = context.model, meta = m.metaOf(a);
    final line = Line(
      leading: BankBadge(a.bank, color: m.colorOf(a)),
      title: m.nameOf(a),
      text: [
        if (meta.state == 'closed') tr('closed'),
        if (meta.state == 'foreign') tr('not mine'),
        // It is part of the name already, unless the user gave it another one.
        if (meta.name != null) ?m.numberOf(a),
        if (meta.state == null && !meta.counted) tr('not in the total'),
        if (full) tr('{0} transaction{1}', [a.txns.length, a.txns.length == 1 ? '' : 's']),
        if (a.updated != null) dayName(m, a.updated!),
      ].join(' · '),
      trailing: Text(
        a.balance == null ? tr('Unknown') : m.money(a.balance!, unit: false),
        style: context.text.titleMedium!.tabular.copyWith(
          color: a.balance == null || meta.state != null || !meta.counted ? context.hues.soft : null,
        ),
      ),
      last: last,
      onTap: () => context.go(AccountPage(a.id)),
    );
    if (!full) return line;
    return Row(
      children: [
        Expanded(child: line),
        IconButton(
          tooltip: tr('Change {0}', [m.nameOf(a)]),
          icon: Icon(Icons.edit_rounded, size: 20, color: context.hues.soft),
          onPressed: () => editAccount(context, a.id),
        ),
        const SizedBox(width: 6),
      ],
    );
  }
}

class AccountsPage extends StatelessWidget {
  const AccountsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues, all = m.openAccounts, away = m.awayAccounts;
    final banks = <String, List<Account>>{};
    for (final a in all) {
      (banks[a.bank.id] ??= []).add(a);
    }
    final rich = all.where((a) => m.counted(a) && (a.balance ?? 0) > 0).toList();
    final sum = rich.fold(0, (s, a) => s + a.balance!);
    return Page2(
      title: tr('Accounts'),
      lead: all.isEmpty
          ? null
          : tr('Tap one to see how it stands and all its transactions. The pencil changes its name and number.'),
      children: [
        if (all.isEmpty && away.isEmpty)
          Empty(
            Icons.account_balance_wallet_rounded,
            tr('No accounts yet'),
            tr('An account appears with its first message.'),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('Available in all accounts'), style: context.text.bodySmall),
                Amount(m.total, style: context.text.displayMedium),
                const SizedBox(height: 14),
                // What each one holds of it.
                if (sum > 0)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: SizedBox(
                      height: 12,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 2,
                        children: [
                          for (final a in rich)
                            Expanded(
                              flex: (a.balance! * 1000 ~/ sum).clamp(6, 1000),
                              child: ColoredBox(color: Color.lerp(Color(m.colorOf(a)), h.ink, h.dark ? .25 : 0)!),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          for (final l in banks.values) ...[
            Head(
              tr(l.first.bank.name),
              trailing: l.length > 1
                  ? Text(
                      m.money(l.fold(0, (s, a) => s + (a.balance ?? 0)), unit: false),
                      style: context.text.titleSmall!.tabular,
                    )
                  : null,
            ),
            Lines([for (final a in l) AccountLine(a, full: true, last: a == l.last)]),
            if (l.length > 1)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => joinSheet(context, l.first.bank.id),
                  icon: const Icon(Icons.merge_rounded, size: 19),
                  label: Text(tr('The same account twice? Put them together')),
                ),
              ),
          ],
          if (away.isNotEmpty) ...[
            Head(tr('Put away')),
            Lines([for (final a in away) AccountLine(a, full: true, last: a == away.last)]),
          ],
          const SizedBox(height: 18),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              tr(
                'Balances are what each bank last wrote. {0} of {1} transactions agree with the balance before and after them.',
                [m.ledger.verified, m.ledger.checked],
              ),
              style: context.text.bodySmall,
            ),
          ),
        ],
      ],
    );
  }
}

class AccountPage extends StatefulWidget {
  const AccountPage(this.id, {super.key});
  final String id;
  @override
  State<AccountPage> createState() => _AccountPageState();
}

/// The account of [id], also if that is only one of its numbers by now.
Account? _find(AppModel m, String id) =>
    m.ledger.accounts.where((x) => x.id == id).firstOrNull ??
    m.ledger.accounts.where((x) => x.parts.any((p) => p.id == id)).firstOrNull;

class _AccountPageState extends State<AccountPage> {
  Month? _month;
  Flow? _flow;

  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues;
    final a = _find(m, widget.id);
    if (a == null) {
      return Page2(
        title: tr('Account'),
        children: [
          Empty(
            Icons.account_balance_rounded,
            tr('This account is gone'),
            tr('None of the messages is about it any more.'),
          ),
        ],
      );
    }
    final id = a.id, meta = m.metaOf(a);
    // The month of its last transaction, if there is none in this one.
    var month = _month ?? (a.txns.isEmpty ? m.thisMonth : m.monthOf(a.txns.last.date));
    if (month.kind != m.settings.calendar) month = m.monthOf(month.start);
    final its = [
      for (final x in a.txns.reversed)
        if (month.has(x.date)) x,
    ];
    // All that came and went, also to one's other accounts, so that it leads from the first balance to the last.
    var came = 0, went = 0, fees = 0;
    for (final x in its) {
      x.incoming ? came += x.p.amount : went += x.p.amount;
      fees += x.p.charges;
    }
    int? opening, closing;
    for (final (d, b) in a.history) {
      if (d.isBefore(month.start)) opening = b;
      if (d.isBefore(month.start) || month.has(d)) closing = b;
    }

    // The last balance of each day, for as long as there are not more than three months of them.
    final days = <DateTime, int>{for (final (d, b) in a.history) dayOf(d): b};
    final keys = days.keys.toList()..sort();
    final from = keys.isEmpty
        ? null
        : (daysBetween(keys.first, m.now) > 90 ? dayOf(m.now.subtract(const Duration(days: 90))) : keys.first);
    final line = <double?>[], names = <String>[], labels = <String>[];
    if (from != null) {
      int? now;
      for (final k in keys) {
        if (k.isBefore(from)) now = days[k];
      }
      for (var d = from; !d.isAfter(m.now); d = DateTime(d.year, d.month, d.day + 1)) {
        now = days[d] ?? now;
        line.add(now == null ? null : now / 100);
        names.add(dayName(m, d));
        labels.add(dayLabel(d, m.settings.calendar));
      }
    }
    Widget sum(String name, int? v) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(name, style: context.text.labelSmall),
          v == null
              ? Text('–', style: context.text.titleMedium)
              : Amount(v, cents: false, style: context.text.titleMedium),
        ],
      ),
    );
    final cats = MonthReport(month, a.txns).categories(Side.expense);
    final list = _flow == null ? its : its.where((x) => (x.p.flow) == _flow).toList();
    const most = 60;
    final byDay = <DateTime, List<Txn>>{};
    for (final x in list.take(most)) {
      (byDay[dayOf(x.date)] ??= []).add(x);
    }

    // How it stands.
    final checked = a.txns.where((x) => x.verified != null).length;
    final told = a.history.lastOrNull?.$1;
    final lastIn = a.txns.where((x) => x.incoming).lastOrNull, lastOut = a.txns.where((x) => !x.incoming).lastOrNull;
    final silent = a.updated == null ? 0 : daysBetween(a.updated!, m.now);
    final (mark, tone, title) = switch (0) {
      _ when meta.state == 'foreign' => (Icons.person_off_rounded, h.soft, tr('Not mine: nothing of it counts')),
      _ when meta.state == 'closed' => (Icons.inventory_2_rounded, h.soft, tr('Closed: only its past counts')),
      _ when silent > 60 => (Icons.schedule_rounded, h.soft, tr('No message for {0} days', [silent])),
      _ when a.gaps > 0 => (Icons.error_outline_rounded, h.bad, tr('Some messages seem to be missing')),
      _ when checked > 0 => (Icons.verified_rounded, h.good, tr('Everything adds up')),
      _ => (Icons.info_outline_rounded, h.soft, tr('Too little is known yet')),
    };
    final tip = m.feeTips.where((t) => t.$1.id == id).firstOrNull?.$2;
    String moved(Txn x) => '${m.money(x.p.amount, unit: false)} · ${dayName(m, x.date)}';

    return Page2(
      title: m.nameOf(a),
      actions: [
        IconButton(
          tooltip: tr('Search in this account'),
          icon: const Icon(Icons.search_rounded),
          onPressed: () => openFiltered(context, Filter(account: id)),
        ),
        IconButton(
          tooltip: tr('Change this account'),
          icon: const Icon(Icons.edit_rounded),
          onPressed: () => editAccount(context, id),
        ),
      ],
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => editAccount(context, id),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                BankBadge(a.bank, size: 54, color: m.colorOf(a)),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      a.balance == null
                          ? Text(tr('Balance unknown'), style: context.text.headlineSmall)
                          : Amount(a.balance!, style: context.text.displaySmall),
                      Text(
                        [tr(a.bank.name), ?(meta.number ?? m.numberOf(a))].join('  ·  '),
                        style: context.text.bodySmall!.tabular,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        Lines([
          Line(
            title: title,
            icon: mark,
            leading: Icon(mark, size: 23, color: tone),
            text: checked == 0
                ? null
                : tr('{0} of {1} transactions agree with the balance before and after them.', [
                    a.txns.where((x) => x.verified == true).length,
                    checked,
                  ]),
          ),
          if (told != null) Line(title: tr('Balance told'), value: '${dayName(m, told)} ${clockOf(told)}'),
          if (lastIn != null)
            Line(
              title: tr('Last in'),
              text: lastIn.title,
              value: moved(lastIn),
              onTap: () => openTxn(context, lastIn.id),
            ),
          if (lastOut != null)
            Line(
              title: tr('Last out'),
              text: lastOut.title,
              value: moved(lastOut),
              onTap: () => openTxn(context, lastOut.id),
            ),
          Line(
            title: tr('All transactions'),
            value: '${a.txns.length}',
            last: true,
            onTap: () => openFiltered(context, Filter(account: id)),
          ),
        ]),
        if (a.parts.isNotEmpty) ...[
          Head(tr('Several numbers, one account')),
          Lines([
            for (final p in a.parts)
              Line(
                title: '·· ${p.number}',
                text: p.found
                    ? tr('Put together by Lemad, because the balance goes on from one to the other.')
                    : tr('You put it together with this one.'),
                last: p == a.parts.last,
                trailing: TextButton(
                  onPressed: () {
                    m.partAccount(p);
                    context.say(tr('{0} is an account of its own again', ['·· ${p.number}']));
                  },
                  child: Text(tr('Separate')),
                ),
              ),
          ]),
        ],
        if (line.length > 1) ...[
          const SizedBox(height: 10),
          Panel(
            child: Plot(
              kind: PlotKind.area,
              labels: labels,
              names: names,
              every: (labels.length / 4).ceil(),
              series: [Serie(tr('Balance'), h.accent, line)],
              format: (v) => m.money((v * 100).round(), unit: false),
              brief: (v) => m.brief((v * 100).round()),
            ),
          ),
        ],
        const SizedBox(height: 18),
        MonthBar(month: month, onMonth: (x) => setState(() => _month = x)),
        const SizedBox(height: 6),
        Panel(
          child: Column(
            children: [
              Row(spacing: 12, children: [sum(tr('In'), came), sum(tr('Out'), went), sum(tr('Fees'), fees)]),
              const SizedBox(height: 14),
              Row(
                spacing: 12,
                children: [
                  sum(tr('At the start'), opening),
                  sum(tr('At the end'), closing),
                  const Expanded(child: SizedBox()),
                ],
              ),
            ],
          ),
        ),
        if (tip != null)
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => context.go(const FeesPage()),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.lightbulb_outline_rounded, size: 18, color: h.soft),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        text: '${tip.title}. ',
                        style: context.text.bodySmall!.w(620),
                        children: [TextSpan(text: tip.text(m.short), style: context.text.bodySmall)],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        Head(tr('Transactions'), trailing: Text('${list.length}', style: context.text.bodySmall)),
        Pick<Flow?>(
          value: _flow,
          options: {null: tr('All'), Flow.incoming: tr('In'), Flow.outgoing: tr('Out')},
          onPick: (v) => setState(() => _flow = v),
          dense: true,
        ),
        if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
            child: Text(tr('None in {0}.', [month.label]), style: context.text.bodyMedium!.copyWith(color: h.soft)),
          ),
        for (final MapEntry(key: d, value: l) in byDay.entries) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
            child: Text(dayName(m, d), style: context.text.titleSmall),
          ),
          Lines([for (final x in l) TxnTile(x, last: x == l.last)]),
        ],
        if (list.length > most)
          TextButton(
            onPressed: () => openFiltered(context, Filter(account: id, month: month, flow: _flow)),
            child: Text(tr('All {0}', [list.length])),
          ),
        if (cats.isNotEmpty) ...[
          Head(tr('By category'), trailing: Text(month.name, style: context.text.bodySmall)),
          Panel(
            child: Ranking(
              parts: [
                for (final s in cats)
                  Part(
                    s.of.label,
                    s.amount,
                    h.palette[s.of.color],
                    icon: iconOf(s.of.icon),
                    id: s.of.id,
                    count: s.count,
                  ),
              ],
              money: (v) => m.money(v, unit: false, cents: false),
              onOpen: (p) => openFiltered(context, Filter(account: id, month: month, category: p.id)),
            ),
          ),
        ],
        if (a.gaps > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 14, 4, 0),
            child: Text(
              tr('The balance moved {0} time{1} without a message about it. Those transactions say so.', [
                a.gaps,
                a.gaps == 1 ? '' : 's',
              ]),
              style: context.text.bodySmall,
            ),
          ),
      ],
    );
  }
}

/// Everything that can be changed about an account.
Future<void> editAccount(BuildContext context, String id) => context.sheet<void>(_AccountSheet(id));

class _AccountSheet extends StatelessWidget {
  const _AccountSheet(this.id);
  final String id;

  @override
  Widget build(BuildContext context) {
    final m = context.model, a = _find(m, id);
    if (a == null) return const SizedBox(height: 40);
    final meta = m.metaOf(a);
    final others = m.ledger.accounts.where((x) => x.bank.id == a.bank.id && x.id != a.id && x.txns.isNotEmpty).length;
    void put(AccountMeta x) => m.putAccount(a, x);
    void state(String s, String said) {
      put(meta.copyWith(state: s));
      Navigator.pop(context);
      context.say(said, action: tr('Undo'), onAction: () => m.putAccount(a, meta));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            BankBadge(a.bank, color: m.colorOf(a)),
            const SizedBox(width: 14),
            Expanded(child: Text(m.nameOf(a), style: context.text.headlineSmall)),
          ],
        ),
        const SizedBox(height: 12),
        Line(
          title: tr('Name'),
          text: meta.name == null ? tr('Like Salary, Savings or Shop') : null,
          value: meta.name ?? tr('None'),
          icon: Icons.edit_rounded,
          onTap: () async {
            final n = await context.ask(tr('Name'), value: meta.name ?? '', hint: tr('Like Salary, Savings or Shop'));
            if (n != null) put(meta.copyWith(name: n.isEmpty ? null : n));
          },
        ),
        Line(
          title: tr('Account number'),
          text: meta.number == null ? tr('Messages only show the end of it') : null,
          value: meta.number ?? m.numberOf(a) ?? tr('Unknown'),
          icon: Icons.sell_rounded,
          onTap: () async {
            final n = await context.ask(
              tr('Account number'),
              value: meta.number ?? a.number ?? '',
              hint: '1000…',
              keyboard: TextInputType.number,
            );
            if (n != null) put(meta.copyWith(number: n.isEmpty || n == a.number ? null : n));
          },
        ),
        Line(
          title: tr('Colour'),
          icon: Icons.palette_rounded,
          trailing: Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(color: Color(m.colorOf(a)), borderRadius: BorderRadius.circular(9)),
          ),
          onTap: () async {
            final c = await pickColor(context, [a.bank.color, ..._colors], m.colorOf(a));
            if (c != null) put(meta.copyWith(color: c == a.bank.color ? null : c));
          },
        ),
        if (meta.state == null)
          Toggle(
            title: tr('Part of the total'),
            icon: Icons.functions_rounded,
            on: meta.counted,
            onChange: (v) => put(meta.copyWith(counted: v)),
          ),
        if (others > 0)
          Line(
            title: tr('The same as another one'),
            text: tr('Puts the balance and all transactions together'),
            icon: Icons.merge_rounded,
            onTap: () => joinSheet(context, a.bank.id, from: a.id),
          ),
        if (meta.state != null)
          Line(
            title: tr('Take it back'),
            text: tr('It counts again, and is with the others'),
            icon: Icons.undo_rounded,
            last: true,
            onTap: () => put(meta.copyWith(state: null)),
          )
        else ...[
          Line(
            title: tr('It is closed'),
            text: tr('Leaves the lists and the total. What happened stays.'),
            icon: Icons.inventory_2_rounded,
            onTap: () => state('closed', tr('Put away')),
          ),
          Line(
            title: tr('It is not mine'),
            text: tr('Nothing of it counts, in any month, and Lemad says nothing about it.'),
            icon: Icons.person_off_rounded,
            last: true,
            onTap: () => state('foreign', tr('Nothing of it counts any more')),
          ),
        ],
      ],
    );
  }
}

/// Chooses which accounts of a bank are one.
Future<void> joinSheet(BuildContext context, String bank, {String? from}) =>
    context.sheet<void>(_JoinSheet(bank, from: from));

class _JoinSheet extends StatefulWidget {
  const _JoinSheet(this.bank, {this.from});
  final String bank;
  final String? from;
  @override
  State<_JoinSheet> createState() => _JoinSheetState();
}

class _JoinSheetState extends State<_JoinSheet> {
  late final _on = {?widget.from};

  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues;
    final all = [...m.openAccounts, ...m.awayAccounts].where((a) => a.bank.id == widget.bank).toList();
    final chosen = all.where((a) => _on.contains(a.id)).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tr('Which ones are the same?'), style: context.text.headlineSmall),
        const SizedBox(height: 4),
        Text(
          tr('Choose two or more. Their last messages help to tell. You can separate them again.'),
          style: context.text.bodyMedium!.copyWith(color: h.soft),
        ),
        const SizedBox(height: 10),
        for (final a in all)
          MergeSemantics(
            child: Line(
              leading: Checkbox(value: _on.contains(a.id), onChanged: (_) => _tick(a.id)),
              title: m.nameOf(a),
              text: [
                if (a.txns.lastOrNull case final t?) '${t.title}, ${dayName(m, t.date)}',
                tr('{0} transaction{1}', [a.txns.length, a.txns.length == 1 ? '' : 's']),
              ].join('\n'),
              value: a.balance == null ? null : m.money(a.balance!, unit: false),
              go: false,
              last: a == all.last,
              onTap: () => _tick(a.id),
            ),
          ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: chosen.length < 2
                ? null
                : () async {
                    // The one that already has a name keeps it, and then the one with most to it.
                    int worth(Account a) => a.txns.length + (m.metaOf(a).name != null ? 1 << 30 : 0);
                    final main = chosen.reduce((a, b) => worth(b) > worth(a) ? b : a);
                    final nav = Navigator.of(context);
                    await m.joinAccounts(main, chosen);
                    nav.pop();
                  },
            child: Text(chosen.length < 2 ? tr('Choose at least two') : tr('Put {0} together', [chosen.length])),
          ),
        ),
      ],
    );
  }

  void _tick(String id) => setState(() => _on.contains(id) ? _on.remove(id) : _on.add(id));
}

const _colors = [
  0xff0e5a43,
  0xff175a94,
  0xffa2341f,
  0xff7b5a1e,
  0xff6b3a78,
  0xff2b3833,
  0xff00838f,
  0xffc2185b,
  0xffef6c00,
  0xff558b2f,
  0xff4527a0,
];

Future<int?> pickColor(BuildContext context, List<int> all, int now) => context.sheet<int>(
  Builder(
    builder: (c) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tr('Colour'), style: c.text.headlineSmall),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final (i, x) in all.indexed)
              Semantics(
                button: true,
                selected: x == now,
                label: tr('Colour {0}', [i + 1]),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => Navigator.pop(c, x),
                  child: Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(color: Color(x), borderRadius: BorderRadius.circular(16)),
                    child: x == now
                        ? Icon(
                            Icons.check_rounded,
                            color: Color(x).computeLuminance() > .4 ? Colors.black : Colors.white,
                          )
                        : null,
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  ),
);
