import 'package:flutter/services.dart';
import 'package:lemad_engine/lemad_engine.dart' hide Flow;
import 'package:material_ui/material_ui.dart';

import '../../data/groups.dart';
import '../../data/model.dart';
import '../../platform/native.dart';
import '../glyphs.dart';
import '../home.dart';
import '../icons.dart';
import '../parts.dart';
import '../theme.dart';
import '../txns.dart';

/// The same person always has the same colour, on every phone.
Color memberColor(Hues h, Group g, String id) {
  final all = g.members.keys.toList()..sort();
  return h.palette[const [0, 1, 2, 6, 4, 5, 3, 7][all.indexOf(id).clamp(0, 99) % 8]];
}

String memberName(Group g, String id) => id == g.me ? tr('You') : g.members[id]?.name ?? '?';

class _Face extends StatelessWidget {
  const _Face(this.g, this.id, {this.size = 36});
  final Group g;
  final String id;
  final double size;
  @override
  Widget build(BuildContext context) {
    final h = context.hues, c = memberColor(h, g, id), n = (g.members[id]?.name ?? '').trim();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: h.tint(c), shape: BoxShape.circle),
      child: ExcludeSemantics(
        child: Text(
          n.isEmpty ? '?' : String.fromCharCode(n.runes.first).toUpperCase(),
          textScaler: TextScaler.noScaling,
          style: context.text.titleSmall!.copyWith(fontSize: size * .42),
        ),
      ),
    );
  }
}

/// People to share some payments with, without a server.
class GroupsPage extends StatelessWidget {
  const GroupsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues;
    final all = m.groups.values.toList()..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    String standing(Group g) {
      if (g.splits) {
        final b = g.balances[g.me] ?? 0;
        return b == 0
            ? (g.open.isEmpty ? tr('Nothing in it yet') : tr('You are even'))
            : b > 0
            ? tr('You get back {0}', [m.money(b, cents: false)])
            : tr('You owe {0}', [m.money(-b, cents: false)]);
      }
      final spent = g.open.where((x) => m.thisMonth.has(x.date)).fold(0, (s, x) => s + x.amount);
      return g.budget == null
          ? tr('{0} this month', [m.money(spent, cents: false)])
          : tr('{0} of {1}', [m.money(spent, cents: false), m.money(g.budget!, cents: false)]);
    }

    return Page2(
      title: tr('Groups'),
      lead: all.isEmpty
          ? null
          : tr('You choose which payments go into a group. The others see those, and nothing else of yours.'),
      children: [
        if (all.isEmpty)
          Empty(
            Icons.group_rounded,
            tr('Share some payments'),
            tr(
              'With your partner, family or friends. You choose which payments go in, and send them as a link in any app. There is no account and no server.',
            ),
          )
        else
          for (final g in all)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Panel(
                onTap: () => context.go<void>(GroupPage(g.id)),
                child: Row(
                  children: [
                    Badge2(iconOf(g.icon), h.accent, size: 50),
                    const SizedBox(width: 15),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(g.name, style: context.text.titleLarge, maxLines: 1, overflow: TextOverflow.ellipsis),
                          Text(standing(g), style: context.text.bodyMedium!.tabular),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              for (final p in g.people.take(6))
                                Padding(padding: const EdgeInsets.only(right: 5), child: _Face(g, p.id, size: 26)),
                              if (g.people.length > 6) Text('+${g.people.length - 6}', style: context.text.bodySmall),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, size: 20, color: h.soft),
                  ],
                ),
              ),
            ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: () async {
            final g = await context.sheet<Group>(const _New());
            if (g != null && context.mounted) await context.go<void>(GroupPage(g.id));
          },
          icon: const Icon(Icons.add_rounded),
          label: Text(tr('New group')),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => askCode(context),
          icon: const Icon(Icons.content_paste_rounded, size: 19),
          label: Text(tr('Take in a code')),
        ),
      ],
    );
  }
}

// ---- codes

/// Asks for a message with a code, and does what is in it.
Future<void> askCode(BuildContext context) async {
  final t = await context.sheet<String>(const _Take());
  if (t != null && context.mounted) await takeCode(context, t);
}

