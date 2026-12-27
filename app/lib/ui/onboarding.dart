import 'package:lemad_engine/lemad_engine.dart' show tr;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'glyphs.dart';

import '../data/language.dart';
import '../data/model.dart';
import '../data/pin.dart';
import '../platform/native.dart';
import '../platform/updates.dart';
import 'charts.dart';
import 'lock.dart';
import 'manage/data.dart';
import 'manage/phone.dart';
import 'parts.dart';
import 'theme.dart';

class Onboarding extends StatefulWidget {
  const Onboarding({super.key});
  @override
  State<Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends State<Onboarding> with WidgetsBindingObserver {
  int _step = 0;
  bool _denied = false, _blocked = false, _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Back from the settings, where it may have been allowed.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _denied && _step == 1) {
      Native.instance.canReadSms().then((ok) => ok && mounted ? _scan() : null);
    }
  }

  Future<void> _allow() async {
    if (_busy) return;
    _busy = true;
    final ok = await Native.instance.askSms();
    final blocked = !ok && await Native.instance.smsBlocked();
    _busy = false;
    if (!mounted) return;
    if (ok) return _scan();
    setState(() {
      _denied = true;
      _blocked = blocked;
    });
  }

  Future<void> _scan() async {
    if (_step == 2) return;
    setState(() => _step = 2);
    await context.still.catchUp(everything: true, show: true);
  }

  Future<void> _finish({bool lock = false}) async {
    final m = context.still;
    if (lock) {
      final pin = await context.go<String>(const NewPinPage());
      if (pin == null) return;
      final salt = newSalt();
      await m.save(
        (s) => s
          ..salt = salt
          ..pin = hashPin(pin, salt),
      );
      if (await hasBiometrics() && await askBiometrics(tr('Use this to open Lemad'))) {
        await m.save((s) => s.biometric = true);
      }
      await Native.instance.secure(true);
    }
    if (Native.hasNotifications && !await Native.instance.canNotify()) await Native.instance.askNotify();
    await m.save((s) => s.onboarded = true);
    await m.applySchedule();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: AnimatedSwitcher(
            duration: context.ms(320),
            child: KeyedSubtree(
              key: ValueKey(_step),
              child: switch (_step) {
                0 => _Welcome(onNext: () => Native.hasInbox ? setState(() => _step = 1) : setState(() => _step = 3)),
                1 => _Permission(
                  denied: _denied,
                  blocked: _blocked,
                  onAllow: _allow,
                  onSkip: () => setState(() => _step = 4),
                ),
                2 => _Scanning(onNext: () => setState(() => _step = 4)),
                3 => _Import(onNext: () => setState(() => _step = 4)),
                _ => _Lock(onLock: () => _finish(lock: true), onSkip: _finish),
              },
            ),
          ),
        ),
      ),
    ),
  );
}

class _Step extends StatelessWidget {
  const _Step({required this.children, required this.actions});
  final List<Widget> children, actions;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
            ),
          ),
        ),
        const SizedBox(height: 16),
        ...actions,
      ],
    ),
  );
}

class _Welcome extends StatelessWidget {
  const _Welcome({required this.onNext});
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final h = context.hues;
    return _Step(
      actions: [
        FilledButton(onPressed: onNext, child: Text(tr('Start'))),
        TextButton(onPressed: () => context.still.startDemo(), child: Text(tr('Look around first'))),
      ],
      children: [
        const LanguagePick(),
        const SizedBox(height: 16),
        ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: Container(
            height: 210,
            width: double.infinity,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [h.hero.$1, h.hero.$2],
              ),
            ),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: context.ms(2200),
              curve: Curves.easeOutCubic,
              builder: (_, t, child) => CustomPaint(painter: Guilloche(const Color(0x33f4f8f5), t), child: child),
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: Text(
                    'Lemad',
                    style: context.text.headlineMedium!.copyWith(color: const Color(0xfff4f8f5), fontSize: 40),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 28),
        Text(tr('Your bank already tells you where your money goes'), style: context.text.headlineMedium),
        const SizedBox(height: 10),
        Text(
          tr(
            'Lemad reads those messages and makes one clear picture of all your accounts: the balances, what comes in, what goes out, and every fee. It happens on this device, and nothing leaves it.',
          ),
          style: context.text.bodyLarge!.copyWith(color: h.soft),
        ),
      ],
    );
  }
}

