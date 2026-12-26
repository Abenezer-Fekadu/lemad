import 'package:flutter/services.dart';
import 'package:lemad_engine/lemad_engine.dart';
import 'package:material_ui/material_ui.dart' hide Flow;

import '../platform/native.dart';
import 'manage/messages.dart';
import 'parts.dart';
import 'txns.dart';

/// The page of the bank about a transaction, if its message has a link to one.
String? receiptOf(String body) {
  for (final m in RegExp(r'https?://[^\s]+').allMatches(body)) {
    final u = Uri.tryParse(m[0]!.replaceFirst(RegExp(r'[.,;)]+$'), ''));
    if (u != null && RegExp('receipt|reciept|reciep|transactioninfo|/\\?id=', caseSensitive: false).hasMatch('$u')) return '$u';
  }
  return null;
}

/// Did it go through? Goes by what the banks wrote, not by what someone shows.
class CheckPage extends StatefulWidget {
  const CheckPage({super.key});
  @override
  State<CheckPage> createState() => _CheckPageState();
}

class _CheckPageState extends State<CheckPage> {
  final _field = TextEditingController();
  String _list = 'failed';

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues, q = _field.text.trim();
    final found = q.length < 2 ? const <Checked>[] : m.check(q);
    final failed = m.failures;
    final back = [for (final t in m.ledger.txns) if (t.p.kind == Kind.reversal && t.incoming) t];
    final odd = [for (final t in m.ledger.txns) if (t.gap != 0) t];

    return Page2(title: 'Check a payment', lead: 'Someone says they paid you, or you wonder if yours arrived? Lemad looks in what your banks wrote. A screenshot can be made up, a message from the bank is harder to.', children: [
      TextField(
        controller: _field,
        minLines: 1,
        maxLines: 5,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          hintText: 'Reference, amount or receipt',
          prefixIcon: Icon(Icons.verified_rounded, color: h.soft),
          suffixIcon: IconButton(
            tooltip: q.isEmpty ? 'Paste' : 'Clear',
            icon: Icon(q.isEmpty ? Icons.content_paste_rounded : Icons.close_rounded),
            onPressed: () async {
              if (q.isNotEmpty) return setState(_field.clear);
              final t = await Clipboard.getData(Clipboard.kTextPlain);
              if (mounted && t?.text != null) setState(() => _field.text = t!.text!);
            },
          ),
        ),
      ),
      if (q.length >= 2)
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: found.isEmpty
              ? _Card(
                  icon: Icons.help_rounded,
                  color: h.palette[3],
                  title: 'No bank wrote about it',
                  text: 'There is no message with this yet. If it was paid to you, wait for the message of your bank before you hand anything over. Messages can be some minutes late.',
                  action: Native.hasInbox ? 'Look again' : null,
                  onAction: () async {
                    await m.catchUp();
                    if (mounted) setState(() {});
                  },
                )
              : Column(children: [for (final c in found) Padding(padding: const EdgeInsets.only(bottom: 10), child: _Result(c))]),
        ),
      const Head('To keep an eye on'),
      Pick(value: _list, options: {'failed': 'Failed ${failed.length}', 'back': 'Came back ${back.length}', 'odd': 'Unclear ${odd.length}'}, onPick: (v) => setState(() => _list = v)),
      const SizedBox(height: 10),
      AnimatedSwitcher(
        duration: context.ms(240),
        layoutBuilder: (now, before) => now ?? const SizedBox(),
        child: KeyedSubtree(
          key: ValueKey(_list),
          child: switch (_list) {
            'failed' => failed.isEmpty
                ? const _None('No payment failed.')
                : Lines([
                    for (final f in failed.take(30))
                      Line(
                          leading: Badge2(Icons.close_rounded, h.bad),
                          title: dayName(m, f.date),
                          text: f.body.length > 150 ? '${f.body.substring(0, 150)}…' : f.body,
                          last: f == failed.take(30).last,
                          onTap: () => context.go(MessagePage(f.id))),
                  ]),
            'back' => back.isEmpty ? const _None('Nothing came back.') : Lines([for (final t in back.take(30)) TxnTile(t, showDay: true, last: t == back.take(30).last)]),
            _ => odd.isEmpty
                ? const _None('Every balance agrees with its transactions.')
                : Lines([
                    for (final t in odd.take(30))
                      Line(
                          leading: CategoryBadge(t.category),
                          title: t.title,
                          text: '${dayName(m, t.date)}. ${m.nameOf(t.account)} had moved by ${m.money(t.gap, sign: true)} before it, without a message.',
                          last: t == odd.take(30).last,
                          onTap: () => openTxn(context, t.id)),
                  ]),
          },
        ),
      ),
    ]);
  }
}

class _None extends StatelessWidget {
  const _None(this.text);
  final String text;
  @override
  Widget build(BuildContext context) =>
      Panel(child: Row(children: [Icon(Icons.done_all_rounded, size: 20, color: context.hues.good), const SizedBox(width: 12), Expanded(child: Text(text, style: context.text.bodyMedium))]));
}

class _Result extends StatelessWidget {
  const _Result(this.c);
  final Checked c;
  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues, t = c.txn;
    if (t == null) {
      return _Card(
          icon: Icons.cancel_rounded,
          color: h.bad,
          title: 'It did not go through',
          text: '${dayName(m, c.failed!.date)}. The bank wrote: “${c.failed!.body}”',
          action: 'The message',
          onAction: () => context.go(MessagePage(c.failed!.id)));
    }
    final what = '${m.money(t.p.amount)} ${t.incoming ? 'from' : 'to'} ${t.title}, ${dayName(m, t.date)} ${clockOf(t.date)}, ${m.nameOf(t.account)}.';
    final (icon, color, title, text) = switch (c.verdict) {
      Verdict.confirmed => (Icons.check_circle_rounded, h.good, t.incoming ? 'It arrived' : 'It went through', 'The balance moved by exactly this.'),
      Verdict.written => (Icons.check_circle_rounded, h.good, t.incoming ? 'It arrived' : 'It went through', 'The bank wrote so. There was no earlier balance to hold it against.'),
      Verdict.returned => (Icons.undo_rounded, h.palette[3], 'It came back', 'It was returned to you ${dayName(m, c.back!.date)}.'),
      _ => (Icons.error_rounded, h.palette[3], t.incoming ? 'It arrived, with a question' : 'It went through, with a question', 'The balance does not agree by ${m.money(t.gap.abs())}. A message may be missing.'),
    };
    return _Card(icon: icon, color: color, title: title, text: '$what $text', action: 'Details', onAction: () => openTxn(context, t.id), link: receiptOf(t.entry.body));
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.icon, required this.color, required this.title, required this.text, this.action, this.onAction, this.link});
  final IconData icon;
  final Color color;
  final String title, text;
  final String? action, link;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Enter(
        child: Panel(
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: context.ms(700),
              curve: const Spring(.45),
              builder: (_, t, child) => Transform.scale(scale: t, child: child),
              child: Icon(icon, size: 34, color: color),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: context.text.titleLarge),
                const SizedBox(height: 3),
                Text(text, style: context.text.bodyMedium!.copyWith(color: context.hues.soft)),
                if (action != null || link != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Wrap(spacing: 4, children: [
                      if (action != null) TextButton(onPressed: onAction, child: Text(action!)),
                      if (link != null) TextButton(onPressed: () => Native.instance.open(link!), child: const Text('Receipt of the bank')),
                    ]),
                  ),
              ]),
            ),
          ]),
        ),
      );
}
