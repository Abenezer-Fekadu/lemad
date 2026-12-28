import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:lemad_engine/lemad_engine.dart';
import 'package:material_ui/material_ui.dart' hide Flow;

import '../../data/model.dart';
import '../../data/plan.dart';
import '../icons.dart';
import '../parts.dart';
import '../theme.dart';
import '../txns.dart';
import 'budgets.dart' show DialPainter;

/// How far a goal is, around its picture.
class GoalRing extends StatelessWidget {
  const GoalRing(this.p, {super.key, this.size = 64});
  final Progress p;
  final double size;
  @override
  Widget build(BuildContext context) {
    final h = context.hues, color = p.done ? h.good : h.palette[p.goal.color % h.palette.length];
    return Semantics(
      label: '${(p.share * 100).floor()}%',
      child: SizedBox.square(
        dimension: size,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: p.share),
          duration: context.ms(1000),
          curve: Curves.easeOutCubic,
          builder: (_, t, child) => CustomPaint(
            painter: DialPainter(t, null, color, h, width: size * .08, sweep: 2 * math.pi),
            child: child,
          ),
          child: Center(child: Badge2(p.done ? Icons.check_rounded : iconOf(p.goal.icon), color, size: size * .69)),
        ),
      ),
    );
  }
}

/// What to do for it, in a line.
String goalAdvice(AppModel m, Progress p) {
  if (p.done) return tr('It is all there.');
  final left = m.money(p.left, cents: false);
  if (p.goal.by == null) return tr('{0} to go', [left]);
  final day = dayLabel(p.goal.by!, m.settings.calendar, year: daysBetween(m.now, p.goal.by!).abs() > 300);
  if (p.months == 0) return tr('{0} was the day, {1} to go', [day, left]);
  return tr('{0} a month until {1}', [m.money(p.monthly!, cents: false), day]);
}

class GoalTile extends StatelessWidget {
  const GoalTile(this.p, {super.key, this.last = false});
  final Progress p;
  final bool last;
  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues;
    return InkWell(
      onTap: () => openGoal(context, p.goal.id),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.symmetric(vertical: 13),
        decoration: BoxDecoration(
          border: last ? null : Border(bottom: BorderSide(color: h.line)),
        ),
        child: Row(
          children: [
            GoalRing(p, size: 58),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(button: true, child: Text(p.goal.name, style: context.text.titleMedium!.w(560))),
                  Text(
                    tr('{0} of {1}', [m.money(p.saved, cents: false), m.money(p.goal.target, cents: false)]),
                    style: context.text.bodySmall!.tabular.copyWith(color: h.ink),
                  ),
                  Text(goalAdvice(m, p), style: context.text.bodySmall!.tabular),
                ],
              ),
            ),
            if (p.goal.account == null && !p.done)
              IconButton(
                tooltip: tr('Put aside'),
                icon: Icon(Icons.add_circle_rounded, color: h.accent, size: 30),
                onPressed: () => putAside(context, p),
              ),
          ],
        ),
      ),
    );
  }
}

class GoalsPage extends StatelessWidget {
  const GoalsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final m = context.model, all = m.goals;
    final need = all.fold(0, (s, p) => s + (p.monthly ?? 0)), kept = m.kept;
    return Page2(
      title: tr('Goals'),
      floating: FloatingActionButton.extended(
        onPressed: () => editGoal(context),
        icon: const Icon(Icons.add_rounded),
        label: Text(tr('Add a goal')),
      ),
      children: [
        if (all.isEmpty)
          Empty(
            Icons.savings_rounded,
            tr('What do you save for?'),
            tr('Set an amount and a day. Lemad says how much to put aside each month, and how far you are.'),
          )
        else
          Lines([for (final p in all) GoalTile(p, last: p == all.last)]),
        if (need > 0 && kept != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 14, 4, 0),
            child: Text(
              kept >= need
                  ? tr('Together that is {0} a month. Lately about {1} was left over each month, so it fits.', [
                      m.money(need, cents: false),
                      m.money(kept, cents: false),
                    ])
                  : tr(
                      'Together that is {0} a month. Lately about {1} was left over each month, so a later day may suit you better.',
                      [m.money(need, cents: false), m.money(math.max(0, kept), cents: false)],
                    ),
              style: context.text.bodyMedium!.copyWith(color: context.hues.soft),
            ),
          ),
      ],
    );
  }
}

Future<void> openGoal(BuildContext context, String id) => context.sheet<void>(_GoalSheet(id));

