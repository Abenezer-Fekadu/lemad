import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:lemad_engine/lemad_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/plan.dart';
import '../../data/sealed.dart';
import '../../platform/native.dart';
import '../parts.dart';
import '../txns.dart';

/// Saves a file where the user wants it.
Future<void> saveFile(BuildContext context, String name, Uint8List bytes, String mime) async {
  try {
    final to = await FilePicker.saveFile(fileName: name, bytes: bytes, mimeType: mime);
    if (to != null && context.mounted) context.say(tr('Saved as {0}.', [name]));
  } on Object {
    if (context.mounted) context.say(tr('The file could not be saved.'));
  }
}

/// Asks for the password of a backup.
Future<String?> askPassword(BuildContext context) {
  final field = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(tr('Password of the backup')),
      content: TextField(
        controller: field,
        autofocus: true,
        obscureText: true,
        enableSuggestions: false,
        autocorrect: false,
        decoration: InputDecoration(hintText: tr('Password')),
        onSubmitted: (v) => Navigator.pop(c, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(c, field.text), child: Text(tr('Open'))),
      ],
    ),
  );
}

/// Does [work] behind a sign that something is going on.
Future<T> _wait<T>(BuildContext context, String what, Future<T> Function() work) async {
  final nav = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const SizedBox.square(dimension: 26, child: CircularProgressIndicator(strokeWidth: 3)),
            const SizedBox(width: 18),
            Expanded(child: Text(what)),
          ],
        ),
      ),
    ),
  );
  try {
    return await work();
  } finally {
    nav.pop();
  }
}

/// Opens a backup that has a password. Null if it was called off.
Future<String?> openSealed(BuildContext context, Uint8List file) async {
  final password = await askPassword(context);
  if (password == null || !context.mounted) return null;
  return _wait(context, tr('Opening the backup'), () => Sealer.open(file, password));
}

/// A backup in one file, now.
Future<void> backUpNow(BuildContext context) => context.sheet<void>(
  _Password(
    title: tr('Back up'),
    text: tr('Everything goes into one file, which you can open in Lemad on any device.'),
    free: true,
    yes: tr('Save the file'),
    onDone: (password) async {
      final m = context.still, day = m.now.toIso8601String().substring(0, 10);
      if (password == null) {
        final text = utf8.encode(await m.backup());
        if (context.mounted) await saveFile(context, 'lemad-$day.json', text, 'application/json');
        return;
      }
      final file = await _wait(
        context,
        tr('Making the backup'),
        () async => (await Sealer.make(password)).seal(await m.backup()),
      );
      if (context.mounted) await saveFile(context, 'lemad-$day.lemad', file, 'application/octet-stream');
    },
  ),
);

class _Password extends StatefulWidget {
  const _Password({
    required this.title,
    required this.text,
    required this.yes,
    required this.onDone,
    this.free = false,
  });
  final String title, text, yes;

  /// It may also go without one.
  final bool free;
  final Future<void> Function(String? password) onDone;
  @override
  State<_Password> createState() => _PasswordState();
}

class _PasswordState extends State<_Password> {
  final _a = TextEditingController(), _b = TextEditingController();
  bool _with = true, _seen = false;
  static const _least = 8;

  @override
  void dispose() {
    _a.dispose();
    _b.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ok = !_with || _a.text.length >= _least && _a.text == _b.text;
    Widget field(TextEditingController c, String hint, String? wrong) => TextField(
      controller: c,
      obscureText: !_seen,
      enableSuggestions: false,
      autocorrect: false,
      keyboardType: TextInputType.visiblePassword,
      decoration: InputDecoration(
        hintText: hint,
        errorText: wrong,
        suffixIcon: c == _a
            ? IconButton(
                tooltip: _seen ? tr('Hide') : tr('Show'),
                icon: Icon(_seen ? Icons.visibility_off_rounded : Icons.visibility_rounded),
                onPressed: () => setState(() => _seen = !_seen),
              )
            : null,
      ),
      onChanged: (_) => setState(() {}),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.title, style: context.text.headlineSmall),
        const SizedBox(height: 4),
        Text(widget.text, style: context.text.bodyMedium!.copyWith(color: context.hues.soft)),
        const SizedBox(height: 14),
        if (widget.free)
          Toggle(
            title: tr('With a password'),
            text: _with ? tr('Nobody can read it without') : tr('Whoever finds the file can read all of it'),
            on: _with,
            last: true,
            onChange: (v) => setState(() => _with = v),
          ),
        Grow(
          child: !_with
              ? const SizedBox(width: double.infinity)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 6),
                    field(
                      _a,
                      tr('Password, at least {0} characters', [_least]),
                      _a.text.isNotEmpty && _a.text.length < _least ? tr('A longer one is safer.') : null,
                    ),
                    const SizedBox(height: 10),
                    field(
                      _b,
                      tr('The same once more'),
                      _b.text.isNotEmpty && !_a.text.startsWith(_b.text) ? tr('They are not the same.') : null,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      tr(
                        'Write it down somewhere safe. Without it nobody can open the backup, and Lemad cannot either.',
                      ),
                      style: context.text.bodySmall,
                    ),
                  ],
                ),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: ok
              ? () {
                  Navigator.pop(context);
                  widget.onDone(_with ? _a.text : null);
                }
              : null,
          child: Text(widget.yes),
        ),
      ],
    );
  }
}

