import 'package:material_ui/material_ui.dart';
import 'package:lemad_engine/lemad_engine.dart';

import '../data/model.dart';
import 'activity.dart';
import 'charts.dart';
import 'icons.dart';
import 'parts.dart';
import 'theme.dart';
import 'txns.dart';

class AccountLine extends StatelessWidget {
  const AccountLine(this.a, {super.key, this.last = false});
  final Account a;
  final bool last;
  @override
  Widget build(BuildContext context) {
    final m = context.model;
    return Line(
      leading: BankBadge(a.bank, color: m.colorOf(a)),
      title: m.nameOf(a),
      text: [if (!m.counted(a)) 'not in the total', if (a.updated != null) dayName(m, a.updated!)].join(' · '),
      trailing: Text(a.balance == null ? 'Unknown' : m.money(a.balance!, unit: false), style: context.text.titleMedium!.tabular.copyWith(color: a.balance == null || !m.counted(a) ? context.hues.soft : null)),
      last: last,
      onTap: () => context.go(AccountPage(a.id)),
    );
  }
}

class AccountsPage extends StatelessWidget {
  const AccountsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues, all = m.openAccounts;
    final banks = <String, List<Account>>{};
    for (final a in all) {
      (banks[a.bank.id] ??= []).add(a);
    }
    final rich = all.where((a) => m.counted(a) && (a.balance ?? 0) > 0).toList();
    final sum = rich.fold(0, (s, a) => s + a.balance!);
    return Page2(title: 'Accounts', children: [
      if (all.isEmpty)
        const Empty(Icons.account_balance_wallet_rounded, 'No accounts yet', 'An account appears with its first message.')
      else ...[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Available in all accounts', style: context.text.bodySmall),
            Amount(m.total, style: context.text.displayMedium),
            const SizedBox(height: 14),
            // What each one holds of it.
            if (sum > 0)
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  height: 12,
                  child: Row(spacing: 2, children: [for (final a in rich) Expanded(flex: (a.balance! * 1000 ~/ sum).clamp(6, 1000), child: ColoredBox(color: Color.lerp(Color(m.colorOf(a)), h.ink, h.dark ? .25 : 0)!))]),
                ),
              ),
          ]),
        ),
        for (final l in banks.values) ...[
          Head(l.first.bank.name, trailing: l.length > 1 ? Text(m.money(l.fold(0, (s, a) => s + (a.balance ?? 0)), unit: false), style: context.text.titleSmall!.tabular) : null),
          Lines([for (final a in l) AccountLine(a, last: a == l.last)]),
        ],
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text('Balances are what each bank last wrote. ${m.ledger.verified} of ${m.ledger.checked} transactions agree with the balance before and after them.', style: context.text.bodySmall),
        ),
      ],
    ]);
  }
}