class _GoalSheet extends StatelessWidget {
  const _GoalSheet(this.id);
  final String id;
  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues;
    final p = m.goals.where((x) => x.goal.id == id).firstOrNull;
    if (p == null) return const SizedBox(height: 40);
    final g = p.goal, moves = g.moves.reversed.toList();
    final account = g.account == null ? null : m.ledger.accounts.where((a) => a.id == g.account).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(child: GoalRing(p, size: 132)),
        const SizedBox(height: 14),
        Text(g.name, textAlign: TextAlign.center, style: context.text.headlineSmall),
        const SizedBox(height: 4),
        Text(
          tr('{0} of {1}', [m.money(p.saved, cents: false), m.money(g.target, cents: false)]),
          textAlign: TextAlign.center,
          style: context.text.titleMedium!.tabular,
        ),
        const SizedBox(height: 2),
        Text(
          goalAdvice(m, p),
          textAlign: TextAlign.center,
          style: context.text.bodyMedium!.tabular.copyWith(color: h.soft),
        ),
        if (g.account != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              account == null
                  ? tr('The account that it followed is gone. Choose another one.')
                  : tr('It follows the balance of {0}.', [m.nameOf(account)]),
              textAlign: TextAlign.center,
              style: context.text.bodySmall,
            ),
          ),
        const SizedBox(height: 18),
        Row(
          spacing: 10,
          children: [
            Expanded(
              child: OutlinedButton(onPressed: () => editGoal(context, g), child: Text(tr('Change'))),
            ),
            if (g.account == null)
              Expanded(
                child: FilledButton(onPressed: () => putAside(context, p), child: Text(tr('Put aside'))),
              ),
          ],
        ),
        if (g.account == null && moves.isNotEmpty) ...[
          Head(tr('So far'), padding: const EdgeInsets.fromLTRB(0, 22, 0, 2)),
          for (final x in moves.take(20))
            Row(
              children: [
                Expanded(child: Text(dayName(m, x.$1), style: context.text.bodyMedium)),
                Text(m.money(x.$2, sign: true, cents: false), style: context.text.titleSmall!.tabular),
                IconButton(
                  tooltip: tr('Remove'),
                  icon: Icon(Icons.close_rounded, size: 18, color: h.soft),
                  onPressed: () {
                    m.putGoal(g.copyWith(moves: [...g.moves]..remove(x)));
                  },
                ),
              ],
            ),
        ],
      ],
    );
  }
}

Future<void> putAside(BuildContext context, Progress p) => context.sheet<void>(_Put(p));

class _Put extends StatefulWidget {
  const _Put(this.p);
  final Progress p;
  @override
  State<_Put> createState() => _PutState();
}

class _PutState extends State<_Put> {
  final _amount = TextEditingController();
  int _way = 1;
  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = context.model, p = widget.p, h = context.hues;
    final n = readAmount(_amount.text) ?? 0, much = _way < 0 && n > p.saved;
    final offers = {
      ?p.monthly: tr('For this month: {0}', [m.brief(p.monthly ?? 0)]),
      if (p.left > 0) p.left: tr('All of it: {0}', [m.brief(p.left)]),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(p.goal.name, style: context.text.headlineSmall),
        const SizedBox(height: 14),
        Pick(value: _way, options: {1: tr('Put aside'), -1: tr('Take out')}, onPick: (v) => setState(() => _way = v)),
        const SizedBox(height: 12),
        TextField(
          controller: _amount,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: context.text.displaySmall!.tabular,
          decoration: InputDecoration(
            prefixText: '${m.settings.currency} ',
            hintText: '0',
            errorText: much ? tr('There is only {0}.', [m.money(p.saved, cents: false)]) : null,
          ),
          onChanged: (_) => setState(() {}),
        ),
        if (_way > 0 && offers.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final MapEntry(key: v, value: name) in offers.entries)
                  Pill(
                    name,
                    on: n == v,
                    ground: h.raised,
                    onTap: () => setState(() => _amount.text = AppModel.digits(v, cents: v % 100 != 0)),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 10),
        Text(tr('Lemad only keeps count. It does not move your money.'), style: context.text.bodySmall),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: n == 0 || much
              ? null
              : () {
                  HapticFeedback.lightImpact();
                  Navigator.pop(context);
                  m.putGoal(p.goal.copyWith(moves: [...p.goal.moves, (m.now, n * _way)]));
                  if (!p.done && n * _way >= p.left) context.say(tr('You did it! {0} is all there.', [p.goal.name]));
                },
          child: Text(tr('Save')),
        ),
      ],
    );
  }
}

const _pictures = ['saving', 'home', 'transport', 'education', 'travel', 'gift', 'tools', 'health', 'baby', 'star'];

Future<void> editGoal(BuildContext context, [Goal? g]) => context.sheet<void>(_Edit(g));

