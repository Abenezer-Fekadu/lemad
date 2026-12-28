import 'dart:async';
import 'dart:convert';

import 'package:lemad_engine/lemad_engine.dart' show dayLabel, tr;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../platform/native.dart';
import '../../platform/updates.dart';
import '../charts.dart';
import '../glyphs.dart';
import '../parts.dart';
import '../theme.dart';

/// One thing that is new.
class Change {
  const Change(this.title, this.text, [this.icon]);
  final String title;
  final String? text;
  final IconData? icon;

  factory Change.fromJson(Map<String, Object?> j) =>
      Change(j['title'] as String, j['text'] as String?, _icons[j['icon']]);

  /// The notes of a release are lines like "- Title: what it does", written by tool/notes.py.
  static List<Change> read(String notes) {
    final out = <Change>[];
    for (var l in notes.split('\n')) {
      l = l.trim().replaceFirst(RegExp(r'^(?:[-*•]|#+)\s+'), '').replaceAll('**', '').trim();
      if (l.isEmpty) continue;
      final at = l.indexOf(': ');
      out.add(at > 0 && at < 50 ? Change(l.substring(0, at), l.substring(at + 2)) : Change(l, null));
    }
    return out;
  }
}

const _icons = {
  'account': Icons.account_balance_wallet_rounded,
  'bank': Icons.account_balance_rounded,
  'bell': Icons.notifications_rounded,
  'budget': Icons.track_changes_rounded,
  'calendar': Icons.calendar_month_rounded,
  'chart': Icons.insights_rounded,
  'check': Icons.verified_rounded,
  'fees': Icons.percent_rounded,
  'group': Icons.group_rounded,
  'language': Icons.translate_rounded,
  'link': Icons.link_rounded,
  'lock': Icons.lock_rounded,
  'message': Icons.sms_rounded,
  'name': Icons.sell_rounded,
  'paint': Icons.palette_rounded,
  'phone': Icons.phone_android_rounded,
  'read': Icons.data_object_rounded,
  'spark': Icons.auto_awesome_rounded,
  'update': Icons.system_update_rounded,
};

class ChangeList extends StatelessWidget {
  const ChangeList(this.all, {super.key});
  final List<Change> all;
  @override
  Widget build(BuildContext context) {
    final h = context.hues;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, c) in all.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: h.tint(h.accent, .13), borderRadius: BorderRadius.circular(11)),
                  child: Glyph(c.icon ?? Icons.auto_awesome_rounded, size: 19, color: h.accent),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(top: c.text == null ? 6 : 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(c.title, style: context.text.titleSmall),
                        if (c.text != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(c.text!, style: context.text.bodyMedium!.copyWith(color: h.soft)),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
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
  String? _open;
  List<Map<String, Object?>> _versions = const [];

  @override
  void initState() {
    super.initState();
    unawaited(
      rootBundle.loadString('assets/changes.json').then((s) {
        if (mounted) setState(() => _versions = (jsonDecode(s) as List).cast());
      }),
    );
    // How far it went in the meantime.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(context.updates.look());
    });
  }

  @override
  Widget build(BuildContext context) {
    final m = context.model, u = context.updates;
    return Page2(
      title: tr('Updates'),
      children: [
        ListenableBuilder(listenable: u, builder: (context, _) => _Now(u)),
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
        for (final (i, v) in _versions.indexed)
          _Version(
            v,
            open: (_open ?? _versions.first['version']) == v['version'],
            first: i == 0,
            last: i == _versions.length - 1,
            onTap: () => setState(
              () => _open = (_open ?? _versions.first['version']) == v['version'] ? '' : v['version'] as String,
            ),
          ),
      ],
    );
  }
}

