import 'package:flutter/services.dart';
import 'package:lemad_engine/lemad_engine.dart';
import 'package:material_ui/material_ui.dart' hide Flow;

import '../platform/native.dart';
import 'manage/messages.dart';
import 'glyphs.dart';
import 'parts.dart';
import 'txns.dart';

/// The page of the bank about a transaction, if its message has a link to one.
String? receiptOf(String body) {
  for (final m in RegExp(r'https?://[^\s]+').allMatches(body)) {
    final u = Uri.tryParse(m[0]!.replaceFirst(RegExp(r'[.,;)]+$'), ''));
    if (u != null && RegExp('receipt|reciept|reciep|transactioninfo|/\\?id=', caseSensitive: false).hasMatch('$u')) {
      return '$u';
    }
  }
  return null;
}

/// Did it go through? Goes by what the banks wrote, not by what someone shows.
class CheckPage extends StatefulWidget {
  const CheckPage({super.key, this.text, this.picture});

  /// What to look for, if it was shared from another app.
  final String? text;

  /// Where a picture is to be read from at once: see [Native.readPicture].
  final String? picture;
  @override
  State<CheckPage> createState() => _CheckPageState();
}

class _CheckPageState extends State<CheckPage> {
  late final _field = TextEditingController(text: widget.text);
  String _list = 'failed';
  PictureText? _read;
  bool _busy = false;
  int _turn = 0;
  String? _problem;

  @override
  void initState() {
    super.initState();
    if (widget.picture case final from?) WidgetsBinding.instance.addPostFrameCallback((_) => _picture(from));
  }

  Future<void> _picture(String from) async {
    final m = context.still, turn = ++_turn;
    setState(() {
      _busy = true;
      _problem = null;
    });
    PictureText? r;
    String? problem;
    try {
      r = await Native.instance.readPicture(from);
      if (r != null) await m.catchUp();
    } on Object {
      problem = tr('The picture could not be read. Try another one, or write the reference above.');
    }
    // Only the last one that was chosen counts.
    if (!mounted || turn != _turn) return;
    setState(() {
      _busy = false;
      _problem = problem;
      // Nothing was chosen: what is there stays.
      if (r != null) {
        _read = r;
        _field.clear();
      }
    });
  }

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
    final back = [
      for (final t in m.ledger.txns)
        if (t.p.kind == Kind.reversal && t.incoming) t,
    ];
    final odd = [
      for (final t in m.ledger.txns)
        if (t.gap != 0) t,
    ];

