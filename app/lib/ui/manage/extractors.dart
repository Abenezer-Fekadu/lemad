import 'package:material_ui/material_ui.dart' hide Flow;
import 'package:lemad_engine/lemad_engine.dart';

import '../../data/model.dart';
import '../parts.dart';
import '../theme.dart';
import '../txns.dart';
import 'messages.dart';
import 'restart.dart';

String originName(Origin o) => switch (o) {
  Origin.pack => tr('Came with Lemad'),
  Origin.learned => tr('Written by Lemad'),
  Origin.user => tr('Made by you'),
};

class ExtractorsPage extends StatelessWidget {
  const ExtractorsPage({super.key, this.bank});
  final String? bank;

  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final uses = _uses(m);
    final by = <String, List<Extractor>>{};
    for (final e in m.engine.extractors) {
      if (bank == null || e.bank == bank) (by[e.bank] ??= []).add(e);
    }
    int used(String b) => by[b]!.fold(0, (s, e) => s + (uses[e.path] ?? 0));
    final banks = by.keys.toList()..sort((a, b) => used(b).compareTo(used(a)));
    final learned = m.engine.extractors.where((e) => e.origin == Origin.learned).length;
    return Page2(
      title: tr('Extractors'),
      lead: tr(
        'An extractor is the pattern of one kind of message. When a bank changes its wording, Lemad writes a new version and keeps the old one for older messages.',
      ),
      children: [
        if (bank == null)
          Lines([
            Line(
              icon: Icons.history_rounded,
              title: tr('What changed'),
              text: learned == 0 ? tr('Lemad has not had to write any yet') : tr('{0} written by Lemad', [learned]),
              last: true,
              onTap: () => context.go(const HistoryPage()),
            ),
          ]),
        for (final b in banks) ...[
          Head(m.engine.bank(b)?.name ?? b),
          Lines([
            for (final id in {for (final e in by[b]!) e.id})
              () {
                final versions = by[b]!.where((e) => e.id == id).toList()
                  ..sort((x, y) => y.version.compareTo(x.version));
                final e = versions.first;
                final n = uses[e.path] ?? 0;
                return Line(
                  icon: e.flow == Flow.incoming ? Icons.south_west_rounded : Icons.north_east_rounded,
                  title: extractorName(e),
                  text:
                      '${extractorWords(e)}${[
                        if (e.origin != Origin.pack) originName(e.origin),
                        if (versions.length > 1) tr('{0} versions', [versions.length]),
                        if (!e.enabled) tr('Off'),
                      ].map((s) => '\n$s').join()}',
                  value: n == 0 ? null : '$n',
                  last: id == by[b]!.last.id,
                  onTap: () => context.go(ExtractorPage(e.key)),
                );
              }(),
          ]),
        ],
      ],
    );
  }
}

Map<String, int> _uses(AppModel m) {
  final out = <String, int>{};
  for (final x in m.messages.values) {
    if (x.status == Status.transaction && x.parsed?.extractor != null) {
      out.update(x.parsed!.extractor!, (n) => n + 1, ifAbsent: () => 1);
    }
  }
  return out;
}

const fieldColors = {
  'amount': 1,
  'party': 0,
  'balance': 2,
  'fee': 3,
  'vat': 6,
  'levy': 7,
  'total': 4,
  'account': 5,
  'partyAccount': 5,
  'ref': 6,
};

/// A format with its fields as marks in the text.
class FormatView extends StatelessWidget {
  const FormatView(this.format, {super.key});
  final String format;
  @override
  Widget build(BuildContext context) {
    final h = context.hues;
    final spans = <InlineSpan>[];
    var at = 0;
    for (final x in RegExp(r'\{([^}]*)\}').allMatches(format)) {
      if (x.start > at) spans.add(TextSpan(text: format.substring(at, x.start)));
      final any = x[1] == '*';
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 1),
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
            decoration: BoxDecoration(
              color: any ? h.raised : h.tint(h.palette[fieldColors[x[1]] ?? 0], .22),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Text(any ? '…' : tr(fieldNames[x[1]] ?? x[1]!), style: context.text.labelMedium),
          ),
        ),
      );
      at = x.end;
    }
    spans.add(TextSpan(text: format.substring(at)));
    return Text.rich(TextSpan(children: spans, style: context.text.bodyLarge!.copyWith(height: 1.7)));
  }
}

