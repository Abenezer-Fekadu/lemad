import 'package:material_ui/material_ui.dart' hide Flow;
import 'package:lemad_engine/lemad_engine.dart';

import '../../data/model.dart';
import '../parts.dart';
import '../theme.dart';
import '../txns.dart';
import 'extractors.dart';
import 'restart.dart';

const _reasons = {
  'bank off': 'Its bank is turned off.',
  'dismissed': 'You said it is no transaction.',
  'no movement': 'It does not say that money came in or went out.',
  'no amount': 'It does not say how much.',
  'no money': 'There is no amount in it.',
  'failed': 'It is about something that did not go through.',
  'reminder': 'It is a reminder.',
  'request': 'It asks for money, but none has moved.',
  'credit': 'It is about credit that was offered or approved.',
  'code': 'It is a code for signing in or confirming.',
  'new sender': 'It looks like a transaction, but Lemad does not know who sent it.',
  'no sender': 'It does not say which bank it is from.',
  'unsure': 'It looks like a transaction, but the wording is unusual.',
};
String reasonText(String? r) => r == null ? '' : tr(_reasons[r] ?? 'It is no transaction.');

String statusName(Status s) => switch (s) {
  Status.transaction => tr('Transactions'),
  Status.review => tr('Not sure'),
  Status.ignored => tr('Other'),
  Status.unknown => tr('Unknown sender'),
};

/// Takes messages away, and says how to get them back.
Future<void> removeMsgs(BuildContext context, List<Msg> all) async {
  final m = context.still, bar = ScaffoldMessenger.of(context);
  if (all.length > 1 &&
      !await context.sure(
        tr('Remove {0} messages?', [all.length]),
        tr('They leave Lemad and do not come back. The messages on your phone stay as they are.'),
        tr('Remove'),
      )) {
    return;
  }
  await m.removeMessages(all);
  bar
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(tr('{0} message{1} removed', [all.length, all.length == 1 ? '' : 's'])),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        action: SnackBarAction(label: tr('Undo'), onPressed: () => m.putBack(all)),
      ),
    );
}

/// A message that can be swiped away, unless money moved in it.
class SwipeTile extends StatelessWidget {
  const SwipeTile(this.x, {super.key, this.last = false});
  final Msg x;
  final bool last;
  @override
  Widget build(BuildContext context) {
    final h = context.hues, tile = MsgTile(x, last: last);
    if (x.status == Status.transaction) return tile;
    Widget under(Alignment a) => ColoredBox(
      color: h.tint(h.bad, .2),
      child: Align(
        alignment: a,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Icon(Icons.delete_outline_rounded, color: h.bad),
        ),
      ),
    );
    return Dismissible(
      key: ValueKey(x.id),
      background: under(Alignment.centerLeft),
      secondaryBackground: under(Alignment.centerRight),
      onDismissed: (_) => removeMsgs(context, [x]),
      child: tile,
    );
  }
}