/// A version on the line of all that there were. The one that is open says what it brought.
class _Version extends StatelessWidget {
  const _Version(this.v, {required this.open, required this.first, required this.last, required this.onTap});
  final Map<String, Object?> v;
  final bool open, first, last;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues;
    final number = v['version'] as String, mine = number == version;
    final all = [for (final c in (v['changes'] as List)) Change.fromJson((c as Map).cast())];
    return Stack(
      children: [
        // The line goes from the first dot to the last.
        Positioned(
          left: 10.25,
          top: first ? 28 : 0,
          bottom: last ? null : 0,
          height: last ? 28 : null,
          child: Container(width: 1.5, color: h.line),
        ),
        Positioned(
          left: 4,
          top: 21,
          child: AnimatedContainer(
            duration: context.ms(260),
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              color: open ? h.accent : h.ground,
              shape: BoxShape.circle,
              border: Border.all(color: open ? h.accent : h.soft.withValues(alpha: .5), width: 2),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 32, bottom: 10),
          child: Panel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                Semantics(
                  button: true,
                  expanded: open,
                  child: InkWell(
                    onTap: onTap,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 13, 10, 13),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(number, style: context.text.titleMedium!.tabular),
                                    if (mine)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: h.tint(h.accent, .15),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          tr('Yours'),
                                          style: context.text.labelSmall!.copyWith(color: h.accent),
                                        ),
                                      ),
                                  ],
                                ),
                                Text(
                                  '${v['title']}  ·  ${dayLabel(DateTime.parse(v['date'] as String), m.settings.calendar)}',
                                  style: context.text.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          AnimatedRotation(
                            turns: open ? .5 : 0,
                            duration: context.ms(260),
                            child: Icon(Icons.expand_more_rounded, color: h.soft),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Grow(
                  child: open
                      ? Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 18), child: ChangeList(all))
                      : const SizedBox(width: double.infinity),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The version that is installed, and how it goes with the next one.
class _Now extends StatelessWidget {
  const _Now(this.u);
  final Updates u;

  @override
  Widget build(BuildContext context) {
    final h = context.hues, r = u.release;
    final has =
        r != null &&
        const {UpdateState.available, UpdateState.downloading, UpdateState.ready, UpdateState.failed}.contains(u.state);
    String mb(num bytes) => (bytes / 1e6).toStringAsFixed(1);
    final (icon, title, text) = kIsWeb
        ? (
            Icons.cloud_done_rounded,
            tr('Version {0}', [version]),
            tr('On the web, Lemad is always the newest one. Close it and open it again to be sure.'),
          )
        : play
        ? (Icons.shop_rounded, tr('Version {0}', [version]), tr('Google Play brings new versions.'))
        : switch (u.state) {
            UpdateState.none => (Icons.verified_rounded, tr('Version {0}', [version]), tr('This is the newest one.')),
            UpdateState.idle => (
              Icons.verified_rounded,
              tr('Version {0}', [version]),
              tr('Lemad looks for a new one each day.'),
            ),
            UpdateState.checking => (Icons.sync_rounded, tr('Looking…'), tr('Version {0} is installed.', [version])),
            UpdateState.available => (
              Icons.auto_awesome_rounded,
              tr('Version {0} is here', [r!.version]),
              [
                tr('You have {0}', [version]),
                if (r.size > 0) tr('{0} MB', [mb(r.size)]),
              ].join('  ·  '),
            ),
            UpdateState.downloading => (
              Icons.downloading_rounded,
              tr('Getting version {0}', [r!.version]),
              [
                if (u.waiting) tr('Waiting for a connection'),
                r.size == 0
                    ? '${(u.progress * 100).round()}%'
                    : tr('{0} of {1} MB', [mb(r.size * u.progress), mb(r.size)]),
              ].join('  ·  '),
            ),
            UpdateState.ready => (
              Icons.download_done_rounded,
              tr('Version {0} is ready', [r!.version]),
              tr('Android may ask you to allow it.'),
            ),
            UpdateState.failed => (Icons.error_outline_rounded, tr('That did not work'), u.error ?? ''),
          };
    final notes = has ? Change.read(r.notes) : const <Change>[];
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [h.hero.$1, h.hero.$2],
                  ),
                  borderRadius: BorderRadius.circular(17),
                ),
                alignment: Alignment.center,
                child: Swap(icon, child: Icon(icon, color: const Color(0xfff4f8f5), size: 26)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: context.text.titleLarge),
                    Text(text, style: context.text.bodyMedium!.tabular.copyWith(color: h.soft)),
                  ],
                ),
              ),
            ],
          ),
          if (u.state == UpdateState.downloading) ...[
            const SizedBox(height: 16),
            Meter(u.progress, u.waiting ? h.soft : h.accent, height: 10),
            const SizedBox(height: 10),
            Text(
              tr('You can leave Lemad. It goes on, and is still here when you come back.'),
              style: context.text.bodySmall,
            ),
          ],
          if (notes.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Divider(height: 1, color: h.line),
            ),
            ChangeList(notes),
          ],
          if (!kIsWeb && !play) ...[
            const SizedBox(height: 18),
            if (u.state == UpdateState.downloading)
              OutlinedButton(onPressed: u.cancel, child: Text(tr('Stop')))
            else
              FilledButton(
                onPressed: u.state == UpdateState.checking ? null : (has ? u.install : u.check),
                child: Text(
                  !has
                      ? tr('Look for a new version')
                      : !Native.android
                      ? tr('Open the download page')
                      : u.state == UpdateState.failed
                      ? tr('Try again')
                      : u.state == UpdateState.ready
                      ? (u.handing ? tr('Installing…') : tr('Install'))
                      : tr('Get it and install'),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