/// Each language by its own name, so that it is found whatever is set.
class LanguagePick extends StatelessWidget {
  const LanguagePick({super.key});
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final MapEntry(key: k, value: n) in languages.entries)
        Pill(
          n,
          on: languageFor(context.model.settings.language) == k,
          onTap: () => context.still.save((s) => s.language = k),
        ),
    ],
  );
}

class _Permission extends StatelessWidget {
  const _Permission({required this.denied, required this.blocked, required this.onAllow, required this.onSkip});
  final bool denied, blocked;
  final VoidCallback onAllow, onSkip;

  @override
  Widget build(BuildContext context) => _Step(
    actions: [
      if (denied && blocked)
        FilledButton(onPressed: Native.instance.appSettings, child: Text(tr('Open settings')))
      else
        FilledButton(onPressed: onAllow, child: Text(denied ? tr('Ask again') : tr('Allow reading messages'))),
      TextButton(onPressed: onSkip, child: Text(tr('Not now'))),
    ],
    children: [
      Badge2(Icons.sms_rounded, context.hues.accent, size: 60),
      const SizedBox(height: 22),
      Text(
        denied ? tr('Android has not allowed it yet') : tr('Let Lemad read your bank messages'),
        style: context.text.headlineMedium,
      ),
      const SizedBox(height: 10),
      if (!denied)
        const InboxUse()
      else ...[
        Text(
          play
              ? tr('You can allow it in the settings:')
              : tr('Apps from outside the Play Store need one more step on newer phones:'),
          style: context.text.bodyLarge!.copyWith(color: context.hues.soft),
        ),
        const SizedBox(height: 14),
        Steps([
          tr('Tap Open settings.'),
          if (!play)
            tr(
              'Tap the three dots at the top right and choose Allow restricted settings. If they are not there, go on.',
            ),
          tr('Tap Permissions, then SMS, then Allow.'),
          tr('Come back here.'),
        ]),
        if (!blocked)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: OutlinedButton(onPressed: Native.instance.appSettings, child: Text(tr('Open settings'))),
          ),
      ],
    ],
  );
}

/// What Lemad does with messages, said before Android asks.
class InboxUse extends StatelessWidget {
  const InboxUse({super.key});
  @override
  Widget build(BuildContext context) {
    Widget row(IconData i, String title, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Glyph(i, size: 24, color: context.hues.accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: context.text.titleSmall),
                Text(text, style: context.text.bodyMedium!.copyWith(color: context.hues.soft)),
              ],
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 6),
        row(
          Icons.sms_rounded,
          tr('What it reads'),
          tr('The SMS messages on this phone, and new ones as they arrive, also when Lemad is closed or not in use.'),
        ),
        row(
          Icons.pie_chart_rounded,
          tr('What for'),
          tr('To find the messages of banks and wallets, and show your balances, spending, income and fees.'),
        ),
        row(
          Icons.phonelink_lock_rounded,
          tr('Where it stays'),
          tr(
            'On this phone. No message is sent to us or to anyone else. Messages from people are passed over and not kept.',
          ),
        ),
        TextButton(
          style: TextButton.styleFrom(padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
          onPressed: () => Native.instance.open(privacyPage),
          child: Text(tr('Privacy policy')),
        ),
      ],
    );
  }
}

/// Says what Lemad does with messages, and then lets Android ask. True if it may read them.
Future<bool> askInbox(BuildContext context) async {
  if (await Native.instance.canReadSms()) return true;
  if (!context.mounted) return false;
  final yes = await context.sheet<bool>(
    Builder(
      builder: (context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(tr('Let Lemad read your bank messages'), style: context.text.headlineSmall),
          const SizedBox(height: 8),
          const InboxUse(),
          const SizedBox(height: 8),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(tr('Allow reading messages'))),
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Not now'))),
        ],
      ),
    ),
  );
  return yes == true && await Native.instance.askSms();
}

