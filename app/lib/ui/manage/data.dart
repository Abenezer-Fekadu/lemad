import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lemad_engine/lemad_engine.dart';

import '../../data/model.dart';
import '../../platform/native.dart';
import '../parts.dart';
import 'phone.dart';

String _found(List<Msg> l) {
  final n = l.where((x) => x.status == Status.transaction).length;
  if (l.isEmpty) return 'Nothing new in it.';
  return '${l.length} new message${l.length == 1 ? '' : 's'}, $n transaction${n == 1 ? '' : 's'}.';
}

Future<void> importFile(BuildContext context) async {
  final m = context.still;
  try {
    final f = await FilePicker.pickFile();
    if (f == null) return;
    final text = utf8.decode(await f.readAsBytes(), allowMalformed: true);
    if (text.trimLeft().startsWith('{"lemad"')) {
      if (!context.mounted || !await context.sure('Restore this backup?', 'It takes the place of everything that is in Lemad now.', 'Restore')) return;
      await m.restore(text);
      if (context.mounted) context.say('The backup is restored.');
      return;
    }
    final l = await m.importText(text);
    if (context.mounted) context.say(_found(l));
  } on FormatException catch (e) {
    if (context.mounted) context.say(e.message);
  } on PlatformException catch (e) {
    if (context.mounted) context.say('The file could not be opened. ${e.message ?? ''}');
  }
}

Future<void> pasteMessages(BuildContext context) => context.sheet<void>(const _Paste());

class _Paste extends StatefulWidget {
  const _Paste();
  @override
  State<_Paste> createState() => _PasteState();
}

class _PasteState extends State<_Paste> {
  final _text = TextEditingController();
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Paste messages', style: context.text.headlineSmall),
        const SizedBox(height: 4),
        Text('Copy a message from your bank, or several with an empty line between them.', style: context.text.bodySmall),
        const SizedBox(height: 14),
        TextField(controller: _text, minLines: 5, maxLines: 10, decoration: const InputDecoration(hintText: 'Dear customer, your account…'), onChanged: (_) => setState(() {})),
        const SizedBox(height: 10),
        Row(spacing: 10, children: [
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.content_paste_rounded, size: 18),
              label: const Text('Paste'),
              onPressed: () async {
                final d = await Clipboard.getData(Clipboard.kTextPlain);
                if (d?.text != null && mounted) setState(() => _text.text = _text.text.isEmpty ? d!.text! : '${_text.text}\n\n${d!.text!}');
              },
            ),
          ),
          Expanded(
            child: FilledButton(
              onPressed: _text.text.trim().isEmpty
                  ? null
                  : () async {
                      final nav = Navigator.of(context), m = context.still;
                      final l = await m.importText(_text.text);
                      if (!context.mounted) return;
                      nav.pop();
                      context.say(_found(l));
                    },
              child: const Text('Read them'),
            ),
          ),
        ]),
      ]);
}

Future<void> _save(BuildContext context, String name, String text, String mime) async {
  try {
    final to = await FilePicker.saveFile(fileName: name, bytes: Uint8List.fromList(utf8.encode(text)), mimeType: mime);
    if (to != null && context.mounted) context.say('Saved as $name.');
  } on Object {
    if (context.mounted) context.say('The file could not be saved.');
  }
}

class DataPage extends StatelessWidget {
  const DataPage({super.key});
  @override
  Widget build(BuildContext context) {
    final m = context.model;
    String day() => m.now.toIso8601String().substring(0, 10);
    return Page2(title: 'Your data', lead: Native.hasInbox ? 'Everything stays on this phone. Nothing you see here is ever sent anywhere.' : 'Everything stays on this device. Nothing you see here is ever sent anywhere.', children: [
      const Head('Bring in', padding: EdgeInsets.fromLTRB(4, 0, 4, 10)),
      Lines([
        if (Native.hasInbox)
          Line(
            icon: Icons.sms_rounded,
            title: 'Look through all messages again',
            text: 'Finds what was missed',
            go: false,
            onTap: () async {
              if (!m.inboxAllowed && !await Native.instance.askSms()) {
                if (context.mounted) context.say('Lemad may not read messages yet.', action: 'Settings', onAction: Native.instance.appSettings);
                return;
              }
              final n = m.messages.length;
              await m.catchUp(everything: true);
              if (context.mounted) context.say(m.messages.length == n ? 'Nothing was missed.' : '${m.messages.length - n} new messages.');
            },
          ),
        Line(icon: Icons.content_paste_rounded, title: 'Paste messages', go: false, onTap: () => pasteMessages(context)),
        Line(icon: Icons.upload_file_rounded, title: 'Open a file', text: 'Text, a backup of Lemad, or one from SMS Backup & Restore', go: false, onTap: () => importFile(context), last: Native.android),
        if (!Native.android) Line(icon: Icons.phone_iphone_rounded, title: 'From an iPhone', text: 'With a shortcut that collects messages', last: true, onTap: () => context.go(const PhonePage())),
      ]),
      const Head('Take out'),
      Lines([
        Line(icon: Icons.save_rounded, title: 'Back up', text: 'All of it in one file. It is not encrypted, so keep it somewhere safe.', go: false, onTap: () async {
          final s = await m.backup();
          if (context.mounted) await _save(context, 'lemad-${day()}.json', s, 'application/json');
        }),
        Line(icon: Icons.table_chart_rounded, title: 'Export as a table', text: 'CSV, for Excel or Sheets', last: true, go: false, onTap: () => _save(context, 'lemad-${day()}.csv', '\ufeff${m.csv()}', 'text/csv')),
      ]),
      const Head('Start over'),
      Lines([
        if (!m.settings.demo) Line(icon: Icons.science_rounded, title: 'Look around with made-up messages', text: 'Yours are kept and come back after', go: false, onTap: () => m.startDemo()),
        Line(
          icon: Icons.delete_forever_rounded,
          title: 'Erase everything',
          danger: true,
          last: true,
          go: false,
          onTap: () async {
            if (!await context.sure('Erase everything?', 'Transactions, categories, notes and settings are gone for good, unless you have a backup. The messages on your phone stay.', 'Erase')) return;
            if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
            m.settings.demo ? await m.leaveDemo() : await m.eraseAll();
          },
        ),
      ]),
    ]);
  }
}
