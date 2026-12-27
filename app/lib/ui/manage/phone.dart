import 'package:lemad_engine/lemad_engine.dart' show tr;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../platform/native.dart';
import '../parts.dart';
import 'data.dart';

class Steps extends StatelessWidget {
  const Steps(this.steps, {super.key});
  final List<String> steps;
  @override
  Widget build(BuildContext context) => Panel(
    child: Column(
      children: [
        for (final (i, s) in steps.indexed)
          Padding(
            padding: EdgeInsets.only(bottom: i == steps.length - 1 ? 0 : 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 28,
                  child: Text('${i + 1}', style: context.text.titleMedium!.copyWith(color: context.hues.accent)),
                ),
                Expanded(child: Text(s, style: context.text.bodyMedium)),
              ],
            ),
          ),
      ],
    ),
  );
}

/// iOS lets no app read messages. A shortcut of the user may, and hands them over.
class PhonePage extends StatelessWidget {
  const PhonePage({super.key});

  @override
  Widget build(BuildContext context) {
    const link = 'lemad://add?text=', block = 'From: [Sender]\nDate: [Current Date]\n[Content]\n---';
    void copy(String s) {
      Clipboard.setData(ClipboardData(text: s));
      context.say(tr('Copied.'));
    }

    return Page2(
      title: tr('From an iPhone'),
      lead: tr(
        'An iPhone lets no app read your messages. The Shortcuts app that comes with it can pass on the ones about money. You set it up once.',
      ),
      children: [
        if (Native.ios) ...[
          Head(tr('Each message at once'), padding: EdgeInsets.fromLTRB(4, 0, 4, 10)),
          Steps([
            tr('Open Shortcuts, go to Automation and tap +.'),
            tr('Choose Message. For Message Contains, enter ETB. Choose Run Immediately and tap Next.'),
            tr(
              'Tap New Blank Automation. Add the action URL Encode, and choose Shortcut Input, then Content, as its text.',
            ),
            tr(
              'Add the action Open URLs. Paste the address below, and put the variable URL Encoded Text right behind it.',
            ),
          ]),
          const SizedBox(height: 10),
          Lines([
            Line(
              icon: Icons.link_rounded,
              title: link,
              last: true,
              trailing: const Icon(Icons.copy_rounded, size: 18),
              onTap: () => copy(link),
            ),
          ]),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(tr('Lemad opens for a moment whenever such a message comes.'), style: context.text.bodySmall),
          ),
        ],
        Head(Native.ios ? tr('Or collect them in a file') : tr('Collect them in a file')),
        Steps([
          tr('Open Shortcuts, go to Automation and tap +.'),
          tr('Choose Message. For Message Contains, enter ETB. Choose Run Immediately and tap Next.'),
          tr(
            'Tap New Blank Automation. Add the action Append to Text File, with the text below. Put the variables of the message where the brackets are, and set the format of the date to ISO 8601. Name the file lemad.txt.',
          ),
          tr(
            'Now and then, open that file here. Messages that you already have are skipped, so the file can keep growing.',
          ),
        ]),
        const SizedBox(height: 10),
        Panel(
          onTap: () => copy(block),
          child: Row(
            children: [
              Expanded(child: Text(block, style: context.text.bodyMedium)),
              const Icon(Icons.copy_rounded, size: 18),
            ],
          ),
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: () => importFile(context),
          icon: const Icon(Icons.upload_file_rounded),
          label: Text(tr('Open the file')),
        ),
        Head(tr('Older messages')),
        Text(
          tr(
            'Shortcuts only sees new ones. Copy the older ones in Messages and paste them here, several at a time if you like.',
          ),
          style: context.text.bodyMedium,
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => pasteMessages(context),
          icon: const Icon(Icons.content_paste_rounded, size: 18),
          label: Text(tr('Paste messages')),
        ),
      ],
    );
  }
}