class ExtractorPage extends StatelessWidget {
  const ExtractorPage(this.id, {super.key});
  final String id;

  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final e = m.engine.extractors.where((x) => x.key == id).firstOrNull;
    if (e == null) {
      return Page2(
        title: tr('Extractor'),
        children: [Empty(Icons.data_object_rounded, tr('It is gone'), tr('This version was removed.'))],
      );
    }
    final versions = m.engine.extractors.where((x) => x.bank == e.bank && x.id == e.id).toList()
      ..sort((a, b) => b.version.compareTo(a.version));
    final read = m.matches(e)..sort((a, b) => b.date.compareTo(a.date));
    return Page2(
      title: extractorName(e),
      actions: [
        IconButton(
          tooltip: tr('Edit'),
          icon: const Icon(Icons.edit_rounded),
          onPressed: () => context.go(FormatPage(extractor: e)),
        ),
      ],
      children: [
        Text(
          tr('{0} · version {1} · {2}', [m.engine.bank(e.bank)?.name ?? e.bank, e.version, originName(e.origin)]),
          style: context.text.bodySmall,
        ),
        const SizedBox(height: 12),
        Panel(child: FormatView(e.format)),
        if (e.note != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
            child: Text(e.note!, style: context.text.bodySmall),
          ),
        const SizedBox(height: 14),
        Lines([
          Toggle(
            title: tr('In use'),
            on: e.enabled,
            onChange: (v) => m.putExtractor(e.copyWith(enabled: v)),
            last: e.origin == Origin.pack,
          ),
          if (e.origin != Origin.pack)
            Line(
              title: tr('Delete this version'),
              danger: true,
              last: true,
              go: false,
              onTap: () async {
                if (!await context.sure(
                  tr('Delete this version?'),
                  tr('Its messages are read again without it. Lemad may write it anew.'),
                  tr('Delete'),
                )) {
                  return;
                }
                if (!context.mounted) return;
                Navigator.pop(context);
                await m.removeExtractor(e);
              },
            ),
        ]),
        if (versions.length > 1) ...[
          Head(tr('Versions')),
          Lines([
            for (final (i, v) in versions.indexed)
              Line(
                title: tr('Version {0}', [v.version]),
                text: i + 1 < versions.length
                    ? (v.note ?? describeChange(versions[i + 1].format, v.format))
                    : (v.note ?? originName(v.origin)),
                trailing: v.key == id ? Icon(Icons.check_rounded, color: context.hues.accent) : null,
                last: i == versions.length - 1,
                onTap: v.key == id
                    ? null
                    : () => Navigator.pushReplacement(
                        context,
                        MaterialPageRoute<void>(builder: (_) => ExtractorPage(v.key)),
                      ),
              ),
          ]),
        ],
        Head(tr('Fits {0} message{1}', [read.length, read.length == 1 ? '' : 's'])),
        if (read.isEmpty)
          Text(e.sample ?? tr('None of your messages looks like this.'), style: context.text.bodyMedium)
        else
          Lines([
            for (final (i, x) in read.take(10).indexed) MsgTile(x, last: i == (read.length > 10 ? 9 : read.length - 1)),
          ]),
      ],
    );
  }
}

/// Writes or edits the text of a format, and shows at once what it reads.
class FormatPage extends StatefulWidget {
  const FormatPage({super.key, required this.extractor, this.sample});
  final Extractor extractor;
  final Msg? sample;
  @override
  State<FormatPage> createState() => _FormatPageState();
}