class MsgTile extends StatelessWidget {
  const MsgTile(this.x, {super.key, this.last = false});
  final Msg x;
  final bool last;
  @override
  Widget build(BuildContext context) {
    final m = context.model, b = x.bank == null ? null : m.engine.bank(x.bank!);
    return InkWell(
      onTap: () => context.go(MessagePage(x.id)),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          border: last ? null : Border(bottom: BorderSide(color: context.hues.line)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            b == null ? Badge2(Icons.sms_rounded, context.hues.soft, size: 34) : BankBadge(b, size: 34),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          b?.label ?? (x.sender.isEmpty ? tr('Unknown') : x.sender),
                          style: context.text.titleSmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(dayName(m, x.date), style: context.text.labelSmall),
                    ],
                  ),
                  Text(x.body, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.bodySmall),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Every message there is, and what became of it.
class MessagesPage extends StatefulWidget {
  const MessagesPage({super.key, this.bank, this.status});
  final String? bank;
  final Status? status;
  @override
  State<MessagesPage> createState() => _MessagesPageState();
}

class _MessagesPageState extends State<MessagesPage> {
  late Status? _status = widget.status;
  String _text = '';

  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final all = m.messages.values.where((x) => !x.manual && (widget.bank == null || x.bank == widget.bank)).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    final q = _text.toLowerCase();
    final list = all
        .where(
          (x) =>
              (_status == null || x.status == _status) &&
              (q.isEmpty || '${x.sender} ${x.body}'.toLowerCase().contains(q)),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.bank == null ? tr('Messages') : tr('Messages from {0}', [m.engine.bank(widget.bank!)?.label ?? '']),
        ),
      ),
      body: Wide(
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              sliver: SliverList.list(
                children: [
                  TextField(
                    onChanged: (v) => setState(() => _text = v),
                    decoration: InputDecoration(
                      hintText: tr('Search messages'),
                      prefixIcon: Icon(Icons.search_rounded, color: context.hues.soft),
                    ),
                  ),
                  const SizedBox(height: 6),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    clipBehavior: Clip.none,
                    child: Row(
                      spacing: 8,
                      children: [
                        Pill(
                          tr('All {0}', [all.length]),
                          on: _status == null,
                          onTap: () => setState(() => _status = null),
                        ),
                        for (final s in Status.values)
                          if (s == _status || all.any((x) => x.status == s))
                            Pill(
                              '${statusName(s)} ${all.where((x) => x.status == s).length}',
                              on: _status == s,
                              onTap: () => setState(() => _status = s),
                            ),
                      ],
                    ),
                  ),
                  // Only what is no transaction can go at once.
                  if (_status != null && _status != Status.transaction && list.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(tr('Swipe one away, or remove them all.'), style: context.text.bodySmall),
                          ),
                          TextButton.icon(
                            style: TextButton.styleFrom(foregroundColor: context.hues.bad),
                            onPressed: () => removeMsgs(context, list),
                            icon: const Icon(Icons.delete_sweep_rounded, size: 20),
                            label: Text(tr('Remove {0}', [list.length])),
                          ),
                        ],
                      ),
                    ),
                  if (m.removed > 0 && _text.isEmpty)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: m.bringBack,
                        child: Text(tr('Bring back {0} that you removed', [m.removed])),
                      ),
                    ),
                ],
              ),
            ),
            if (list.isEmpty)
              SliverToBoxAdapter(
                child: Empty(
                  Icons.sms_rounded,
                  tr('No messages here'),
                  tr('Messages from people are never read or kept.'),
                ),
              )
            else
              SliverPadding(
                padding: EdgeInsets.fromLTRB(16, 4, 16, 32 + MediaQuery.paddingOf(context).bottom),
                sliver: SliverList.builder(
                  itemCount: list.length,
                  itemBuilder: (_, i) => Material(
                    color: context.hues.surface,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(i == 0 ? 20 : 0),
                      bottom: Radius.circular(i == list.length - 1 ? 20 : 0),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: SwipeTile(list[i], last: i == list.length - 1),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class ReviewPage extends StatelessWidget {
  const ReviewPage({super.key});
  @override
  Widget build(BuildContext context) {
    final list = context.model.toReview;
    return Page2(
      title: tr('To look at'),
      actions: [
        TextButton(onPressed: () => context.go(const RestartPage()), child: Text(tr('Read again'))),
        if (list.isNotEmpty)
          IconButton(
            tooltip: tr('Remove all of these'),
            icon: const Icon(Icons.delete_sweep_rounded),
            onPressed: () => removeMsgs(context, list),
          ),
      ],
      lead: list.isEmpty
          ? null
          : tr(
              'These came from a bank and may be transactions. Say what they are, and Lemad knows the next ones by itself.',
            ),
      children: [
        if (list.isEmpty)
          Empty(Icons.done_all_rounded, tr('All clear'), tr('Every message was understood.'))
        else
          Lines([for (final x in list) SwipeTile(x, key: ValueKey(x.id), last: x == list.last)]),
      ],
    );
  }
}

/// One message: what was read in it, and what can be done if that is wrong.
class MessagePage extends StatelessWidget {
  const MessagePage(this.id, {super.key});
  final String id;

  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues, x = m.messages[id];
    if (x == null) return Page2(title: tr('Message'), children: []);
    final b = x.bank == null ? null : m.engine.bank(x.bank!);
    final p = x.parsed;
    final e = p?.extractor == null
        ? null
        : m.engine.extractors.where((e) => e.path == p!.extractor && e.version == p.extractorVersion).firstOrNull;
    return Page2(
      title: tr('Message'),
      children: [
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(x.sender.isEmpty ? tr('Unknown sender') : x.sender, style: context.text.titleSmall),
                  ),
                  Text('${dayName(m, x.date)}, ${clockOf(x.date)}', style: context.text.bodySmall),
                ],
              ),
              const SizedBox(height: 8),
              SelectableText(x.body, style: context.text.bodyLarge),
            ],
          ),
        ),
        Head(switch (x.status) {
          Status.transaction => tr('What was read'),
          Status.review => tr('Lemad is not sure'),
          Status.ignored => tr('No transaction'),
          Status.unknown => tr('Unknown sender'),
        }),
        if (p != null && x.status != Status.ignored)
          ParsedView(p, flowOnly: false)
        else
          Text(reasonText(x.reason), style: context.text.bodyMedium),
        const SizedBox(height: 16),
        if (e != null) ...[
          Lines([
            Line(
              icon: Icons.data_object_rounded,
              title: extractorName(e),
              text: tr('The extractor that read it, version {0}', [e.version]),
              last: true,
              onTap: () => context.go(ExtractorPage(e.key)),
            ),
          ]),
          const SizedBox(height: 16),
        ],
        if (x.decided) ...[
          Text(tr('You decided this yourself.'), style: context.text.bodySmall),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: () => m.undecide(x), child: Text(tr('Let Lemad decide again'))),
        ] else ...[
          if (x.status == Status.review && p != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(onPressed: () => m.decide(x, p), child: Text(tr('That is right'))),
              ),
            ),
          if (b != null)
            SizedBox(
              width: double.infinity,
              child: (x.status == Status.review ? OutlinedButton.new : FilledButton.new)(
                onPressed: () => context.go(TeachPage(message: x)),
                child: Text(x.status == Status.transaction ? tr('Correct it') : tr('Show what it says')),
              ),
            ),
          if (b == null)
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => addSender(context, x.sender, only: x),
                child: Text(x.sender.isEmpty ? tr('Choose the bank') : tr('{0} is a bank', [x.sender])),
              ),
            ),
          if (x.status == Status.transaction || x.status == Status.review)
            SizedBox(
              width: double.infinity,
              child: TextButton(
                style: TextButton.styleFrom(foregroundColor: h.bad),
                onPressed: () => m.decide(x, null),
                child: Text(tr('This is no transaction')),
              ),
            ),
        ],
        if (x.status != Status.transaction)
          SizedBox(
            width: double.infinity,
            child: TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: h.bad),
              onPressed: () {
                removeMsgs(context, [x]);
                Navigator.pop(context);
              },
              icon: const Icon(Icons.delete_outline_rounded, size: 20),
              label: Text(tr('Remove this message')),
            ),
          ),
      ],
    );
  }
}

