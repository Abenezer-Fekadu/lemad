import 'package:material_ui/material_ui.dart' hide Flow;
import 'package:lemad_engine/lemad_engine.dart';

import '../data/model.dart';
import 'calendar.dart';
import 'icons.dart';
import 'manage/categories.dart';
import 'parts.dart';
import 'theme.dart';
import 'txns.dart';

/// What to show of all transactions.
class Filter {
  const Filter({
    this.text = '',
    this.account,
    this.flow,
    this.category,
    this.month,
    this.day,
    this.feesOnly = false,
    this.party,
  });
  final String text;
  final String? account, category, party;
  final Flow? flow;
  final Month? month;
  final DateTime? day;
  final bool feesOnly;

  Filter copyWith({
    String? text,
    Object? account = _s,
    Object? flow = _s,
    Object? category = _s,
    Object? month = _s,
    Object? day = _s,
    bool? feesOnly,
    Object? party = _s,
  }) => Filter(
    text: text ?? this.text,
    account: account == _s ? this.account : account as String?,
    flow: flow == _s ? this.flow : flow as Flow?,
    category: category == _s ? this.category : category as String?,
    month: month == _s ? this.month : month as Month?,
    day: day == _s ? this.day : day as DateTime?,
    party: party == _s ? this.party : party as String?,
    feesOnly: feesOnly ?? this.feesOnly,
  );
  static const _s = Object();

  bool get any =>
      account != null || flow != null || category != null || month != null || day != null || feesOnly || party != null;

  /// [more] is what else can be found of a transaction, like the name that the user gave its account.
  List<Txn> of(List<Txn> all, [String Function(Txn)? more]) {
    // Every word has to be somewhere. Amounts may be typed with commas.
    final words = text
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .map((w) => RegExp(r'^[\d,]+(\.\d+)?$').hasMatch(w) ? w.replaceAll(',', '') : w)
        .toList();
    final who = party == null ? null : nameKey(party);
    return [
      for (final t in all)
        if ((account == null || t.account.id == account) &&
            (flow == null || t.p.flow == flow) &&
            (category == null || t.category.id == category || t.within(category!) > 0) &&
            (month == null || month!.has(t.date)) &&
            (day == null || dayOf(t.date) == day) &&
            (!feesOnly || t.fees > 0) &&
            (who == null || nameKey(t.title) == who) &&
            words.every((w) => t.haystack.contains(w) || (more?.call(t).contains(w) ?? false)))
          t,
    ];
  }
}

Future<void> openFiltered(BuildContext context, Filter f) => context.go(
  Scaffold(
    appBar: AppBar(title: Text(tr('Transactions'))),
    body: ActivityPage(start: f),
  ),
);
Future<void> openDay(BuildContext context, DateTime d) => context.sheet<void>(DaySheet(dayOf(d)));

class ActivityPage extends StatefulWidget {
  const ActivityPage({super.key, this.start = const Filter(), this.root = false});
  final Filter start;
  final bool root;
  @override
  State<ActivityPage> createState() => _ActivityPageState();
}

class _ActivityPageState extends State<ActivityPage> {
  late Filter _f = widget.start;
  final _search = TextEditingController();
  Ledger? _of;
  Filter? _with;
  List<Txn> _found = const [];
  List<Object> _rows = const [];

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _set(Filter f) => setState(() => _f = f);

  void _read(AppModel m) {
    if (_of == m.ledger && _with == _f) return;
    _of = m.ledger;
    _with = _f;
    final names = <String, String>{};
    _found = _f.of(
      m.ledger.txns,
      (t) =>
          '${names[t.account.id] ??= m.nameOf(t.account).toLowerCase()} ${kindName(t.p.kind, t.incoming).toLowerCase()} ${t.incoming ? 'in income' : 'out'} ${t.own ? 'own' : ''}',
    );
    final rows = <Object>[];
    DateTime? day;
    for (final t in _found) {
      final d = dayOf(t.date);
      if (d != day) {
        rows.add((d, Totals()));
        day = d;
      }
      final sum = (rows.lastWhere((r) => r is (DateTime, Totals)) as (DateTime, Totals)).$2;
      _f.category == null ? sum.add(t) : sum.addWithin(t, _f.category!);
      rows.add(t);
    }
    _rows = rows;
  }