class _FormatPageState extends State<FormatPage> {
  late final _text = TextEditingController(text: widget.extractor.format);
  late Flow _flow = widget.extractor.flow;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Extractor get _now => widget.extractor.copyWith(format: _text.text.trim(), flow: _flow);

  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues, e = _now, problem = e.problem;
    final fits = problem == null ? m.matches(e) : const <Msg>[];
    final test = widget.sample?.body ?? fits.firstOrNull?.body ?? widget.extractor.sample;
    final p = problem != null || test == null ? null : e.parse(normalize(test));
    return Page2(
      title: tr('Format'),
      lead: tr('Write the message as the bank does, with a field where something changes. {*} stands for anything.'),
      actions: [
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(64, 40)),
          onPressed: problem != null
              ? null
              : () async {
                  final old = widget.extractor;
                  final v =
                      m.engine.extractors
                          .where((x) => x.bank == old.bank && x.id == old.id)
                          .fold(0, (a, x) => x.version > a ? x.version : a) +
                      1;
                  Navigator.pop(context);
                  context.say(tr('Saved. The messages are read again.'));
                  await m.putExtractor(
                    e.copyWith(
                      version: v,
                      origin: Origin.user,
                      created: m.now,
                      note: tr('Edited by you'),
                      enabled: true,
                    ),
                  );
                },
          child: Text(tr('Save')),
        ),
      ],
      children: [
        TextField(
          controller: _text,
          minLines: 5,
          maxLines: 14,
          style: context.text.bodyLarge,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final MapEntry(key: k, value: n) in {...fieldNames, '*': 'anything'}.entries)
              Pill(
                tr(n),
                icon: Icons.add_rounded,
                on: false,
                onTap: () {
                  final s = _text.selection.isValid
                      ? _text.selection
                      : TextSelection.collapsed(offset: _text.text.length);
                  final put = '{$k}';
                  setState(
                    () => _text.value = TextEditingValue(
                      text: _text.text.replaceRange(s.start, s.end, put),
                      selection: TextSelection.collapsed(offset: s.start + put.length),
                    ),
                  );
                },
              ),
          ],
        ),
        const SizedBox(height: 10),
        Pick(
          value: _flow,
          options: {Flow.outgoing: tr('Money goes out'), Flow.incoming: tr('Money comes in')},
          onPick: (v) => setState(() => _flow = v),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Icon(
              problem != null
                  ? Icons.error_rounded
                  : (fits.isEmpty && p == null ? Icons.info_rounded : Icons.check_circle_rounded),
              size: 18,
              color: problem != null ? h.bad : (fits.isEmpty && p == null ? h.soft : h.good),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(problem ?? tr('Fits {0} of your messages.', [fits.length]), style: context.text.titleSmall),
            ),
          ],
        ),
        if (test != null) ...[
          Head(tr('Tried on')),
          Panel(child: Text(test, style: context.text.bodyMedium)),
          const SizedBox(height: 10),
          if (p != null)
            ParsedView(p)
          else if (problem == null)
            Text(tr('It does not fit this message.'), style: context.text.bodyMedium!.copyWith(color: h.bad)),
        ],
      ],
    );
  }
}

/// Makes an extractor out of a message by tapping its words.
class TeachPage extends StatefulWidget {
  const TeachPage({super.key, required this.message});
  final Msg message;
  @override
  State<TeachPage> createState() => _TeachPageState();
}

class _TeachPageState extends State<TeachPage> {
  late final String _text = normalize(widget.message.body);
  // Numbers and words apart from the marks around them, so that a full stop is not part of an amount.
  late final _words = RegExp(
    r"https?://\S+|\d{1,4}[/-]\d{1,2}[/-]\d{2,4}|\d{1,2}:\d{2}(?::\d{2})?|\d[\d,]*(?:\.\d+)?(?![A-Za-z\d*])|[A-Za-z\d*'/@&-]+(?:\.(?=[A-Za-z\d])[A-Za-z\d*]+)*|[^\sA-Za-z\d]",
  ).allMatches(_text).map((m) => (m.start, m.end)).toList();
  final _marks = <String, (int, int)>{};
  String _field = 'amount';
  late Flow _flow;
  late Kind _kind;

  @override
  void initState() {
    super.initState();
    // Starts with what is already known.
    final r = read(widget.message.body);
    if (r is Reading) {
      for (final MapEntry(:key, :value) in r.spans.entries) {
        if (fieldNames.containsKey(key)) _marks[key] = value;
      }
      _flow = r.parsed.flow;
      _kind = r.parsed.kind;
    } else {
      _flow = readFlow(_text) ?? Flow.outgoing;
      _kind = Kind.transfer;
    }
    if (widget.message.parsed case final p?) {
      _flow = p.flow;
      _kind = p.kind;
    }
    _field = _marks.containsKey('amount') ? 'party' : 'amount';
  }

