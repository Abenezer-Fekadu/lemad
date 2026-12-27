import 'package:lemad_engine/lemad_engine.dart' show tr;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../platform/native.dart';
import '../../platform/updates.dart';
import '../parts.dart';
import '../txns.dart';
import 'extractors.dart';
import 'phone.dart';

/// Brings the extractors of this phone to GitHub, from where every phone takes them. No new version of the app is needed.
class PublishPage extends StatefulWidget {
  const PublishPage({super.key});
  @override
  State<PublishPage> createState() => _PublishPageState();
}

class _PublishPageState extends State<PublishPage> {
  late final _on = {for (final e in context.still.own) e.key};
  bool _copied = false;

  @override
  Widget build(BuildContext context) {
    final m = context.model, own = m.own;
    const page = 'https://github.com/$repo/edit/main/app/assets/pack.json';
    return Page2(
      title: tr('Give formats to everyone'),
      lead: tr(
        'All extractors are one text file on GitHub. Each phone takes it when it changes, so a new format needs no new version of Lemad.',
      ),
      children: [
        if (own.isEmpty)
          Empty(
            Icons.cloud_done_rounded,
            tr('Nothing new here'),
            tr('Formats that this phone learned, or that you taught it, appear here.'),
          )
        else ...[
          Head(tr('New on this phone'), padding: EdgeInsets.fromLTRB(4, 4, 4, 10)),
          Lines([
            for (final e in own)
              InkWell(
                onTap: () => setState(() {
                  _copied = false;
                  _on.contains(e.key) ? _on.remove(e.key) : _on.add(e.key);
                }),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${m.engine.bank(e.bank)?.label ?? e.bank}: ${extractorName(e)}',
                              style: context.text.titleSmall,
                            ),
                            const SizedBox(height: 6),
                            FormatView(e.format),
                          ],
                        ),
                      ),
                      Checkbox(
                        value: _on.contains(e.key),
                        onChanged: (v) => setState(() {
                          _copied = false;
                          v! ? _on.add(e.key) : _on.remove(e.key);
                        }),
                      ),
                    ],
                  ),
                ),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
            child: Text(
              tr(
                'Read them through first: everyone can see this file. Your name or number should not be in a format. If it is, open the extractor and put {*} in its place.',
              ),
              style: context.text.bodySmall,
            ),
          ),
          Head(tr('How')),
          Panel(
            child: Steps([
              tr('Tap Copy. The whole file is copied, with these formats in it.'),
              tr('Open the file on GitHub and sign in there.'),
              tr('Select all of it, paste, and tap Commit changes.'),
            ]),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _on.isEmpty
                ? null
                : () async {
                    await Clipboard.setData(ClipboardData(text: m.packWith(_on)));
                    if (!context.mounted) return;
                    setState(() => _copied = true);
                    context.say(tr('Copied. Now paste it on GitHub.'));
                  },
            icon: Icon(_copied ? Icons.check_rounded : Icons.copy_rounded, size: 19),
            label: Text(_copied ? tr('Copied') : tr('Copy')),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => Native.instance.open(page),
            icon: const Icon(Icons.open_in_new_rounded, size: 19),
            label: Text(tr('Open the file on GitHub')),
          ),
        ],
        Head(tr('Get the newest')),
        Lines([
          Line(
            icon: Icons.cloud_download_rounded,
            title: tr('Look on GitHub now'),
            text: kIsWeb || m.settings.autoExtractors
                ? tr('Happens by itself each hour while you use Lemad, and once a day')
                : tr('It does not happen by itself: that is turned off under Updates'),
            last: true,
            go: false,
            onTap: () async {
              final r = await context.updates.updatePack(m);
              if (context.mounted) {
                context.say(switch (r) {
                  true => tr('New formats are here, and your messages were read again.'),
                  false => tr('You have the newest ones.'),
                  _ => tr('GitHub could not be reached. Try again when you are online.'),
                });
              }
            },
          ),
        ]),
      ],
    );
  }
}
