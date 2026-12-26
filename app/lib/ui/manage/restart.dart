import 'package:material_ui/material_ui.dart';

import '../../data/model.dart';
import '../../platform/native.dart';
import '../charts.dart';
import '../parts.dart';
import '../theme.dart';
import 'data.dart';
import 'extractors.dart';
import 'messages.dart';

/// Reads everything anew, for when something was not detected.
class RestartPage extends StatefulWidget {
  const RestartPage({super.key});
  @override
  State<RestartPage> createState() => _RestartPageState();
}

class _RestartPageState extends State<RestartPage> with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(vsync: this, duration: const Duration(seconds: 14));
  bool _forget = true, _fetch = true;
  int _step = 0;
  Redo? _done;

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final m = context.still, u = context.updates;
    if (context.moves) _turn.repeat();
    setState(() {
      _done = null;
      _step = 1;
    });
    if (_fetch && !m.settings.demo) await u.updatePack(m);
    if (!mounted) return;
    setState(() => _step = 2);
    final r = await m.startOver(forget: _forget);
    if (!mounted) return;
    _turn.stop();
    setState(() {
      _step = 0;
      _done = r;
    });
  }

  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues, s = m.scan, busy = _step > 0, r = _done;
    final more = r == null ? 0 : r.after - r.before;
    final part = s == null || s.finished || s.total == 0 ? null : s.done / s.total;
    return Page2(title: 'Read everything again', lead: 'When a transaction is missing or was read wrongly. Your notes, categories, budgets and corrections stay as they are.', children: [
      Panel(
        padding: const EdgeInsets.fromLTRB(20, 26, 20, 20),
        child: Column(children: [
          SizedBox.square(
            dimension: 132,
            child: Stack(alignment: Alignment.center, children: [
              RotationTransition(turns: _turn, child: CustomPaint(size: const Size.square(132), painter: Rosette(h.accent.withValues(alpha: busy ? .9 : .35)))),
              AnimatedSwitcher(
                duration: context.ms(300),
                transitionBuilder: (c, a) => ScaleTransition(scale: CurvedAnimation(parent: a, curve: const Spring(.5)), child: c),
                child: busy
                    ? Text(part == null ? '' : '${(part * 100).round()}%', key: const ValueKey('n'), style: context.text.titleLarge!.tabular)
                    : Icon(r == null ? Icons.sms_rounded : Icons.check_rounded, key: ValueKey(r), size: 34, color: h.accent),
              ),
            ]),
          ),
          const SizedBox(height: 18),
          Text(
            busy
                ? (_step == 1 ? 'Getting the newest formats' : (part == null ? 'Reading what is here' : 'Reading ${s!.done} of ${s.total}'))
                : (r == null ? '${m.messages.values.where((x) => !x.manual).length} messages, ${m.ledger.txns.length} transactions' : (more == 0 ? 'Nothing was missing' : (more > 0 ? '$more more transaction${more == 1 ? '' : 's'} found' : '${-more} fewer transaction${more == -1 ? '' : 's'}'))),
            textAlign: TextAlign.center,
            style: context.text.titleLarge,
          ),
          if (r != null && !busy)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('${r.messages} messages were read with ${r.formats} extractors, ${r.found} of them for the first time.', textAlign: TextAlign.center, style: context.text.bodyMedium!.copyWith(color: h.soft)),
            ),
          const SizedBox(height: 18),
          SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: busy ? null : _start, icon: const Icon(Icons.restart_alt_rounded), label: Text(r == null ? 'Start' : 'Once more'))),
        ]),
      ),
      const SizedBox(height: 12),
      Lines([
        Toggle(title: 'Get the newest formats first', text: 'From GitHub', on: _fetch, onChange: (v) => busy ? null : setState(() => _fetch = v)),
        Toggle(title: 'Write the extractors anew', text: 'Forgets those Lemad wrote by itself. Yours stay.', on: _forget, last: true, onChange: (v) => busy ? null : setState(() => _forget = v)),
      ]),
      const Head('Still missing something?'),
      Lines([
        if (m.toReview.isNotEmpty) Line(icon: Icons.rule_rounded, title: 'Messages to look at', text: 'Say what they are, and the next ones are read', value: '${m.toReview.length}', onTap: () => context.go(const ReviewPage())),
        Line(icon: Icons.search_rounded, title: 'Find the message', text: 'Open it and mark the amount in it', onTap: () => context.go(const MessagesPage())),
        Line(icon: Icons.account_balance_rounded, title: 'Is the sender known?', text: 'A new number or name can be added to its bank', onTap: () => context.go(const BanksPage())),
        Line(icon: Icons.content_paste_rounded, title: 'Paste it', text: Native.hasInbox ? 'If it is not on this phone any more' : 'One message or many', last: true, onTap: () => pasteMessages(context)),
      ]),
    ]);
  }
}