    return Page2(
      title: tr('Check a payment'),
      lead: tr(
        'Someone says they paid you, or you wonder if yours arrived? Lemad looks in what your banks wrote. A screenshot can be made up, a message from the bank is harder to.',
      ),
      children: [
        TextField(
          controller: _field,
          minLines: 1,
          maxLines: 5,
          onChanged: (_) => setState(() => _read = null),
          decoration: InputDecoration(
            hintText: tr('Reference, amount or receipt'),
            prefixIcon: Padding(
              padding: const EdgeInsets.all(12),
              child: Glyph(Icons.verified_rounded, color: h.soft),
            ),
            suffixIcon: IconButton(
              tooltip: q.isEmpty ? tr('Paste') : tr('Clear'),
              icon: Icon(q.isEmpty ? Icons.content_paste_rounded : Icons.close_rounded),
              onPressed: () async {
                if (q.isNotEmpty) return setState(_field.clear);
                final t = await Clipboard.getData(Clipboard.kTextPlain);
                if (mounted && t?.text != null) {
                  setState(() {
                    _read = null;
                    _field.text = t!.text!;
                  });
                }
              },
            ),
          ),
        ),
        if (Native.hasPictures)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(
              spacing: 10,
              children: [
                if (Native.android || Native.ios)
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 12)),
                      onPressed: () => _picture('camera'),
                      icon: const Icon(Icons.photo_camera_rounded, size: 19),
                      label: FittedBox(fit: BoxFit.scaleDown, child: Text(tr('Take a photo'), maxLines: 1)),
                    ),
                  ),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 12)),
                    onPressed: () => _picture('gallery'),
                    icon: const Icon(Icons.image_rounded, size: 19),
                    label: FittedBox(fit: BoxFit.scaleDown, child: Text(tr('Choose a picture'), maxLines: 1)),
                  ),
                ),
              ],
            ),
          ),
        if (_busy)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Panel(
              child: Row(
                children: [
                  const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.5)),
                  const SizedBox(width: 14),
                  Expanded(child: Text(tr('Reading the picture on your device…'), style: context.text.bodyMedium)),
                ],
              ),
            ),
          )
        else if (_problem != null)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: _Card(
              icon: Icons.image_not_supported_rounded,
              color: h.palette[3],
              title: tr('That did not work'),
              text: _problem!,
            ),
          )
        else if (_read != null)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: _OfPicture(
              readReceipt(_read!.text, m.ledger.txns, failed, codes: _read!.codes, now: m.now),
              onCorrect: (ref) => setState(() {
                _read = null;
                _field.text = ref;
              }),
            ),
          ),
        if (q.length >= 2)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: found.isEmpty
                ? _Card(
                    icon: Icons.help_rounded,
                    color: h.palette[3],
                    title: tr('No bank wrote about it'),
                    text: tr(
                      'There is no message with this yet. If it was paid to you, wait for the message of your bank before you hand anything over. Messages can be some minutes late.',
                    ),
                    action: Native.hasInbox ? tr('Look again') : null,
                    onAction: () async {
                      await m.catchUp();
                      if (mounted) setState(() {});
                    },
                  )
                : Column(
                    children: [
                      for (final c in found) Padding(padding: const EdgeInsets.only(bottom: 10), child: _Result(c)),
                    ],
                  ),
          ),
        Head(tr('To keep an eye on')),
        Pick(
          value: _list,
          options: {
            'failed': tr('Failed {0}', [failed.length]),
            'back': tr('Came back {0}', [back.length]),
            'odd': tr('Unclear {0}', [odd.length]),
          },
          onPick: (v) => setState(() => _list = v),
        ),
        const SizedBox(height: 10),
        AnimatedSwitcher(
          duration: context.ms(240),
          layoutBuilder: (now, before) => now ?? const SizedBox(),
          child: KeyedSubtree(
            key: ValueKey(_list),
            child: switch (_list) {
              'failed' =>
                failed.isEmpty
                    ? _None(tr('No payment failed.'))
                    : Lines([
                        for (final f in failed.take(30))
                          Line(
                            leading: Badge2(Icons.close_rounded, h.bad),
                            title: dayName(m, f.date),
                            text: f.body.length > 150 ? '${f.body.substring(0, 150)}…' : f.body,
                            last: f == failed.take(30).last,
                            onTap: () => context.go(MessagePage(f.id)),
                          ),
                      ]),
              'back' =>
                back.isEmpty
                    ? _None(tr('Nothing came back.'))
                    : Lines([for (final t in back.take(30)) TxnTile(t, showDay: true, last: t == back.take(30).last)]),
              _ =>
                odd.isEmpty
                    ? _None(tr('Every balance agrees with its transactions.'))
                    : Lines([
                        for (final t in odd.take(30))
                          Line(
                            leading: CategoryBadge(t.category),
                            title: t.title,
                            text: tr('{0}. {1} had moved by {2} before it, without a message.', [
                              dayName(m, t.date),
                              m.nameOf(t.account),
                              m.money(t.gap, sign: true),
                            ]),
                            last: t == odd.take(30).last,
                            onTap: () => openTxn(context, t.id),
                          ),
                      ]),
            },
          ),
        ),
      ],
    );
  }
}