class _Scanning extends StatelessWidget {
  const _Scanning({required this.onNext});
  final VoidCallback onNext;
  @override
  Widget build(BuildContext context) {
    final m = context.model, s = m.scan ?? Scan();
    final banks = s.banks.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final kinds = {for (final x in m.messages.values) ?x.parsed?.extractor}.length;
    Widget row(String a, String b) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(child: Text(a, style: context.text.bodyLarge)),
          Text(b, style: context.text.titleMedium!.tabular),
        ],
      ),
    );
    return _Step(
      actions: [
        FilledButton(onPressed: s.finished ? onNext : null, child: Text(s.finished ? tr('Continue') : tr('Reading…'))),
      ],
      children: [
        Text(
          s.finished ? (s.transactions == 0 ? tr('No bank messages yet') : tr('Done')) : tr('Going over your messages'),
          style: context.text.headlineMedium,
        ),
        const SizedBox(height: 16),
        Meter(s.total == 0 ? (s.finished ? 1 : 0) : s.done / s.total, context.hues.accent, height: 10),
        const SizedBox(height: 6),
        if (s.total > 0) Text(tr('{0} of {1}', [s.done, s.total]), style: context.text.bodySmall!.tabular),
        const SizedBox(height: 18),
        Panel(
          child: Column(
            children: [
              row(tr('Transactions'), '${s.transactions}'),
              row(tr('Kinds of messages'), '$kinds'),
              row(tr('New extractors written'), '${s.learned}'),
              if (s.review > 0) row(tr('To look at later'), '${s.review}'),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Wrap(spacing: 8, children: [for (final b in banks) Pill('${b.key} ${b.value}', on: false, onTap: () {})]),
        if (s.finished && s.transactions == 0)
          Text(tr('Lemad will tell you when the first one comes.'), style: context.text.bodyLarge),
      ],
    );
  }
}

class _Import extends StatelessWidget {
  const _Import({required this.onNext});
  final VoidCallback onNext;
  @override
  Widget build(BuildContext context) {
    final m = context.model, n = m.ledger.txns.length;
    final standalone = !kIsWeb;
    return _Step(
      actions: [FilledButton(onPressed: onNext, child: Text(n == 0 ? tr('Later') : tr('Continue')))],
      children: [
        Text(
          n == 0 ? tr('Bring in your messages') : tr('{0} transaction{1} so far', [n, n == 1 ? '' : 's']),
          style: context.text.headlineMedium,
        ),
        const SizedBox(height: 10),
        Text(
          standalone
              ? tr('An iPhone lets no app read messages, so you hand them over. A shortcut can do that for you.')
              : tr('A web page cannot read messages, so you hand them over.'),
          style: context.text.bodyLarge!.copyWith(color: context.hues.soft),
        ),
        const SizedBox(height: 18),
        Lines([
          Line(icon: Icons.content_paste_rounded, title: tr('Paste messages'), onTap: () => pasteMessages(context)),
          Line(
            icon: Icons.upload_file_rounded,
            title: tr('Open a file'),
            text: tr('Text, a backup of Lemad, or one from SMS Backup & Restore'),
            onTap: () => importFile(context),
          ),
          Line(
            icon: Icons.bolt_rounded,
            title: tr('Set up a shortcut on an iPhone'),
            last: true,
            onTap: () => context.go(const PhonePage()),
          ),
        ]),
        if (kIsWeb)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 16, 4, 0),
            child: Text(
              tr(
                'To keep Lemad on an iPhone, tap Share in Safari and choose Add to Home Screen. Do this first: what you bring in on the page does not move to the app.',
              ),
              style: context.text.bodySmall,
            ),
          ),
      ],
    );
  }
}

class _Lock extends StatelessWidget {
  const _Lock({required this.onLock, required this.onSkip});
  final VoidCallback onLock, onSkip;
  @override
  Widget build(BuildContext context) => _Step(
    actions: [
      FilledButton(onPressed: onLock, child: Text(tr('Choose a PIN'))),
      TextButton(onPressed: onSkip, child: Text(tr('No lock'))),
    ],
    children: [
      Badge2(Icons.lock_rounded, context.hues.accent, size: 60),
      const SizedBox(height: 22),
      Text(tr('Keep it to yourself'), style: context.text.headlineMedium),
      const SizedBox(height: 10),
      Text(
        tr('A PIN keeps others out when they have your device in their hands. You can change this at any time.'),
        style: context.text.bodyLarge!.copyWith(color: context.hues.soft),
      ),
    ],
  );
}
