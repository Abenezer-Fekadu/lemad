import 'package:lemad_engine/lemad_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../data/report.dart';
import '../platform/native.dart';
import 'manage/vault.dart' show saveFile;
import 'parts.dart';
import 'theme.dart';

/// A month as a PDF, to keep or to hand on.
Future<void> openReport(BuildContext context, Month month) => context.sheet<void>(_Report(month));

class _Report extends StatefulWidget {
  const _Report(this.month);
  final Month month;
  @override
  State<_Report> createState() => _ReportState();
}

class _ReportState extends State<_Report> {
  late Month _month = widget.month;
  bool _every = false, _busy = false;

  Future<void> _make({required bool share}) async {
    final m = context.still, h = themeOf(m.settings, dark: false).extension<Hues>()!;
    setState(() => _busy = true);
    try {
      final name = 'lemad-${_month.year}-${'${_month.month}'.padLeft(2, '0')}.pdf';
      // Lets the button show that something is going on.
      await Future<void>.delayed(const Duration(milliseconds: 60));
      final bytes = await monthReport(
        m,
        _month,
        Inks(
          accent: h.accent.toARGB32(),
          spent: h.outflow.toARGB32(),
          palette: [for (final c in h.palette) c.toARGB32()],
        ),
        every: _every,
      );
      if (!mounted) return;
      if (!share || !await Native.instance.shareFile(name, 'application/pdf', bytes)) {
        if (mounted) await saveFile(context, name, bytes, 'application/pdf');
      }
    } on Object {
      if (mounted) context.say(tr('The report could not be made.'));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final m = context.model, n = m.report(_month).txns.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(tr('Report of a month'), style: context.text.headlineSmall),
        const SizedBox(height: 4),
        Text(
          tr('A PDF with what came and went, where it went, the largest payments and your accounts.'),
          style: context.text.bodyMedium!.copyWith(color: context.hues.soft),
        ),
        const SizedBox(height: 10),
        MonthBar(month: _month, onMonth: (x) => setState(() => _month = x)),
        Toggle(
          title: tr('With every transaction'),
          text: tr('{0} in {1}', [n, _month.name]),
          on: _every,
          last: true,
          onChange: (v) => setState(() => _every = v),
        ),
        const SizedBox(height: 14),
        Row(
          spacing: 10,
          children: [
            Expanded(
              child: (Native.android ? OutlinedButton.new : FilledButton.new)(
                onPressed: _busy || n == 0 ? null : () => _make(share: false),
                child: Text(tr('Save')),
              ),
            ),
            if (Native.android)
              Expanded(
                child: FilledButton(
                  onPressed: _busy || n == 0 ? null : () => _make(share: true),
                  child: Text(_busy ? tr('One moment') : tr('Share')),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
