import 'package:flutter/services.dart';
import 'package:lemad_engine/lemad_engine.dart' hide Flow;
import 'package:material_ui/material_ui.dart';

import '../../data/pin.dart';
import '../../data/together.dart';
import '../../platform/native.dart';
import '../home.dart';
import '../parts.dart';
import '../theme.dart';
import '../txns.dart';

/// One budget for several people, without a server: each sends the others a code.
class TogetherPage extends StatefulWidget {
  const TogetherPage({super.key});
  @override
  State<TogetherPage> createState() => _TogetherPageState();
}

class _TogetherPageState extends State<TogetherPage> {
  Month? _month;

  Future<void> _send() async {
    final m = context.still;
    if (m.settings.shareName == null) {
      final n = await context.ask(tr('Your name'), hint: tr('As the others see it'), yes: tr('Next'));
      if (n == null || n.isEmpty) return;
      await m.save(
        (s) => s
          ..shareName = n
          ..shareId ??= newSalt(),
      );
    }
    if (!mounted) return;
    final text = tr(
      'What {0} spent, for our budget in Lemad. Copy this whole message and take it in under Shared budget.\n\n{1}',
      [m.settings.shareName, m.myself.code],
    );
    if (await Native.instance.share(text)) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) context.say(tr('Copied. Send it to the others in any app.'));
  }

  Future<void> _take() async {
    final t = await context.sheet<String>(const _Take());
    if (t == null || !mounted) return;
    try {
      final p = Person.read(t);
      await context.still.putPerson(p);
      if (mounted) context.say(tr('{0} is part of it now.', [p.name]));
    } on FormatException catch (e) {
      if (mounted) context.say(e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues;
    var month = _month ?? m.thisMonth;
    if (month.kind != m.settings.calendar) month = m.monthOf(month.start);
    final mine = m.myself.of(month);
    final all = [
      (m.settings.shareName ?? tr('You'), mine, null as Person?),
      for (final p in m.people) (p.name, p.of(month), p),
    ];
    int sum(Map<String, int> x) => x.values.fold(0, (a, b) => a + b);
    final total = all.fold(0, (s, x) => s + sum(x.$2));
    final cats = <String, List<int>>{};
    for (final (i, x) in all.indexed) {
      x.$2.forEach((k, v) => (cats[k] ??= List.filled(all.length, 0))[i] += v);
    }
    final names = cats.keys.toList()
      ..sort((a, b) => cats[b]!.reduce((x, y) => x + y).compareTo(cats[a]!.reduce((x, y) => x + y)));
    final r = m.report(month);
    // The same person always has the same colour.
    Color colour(int i) => h.palette[const [0, 1, 2, 6, 4, 5, 3, 7][i % 8]];
    final chosen = m.settings.shareCategories;

    Widget split(List<int> v, {double height = 12}) {
      final of = v.fold(0, (a, b) => a + b);
      return ClipRRect(
        borderRadius: BorderRadius.circular(height / 2),
        child: SizedBox(
          height: height,
          child: of == 0
              ? ColoredBox(color: h.raised, child: const SizedBox.expand())
              : Row(
                  spacing: 2,
                  children: [
                    for (final (i, x) in v.indexed)
                      if (x > 0)
                        Expanded(
                          flex: (x / of * 1000).ceil(),
                          child: ColoredBox(color: colour(i), child: const SizedBox.expand()),
                        ),
                  ],
                ),
        ),
      );
    }

    return Page2(
      title: tr('Shared budget'),
      lead: tr(
        'For a home, a couple or a trip. Everyone sends a code with what they spent by day and category. No names of others, no accounts and no messages are in it.',
      ),
      children: [
        MonthBar(month: month, onMonth: (x) => setState(() => _month = x)),
        const SizedBox(height: 8),
        Panel(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr('Spent together'), style: context.text.titleSmall!.copyWith(color: h.soft)),
              Amount(total, cents: false, style: context.text.displayMedium),
              const SizedBox(height: 14),
              split([for (final x in all) sum(x.$2)], height: 18),
              const SizedBox(height: 10),
              for (final (i, x) in all.indexed)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      Container(
                        width: 11,
                        height: 11,
                        decoration: BoxDecoration(color: colour(i), borderRadius: BorderRadius.circular(4)),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            text: x.$1,
                            children: [
                              if (x.$3 case final p?)
                                TextSpan(text: tr('  as of {0}', [dayName(m, p.sent)]), style: context.text.bodySmall),
                            ],
                          ),
                          style: context.text.titleSmall,
                        ),
                      ),
                      Text(m.money(sum(x.$2), unit: false, cents: false), style: context.text.titleSmall!.tabular),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Panel(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: () {
            Future<void> set() async {
              final s = await context.ask(
                tr('Budget for all of you'),
                value: m.settings.shareBudget == null ? '' : '${m.settings.shareBudget! ~/ 100}',
                hint: tr('Amount for a month'),
                keyboard: TextInputType.number,
              );
              if (s == null) return;
              final v = readAmount(s.isEmpty ? '0' : s);
              if (v != null) await m.save((x) => x.shareBudget = v == 0 ? null : v);
            }

            return m.settings.shareBudget == null
                ? Line(
                    icon: Icons.track_changes_rounded,
                    title: tr('Set a budget for all of you'),
                    last: true,
                    onTap: set,
                  )
                : BudgetBar(
                    name: tr('Together'),
                    spent: total,
                    budget: m.settings.shareBudget!,
                    pace: month.has(m.now) ? r.daysSoFar(m.now) / month.days : null,
                    onTap: set,
                  );
          }(),
        ),
        const SizedBox(height: 14),
        Row(
          spacing: 10,
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _send,
                icon: const Icon(Icons.ios_share_rounded, size: 19),
                label: Text(tr('Send mine')),
              ),
            ),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _take,
                icon: const Icon(Icons.content_paste_rounded, size: 19),
                label: Text(tr('Take one in')),
              ),
            ),
          ],
        ),
        if (names.isNotEmpty) ...[
          Head(tr('Where it went')),
          Panel(
            child: Column(
              children: [
                for (final n in names.take(10))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(child: Text(n, style: context.text.titleSmall)),
                            Text(
                              m.money(cats[n]!.reduce((a, b) => a + b), unit: false, cents: false),
                              style: context.text.titleSmall!.tabular,
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        LayoutBuilder(
                          builder: (context, box) {
                            final most = cats[names.first]!.reduce((a, b) => a + b),
                                of = cats[n]!.reduce((a, b) => a + b);
                            return Align(
                              alignment: Alignment.centerLeft,
                              child: SizedBox(
                                width: (box.maxWidth * of / most).clamp(8, box.maxWidth),
                                child: split(cats[n]!),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (m.people.isNotEmpty) ...[
          Head(tr('Who is part of it')),
          Lines([
            for (final p in m.people)
              Line(
                icon: Icons.person_rounded,
                title: p.name,
                text: tr('Sent {0}. Ask for a new code to see what came since.', [dayName(m, p.sent)]),
                last: p == m.people.last,
                trailing: IconButton(
                  tooltip: tr('Remove'),
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () async {
                    if (await context.sure(
                      tr('Remove {0}?', [p.name]),
                      tr('What {0} sent you is taken out of this budget.', [p.name]),
                      tr('Remove'),
                    )) {
                      await m.removePerson(p);
                    }
                  },
                ),
              ),
          ]),
        ],
        Head(tr('What you share')),
        Lines([
          if (m.settings.shareName != null)
            Line(
              title: tr('Your name'),
              value: m.settings.shareName,
              onTap: () async {
                final n = await context.ask(tr('Your name'), value: m.settings.shareName!);
                if (n != null && n.isNotEmpty) await m.save((s) => s.shareName = n);
              },
            ),
          Toggle(
            title: tr('All categories'),
            text: chosen == null ? tr('Everything you spend') : tr('Only the ones below'),
            on: chosen == null,
            last: chosen == null,
            onChange: (v) => m.save(
              (s) => s.shareCategories = v
                  ? null
                  : ['food', 'groceries', 'home', 'bills'].where((c) => m.categories.any((x) => x.id == c)).toList(),
            ),
          ),
          if (chosen != null)
            for (final c in m.categories.where((c) => c.side == Side.expense && !c.hidden))
              Line(
                leading: CategoryBadge(c, size: 34),
                title: c.label,
                go: false,
                onTap: () => m.save(
                  (s) => s.shareCategories = chosen.contains(c.id)
                      ? chosen.where((x) => x != c.id).toList()
                      : [...chosen, c.id],
                ),
                trailing: Icon(
                  chosen.contains(c.id) ? Icons.check_circle_rounded : Icons.circle_outlined,
                  color: chosen.contains(c.id) ? h.accent : h.soft,
                ),
              ),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
          child: Text(
            tr('The code covers the last hundred days. It is not encrypted: whoever has it can see your sums by day.'),
            style: context.text.bodySmall,
          ),
        ),
      ],
    );
  }
}

class _Take extends StatefulWidget {
  const _Take();
  @override
  State<_Take> createState() => _TakeState();
}

class _TakeState extends State<_Take> {
  final _field = TextEditingController();
  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(tr('Take in a code'), style: context.text.headlineSmall),
      const SizedBox(height: 4),
      Text(tr('Copy the whole message that you were sent.'), style: context.text.bodySmall),
      const SizedBox(height: 14),
      TextField(
        controller: _field,
        maxLines: 4,
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(hintText: 'lemad1:…'),
      ),
      const SizedBox(height: 12),
      Row(
        spacing: 10,
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () async {
                final t = await Clipboard.getData(Clipboard.kTextPlain);
                if (mounted && t?.text != null) setState(() => _field.text = t!.text!);
              },
              child: Text(tr('Paste')),
            ),
          ),
          Expanded(
            child: FilledButton(
              onPressed: _field.text.trim().isEmpty ? null : () => Navigator.pop(context, _field.text),
              child: Text(tr('Take it in')),
            ),
          ),
        ],
      ),
    ],
  );
}