/// Takes in what someone sent. For a group that is not here yet, it is asked who one is in it.
///
/// [open] shows the group in any case: the page that is there may be on its way out.
Future<void> takeCode(BuildContext context, String text, {bool open = false}) async {
  final m = context.still;
  final Group g;
  try {
    g = Group.read(text);
  } on FormatException catch (e) {
    return context.say(e.message);
  }
  if (m.groups[g.id] != null) {
    final n = await m.takeGroup(g);
    if (!context.mounted) return;
    final now = m.groups[g.id]!;
    context.say(
      n == 0
          ? tr('{0} is up to date.', [now.name])
          : n == 1
          ? tr('One new payment in {0}.', [now.name])
          : tr('{0} new payments in {1}.', [n, now.name]),
    );
  } else {
    if (await context.sheet<bool>(_Join(g)) != true || !context.mounted) return;
  }
  // Not twice, if it is already open.
  if (open || GroupPage.shown != g.id) await context.go<void>(GroupPage(g.id));
}

Future<void> sendCode(BuildContext context, Group g, {bool all = false}) async {
  final m = context.still, links = g.codes(all: all);
  final text = tr('{0} in Lemad, from {1}. Tap the link, or copy this whole message and take it in under Groups.', [
    g.name,
    g.members[g.me]?.name ?? '',
  ]);
  final message = '$text\n\n${links.join('\n\n')}';
  if (!await Native.instance.share(message)) {
    await Clipboard.setData(ClipboardData(text: message));
    if (context.mounted) context.say(tr('Copied. Send it to the others in any app.'));
  }
  await m.tellGroup(m.groups[g.id] ?? g);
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
        decoration: const InputDecoration(hintText: 'https://lemad…'),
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

class _Join extends StatefulWidget {
  const _Join(this.g);
  final Group g;
  @override
  State<_Join> createState() => _JoinState();
}

class _JoinState extends State<_Join> {
  late final _name = TextEditingController(text: context.still.settings.shareName);
  String? _who;
  @override
  void initState() {
    super.initState();
    // Whoever made the group may have written down the name already.
    final mine = _name.text.trim().toLowerCase();
    _who = widget.g.people.where((p) => !p.here && p.name.toLowerCase() == mine && mine.isNotEmpty).firstOrNull?.id;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.g, h = context.hues;
    Widget mark(bool on) =>
        Icon(on ? Icons.check_circle_rounded : Icons.circle_outlined, color: on ? h.accent : h.soft);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Badge2(iconOf(g.icon), h.accent),
            const SizedBox(width: 12),
            Expanded(child: Text(g.name, style: context.text.headlineSmall)),
          ],
        ),
        const SizedBox(height: 14),
        Text(tr('Who are you in this group?'), style: context.text.titleMedium),
        const SizedBox(height: 4),
        for (final p in g.people)
          Line(
            leading: _Face(g, p.id),
            title: p.name,
            text: p.here ? tr('Already in it with a phone. Choose this only if it was you.') : null,
            trailing: mark(_who == p.id),
            onTap: () => setState(() => _who = p.id),
          ),
        Line(
          icon: Icons.person_add_rounded,
          title: tr('Someone new'),
          trailing: mark(_who == null),
          last: true,
          onTap: () => setState(() => _who = null),
        ),
        if (_who == null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              maxLength: 40,
              decoration: InputDecoration(hintText: tr('Your name'), counterText: ''),
              onChanged: (_) => setState(() {}),
            ),
          ),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: _who == null && _name.text.trim().isEmpty
              ? null
              : () async {
                  final close = Navigator.of(context);
                  await context.still.joinGroup(g, as: _who, name: _name.text.trim());
                  close.pop(true);
                },
          child: Text(tr('Join')),
        ),
      ],
    );
  }
}

// ---- a new one

const _pictures = ['home', 'people', 'food', 'groceries', 'travel', 'transport', 'education', 'gift', 'work', 'star'];
IconData _picture(String s) => iconOf(s == 'work' ? 'salary' : s);

class _Pictures extends StatelessWidget {
  const _Pictures(this.value, this.onPick);
  final String value;
  final ValueChanged<String> onPick;
  @override
  Widget build(BuildContext context) {
    final h = context.hues;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final x in _pictures.map((x) => x == 'work' ? 'salary' : x))
          Semantics(
            button: true,
            selected: x == value,
            label: x,
            child: GestureDetector(
              onTap: () => onPick(x),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(17),
                  border: Border.all(color: x == value ? h.accent : Colors.transparent, width: 2),
                ),
                padding: const EdgeInsets.all(2),
                child: Badge2(_picture(x), h.accent),
              ),
            ),
          ),
      ],
    );
  }
}

class _New extends StatefulWidget {
  const _New();
  @override
  State<_New> createState() => _NewState();
}

class _NewState extends State<_New> {
  final _name = TextEditingController(), _others = TextEditingController();
  late final _me = TextEditingController(text: context.still.settings.shareName);
  GroupKind _kind = GroupKind.costs;
  String? _icon;