  void _tap((int, int) w) => setState(() {
    final now = _marks[_field];
    if (now != null && w.$1 >= now.$1 && w.$2 <= now.$2) {
      // Tapping what is marked takes it back.
      _marks.remove(_field);
      return;
    }
    // A second word next to the first makes a longer name.
    final next = now != null && const {'party'}.contains(_field)
        ? (now.$1 < w.$1 ? now.$1 : w.$1, now.$2 > w.$2 ? now.$2 : w.$2)
        : w;
    _marks[_field] = next;
    _marks.removeWhere((k, v) => k != _field && v.$1 < next.$2 && next.$1 < v.$2);
  });

  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues;
    final x = widget.message;
    final format = _marks.containsKey('amount')
        ? writeFormatFrom(_text, [for (final MapEntry(:key, :value) in _marks.entries) (key, value.$1, value.$2)])
        : null;
    final base = '${_kind.name}-${_flow == Flow.incoming ? 'in' : 'out'}';
    final e = format == null
        ? null
        : Extractor(
            id: _id(m, x.bank!, base),
            bank: x.bank!,
            format: format,
            flow: _flow,
            kind: _kind,
            origin: Origin.user,
            created: m.now,
            sample: x.body,
            note: tr('Made by you'),
          );
    final p = e == null || e.problem != null ? null : e.parse(_text);
    return Page2(
      title: tr('Show what it says'),
      lead: tr(
        'Choose what to mark, then tap it in the message. For a name of several words, tap the first and the last one.',
      ),
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final MapEntry(key: k, value: n) in fieldNames.entries)
              Pill(
                tr(n),
                icon: _marks.containsKey(k) ? Icons.check_rounded : null,
                on: _field == k,
                onTap: () => setState(() => _field = k),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Panel(
          child: Wrap(
            runSpacing: 4,
            children: [
              for (final w in _words)
                () {
                  final f = _marks.entries.where((e) => w.$1 >= e.value.$1 && w.$2 <= e.value.$2).firstOrNull;
                  final space = w.$2 < _text.length && _text[w.$2] == ' ';
                  final inner = f != null && w.$2 < f.value.$2;
                  return Semantics(
                    button: true,
                    child: GestureDetector(
                      onTap: () => _tap(w),
                      child: AnimatedContainer(
                        duration: context.ms(150),
                        padding: EdgeInsets.fromLTRB(
                          f != null && w.$1 == f.value.$1
                              ? 3
                              : (f == null && w.$1 > 0 && _text[w.$1 - 1] == ' ' ? 2 : 0),
                          5,
                          inner ? (space ? 4 : 0) : (f != null || space ? 3 : 0),
                          5,
                        ),
                        decoration: BoxDecoration(
                          color: f == null ? null : h.tint(h.palette[fieldColors[f.key] ?? 0], .3),
                          borderRadius: BorderRadius.horizontal(
                            left: Radius.circular(f != null && w.$1 == f.value.$1 ? 7 : 0),
                            right: Radius.circular(f != null && !inner ? 7 : 0),
                          ),
                        ),
                        child: Text(
                          _text.substring(w.$1, w.$2),
                          style: context.text.bodyLarge!.w(f == null ? 420 : 620),
                        ),
                      ),
                    ),
                  );
                }(),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Pick(
          value: _flow,
          options: {Flow.outgoing: tr('Money went out'), Flow.incoming: tr('Money came in')},
          onPick: (v) => setState(() => _flow = v),
        ),
        const SizedBox(height: 6),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            spacing: 8,
            children: [
              for (final k in Kind.values)
                Pill(kindName(k, _flow == Flow.incoming), on: _kind == k, onTap: () => setState(() => _kind = k)),
            ],
          ),
        ),
        if (e == null)
          Padding(
            padding: const EdgeInsets.only(top: 18),
            child: Text(tr('Mark the amount first.'), style: context.text.titleSmall),
          )
        else ...[
          Head(tr('What Lemad reads now')),
          if (p != null)
            ParsedView(p)
          else
            Text(e.problem ?? tr('It does not fit yet.'), style: context.text.bodyMedium!.copyWith(color: h.bad)),
          Head(tr('The extractor')),
          Panel(child: FormatView(e.format)),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: p == null
                ? null
                : () async {
                    final nav = Navigator.of(context);
                    x.decided = false;
                    await m.putExtractor(e);
                    final n = m.messages.values.where((o) => o.parsed?.extractor == e.path).length;
                    if (context.mounted) context.say(tr('Saved. It reads {0} message{1}.', [n, n == 1 ? '' : 's']));
                    nav.pop();
                  },
            child: Text(tr('Save extractor')),
          ),
          TextButton(
            onPressed: () => context.go(FormatPage(extractor: e, sample: x)),
            child: Text(tr('Edit it as text')),
          ),
          if (p != null)
            TextButton(
              onPressed: () => m.decide(x, p).then((_) => context.mounted ? Navigator.pop(context) : null),
              child: Text(tr('Only for this message')),
            ),
        ],
      ],
    );
  }

  static String _id(AppModel m, String bank, String base) {
    final taken = {
      for (final e in m.engine.extractors)
        if (e.bank == bank) e.id,
    };
    if (!taken.contains(base)) return base;
    for (var i = 2; ; i++) {
      if (!taken.contains('$base-$i')) return '$base-$i';
    }
  }
}