/// Backups that go to a folder by themselves.
class VaultPage extends StatelessWidget {
  const VaultPage({super.key});

  Future<void> _start(BuildContext context) async {
    final m = context.still;
    final ({String folder, String name})? to;
    try {
      to = await Native.instance.pickFolder();
    } on PlatformException {
      if (context.mounted) context.say(tr('This folder cannot be used. Choose another one.'));
      return;
    }
    if (to == null || !context.mounted) return;
    final (:folder, :name) = to;
    await context.sheet<void>(
      _Password(
        title: tr('A password for your backups'),
        text: tr('They go to {0}.', [name]),
        yes: tr('Begin'),
        onDone: (password) async {
          final ok = await _wait(
            context,
            tr('Making the first backup'),
            () async => m.openVault(Vault(folder: folder, name: name), await Sealer.make(password!)),
          );
          if (!context.mounted) return;
          context.say(
            ok
                ? tr('The first backup is in {0}.', [name])
                : tr('Lemad could not write to the folder {0}. Choose another one.', [name]),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = context.model, v = m.vault, h = context.hues;
    return Page2(
      title: tr('Automatic backup'),
      lead: tr(
        'Lemad writes a backup into a folder of yours, locked with a password that only you know. The last seven are kept.',
      ),
      children: [
        if (v == null) ...[
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (icon, text) in [
                  (Icons.folder_rounded, tr('Choose a folder that Lemad may write to. It sees nothing else.')),
                  (Icons.lock_rounded, tr('Choose a password. It is needed to open a backup.')),
                  (
                    Icons.sync_rounded,
                    tr(
                      'A folder on a memory card, or one that another app copies to the cloud, also helps if the phone is lost.',
                    ),
                  ),
                ])
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(icon, size: 21, color: h.accent),
                        const SizedBox(width: 14),
                        Expanded(child: Text(text, style: context.text.bodyMedium)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: m.settings.demo ? null : () => _start(context), child: Text(tr('Choose a folder'))),
          if (m.settings.demo)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(tr('Not while you look at made-up messages.'), style: context.text.bodySmall),
            ),
        ] else ...[
          Lines([
            Line(
              icon: v.problem ? Icons.error_rounded : Icons.check_circle_rounded,
              title: v.problem ? tr('The last backup did not work') : tr('Your data is backed up'),
              text: v.problem
                  ? tr('Lemad could not write to the folder {0}. Choose it again.', [v.name])
                  : v.last == null
                  ? null
                  : tr('Last on {0}, {1}', [dayLabel(v.last!, m.settings.calendar), clockOf(v.last!)]),
              danger: v.problem,
            ),
            Line(icon: Icons.folder_rounded, title: tr('Folder'), value: v.name, onTap: () => _start(context)),
            Line(
              icon: Icons.save_rounded,
              title: tr('Back up now'),
              last: true,
              go: false,
              onTap: () async {
                final ok = await m.backUp(force: true);
                if (context.mounted) context.say(ok ? tr('The backup is made.') : tr('The backup did not work'));
              },
            ),
          ]),
          Head(tr('How often')),
          Pick(
            value: v.days <= 1 ? 1 : 7,
            options: {1: tr('Each day'), 7: tr('Each week')},
            onPick: (n) => m.changeVault(days: n),
          ),
          const SizedBox(height: 18),
          Text(
            tr(
              'To bring one back, open the file under Your data on any device with Lemad. Another folder or password takes effect for new backups only.',
            ),
            style: context.text.bodySmall,
          ),
          const SizedBox(height: 14),
          OutlinedButton(
            onPressed: () async {
              if (!await context.sure(
                tr('Stop the backups?'),
                tr('Those that are in the folder stay there.'),
                tr('Stop'),
              )) {
                return;
              }
              await m.closeVault();
            },
            child: Text(tr('Turn off')),
          ),
        ],
      ],
    );
  }
}