  Future<void> _account(AppModel m) async {
    final a = await context.sheet<String>(
      Builder(
        builder: (c) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('Account'), style: c.text.headlineSmall),
            const SizedBox(height: 8),
            Line(
              title: tr('All accounts'),
              icon: Icons.all_inclusive_rounded,
              onTap: () => Navigator.pop(c, ''),
              go: false,
            ),
            for (final a in m.openAccounts)
              Line(
                leading: BankBadge(a.bank, size: 36, color: m.colorOf(a)),
                title: m.nameOf(a),
                value: '${a.txns.length}',
                onTap: () => Navigator.pop(c, a.id),
                last: a == m.openAccounts.last,
                go: false,
              ),
          ],
        ),
      ),
    );
    if (a != null) _set(_f.copyWith(account: a.isEmpty ? null : a));
  }

  /// Accounts and categories that are meant by what is typed, and with a chosen account, its categories.
  List<Widget> _offers(AppModel m) {
    final q = _f.text.trim().toLowerCase();
    if (q.length >= 2) {
      bool like(String s) => s.toLowerCase().split(' ').any((w) => w.startsWith(q)) || s.toLowerCase().startsWith(q);
      void take(Filter f) {
        _search.clear();
        _set(f.copyWith(text: ''));
      }

      return [
        if (_f.account == null)
          for (final a in m.openAccounts.where((a) => like(m.nameOf(a)) || like(a.bank.name)).take(4))
            Pill(
              tr('In {0}', [m.nameOf(a)]),
              icon: Icons.account_balance_wallet_rounded,
              on: false,
              onTap: () => take(_f.copyWith(account: a.id)),
            ),
        if (_f.category == null)
          for (final c in m.categories.where((c) => !c.hidden && like(c.label)).take(4))
            Pill(
              tr('All {0}', [c.label]),
              icon: iconOf(c.icon),
              on: false,
              onTap: () => take(_f.copyWith(category: c.id)),
            ),
      ];
    }
    if (_f.account == null) return const [];
    final by = <String, int>{};
    for (final t in Filter(account: _f.account, flow: _f.flow, month: _f.month, day: _f.day).of(m.ledger.txns)) {
      if (t.places.length < 2) {
        by.update(t.category.id, (v) => v + t.p.amount, ifAbsent: () => t.p.amount);
      } else {
        for (final (c, n) in t.places) {
          by.update(c.id, (v) => v + n, ifAbsent: () => n);
        }
      }
    }
    if (by.length < 2) return const [];
    final ids = by.keys.toList()..sort((a, b) => by[b]!.compareTo(by[a]!));
    return [
      for (final id in ids)
        Pill(
          '${m.category(id).label}  ${m.brief(by[id]!)}',
          icon: iconOf(m.category(id).icon),
          on: _f.category == id,
          onTap: () => _set(_f.copyWith(category: _f.category == id ? null : id)),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues;
    _read(m);
    final offers = _offers(m);
    final sums = Totals();
    for (final t in _found) {
      _f.category == null ? sums.add(t) : sums.addWithin(t, _f.category!);
    }
    final account = _f.account == null ? null : m.ledger.accounts.where((a) => a.id == _f.account).firstOrNull;
    return Wide(
      child: CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(16, widget.root ? MediaQuery.paddingOf(context).top + 14 : 4, 16, 0),
            sliver: SliverList.list(
              children: [
                if (widget.root)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 0, 0, 12),
                    child: Row(
                      children: [
                        Expanded(child: Text(tr('Activity'), style: context.text.headlineMedium)),
                        IconButton.filled(
                          onPressed: () => addCash(context),
                          tooltip: tr('Add cash'),
                          style: IconButton.styleFrom(
                            backgroundColor: h.accent,
                            foregroundColor: h.onAccent,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                          ),
                          icon: const Icon(Icons.add_rounded, size: 26),
                        ),
                      ],
                    ),
                  ),
                TextField(
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  onChanged: (v) => _set(_f.copyWith(text: v)),
                  decoration: InputDecoration(
                    hintText: tr('Name, account, category, amount…'),
                    prefixIcon: Icon(Icons.search_rounded, color: h.soft),
                    suffixIcon: _f.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: tr('Clear'),
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () {
                              _search.clear();
                              _set(_f.copyWith(text: ''));
                            },
                          ),
                  ),
                ),
                const SizedBox(height: 6),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.none,
                  child: Row(
                    spacing: 8,
                    children: [
                      if (_f.any)
                        Pill(
                          tr('Clear'),
                          icon: Icons.close_rounded,
                          on: false,
                          onTap: () => _set(Filter(text: _f.text)),
                        ),
                      if (_f.day != null)
                        Pill(dayName(m, _f.day!), on: true, onTap: () => _set(_f.copyWith(day: null))),
                      if (_f.party != null) Pill(_f.party!, on: true, onTap: () => _set(_f.copyWith(party: null))),
                      Pill(
                        account == null ? tr('Account') : m.nameOf(account),
                        on: account != null,
                        menu: true,
                        onTap: () => _account(m),
                      ),
                      Pill(
                        _f.month?.label ?? tr('Month'),
                        on: _f.month != null,
                        menu: true,
                        onTap: () async {
                          if (_f.month != null) return _set(_f.copyWith(month: null));
                          final x = await pickMonth(context, null);
                          if (x != null) _set(_f.copyWith(month: x, day: null));
                        },
                      ),
                      Pill(
                        tr('In'),
                        on: _f.flow == Flow.incoming,
                        onTap: () => _set(_f.copyWith(flow: _f.flow == Flow.incoming ? null : Flow.incoming)),
                      ),
                      Pill(
                        tr('Out'),
                        on: _f.flow == Flow.outgoing,
                        onTap: () => _set(_f.copyWith(flow: _f.flow == Flow.outgoing ? null : Flow.outgoing)),
                      ),
                      Pill(
                        _f.category == null ? tr('Category') : m.category(_f.category!).label,
                        on: _f.category != null,
                        menu: true,
                        onTap: () async {
                          if (_f.category != null) return _set(_f.copyWith(category: null));
                          final c = await pickCategory(context, null);
                          if (c != null) _set(_f.copyWith(category: c.id));
                        },
                      ),
                      Pill(
                        tr('With fees'),
                        on: _f.feesOnly,
                        onTap: () => _set(_f.copyWith(feesOnly: !_f.feesOnly)),
                      ),
                    ],
                  ),
                ),
                Grow(
                  child: offers.isEmpty
                      ? const SizedBox(width: double.infinity)
                      : SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          clipBehavior: Clip.none,
                          child: Row(spacing: 8, children: offers),
                        ),
                ),
                if (_found.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
                    child: Text(
                      tr('{0} transaction{1}  ·  {2} in  ·  {3} out  ·  {4} fees', [
                        _found.length,
                        _found.length == 1 ? '' : 's',
                        m.money(sums.earned, unit: false, cents: false),
                        m.money(sums.spent, unit: false, cents: false),
                        m.money(sums.fees, unit: false, cents: false),
                      ]),
                      style: context.text.bodySmall!.tabular,
                    ),
                  ),
              ],
            ),
          ),
          if (_found.isEmpty)
            SliverToBoxAdapter(
              child: _f.any || _f.text.isNotEmpty
                  ? Empty(
                      Icons.search_off_rounded,
                      tr('Nothing found'),
                      tr('Try fewer words or another filter.'),
                      action: tr('Clear all'),
                      onAction: () {
                        _search.clear();
                        _set(const Filter());
                      },
                    )
                  : Empty(
                      Icons.receipt_long_rounded,
                      tr('No transactions yet'),
                      tr('They appear here as soon as your bank sends a message.'),
                    ),
            )
          else
            SliverPadding(
              padding: EdgeInsets.fromLTRB(16, 4, 16, 28 + MediaQuery.paddingOf(context).bottom),
              sliver: SliverList.builder(
                itemCount: _rows.length,
                itemBuilder: (context, i) {
                  final r = _rows[i];
                  if (r is (DateTime, Totals)) {
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
                      child: Row(
                        children: [
                          Expanded(child: Text(dayName(m, r.$1), style: context.text.titleSmall)),
                          Text(
                            [
                              if (r.$2.earned > 0) '+${m.money(r.$2.earned, unit: false, cents: false)}',
                              if (r.$2.spent > 0) m.money(-r.$2.spent, unit: false, cents: false),
                            ].join('   '),
                            style: context.text.bodySmall!.tabular,
                          ),
                        ],
                      ),
                    );
                  }
                  final first = i == 0 || _rows[i - 1] is! Txn, last = i == _rows.length - 1 || _rows[i + 1] is! Txn;
                  return Material(
                    color: h.surface,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(first ? 20 : 0),
                      bottom: Radius.circular(last ? 20 : 0),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: TxnTile(r as Txn, last: last),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