class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key});
  @override
  Widget build(BuildContext context) {
    final m = context.model;
    return Page2(
      title: tr('What changed'),
      actions: [TextButton(onPressed: () => context.go(const RestartPage()), child: Text(tr('Read again')))],
      children: [
        if (m.events.isEmpty)
          Empty(Icons.history_rounded, tr('Nothing yet'), tr('New kinds of messages and changed ones are listed here.'))
        else
          Lines([
            for (final e in m.events.take(100))
              Line(
                icon: switch (e.kind) {
                  'bank' => Icons.account_balance_rounded,
                  'pack' => Icons.cloud_download_rounded,
                  'changed' => Icons.published_with_changes_rounded,
                  _ => Icons.auto_awesome_rounded,
                },
                title: e.title,
                text: '${dayName(m, e.date)}. ${e.text}',
                last: e == m.events.take(100).last,
                onTap: e.extractor == null ? null : () => context.go(ExtractorPage(e.extractor!)),
              ),
          ]),
      ],
    );
  }
}

class BanksPage extends StatelessWidget {
  const BanksPage({super.key});
  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final counts = <String, int>{};
    for (final x in m.messages.values) {
      if (x.bank != null) counts.update(x.bank!, (n) => n + 1, ifAbsent: () => 1);
    }
    final all = m.engine.banks.where((b) => b.id != 'cash').toList()
      ..sort(
        (a, b) => (counts[b.id] ?? 0) != (counts[a.id] ?? 0)
            ? (counts[b.id] ?? 0).compareTo(counts[a.id] ?? 0)
            : a.name.compareTo(b.name),
      );
    final yours = all.where((b) => counts.containsKey(b.id)).toList(),
        others = all.where((b) => !counts.containsKey(b.id)).toList();
    final unknown = <String, int>{};
    for (final x in m.messages.values) {
      if (x.status == Status.unknown && x.sender.isNotEmpty) unknown.update(x.sender, (n) => n + 1, ifAbsent: () => 1);
    }
    Widget list(List<Bank> l) => Lines([
      for (final b in l)
        Line(
          leading: BankBadge(b),
          title: b.name,
          text: [
            b.senders.take(3).join(', '),
            if (b.discovered) tr('found by Lemad'),
            if (!b.enabled) tr('off'),
          ].where((s) => s.isNotEmpty).join(' · '),
          value: counts[b.id] == null ? null : '${counts[b.id]}',
          last: b == l.last,
          onTap: () => context.go(BankPage(b.id)),
        ),
    ]);
    return Page2(
      title: tr('Banks and senders'),
      children: [
        if (yours.isNotEmpty) ...[Head(tr('Yours'), padding: EdgeInsets.fromLTRB(4, 4, 4, 10)), list(yours)],
        if (unknown.isNotEmpty) ...[
          Head(tr('Other senders that write about money')),
          Lines([
            for (final (i, s) in unknown.keys.indexed)
              Line(
                icon: Icons.sms_rounded,
                title: s,
                value: '${unknown[s]}',
                last: i == unknown.length - 1,
                onTap: () => addSender(context, s),
              ),
          ]),
        ],
        Head(tr('Known to Lemad')),
        list(others),
      ],
    );
  }
}