class _Edit extends StatefulWidget {
  const _Edit(this.g);
  final Goal? g;
  @override
  State<_Edit> createState() => _EditState();
}

class _EditState extends State<_Edit> {
  late final _name = TextEditingController(text: widget.g?.name);
  late final _amount = TextEditingController(
    text: switch (widget.g?.target) {
      final a? => AppModel.digits(a, cents: a % 100 != 0),
      _ => '',
    },
  );
  late String _icon = widget.g?.icon ?? 'saving';
  late DateTime? _by = widget.g?.by;
  late String? _account = widget.g?.account;

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _follow(AppModel m) async {
    final to = await context.sheet<String>(
      Builder(
        builder: (c) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('Where is it saved?'), style: c.text.headlineSmall),
            const SizedBox(height: 8),
            Line(
              icon: Icons.edit_rounded,
              title: tr('I say what I put aside'),
              go: false,
              onTap: () => Navigator.pop(c, ''),
            ),
            for (final a in m.openAccounts.where((a) => a.balance != null))
              Line(
                leading: BankBadge(a.bank, size: 34, color: m.colorOf(a)),
                title: m.nameOf(a),
                text: tr('Its whole balance is what is saved'),
                go: false,
                onTap: () => Navigator.pop(c, a.id),
              ),
          ],
        ),
      ),
    );
    if (to != null) setState(() => _account = to.isEmpty ? null : to);
  }

  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues, g = widget.g;
    final target = readAmount(_amount.text) ?? 0;
    final account = _account == null ? null : m.ledger.accounts.where((a) => a.id == _account).firstOrNull;
    final color = _pictures.indexOf(_icon).clamp(0, _pictures.length) % h.palette.length;
    final goal = Goal(
      id: g?.id ?? 'goal-${m.now.microsecondsSinceEpoch}',
      name: _name.text.trim(),
      icon: _icon,
      color: _icon == g?.icon ? g!.color : color,
      target: target,
      start: g?.start ?? m.now,
      by: _by,
      account: _account,
      moves: g?.moves ?? const [],
    );
    final p = Progress(goal, _account == null ? goal.put : account?.balance ?? 0, m.now);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(g == null ? tr('Add a goal') : tr('Change the goal'), style: context.text.headlineSmall),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (i, x) in _pictures.indexed)
              Semantics(
                button: true,
                selected: x == _icon,
                child: GestureDetector(
                  onTap: () => setState(() => _icon = x),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(17),
                      border: Border.all(color: x == _icon ? h.accent : Colors.transparent, width: 2),
                    ),
                    padding: const EdgeInsets.all(2),
                    child: Badge2(iconOf(x), h.palette[i % h.palette.length]),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(hintText: tr('What for?')),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: context.text.headlineSmall!.tabular,
          decoration: InputDecoration(prefixText: '${m.settings.currency} ', hintText: tr('How much?')),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 6),
        Line(
          icon: Icons.event_rounded,
          title: tr('By when'),
          value: _by == null ? tr('No hurry') : dayLabel(_by!, m.settings.calendar, year: true),
          trailing: _by == null
              ? null
              : IconButton(
                  tooltip: tr('Clear'),
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () => setState(() => _by = null),
                ),
          onTap: () async {
            final first = dayOf(m.now).add(const Duration(days: 1));
            final d = await showDatePicker(
              context: context,
              initialDate: _by != null && _by!.isAfter(first) ? _by! : DateTime(m.now.year, m.now.month + 6, m.now.day),
              firstDate: first,
              lastDate: DateTime(m.now.year + 40),
            );
            if (d != null) setState(() => _by = dayOf(d));
          },
        ),
        Line(
          icon: Icons.account_balance_wallet_rounded,
          title: tr('Saved in'),
          value: account == null ? tr('I say what I put aside') : m.nameOf(account),
          last: true,
          onTap: () => _follow(m),
        ),
        Grow(
          child: target == 0 || _by == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(goalAdvice(m, p), style: context.text.titleSmall!.tabular.copyWith(color: h.accent)),
                ),
        ),
        const SizedBox(height: 14),
        Row(
          spacing: 10,
          children: [
            if (g != null)
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    Navigator.of(context)
                      ..pop()
                      ..pop();
                    m.removeGoal(g);
                    context.say(tr('The goal is removed.'), action: tr('Undo'), onAction: () => m.putGoal(g));
                  },
                  child: Text(tr('Remove')),
                ),
              ),
            Expanded(
              child: FilledButton(
                onPressed: target > 0 && goal.name.isNotEmpty
                    ? () {
                        Navigator.pop(context);
                        m.putGoal(goal);
                      }
                    : null,
                child: Text(tr('Save')),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