  @override
  void dispose() {
    _name.dispose();
    _others.dispose();
    _me.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final icon = _icon ?? (_kind == GroupKind.budget ? 'home' : 'people');
    final ready = _name.text.trim().isNotEmpty && _me.text.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(tr('New group'), style: context.text.headlineSmall),
        const SizedBox(height: 14),
        Pick(
          value: _kind,
          options: {GroupKind.costs: tr('Split costs'), GroupKind.budget: tr('One budget')},
          onPick: (v) => setState(() => _kind = v),
        ),
        const SizedBox(height: 8),
        Text(
          _kind == GroupKind.costs
              ? tr('For friends, a trip or a shared flat: Lemad works out who owes whom.')
              : tr('For a home or a couple: what all of you spend, against one budget a month.'),
          style: context.text.bodySmall,
        ),
        const SizedBox(height: 14),
        _Pictures(icon, (x) => setState(() => _icon = x)),
        const SizedBox(height: 12),
        TextField(
          controller: _name,
          maxLength: 60,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(hintText: tr('Name of the group'), counterText: ''),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _me,
          maxLength: 40,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(hintText: tr('Your name'), counterText: ''),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _others,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(hintText: tr('The others, with commas: Hana, Dawit')),
        ),
        const SizedBox(height: 6),
        Text(
          tr('They can also join later by a link. Those without Lemad can still be part of it.'),
          style: context.text.bodySmall,
        ),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: !ready
              ? null
              : () async {
                  final close = Navigator.of(context);
                  final g = await context.still.newGroup(
                    kind: _kind,
                    name: _name.text.trim(),
                    icon: icon,
                    myName: _me.text.trim(),
                    others: [
                      for (final s in _others.text.split(RegExp('[,፣،\n]')))
                        if (s.trim().isNotEmpty) s.trim().length > 40 ? s.trim().substring(0, 40) : s.trim(),
                    ],
                  );
                  close.pop(g);
                },
          child: Text(tr('Create')),
        ),
      ],
    );
  }
}

// ---- one group

class GroupPage extends StatefulWidget {
  const GroupPage(this.id, {super.key});
  final String id;

  /// The one that is open.
  static String? get shown => _shown?.widget.id;
  static _GroupPageState? _shown;
  @override
  State<GroupPage> createState() => _GroupPageState();
}

class _GroupPageState extends State<GroupPage> {
  Month? _month;

  @override
  void initState() {
    super.initState();
    GroupPage._shown = this;
  }

  @override
  void dispose() {
    if (GroupPage._shown == this) GroupPage._shown = null;
    super.dispose();
  }

  Future<void> _choose(Group g, {bool alike = false}) => context.go<void>(PaymentsPage(g.id, alike: alike));

  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues, g = m.groups[widget.id];
    if (g == null) return Page2(title: tr('Groups'), children: const []);
    var month = _month ?? m.thisMonth;
    if (month.kind != m.settings.calendar) month = m.monthOf(month.start);
    final list = [
      for (final x in g.open)
        if (g.splits || month.has(x.date)) x,
    ];
    final alike = m.alike(g);
    final waiting = g.waiting, missing = g.missing;

    return Page2(
      title: g.name,
      actions: [
        IconButton(
          tooltip: tr('About the group'),
          icon: const Icon(Icons.tune_rounded),
          onPressed: () => context.go<void>(GroupSettingsPage(g.id)),
        ),
      ],
      floating: FloatingActionButton.extended(
        onPressed: () => _choose(g),
        icon: const Icon(Icons.add_rounded),
        label: Text(tr('Add payments')),
      ),
      children: [
        if (!g.splits) ...[
          MonthBar(month: month, onMonth: (x) => setState(() => _month = x)),
          const SizedBox(height: 8),
        ],
        g.splits ? _Balances(g) : _Together(g, month, list),
        const SizedBox(height: 10),
        Row(
          spacing: 10,
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: () => sendCode(context, g),
                icon: const Icon(Icons.ios_share_rounded, size: 19),
                label: Text(waiting > 0 ? tr('Send {0} new', [waiting]) : tr('Send')),
              ),
            ),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => askCode(context),
                icon: const Icon(Icons.content_paste_rounded, size: 19),
                label: Text(tr('Take one in')),
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
          child: Text(
            g.sent == null && g.people.where((p) => p.here).length > 1
                ? tr('Send yours to the others too, so that they see that you are in.')
                : g.sent == null
                ? tr('Send the link to the others, so that they can join and see what is in here.')
                : waiting > 0
                ? tr('The others see your changes when they open the link that you send.')
                : tr('Last sent: {0}. You see what the others add when they send you theirs.', [dayName(m, g.sent!)]),
            style: context.text.bodySmall,
          ),
        ),
        if (missing.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Lines([
              Line(
                leading: Badge2(Icons.priority_high_rounded, h.palette[3], size: 36),
                title: tr('A link did not arrive'),
                text: tr('Something from {0} is missing here. Ask for everything: it is under “About the group”.', [
                  missing.map((x) => x.name).join(', '),
                ]),
                last: true,
              ),
            ]),
          ),
        if (alike.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Lines([
              Line(
                leading: Badge2(Icons.auto_awesome_rounded, h.accent, size: 36),
                title: alike.length == 1
                    ? tr('One payment may belong here')
                    : tr('{0} payments may belong here', [alike.length]),
                text: tr('They are like ones that you put in before.'),
                last: true,
                onTap: () => _choose(g, alike: true),
              ),
            ]),
          ),
        Head(tr('Payments')),
        if (list.isEmpty)
          Panel(
            child: Text(
              tr('Nothing yet. Choose from your payments, and only those are shared.'),
              style: context.text.bodyMedium!.copyWith(color: h.soft),
            ),
          )
        else
          Lines([for (final x in list) _Item(g, x, last: x == list.last)]),
      ],
    );
  }
}