class BankPage extends StatelessWidget {
  const BankPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context) {
    final m = context.model, b = m.engine.bank(id);
    if (b == null) return Page2(title: tr('Bank'), children: []);
    return Page2(
      title: b.name,
      children: [
        Lines([
          Toggle(
            title: tr('Read its messages'),
            on: b.enabled,
            onChange: (v) => m.putBank(b.copyWith(enabled: v)),
          ),
          Line(
            title: tr('Name'),
            value: b.name,
            onTap: () async {
              final n = await context.ask(tr('Name'), value: b.name);
              if (n != null && n.isNotEmpty) await m.putBank(b.copyWith(name: n));
            },
          ),
          Toggle(
            title: tr('One balance for everything'),
            text: tr('A wallet, or a bank where you have a single account'),
            on: b.wallet,
            onChange: (v) => m.putBank(b.copyWith(wallet: v)),
          ),
          Line(
            title: tr('Extractors'),
            value: '${m.engine.extractors.where((e) => e.bank == id).length}',
            onTap: () => context.go(ExtractorsPage(bank: id)),
          ),
          Line(
            title: tr('Messages'),
            value: '${m.messages.values.where((x) => x.bank == id).length}',
            last: true,
            onTap: () => context.go(MessagesPage(bank: id)),
          ),
        ]),
        Head(
          tr('Senders'),
          action: tr('Add'),
          onAction: () async {
            final s = await context.ask(tr('Sender'), hint: tr('As it is shown in your messages'), yes: tr('Add'));
            if (s != null && s.isNotEmpty) await m.putBank(b.copyWith(senders: [...b.senders, s]));
          },
        ),
        Lines([
          for (final s in b.senders)
            Line(
              title: s,
              last: s == b.senders.last,
              trailing: IconButton(
                tooltip: tr('Remove'),
                icon: const Icon(Icons.close_rounded, size: 20),
                onPressed: b.senders.length < 2
                    ? null
                    : () => m.putBank(b.copyWith(senders: [...b.senders]..remove(s))),
              ),
            ),
        ]),
      ],
    );
  }
}

/// Says which bank a sender is.
Future<void> addSender(BuildContext context, String sender, {Msg? only}) async {
  final m = context.still;
  final all = m.engine.banks.where((b) => b.id != 'cash').toList()..sort((a, b) => a.name.compareTo(b.name));
  final id = await context.sheet<String>(
    Builder(
      builder: (c) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(sender.isEmpty ? tr('Which bank is it?') : tr('Who is {0}?', [sender]), style: c.text.headlineSmall),
          const SizedBox(height: 8),
          Line(icon: Icons.add_rounded, title: tr('A new bank or wallet'), onTap: () => Navigator.pop(c, '')),
          for (final b in all)
            Line(
              leading: BankBadge(b, size: 34),
              title: b.name,
              last: b == all.last,
              go: false,
              onTap: () => Navigator.pop(c, b.id),
            ),
        ],
      ),
    ),
  );
  if (id == null || !context.mounted) return;
  if (id.isNotEmpty) {
    final b = m.engine.bank(id)!;
    sender.isEmpty && only != null
        ? await m.cameFrom(only, b)
        : await m.putBank(b.copyWith(senders: [...b.senders, sender]));
  } else {
    final n = await context.ask(tr('Name'), value: sender);
    if (n == null || n.isEmpty) return;
    final b = Bank(
      id: 'own-${plainSender(sender.isEmpty ? n : sender)}',
      name: n,
      senders: [sender.isEmpty ? n : sender],
      color: 0xff2b3833,
      discovered: true,
    );
    await m.putBank(b);
    if (sender.isEmpty && only != null) await m.cameFrom(only, b);
  }
  if (context.mounted) context.say(tr('Its messages are read now.'));
}