/// What the banks wrote about the receipt in a picture.
class _OfPicture extends StatelessWidget {
  const _OfPicture(this.r, {required this.onCorrect});
  final Receipt r;
  final ValueChanged<String> onCorrect;
  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues;
    final wrong = r.found.where((c) => c.txn != null && r.agrees(c.txn!) == false).firstOrNull;
    final read = [...r.refs.take(1), for (final a in r.amounts.take(4)) m.money(a)];
    Widget gap(Widget w) => Padding(padding: const EdgeInsets.only(bottom: 10), child: w);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (r.empty)
          gap(
            _Card(
              icon: Icons.image_not_supported_rounded,
              color: h.palette[3],
              title: tr('No payment found in the picture'),
              text: tr(
                'Take it from closer and straight, with all of the receipt in it, or write the reference above.',
              ),
            ),
          )
        else if (r.found.isEmpty)
          gap(
            _Card(
              icon: Icons.help_rounded,
              color: h.palette[3],
              title: tr('No bank wrote about it'),
              text: tr(
                'A picture alone is no proof. If it was paid to you, wait for the message of your bank before you hand anything over.',
              ),
            ),
          ),
        if (wrong != null)
          gap(
            _Card(
              icon: Icons.warning_rounded,
              color: h.bad,
              title: tr('The amount is not the same'),
              text: tr('The bank wrote {0}, and that is not in the picture. It may have been changed.', [
                m.money(wrong.txn!.p.amount),
              ]),
            ),
          ),
        for (final c in r.found) gap(_Result(c)),
        if (r.alike.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 10),
            child: Text(
              r.refs.isEmpty
                  ? tr('Lately there was this, of the same amount:')
                  : tr('Lately there was this, of the same amount but with another reference:'),
              style: context.text.bodyMedium,
            ),
          ),
          for (final c in r.alike) gap(_Result(c)),
        ],
        if (read.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(tr('Read in the picture: {0}', [read.join(' · ')]), style: context.text.bodySmall),
          ),
        if (r.found.isEmpty && r.refs.isNotEmpty)
          TextButton(onPressed: () => onCorrect(r.refs.first), child: Text(tr('Correct the reference'))),
      ],
    );
  }
}

class _None extends StatelessWidget {
  const _None(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Panel(
    child: Row(
      children: [
        Icon(Icons.done_all_rounded, size: 20, color: context.hues.good),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: context.text.bodyMedium)),
      ],
    ),
  );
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
        title: tr('It did not go through'),
        text: tr('{0}. The bank wrote: “{1}”', [dayName(m, c.failed!.date), c.failed!.body]),
        action: tr('The message'),
        onAction: () => context.go(MessagePage(c.failed!.id)),
      );
    }
    final what = tr(t.incoming ? '{0} from {1}, {2}, {3}.' : '{0} to {1}, {2}, {3}.', [
      m.money(t.p.amount),
      t.title,
      '${dayName(m, t.date)} ${clockOf(t.date)}',
      m.nameOf(t.account),
    ]);
    final (icon, color, title, text) = switch (c.verdict) {
      Verdict.confirmed => (
        Icons.check_circle_rounded,
        h.good,
        t.incoming ? tr('It arrived') : tr('It went through'),
        tr('The balance moved by exactly this.'),
      ),
      Verdict.written => (
        Icons.check_circle_rounded,
        h.good,
        t.incoming ? tr('It arrived') : tr('It went through'),
        tr('The bank wrote so. There was no earlier balance to hold it against.'),
      ),
      Verdict.returned => (
        Icons.undo_rounded,
        h.palette[3],
        tr('It came back'),
        tr('It was returned to you {0}.', [dayName(m, c.back!.date)]),
      ),
      _ => (
        Icons.error_rounded,
        h.palette[3],
        t.incoming ? tr('It arrived, with a question') : tr('It went through, with a question'),
        tr('The balance does not agree by {0}. A message may be missing.', [m.money(t.gap.abs())]),
      ),
    };
    return _Card(
      icon: icon,
      color: color,
      title: title,
      text: '$what $text',
      action: tr('Details'),
      onAction: () => openTxn(context, t.id),
      link: receiptOf(t.entry.body),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({
    required this.icon,
    required this.color,
    required this.title,
    required this.text,
    this.action,
    this.onAction,
    this.link,
  });
  final IconData icon;
  final Color color;
  final String title, text;
  final String? action, link;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Enter(
    child: Panel(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: context.ms(700),
            curve: const Spring(.45),
            builder: (_, t, child) => Transform.scale(scale: t, child: child),
            child: Icon(icon, size: 34, color: color),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: context.text.titleLarge),
                const SizedBox(height: 3),
                Text(text, style: context.text.bodyMedium!.copyWith(color: context.hues.soft)),
                if (action != null || link != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Wrap(
                      spacing: 4,
                      children: [
                        if (action != null) TextButton(onPressed: onAction, child: Text(action!)),
                        if (link != null)
                          TextButton(
                            onPressed: () => Native.instance.open(link!),
                            child: Text(tr('Receipt of the bank')),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