class _Item extends StatelessWidget {
  const _Item(this.g, this.x, {this.last = false});
  final Group g;
  final Shared x;
  final bool last;
  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues;
    final n = {...x.among}.length;
    return Line(
      leading: x.back
          ? Badge2(Icons.handshake_rounded, h.good, size: 38)
          : Badge2(iconOf(x.icon), h.palette[x.color % h.palette.length], size: 38),
      title: x.back
          ? tr('{0} paid back {1}', [memberName(g, x.by), memberName(g, x.among.firstOrNull ?? '')])
          : x.title,
      text: [
        dayName(m, x.date),
        if (!x.back) memberName(g, x.by),
        if (!x.back && g.splits && n < g.people.length)
          n == 1 ? tr('for {0}', [memberName(g, x.among.first)]) : tr('for {0} of you', [n]),
      ].join(' · '),
      value: m.money(x.amount, unit: false),
      go: false,
      last: last,
      onTap: () => editShared(context, g, x),
    );
  }
}

/// Who owes whom.
class _Balances extends StatelessWidget {
  const _Balances(this.g);
  final Group g;
  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues;
    final mine = g.balances[g.me] ?? 0, pay = g.settle;
    final total = g.open.where((x) => !x.back).fold(0, (s, x) => s + x.amount);
    return Panel(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            mine == 0 ? tr('You are even') : (mine > 0 ? tr('You get back') : tr('You owe')),
            style: context.text.titleSmall!.copyWith(color: h.soft),
          ),
          Amount(mine.abs(), style: context.text.displayMedium!.copyWith(color: mine > 0 ? h.good : h.ink)),
          Text(tr('{0} spent together', [m.money(total, cents: false)]), style: context.text.bodySmall),
          if (pay.isNotEmpty) ...[
            const SizedBox(height: 14),
            Divider(height: 1, color: h.line),
            for (final (from, to, n) in pay)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  children: [
                    _Face(g, from, size: 30),
                    Icon(Icons.arrow_right_alt_rounded, size: 20, color: h.soft),
                    _Face(g, to, size: 30),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr('{0} to {1}', [memberName(g, from), memberName(g, to)]),
                            style: context.text.bodyMedium,
                          ),
                          Text(m.money(n), style: context.text.titleSmall!.tabular),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () async {
                        if (!await context.sure(
                          tr('Paid back?'),
                          tr('{0} gave {1} to {2}. Lemad only writes it down, it does not move money.', [
                            memberName(g, from),
                            m.money(n),
                            memberName(g, to),
                          ]),
                          tr('Yes, paid'),
                        )) {
                          return;
                        }
                        final now = m.groups[g.id]!;
                        await m.putGroup(
                          now.put([
                            Shared(
                              id: Group.newId(),
                              title: '',
                              amount: n,
                              date: DateTime(m.now.year, m.now.month, m.now.day),
                              by: from,
                              among: [to],
                              back: true,
                              at: m.now,
                            ),
                          ], m.now),
                        );
                      },
                      child: Text(tr('Paid')),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// What was spent in a month, by whom and on what.
class _Together extends StatelessWidget {
  const _Together(this.g, this.month, this.list);
  final Group g;
  final Month month;
  final List<Shared> list;
  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues;
    final by = {for (final p in g.people) p.id: 0}, cats = <String, (int, Shared)>{};
    for (final x in list) {
      by.update(x.by, (n) => n + x.amount, ifAbsent: () => x.amount);
      cats.update(x.category, (n) => (n.$1 + x.amount, n.$2), ifAbsent: () => (x.amount, x));
    }
    final total = by.values.fold(0, (a, b) => a + b);
    final top = cats.entries.toList()..sort((a, b) => b.value.$1.compareTo(a.value.$1));
    Widget in18(Widget w) => Padding(padding: const EdgeInsets.symmetric(horizontal: 18), child: w);
    return Panel(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          in18(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('Spent together'), style: context.text.titleSmall!.copyWith(color: h.soft)),
                Amount(total, cents: false, style: context.text.displayMedium),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    height: 16,
                    child: total == 0
                        ? ColoredBox(color: h.raised, child: const SizedBox.expand())
                        : Row(
                            spacing: 2,
                            children: [
                              for (final e in by.entries)
                                if (e.value > 0)
                                  Expanded(
                                    flex: (e.value / total * 1000).ceil(),
                                    child: ColoredBox(color: memberColor(h, g, e.key), child: const SizedBox.expand()),
                                  ),
                            ],
                          ),
                  ),
                ),
                const SizedBox(height: 8),
                for (final e in by.entries)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        Container(
                          width: 11,
                          height: 11,
                          decoration: BoxDecoration(
                            color: memberColor(h, g, e.key),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(child: Text(memberName(g, e.key), style: context.text.titleSmall)),
                        Text(m.money(e.value, unit: false, cents: false), style: context.text.titleSmall!.tabular),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (g.budget case final b?)
            BudgetBar(
              name: tr('Budget'),
              spent: total,
              budget: b,
              pace: month.has(m.now) ? m.report(month).daysSoFar(m.now) / month.days : null,
              onTap: () => setGroupBudget(context, g),
            )
          else
            in18(
              TextButton.icon(
                onPressed: () => setGroupBudget(context, g),
                icon: const Icon(Icons.track_changes_rounded, size: 19),
                label: Text(tr('Set a budget for all of you')),
              ),
            ),
          if (top.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 6, 18, 0),
              child: Wrap(
                spacing: 14,
                runSpacing: 8,
                children: [
                  for (final e in top.take(6))
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Glyph(iconOf(e.value.$2.icon), size: 18, color: h.palette[e.value.$2.color % h.palette.length]),
                        const SizedBox(width: 6),
                        Text(
                          '${m.categories.where((c) => c.name == e.key).firstOrNull?.label ?? e.key} ${m.money(e.value.$1, unit: false, cents: false)}',
                          style: context.text.bodySmall!.tabular,
                        ),
                      ],
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

Future<void> setGroupBudget(BuildContext context, Group g) async {
  final m = context.still;
  final s = await context.ask(
    tr('Budget for all of you'),
    value: g.budget == null ? '' : '${g.budget! ~/ 100}',
    hint: tr('Amount for a month'),
    keyboard: TextInputType.number,
  );
  if (s == null) return;
  final v = readAmount(s.isEmpty ? '0' : s), now = m.groups[g.id];
  if (v != null && now != null) {
    await m.putGroup(now.copyWith(budget: () => v == 0 ? null : v, at: Group.after(m.now, now.at)));
  }
}

// ---- choosing payments

/// One's own payments, to choose those that go into a group.
class PaymentsPage extends StatefulWidget {
  const PaymentsPage(this.group, {super.key, this.alike = false});
  final String group;

  /// Only those that are like the ones put in before, already chosen.
  final bool alike;
  @override
  State<PaymentsPage> createState() => _PaymentsPageState();
}

class _PaymentsPageState extends State<PaymentsPage> {
  final _search = TextEditingController();
  final _chosen = <String>{};
  late bool _alike = widget.alike;
  String? _category;
  List<String>? _among;
  int _shown = 60;

  @override
  void initState() {
    super.initState();
    final m = context.still, g = m.groups[widget.group];
    if (_alike && g != null) _chosen.addAll(m.alike(g).map((t) => t.id));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues, g = m.groups[widget.group];
    if (g == null) return Page2(title: tr('Add payments'), children: const []);
    final all = _alike ? m.alike(g) : m.shareable(g);
    final q = _search.text.trim().toLowerCase(), sum = readAmount(q);
    final cats = <String, (Category, int)>{};
    for (final t in all.take(300)) {
      cats.update(t.category.id, (x) => (x.$1, x.$2 + 1), ifAbsent: () => (t.category, 1));
    }
    final often = (cats.values.toList()..sort((a, b) => b.$2.compareTo(a.$2))).take(6).map((x) => x.$1).toList();
    final list = [
      for (final t in all)
        if ((_category == null || t.category.id == _category) &&
            (q.isEmpty ||
                t.title.toLowerCase().contains(q) ||
                (t.note ?? '').toLowerCase().contains(q) ||
                sum != null && (t.p.amount == sum || t.spent == sum)))
          t,
    ];
    final picked = all.where((t) => _chosen.contains(t.id)).toList();
    final total = picked.fold(0, (s, t) => s + (t.spent > 0 ? t.spent : t.p.total));
    final view = list.take(_shown).toList(), days = <String, List<Txn>>{};
    for (final t in view) {
      (days[dayName(m, t.date)] ??= []).add(t);
    }
    final among = _among ?? [for (final p in g.people) p.id];

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Add payments')),
        actions: [
          TextButton(
            onPressed: () async {
              final close = Navigator.of(context);
              if (await editShared(context, g, null) == true) close.pop();
            },
            child: Text(tr('Write one down')),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Wide(
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              onChanged: (_) => setState(() => _alike = false),
              decoration: InputDecoration(
                hintText: tr('Name or amount'),
                prefixIcon: Icon(Icons.search_rounded, color: h.soft),
              ),
            ),
            const SizedBox(height: 6),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                spacing: 8,
                children: [
                  if (widget.alike) Pill(tr('Like before'), on: _alike, onTap: () => setState(() => _alike = !_alike)),
                  for (final c in often)
                    Pill(
                      c.label,
                      on: _category == c.id,
                      onTap: () => setState(() => _category = _category == c.id ? null : c.id),
                    ),
                ],
              ),
            ),
            if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 40),
                child: Text(
                  tr('No payments here. What was paid in cash you can write down above.'),
                  textAlign: TextAlign.center,
                  style: context.text.bodyMedium!.copyWith(color: h.soft),
                ),
              ),
            for (final e in days.entries) ...[
              Head(e.key),
              Lines([
                for (final t in e.value)
                  Semantics(
                    checked: _chosen.contains(t.id),
                    child: Line(
                      leading: CategoryBadge(t.category, size: 38),
                      title: t.title,
                      text: '${clockOf(t.date)} · ${m.nameOf(t.account)}',
                      value: m.money(t.spent > 0 ? t.spent : t.p.total, unit: false),
                      go: false,
                      last: t == e.value.last,
                      trailing: Icon(
                        _chosen.contains(t.id) ? Icons.check_circle_rounded : Icons.circle_outlined,
                        color: _chosen.contains(t.id) ? h.accent : h.soft,
                      ),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _chosen.remove(t.id) || _chosen.add(t.id));
                      },
                    ),
                  ),
              ]),
            ],
            if (list.length > view.length)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: TextButton(onPressed: () => setState(() => _shown += 100), child: Text(tr('Show older ones'))),
              ),
          ],
        ),
      ),
      bottomNavigationBar: Material(
        color: h.surface,
        child: SafeArea(
          // As high as what is in it, and not as the screen.
          child: Align(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (g.splits && g.people.length > 1) ...[
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          spacing: 6,
                          children: [
                            Text(tr('For'), style: context.text.bodySmall),
                            for (final p in g.people)
                              Pill(
                                memberName(g, p.id),
                                on: among.contains(p.id),
                                ground: h.raised,
                                onTap: () => setState(
                                  () => _among = among.contains(p.id)
                                      ? among.where((x) => x != p.id).toList()
                                      : [...among, p.id],
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                    FilledButton(
                      onPressed: picked.isEmpty || g.splits && among.isEmpty
                          ? null
                          : () async {
                              HapticFeedback.lightImpact();
                              final close = Navigator.of(context);
                              await m.shareTxns(g, picked, among: among);
                              close.pop();
                            },
                      child: Text(
                        picked.isEmpty
                            ? tr('Choose payments')
                            : tr('Add {0}: {1}', [picked.length, m.money(total, cents: false)]),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Chooses the group for one payment, from its own page.
Future<void> shareOne(BuildContext context, Txn t) async {
  final m = context.still;
  final id = await context.sheet<String>(
    Builder(
      builder: (c) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('Put it into a group'), style: c.text.headlineSmall),
          const SizedBox(height: 8),
          for (final g in m.groups.values)
            Line(
              leading: Badge2(iconOf(g.icon), c.hues.accent, size: 38),
              title: g.name,
              text: m.isShared(g, t) ? tr('It is in there. Tap to take it out.') : null,
              go: false,
              last: g.id == m.groups.keys.last,
              trailing: m.isShared(g, t) ? Icon(Icons.check_circle_rounded, color: c.hues.accent) : null,
              onTap: () => Navigator.pop(c, g.id),
            ),
        ],
      ),
    ),
  );
  final g = m.groups[id];
  if (g == null || !context.mounted) return;
  if (m.isShared(g, t)) {
    await m.putGroup(g.put([g.items[g.links[t.id]]!.copyWith(gone: true)], m.now));
    if (context.mounted) context.say(tr('Taken out of {0}.', [g.name]));
  } else {
    await m.shareTxns(g, [t]);
    if (context.mounted) context.say(tr('It is in {0}.', [g.name]));
  }
}

// ---- changing one

Future<bool?> editShared(BuildContext context, Group g, Shared? x) => context.sheet<bool>(_Edit(g, x));

class _Edit extends StatefulWidget {
  const _Edit(this.g, this.x);
  final Group g;
  final Shared? x;
  @override
  State<_Edit> createState() => _EditState();
}

class _EditState extends State<_Edit> {
  late final _title = TextEditingController(text: widget.x?.title);
  late final _amount = TextEditingController(
    text: widget.x == null ? '' : AppModel.digits(widget.x!.amount, cents: widget.x!.amount % 100 != 0),
  );
  late String _by = widget.x?.by ?? widget.g.me;
  late List<String> _among = widget.x?.among ?? [for (final p in widget.g.people) p.id];
  late DateTime _date = widget.x?.date ?? _today;
  DateTime get _today {
    final n = context.still.now;
    return DateTime(n.year, n.month, n.day);
  }

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues, g = widget.g, x = widget.x;
    final n = readAmount(_amount.text) ?? 0, back = x?.back ?? false;
    final ready = n > 0 && (back || _title.text.trim().isNotEmpty) && (!g.splits || _among.isNotEmpty);
    // Someone who is out of the group by now may still have paid.
    final who = [
      ...g.people,
      for (final id in {_by, ..._among})
        if (g.members[id]?.gone ?? false) g.members[id]!,
    ];
    Widget pills(bool Function(String) on, void Function(String) tap) => Wrap(
      spacing: 8,
      children: [
        for (final p in who)
          Pill(memberName(g, p.id), on: on(p.id), ground: h.raised, onTap: () => setState(() => tap(p.id))),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          x == null
              ? tr('Write one down')
              : back
              ? tr('Paid back')
              : tr('Shared payment'),
          style: context.text.headlineSmall,
        ),
        const SizedBox(height: 14),
        if (!back) ...[
          TextField(
            controller: _title,
            maxLength: 60,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(hintText: tr('What was it?'), counterText: ''),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
        ],
        TextField(
          controller: _amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: context.text.headlineSmall!.tabular,
          decoration: InputDecoration(prefixText: '${m.settings.currency} ', hintText: '0'),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 14),
        Text(tr('Who paid?'), style: context.text.titleSmall),
        pills((id) => id == _by, (id) => _by = id),
        if (g.splits) ...[
          const SizedBox(height: 8),
          Text(back ? tr('To whom?') : tr('For whom?'), style: context.text.titleSmall),
          pills(
            _among.contains,
            (id) => _among = back
                ? [id]
                : _among.contains(id)
                ? _among.where((y) => y != id).toList()
                : [..._among, id],
          ),
          if (!back && _among.length > 1 && n > 0)
            Text(tr('{0} each', [m.money(n ~/ _among.length)]), style: context.text.bodySmall!.tabular),
        ],
        const SizedBox(height: 6),
        Line(
          icon: Icons.event_rounded,
          title: tr('Day'),
          value: dayName(m, _date),
          last: true,
          onTap: () async {
            final d = await showDatePicker(
              context: context,
              initialDate: _date.isAfter(m.now) ? m.now : _date,
              firstDate: DateTime(2000),
              lastDate: m.now,
            );
            if (d != null) setState(() => _date = d);
          },
        ),
        const SizedBox(height: 12),
        Row(
          spacing: 10,
          children: [
            if (x != null)
              Expanded(
                child: OutlinedButton(
                  onPressed: () async {
                    final close = Navigator.of(context), now = m.groups[g.id]!;
                    await m.putGroup(now.put([x.copyWith(gone: true)], m.now));
                    close.pop();
                  },
                  child: Text(tr('Take out')),
                ),
              ),
            Expanded(
              child: FilledButton(
                onPressed: !ready
                    ? null
                    : () async {
                        final close = Navigator.of(context), now = m.groups[g.id]!;
                        final among = g.splits ? _among : const <String>[];
                        await m.putGroup(
                          now.put([
                            x?.copyWith(title: _title.text.trim(), amount: n, by: _by, among: among, date: _date) ??
                                Shared(
                                  id: Group.newId(),
                                  title: _title.text.trim(),
                                  amount: n,
                                  date: _date,
                                  by: _by,
                                  among: among,
                                  category: m.categories.firstWhere((c) => c.id == 'other').name,
                                  at: m.now,
                                ),
                          ], m.now),
                        );
                        close.pop(true);
                      },
                child: Text(x == null ? tr('Add') : tr('Save')),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ---- about the group

class GroupSettingsPage extends StatelessWidget {
  const GroupSettingsPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues, g = m.groups[id];
    if (g == null) return Page2(title: tr('About the group'), children: const []);
    Group now() => m.groups[id]!;
    Future<void> member(Member x) => m.putGroup(now().copyWith(members: {...now().members, x.id: x}));
    return Page2(
      title: tr('About the group'),
      children: [
        Lines([
          Line(
            leading: Badge2(iconOf(g.icon), h.accent, size: 38),
            title: g.name,
            text: g.splits ? tr('Split costs') : tr('One budget'),
            go: false,
            trailing: const Icon(Icons.edit_rounded, size: 19),
            last: g.splits,
            onTap: () async {
              final n = await context.ask(tr('Name of the group'), value: g.name);
              if (n != null && n.isNotEmpty) {
                await m.putGroup(now().copyWith(name: n, at: Group.after(m.now, now().at)));
              }
            },
          ),
          if (!g.splits)
            Line(
              icon: Icons.track_changes_rounded,
              title: tr('Budget'),
              value: g.budget == null ? tr('None') : m.money(g.budget!, cents: false),
              last: true,
              onTap: () => setGroupBudget(context, g),
            ),
        ]),
        const SizedBox(height: 12),
        Panel(
          child: _Pictures(g.icon, (x) => m.putGroup(now().copyWith(icon: x, at: Group.after(m.now, now().at)))),
        ),
        Head(tr('Members')),
        Lines([
          for (final p in g.people)
            Line(
              leading: _Face(g, p.id),
              title: p.id == g.me ? tr('{0} (you)', [p.name]) : p.name,
              text: p.here ? null : tr('Has not joined with a phone'),
              go: false,
              onTap: () async {
                final n = await context.ask(tr('Name'), value: p.name);
                if (n != null && n.isNotEmpty) {
                  await member(p.copyWith(name: n.length > 40 ? n.substring(0, 40) : n, at: Group.after(m.now, p.at)));
                }
              },
              trailing: p.id == g.me
                  ? null
                  : IconButton(
                      tooltip: tr('Remove'),
                      icon: const Icon(Icons.close_rounded, size: 20),
                      onPressed: () async {
                        if (g.uses(p.id)) {
                          return context.say(tr('{0} is part of some payments here. Change those first.', [p.name]));
                        }
                        if (await context.sure(
                          tr('Remove {0}?', [p.name]),
                          tr('The others see it with the next link that you send. What {0} already has stays there.', [
                            p.name,
                          ]),
                          tr('Remove'),
                        )) {
                          await member(p.copyWith(gone: true, at: Group.after(m.now, p.at)));
                        }
                      },
                    ),
            ),
          Line(
            icon: Icons.person_add_rounded,
            title: tr('Add someone'),
            last: true,
            go: false,
            onTap: () async {
              final n = await context.ask(tr('Name'), yes: tr('Add'));
              if (n == null || n.isEmpty) return;
              await member(Member(Group.newId(), n.length > 40 ? n.substring(0, 40) : n, Group.after(m.now, null)));
            },
          ),
        ]),
        Head(tr('Links')),
        Lines([
          Line(
            icon: Icons.ios_share_rounded,
            title: tr('Send everything'),
            text: tr('For someone new, or when a link got lost.'),
            onTap: () => sendCode(context, g, all: true),
          ),
          Line(
            icon: Icons.logout_rounded,
            title: tr('Leave the group'),
            danger: true,
            last: true,
            onTap: () async {
              if (!await context.sure(
                tr('Leave {0}?', [g.name]),
                tr('It is removed from this phone. The others keep what they have. Your own payments stay.'),
                tr('Leave'),
              )) {
                return;
              }
              if (!context.mounted) return;
              final nav = Navigator.of(context);
              nav
                ..pop()
                ..pop();
              await m.leaveGroup(g.id);
            },
          ),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
          child: Text(
            tr(
              'A link holds the shared payments themselves: name, day, amount and who paid. It is not encrypted, so send it only to the others.',
            ),
            style: context.text.bodySmall,
          ),
        ),
      ],
    );
  }
}