class ParsedView extends StatelessWidget {
  const ParsedView(this.p, {super.key, this.flowOnly = false});
  final Parsed p;
  final bool flowOnly;
  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final rows = [
      (tr('Kind'), kindName(p.kind, p.flow == Flow.incoming)),
      (tr('Amount'), m.money(p.flow == Flow.incoming ? p.amount : -p.amount, sign: true, cents: true)),
      if (p.party != null) (p.flow == Flow.incoming ? tr('From') : tr('To'), p.party!),
      if (p.fee > 0) (tr('Service fee'), m.money(p.fee, cents: true)),
      if (p.vat > 0) (tr('VAT'), m.money(p.vat, cents: true)),
      if (p.levy > 0) (tr('Disaster levy'), m.money(p.levy, cents: true)),
      if (p.balance != null) (tr('Balance'), m.money(p.balance!, cents: true)),
      if (p.account != null) (tr('Your account'), p.account!),
      if (p.partyAccount != null) (tr('Other account'), p.partyAccount!),
      if (p.ref != null) (tr('Reference'), p.ref!),
    ];
    return Panel(
      child: Column(
        children: [
          for (final (a, b) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 110,
                    child: Text(a, style: context.text.bodyMedium!.copyWith(color: context.hues.soft)),
                  ),
                  Expanded(
                    child: Text(b, textAlign: TextAlign.right, style: context.text.bodyMedium!.w(560).tabular),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
