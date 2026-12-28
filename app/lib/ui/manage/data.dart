import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lemad_engine/lemad_engine.dart';

import '../../data/model.dart';
import '../../data/sealed.dart';
import '../../platform/native.dart';
import '../onboarding.dart';
import '../parts.dart';
import '../report.dart';
import 'phone.dart';
import 'vault.dart';

String _found(List<Msg> l) {
  final n = l.where((x) => x.status == Status.transaction).length;
  if (l.isEmpty) return tr('Nothing new in it.');
  return tr('{0} new message{1}, {2} transaction{3}.', [l.length, l.length == 1 ? '' : 's', n, n == 1 ? '' : 's']);
}

Future<void> importFile(BuildContext context) async {
  final m = context.still;
  try {
    final f = await FilePicker.pickFile();
    if (f == null) return;
    final bytes = await f.readAsBytes();
    var text = '';
    if (Sealer.sealed(bytes)) {
      if (!context.mounted) return;
      final open = await openSealed(context, bytes);
      if (open == null) return;
      text = open;
    } else {
      text = utf8.decode(bytes, allowMalformed: true);
    }
    if (text.trimLeft().startsWith('{"lemad"')) {
      if (!context.mounted ||
          !await context.sure(
            tr('Restore this backup?'),
            tr('It takes the place of everything that is in Lemad now.'),
            tr('Restore'),
          )) {
        return;
      }
      await m.restore(text);
      if (context.mounted) context.say(tr('The backup is restored.'));
      return;
    }
    final l = await m.importText(text);
    if (context.mounted) context.say(_found(l));
  } on FormatException catch (e) {
    if (context.mounted) context.say(e.message);
  } on PlatformException catch (e) {
    if (context.mounted) context.say(tr('The file could not be opened. {0}', [e.message ?? '']));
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
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(tr('Paste messages'), style: context.text.headlineSmall),
      const SizedBox(height: 4),
      Text(
        tr('Copy a message from your bank, or several with an empty line between them.'),
        style: context.text.bodySmall,
      ),
      const SizedBox(height: 14),
      TextField(
        controller: _text,
        minLines: 5,
        maxLines: 10,
        decoration: InputDecoration(hintText: tr('Dear customer, your account…')),
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 10),
      Row(
        spacing: 10,
        children: [
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.content_paste_rounded, size: 18),
              label: Text(tr('Paste')),
              onPressed: () async {
                final d = await Clipboard.getData(Clipboard.kTextPlain);
                if (d?.text != null && mounted) {
                  setState(() => _text.text = _text.text.isEmpty ? d!.text! : '${_text.text}\n\n${d!.text!}');
                }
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
              child: Text(tr('Read them')),
            ),
          ),
        ],
      ),
    ],
  );
}

class DataPage extends StatelessWidget {
  const DataPage({super.key});
  @override
  Widget build(BuildContext context) {
    final m = context.model;
    String day() => m.now.toIso8601String().substring(0, 10);
    return Page2(
      title: tr('Your data'),
      lead: Native.hasInbox
          ? tr('Everything stays on this phone. Nothing you see here is ever sent anywhere.')
          : tr('Everything stays on this device. Nothing you see here is ever sent anywhere.'),
      children: [
        Head(tr('Bring in'), padding: EdgeInsets.fromLTRB(4, 0, 4, 10)),
        Lines([
          if (Native.hasInbox)
            Line(
              icon: Icons.sms_rounded,
              title: tr('Look through all messages again'),
              text: tr('Finds what was missed'),
              go: false,
              onTap: () async {
                if (!m.inboxAllowed && !await askInbox(context)) {
                  if (context.mounted) {
                    context.say(
                      tr('Lemad may not read messages yet.'),
                      action: tr('Settings'),
                      onAction: Native.instance.appSettings,
                    );
                  }
                  return;
                }
                final n = m.messages.length;
                await m.catchUp(everything: true);
                if (context.mounted) {
                  context.say(
                    m.messages.length == n
                        ? tr('Nothing was missed.')
                        : tr('{0} new messages.', [m.messages.length - n]),
                  );
                }
              },
            ),
          Line(
            icon: Icons.content_paste_rounded,
            title: tr('Paste messages'),
            go: false,
            onTap: () => pasteMessages(context),
          ),
          Line(
            icon: Icons.upload_file_rounded,
            title: tr('Open a file'),
            text: tr('Text, a backup of Lemad, or one from SMS Backup & Restore'),
            go: false,
            onTap: () => importFile(context),
            last: Native.android,
          ),
          if (!Native.android)
            Line(
              icon: Icons.phone_iphone_rounded,
              title: tr('From an iPhone'),
              text: tr('With a shortcut that collects messages'),
              last: true,
              onTap: () => context.go(const PhonePage()),
            ),
        ]),
        Head(tr('Take out')),
        Lines([
          Line(
            icon: Icons.save_rounded,
            title: tr('Back up'),
            text: tr('All of it in one file, with a password if you like'),
            go: false,
            onTap: () => backUpNow(context),
          ),
          if (Native.android)
            Line(
              icon: Icons.sync_rounded,
              title: tr('Automatic backup'),
              text: m.vault == null ? tr('To a folder that you choose') : m.vault!.name,
              value: m.vault == null ? tr('Off') : (m.vault!.problem ? tr('Problem') : tr('On')),
              onTap: () => context.go(const VaultPage()),
            ),
          Line(
            icon: Icons.picture_as_pdf_rounded,
            title: tr('Report of a month'),
            text: tr('A PDF to keep or to share'),
            go: false,
            onTap: () => openReport(context, m.thisMonth),
          ),
          Line(
            icon: Icons.table_chart_rounded,
            title: tr('Export as a table'),
            text: tr('CSV, for Excel or Sheets'),
            last: true,
            go: false,
            onTap: () => saveFile(context, 'lemad-${day()}.csv', utf8.encode('\ufeff${m.csv()}'), 'text/csv'),
          ),
        ]),
        Head(tr('Start over')),
        Lines([
          if (!m.settings.demo)
            Line(
              icon: Icons.science_rounded,
              title: tr('Look around with made-up messages'),
              text: tr('Yours are kept and come back after'),
              go: false,
              onTap: () => m.startDemo(),
            ),
          Line(
            icon: Icons.delete_forever_rounded,
            title: tr('Erase everything'),
            danger: true,
            last: true,
            go: false,
            onTap: () async {
              if (!await context.sure(
                tr('Erase everything?'),
                tr(
                  'Transactions, categories, notes and settings are gone for good, unless you have a backup. The messages on your phone stay.',
                ),
                tr('Erase'),
              )) {
                return;
              }
              if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
              m.settings.demo ? await m.leaveDemo() : await m.eraseAll();
            },
          ),
        ]),
      ],
    );
  }
}
