import 'dart:async';
import 'dart:convert';

import 'package:lemad_engine/lemad_engine.dart' show dayLabel, tr;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/pin.dart';
import '../../platform/native.dart';
import '../../platform/updates.dart';
import '../lock.dart';
import '../parts.dart';
import '../txns.dart' show clockOf;

class SecurityPage extends StatefulWidget {
  const SecurityPage({super.key});
  @override
  State<SecurityPage> createState() => _SecurityPageState();
}

class _SecurityPageState extends State<SecurityPage> {
  bool _finger = false;
  @override
  void initState() {
    super.initState();
    hasBiometrics().then((v) => mounted ? setState(() => _finger = v) : null);
  }

  Future<void> _new() async {
    final m = context.still;
    final pin = await context.go<String>(const NewPinPage());
    if (pin == null) return;
    final salt = newSalt();
    await m.save(
      (s) => s
        ..salt = salt
        ..pin = hashPin(pin, salt),
    );
    await Native.instance.secure(m.settings.secure);
    if (mounted) context.say(tr('Lemad is locked with this PIN.'));
  }

  @override
  Widget build(BuildContext context) {
    final m = context.model, s = m.settings;
    final waits = {0: tr('At once'), 30: tr('30 seconds'), 60: tr('1 minute'), 300: tr('5 minutes')};
    return Page2(
      title: tr('Lock'),
      lead: tr(
        'With a PIN, nobody who borrows this device can see your money. If you forget it, the only way in is to install Lemad again and restore a backup.',
      ),
      children: [
        Lines([
          Toggle(
            title: tr('Lock with a PIN'),
            icon: Icons.lock_rounded,
            on: s.locked,
            last: !s.locked,
            onChange: (v) async {
              if (v) return _new();
              await m.save(
                (s) => s
                  ..pin = null
                  ..salt = null
                  ..biometric = false,
              );
              await Native.instance.secure(false);
            },
          ),
          if (s.locked) ...[
            Line(title: tr('Change the PIN'), icon: Icons.pin_rounded, onTap: _new, last: !_finger && !Native.android),
            if (_finger)
              Toggle(
                title: tr('Fingerprint or face'),
                icon: Icons.fingerprint_rounded,
                on: s.biometric,
                last: !Native.android,
                onChange: (v) async {
                  if (v && !await askBiometrics(tr('Use this to open Lemad'))) return;
                  await m.save((s) => s.biometric = v);
                },
              ),
            if (Native.android)
              Toggle(
                title: tr('Hide from screenshots'),
                text: tr('And from the overview of open apps'),
                icon: Icons.screenshot_rounded,
                on: s.secure,
                last: true,
                onChange: (v) async {
                  await m.save((s) => s.secure = v);
                  await Native.instance.secure(v);
                },
              ),
          ],
        ]),
        if (s.locked) ...[
          Head(tr('Lock after leaving')),
          Pick(
            value: waits.containsKey(s.lockAfter) ? s.lockAfter : 30,
            options: waits,
            onPick: (v) => m.save((s) => s.lockAfter = v),
          ),
        ],
      ],
    );
  }
}

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});
  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> with WidgetsBindingObserver {
  bool _allowed = true;
  Health? _health;
  late final int _missed = context.still.settings.missed;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _look();
    // Seen, so home does not have to say it any more.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _missed > 0) unawaited(context.still.save((s) => s.missed = 0));
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => state == AppLifecycleState.resumed ? _look() : null;
  Future<void> _look() async {
    final v = await Native.instance.canNotify();
    final h = await Native.instance.health();
    if (mounted) {
      setState(() {
        _allowed = v;
        _health = h;
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = context.model, s = m.settings;
    final at = '${'${s.dailyMinute ~/ 60}'.padLeft(2, '0')}:${'${s.dailyMinute % 60}'.padLeft(2, '0')}';
    return Page2(
      title: tr('Notifications'),
      children: [
        if (!_allowed) ...[
          Lines([
            Line(
              icon: Icons.notifications_off_rounded,
              title: tr('Notifications are off'),
              text: tr('Tap to allow them.'),
              last: true,
              onTap: () async {
                if (await Native.instance.askNotify() && await Native.instance.canNotify()) return _look();
                if (!await Native.instance.notifySettings()) await Native.instance.appSettings();
                await _look();
              },
            ),
          ]),
          const SizedBox(height: 14),
        ],
        Lines([
          Toggle(
            title: tr('Each transaction'),
            text: tr('What was read, as soon as the message comes'),
            on: s.notifyTransactions,
            onChange: (v) => m.save((s) => s.notifyTransactions = v),
          ),
          Toggle(
            title: tr('Daily summary'),
            text: tr('What you spent today, on what, and the fees'),
            on: s.notifyDaily,
            onChange: (v) async {
              await m.save((s) => s.notifyDaily = v);
              await m.applySchedule();
            },
          ),
          if (s.notifyDaily)
            Line(
              title: tr('At'),
              value: at,
              onTap: () async {
                final t = await showTimePicker(
                  context: context,
                  initialTime: TimeOfDay(hour: s.dailyMinute ~/ 60, minute: s.dailyMinute % 60),
                );
                if (t == null) return;
                await m.save((s) => s.dailyMinute = t.hour * 60 + t.minute);
                await m.applySchedule();
              },
            ),
          Toggle(
            title: tr('Budgets'),
            text: tr('At 80% and when one is used up'),
            on: s.notifyBudgets,
            onChange: (v) => m.save((s) => s.notifyBudgets = v),
          ),
          Toggle(
            title: tr('New kinds of messages'),
            text: tr('When a bank changes its wording'),
            on: s.notifyFormats,
            last: true,
            onChange: (v) => m.save((s) => s.notifyFormats = v),
          ),
        ]),
        const SizedBox(height: 14),
        OutlinedButton(
          onPressed: () async {
            final t = m.ledger.txns.firstOrNull;
            final (title, body) = t == null
                ? (tr('This is what they look like'), tr('The name, the fee and the balance are here.'))
                : m.describeTxn(t);
            await Native.instance.notify(
              id: 3,
              channel: 'transactions',
              title: title,
              body: body,
              payload: t == null ? null : 'txn:${t.id}',
              bank: t?.account.bank.id,
            );
          },
          child: Text(tr('Send one to try')),
        ),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: () => m.tellDay(again: true), child: Text(tr('Show the summary of today'))),
        if (Native.android) ...[
          Head(tr('If they do not come')),
          if (_missed > 0) ...[
            Text(
              tr('{0} came while Lemad was closed, and your phone did not let it know. These settings help.', [
                _missed,
              ]),
              style: context.text.bodyMedium,
            ),
            const SizedBox(height: 12),
          ],
          Lines([
            if (!m.inboxAllowed)
              Line(
                icon: Icons.sms_rounded,
                title: tr('Lemad may not read messages'),
                text: tr('Allow SMS under Permissions.'),
                onTap: Native.instance.appSettings,
              ),
            if (_health?.starts ?? false)
              Line(
                icon: Icons.play_circle_rounded,
                title: tr('Let Lemad start by itself'),
                text: tr('Your phone has a list of apps that may. Turn Lemad on there.'),
                onTap: () async {
                  if (!await Native.instance.startSettings()) await Native.instance.appSettings();
                },
              ),
            Line(
              icon: Icons.battery_charging_full_rounded,
              title: tr('Battery'),
              text: _health?.free ?? false
                  ? tr('Not limited, as it should be')
                  : tr('Android may stop Lemad to save battery. Open Battery, and choose Unrestricted.'),
              onTap: Native.instance.appSettings,
            ),
            Line(
              icon: Icons.schedule_rounded,
              title: tr('Last message caught as it came'),
              text: switch (_health?.caught) {
                final d? => '${dayLabel(d, s.calendar)}, ${clockOf(d)}',
                _ => tr('None yet'),
              },
              last: true,
            ),
          ]),
          const SizedBox(height: 10),
          Text(
            tr(
              'Do not swipe Lemad away in the list of open apps: some phones stop an app for good then. Every 15 minutes Lemad also looks for messages that it was not told about.',
            ),
            style: context.text.bodySmall,
          ),
        ],
      ],
    );
  }
}

class UpdatesPage extends StatefulWidget {
  const UpdatesPage({super.key});
  @override
  State<UpdatesPage> createState() => _UpdatesPageState();
}

class _UpdatesPageState extends State<UpdatesPage> {
  bool _packBusy = false;
  late final Future<List<Object?>> _changes = rootBundle
      .loadString('assets/changes.json')
      .then((s) => jsonDecode(s) as List<Object?>);

  @override
  Widget build(BuildContext context) {
    final m = context.model, u = context.updates, h = context.hues;
    return Page2(
      title: tr('Updates'),
      children: [
        if (play)
          Lines([
            Line(
              icon: Icons.shop_rounded,
              title: tr('Version {0}', [version]),
              text: tr('Google Play brings new versions.'),
              last: true,
            ),
          ])
        else if (kIsWeb)
          Lines([
            Line(
              icon: Icons.cloud_done_rounded,
              title: tr('Version {0}', [version]),
              text: tr('On the web, Lemad is always the newest one. Close it and open it again to be sure.'),
              last: true,
            ),
          ])
        else
          ListenableBuilder(
            listenable: u,
            builder: (context, _) {
              final (title, text) = switch (u.state) {
                UpdateState.idle || UpdateState.none => (
                  tr('Version {0}', [version]),
                  u.state == UpdateState.none
                      ? tr('This is the newest one.')
                      : tr('Lemad looks for a new one each day.'),
                ),
                UpdateState.checking => (tr('Looking…'), tr('Version {0} is installed.', [version])),
                UpdateState.available => (
                  tr('Version {0} is here', [u.release!.version]),
                  u.release!.size == 0 ? null : tr('{0} MB', [(u.release!.size / 1e6).toStringAsFixed(1)]),
                ),
                UpdateState.downloading => (
                  tr('Getting version {0}', [u.release!.version]),
                  '${(u.progress * 100).round()}%',
                ),
                UpdateState.ready => (
                  tr('Version {0} is ready', [u.release!.version]),
                  tr('Android may ask you to allow it.'),
                ),
                UpdateState.failed => (tr('That did not work'), u.error),
              };
              final busy = const {UpdateState.checking, UpdateState.downloading}.contains(u.state);
              final has = u.release != null && u.state != UpdateState.none;
              return Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(title, style: context.text.titleLarge),
                    if (text != null) Text(text, style: context.text.bodyMedium!.copyWith(color: h.soft)),
                    if (u.state == UpdateState.downloading)
                      Padding(
                        padding: const EdgeInsets.only(top: 14),
                        child: LinearProgressIndicator(
                          value: u.progress,
                          borderRadius: BorderRadius.circular(4),
                          minHeight: 6,
                        ),
                      ),
                    if (has && u.release!.notes.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(u.release!.notes, style: context.text.bodyMedium),
                      ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: busy ? null : (has ? u.install : u.check),
                      child: Text(
                        has
                            ? (Native.android ? tr('Install') : tr('Open the download page'))
                            : tr('Look for a new version'),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        const SizedBox(height: 12),
        Lines([
          if (!kIsWeb && !play)
            Toggle(
              title: tr('Look for new versions'),
              on: m.settings.autoUpdate,
              onChange: (v) => m.save((s) => s.autoUpdate = v),
            ),
          Toggle(
            title: tr('Update extractors by themselves'),
            text: tr('New formats, without a new version of the app'),
            on: m.settings.autoExtractors,
            onChange: (v) => m.save((s) => s.autoExtractors = v),
          ),
          Line(
            title: tr('Extractors'),
            text: tr('Version {0}, {1} formats', [m.packVersion, m.engine.extractors.length]),
            last: true,
            trailing: _packBusy
                ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.refresh_rounded),
            onTap: _packBusy
                ? null
                : () async {
                    setState(() => _packBusy = true);
                    final r = await u.updatePack(m);
                    if (!context.mounted) return;
                    setState(() => _packBusy = false);
                    context.say(switch (r) {
                      true => tr('New extractors, version {0}.', [m.packVersion]),
                      false => tr('You have the newest ones.'),
                      _ => tr('GitHub could not be reached. Try again when you are online.'),
                    });
                  },
          ),
        ]),
        Head(tr('What is new')),
        FutureBuilder(
          future: _changes,
          builder: (context, s) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final c in (s.data ?? const []).cast<Map<String, Object?>>()) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 4, 4, 6),
                  child: Text(tr('Version {0}', [c['version']]), style: context.text.titleSmall),
                ),
                for (final x in (c['changes'] as List).cast<String>())
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 3, 4, 3),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 8, right: 10),
                          child: Container(
                            width: 5,
                            height: 5,
                            decoration: BoxDecoration(color: h.accent, shape: BoxShape.circle),
                          ),
                        ),
                        Expanded(child: Text(x, style: context.text.bodyMedium)),
                      ],
                    ),
                  ),
                const SizedBox(height: 12),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});
  @override
  Widget build(BuildContext context) => Page2(
    title: tr('About'),
    children: [
      const SizedBox(height: 10),
      const Center(child: LemadMark(size: 84)),
      const SizedBox(height: 14),
      Center(child: Text('Lemad', style: context.text.headlineMedium)),
      Center(child: Text(tr('Version {0}', [version]), style: context.text.bodySmall)),
      Head(tr('Your privacy')),
      Text(
        tr(
          'Lemad reads the messages of banks and wallets on this device and keeps what it finds here. Messages from people are passed over. There is no account, no server and no tracking.\n\n{0}',
          [
            play || kIsWeb
                ? tr(
                    'It goes online by itself for one thing: to ask GitHub for new extractors. That tells nothing about you, and can be turned off under Updates.',
                  )
                : tr(
                    'It goes online by itself for two things: to ask GitHub for a new version, and for new extractors. Neither tells anything about you, and both can be turned off under Updates.',
                  ),
          ],
        ),
        style: context.text.bodyMedium,
      ),
      const SizedBox(height: 18),
      Lines([
        Line(
          icon: Icons.privacy_tip_rounded,
          title: tr('Privacy policy'),
          onTap: () => Native.instance.open(privacyPage),
        ),
        if (!kIsWeb)
          Line(
            icon: Icons.code_rounded,
            title: tr('Source on GitHub'),
            onTap: () => Native.instance.open('https://github.com/$repo'),
          ),
        Line(
          icon: Icons.article_rounded,
          title: tr('Licences'),
          last: true,
          onTap: () => showLicensePage(context: context, applicationName: 'Lemad', applicationVersion: version),
        ),
      ]),
    ],
  );
}
