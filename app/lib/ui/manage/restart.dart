import 'package:lemad_engine/lemad_engine.dart' show tr;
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
    return Page2(
      title: tr('Read everything again'),
      lead: tr(
        'When a transaction is missing or was read wrongly. Your notes, categories, budgets and corrections stay as they are.',
      ),
      children: [
        Panel(
          padding: const EdgeInsets.fromLTRB(20, 26, 20, 20),
          child: Column(
            children: [
              SizedBox.square(
                dimension: 132,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    RotationTransition(
                      turns: _turn,
                      child: CustomPaint(
                        size: const Size.square(132),
                        painter: Rosette(h.accent.withValues(alpha: busy ? .9 : .35)),
                      ),
                    ),
                    AnimatedSwitcher(
                      duration: context.ms(300),
                      transitionBuilder: (c, a) => ScaleTransition(
                        scale: CurvedAnimation(parent: a, curve: const Spring(.5)),
                        child: c,
                      ),
                      child: busy
                          ? Text(
                              part == null ? '' : '${(part * 100).round()}%',
                              key: const ValueKey('n'),
                              style: context.text.titleLarge!.tabular,
                            )
                          : Icon(
                              r == null ? Icons.sms_rounded : Icons.check_rounded,
                              key: ValueKey(r),
                              size: 34,
                              color: h.accent,
                            ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Text(
                busy
                    ? (_step == 1
                          ? tr('Getting the newest formats')
                          : (part == null ? tr('Reading what is here') : tr('Reading {0} of {1}', [s!.done, s.total])))
                    : (r == null
                          ? tr('{0} messages, {1} transactions', [
                              m.messages.values.where((x) => !x.manual).length,
                              m.ledger.txns.length,
                            ])
                          : (more == 0
                                ? tr('Nothing was missing')
                                : (more > 0
                                      ? tr('{0} more transaction{1} found', [more, more == 1 ? '' : 's'])
                                      : tr('{0} fewer transaction{1}', [-more, more == -1 ? '' : 's'])))),
                textAlign: TextAlign.center,
                style: context.text.titleLarge,
              ),
              if (r != null && !busy)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    tr('{0} messages were read with {1} extractors, {2} of them for the first time.', [
                      r.messages,
                      r.formats,
                      r.found,
                    ]),
                    textAlign: TextAlign.center,
                    style: context.text.bodyMedium!.copyWith(color: h.soft),
                  ),
                ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: busy ? null : _start,
                  icon: const Icon(Icons.restart_alt_rounded),
                  label: Text(r == null ? tr('Start') : tr('Once more')),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Lines([
          Toggle(
            title: tr('Get the newest formats first'),
            text: tr('From GitHub'),
            on: _fetch,
            onChange: (v) => busy ? null : setState(() => _fetch = v),
          ),
          Toggle(
            title: tr('Write the extractors anew'),
            text: tr('Forgets those Lemad wrote by itself. Yours stay.'),
            on: _forget,
            last: true,
            onChange: (v) => busy ? null : setState(() => _forget = v),
          ),
        ]),
        Head(tr('Still missing something?')),
        Lines([
          if (m.toReview.isNotEmpty)
            Line(
              icon: Icons.rule_rounded,
              title: tr('Messages to look at'),
              text: tr('Say what they are, and the next ones are read'),
              value: '${m.toReview.length}',
              onTap: () => context.go(const ReviewPage()),
            ),
          Line(
            icon: Icons.search_rounded,
            title: tr('Find the message'),
            text: tr('Open it and mark the amount in it'),
            onTap: () => context.go(const MessagesPage()),
          ),
          Line(
            icon: Icons.account_balance_rounded,
            title: tr('Is the sender known?'),
            text: tr('A new number or name can be added to its bank'),
            onTap: () => context.go(const BanksPage()),
          ),
          Line(
            icon: Icons.content_paste_rounded,
            title: tr('Paste it'),
            text: Native.hasInbox ? tr('If it is not on this phone any more') : tr('One message or many'),
            last: true,
            onTap: () => pasteMessages(context),
          ),
        ]),
      ],
    );
  }
}