class AccountPage extends StatelessWidget {
  const AccountPage(this.id, {super.key});
  final String id;

  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues;
    final a = m.ledger.accounts.where((x) => x.id == id).firstOrNull;
    if (a == null) return const Page2(title: 'Account', children: [Empty(Icons.account_balance_rounded, 'This account is gone', 'None of the messages is about it any more.')]);
    final meta = m.accounts[id] ?? const AccountMeta();
    final t = Totals();
    for (final x in m.report(m.thisMonth).txns.where((x) => x.account.id == id)) {
      t.add(x);
    }
    // The last balance of each day, for as long as there are not more than three months of them.
    final days = <DateTime, int>{for (final (d, b) in a.history) dayOf(d): b};
    final keys = days.keys.toList()..sort();
    final from = keys.isEmpty ? null : (daysBetween(keys.first, m.now) > 90 ? dayOf(m.now.subtract(const Duration(days: 90))) : keys.first);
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
    final recent = a.txns.reversed.take(8).toList();
    Widget sum(String name, int v) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(name, style: context.text.labelSmall), Amount(v, cents: false, style: context.text.titleMedium)]),
        );
    final cats = MonthReport(m.thisMonth, a.txns).categories(Side.expense);
    return Page2(
      title: m.nameOf(a),
      actions: [IconButton(tooltip: 'Search in this account', icon: const Icon(Icons.search_rounded), onPressed: () => openFiltered(context, Filter(account: id)))],
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(children: [
            BankBadge(a.bank, size: 54, color: m.colorOf(a)),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                a.balance == null ? Text('Balance unknown', style: context.text.headlineSmall) : Amount(a.balance!, style: context.text.displaySmall),
                Text('${a.bank.name}${a.updated == null ? '' : ', ${dayName(m, a.updated!)} ${clockOf(a.updated!)}'}', style: context.text.bodySmall),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 18),
        if (line.length > 1)
          Panel(
            child: Plot(
              kind: PlotKind.area,
              labels: labels,
              names: names,
              every: (labels.length / 4).ceil(),
              series: [Serie('Balance', h.accent, line)],
              format: (v) => m.money((v * 100).round(), unit: false),
              brief: (v) => m.brief((v * 100).round()),
            ),
          ),
        const SizedBox(height: 10),
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(m.thisMonth.label, style: context.text.titleSmall),
            const SizedBox(height: 8),
            Row(spacing: 12, children: [sum('In', t.earned), sum('Out', t.spent), sum('Fees', t.fees)]),
          ]),
        ),
        if (cats.isNotEmpty) ...[
          Head('By category', trailing: Text(m.thisMonth.name, style: context.text.bodySmall)),
          Panel(
            child: Ranking(
              parts: [for (final s in cats) Part(s.of.name, s.amount, h.palette[s.of.color], icon: iconOf(s.of.icon), id: s.of.id, count: s.count)],
              money: (v) => m.money(v, unit: false, cents: false),
              onOpen: (p) => openFiltered(context, Filter(account: id, month: m.thisMonth, category: p.id)),
            ),
          ),
        ],
        Head('Transactions', action: 'All ${a.txns.length}', onAction: () => openFiltered(context, Filter(account: id))),
        Lines([for (final x in recent) TxnTile(x, showDay: true, last: x == recent.last)]),
        const Head('This account'),
        Lines([
          Line(
              title: 'Name',
              value: m.nameOf(a),
              icon: Icons.edit_rounded,
              onTap: () async {
                final n = await context.ask('Name', value: m.nameOf(a));
                if (n != null) m.putAccount(id, AccountMeta(name: n.isEmpty || n == a.label ? null : n, color: meta.color, counted: meta.counted));
              }),
          Line(
              title: 'Colour',
              icon: Icons.palette_rounded,
              trailing: Container(width: 26, height: 26, decoration: BoxDecoration(color: Color(m.colorOf(a)), borderRadius: BorderRadius.circular(9))),
              onTap: () async {
                final c = await pickColor(context, [a.bank.color, ..._colors], m.colorOf(a));
                if (c != null) m.putAccount(id, AccountMeta(name: meta.name, color: c == a.bank.color ? null : c, counted: meta.counted));
              }),
          Toggle(
              title: 'Part of the total',
              icon: Icons.functions_rounded,
              on: meta.counted,
              last: true,
              onChange: (v) => m.putAccount(id, AccountMeta(name: meta.name, color: meta.color, counted: v))),
        ]),
        if (a.gaps > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 14, 4, 0),
            child: Text('The balance moved ${a.gaps} time${a.gaps == 1 ? '' : 's'} without a message about it. Those transactions say so.', style: context.text.bodySmall),
          ),
      ],
    );
  }
}

const _colors = [0xff0e5a43, 0xff175a94, 0xffa2341f, 0xff7b5a1e, 0xff6b3a78, 0xff2b3833, 0xff00838f, 0xffc2185b, 0xffef6c00, 0xff558b2f, 0xff4527a0];

Future<int?> pickColor(BuildContext context, List<int> all, int now) => context.sheet<int>(Builder(
      builder: (c) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Colour', style: c.text.headlineSmall),
        const SizedBox(height: 16),
        Wrap(spacing: 12, runSpacing: 12, children: [
          for (final (i, x) in all.indexed)
            Semantics(
              button: true,
              selected: x == now,
              label: 'Colour ${i + 1}',
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => Navigator.pop(c, x),
                child: Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(color: Color(x), borderRadius: BorderRadius.circular(16)),
                  child: x == now ? Icon(Icons.check_rounded, color: Color(x).computeLuminance() > .4 ? Colors.black : Colors.white) : null,
                ),
              ),
            ),
        ]),
      ]),
    ));
