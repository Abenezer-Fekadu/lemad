import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:lemad_engine/lemad_engine.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'model.dart';

/// The colours of a report, as they are on a light page.
class Inks {
  const Inks({required this.accent, required this.spent, required this.palette});
  final int accent, spent;
  final List<int> palette;
}

const _ink = PdfColor.fromInt(0xff13201b), _soft = PdfColor.fromInt(0xff586660), _line = PdfColor.fromInt(0xffdfe5df);

/// A month on paper: what came and went, where it went, and with [every] each payment of it.
Future<Uint8List> monthReport(AppModel m, Month month, Inks inks, {bool every = false}) async {
  final font = pw.Font.ttf(await rootBundle.load('assets/fonts/HankenGrotesk.ttf'));
  final ethiopic = pw.Font.ttf(await rootBundle.load('assets/fonts/NotoSansEthiopic.ttf'));
  final r = m.report(month), before = m.report(month.plus(-1)), t = r.totals;
  final kind = m.settings.calendar, unit = m.settings.currency;
  // On paper there is nothing to hide: whoever makes a report wants the amounts.
  String sum(int n, {bool cents = false}) => '${n < 0 ? '−' : ''}${AppModel.digits(n, cents: cents)}';
  final accent = PdfColor.fromInt(inks.accent), spent = PdfColor.fromInt(inks.spent);

  pw.TextStyle style(double size, [PdfColor color = _ink]) =>
      pw.TextStyle(font: font, fontFallback: [ethiopic], fontSize: size, color: color);
  pw.Widget text(String s, {double size = 9.5, PdfColor color = _ink, pw.TextAlign? align, int lines = 1}) =>
      pw.Text(s, style: style(size, color), textAlign: align, maxLines: lines, overflow: pw.TextOverflow.clip);
  // The typeface has one weight here, so headings are told by their size and colour.
  pw.Widget head(String s) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 20, bottom: 7),
    child: text(s, size: 13, color: accent),
  );
  pw.Widget row(List<pw.Widget> cells, {bool last = false}) => pw.Container(
    padding: const pw.EdgeInsets.symmetric(vertical: 4.5),
    decoration: last
        ? null
        : const pw.BoxDecoration(
            border: pw.Border(bottom: pw.BorderSide(color: _line, width: .5)),
          ),
    child: pw.Row(children: cells),
  );
  pw.Widget wide(String s, [int flex = 1, PdfColor color = _ink]) => pw.Expanded(
    flex: flex,
    child: pw.Padding(
      padding: const pw.EdgeInsets.only(right: 8),
      child: text(s, color: color),
    ),
  );
  pw.Widget number(String s, double width, [PdfColor color = _ink]) => pw.SizedBox(
    width: width,
    child: text(s, color: color, align: pw.TextAlign.right),
  );

  pw.Widget figure(String name, int n, String note, {bool last = false}) => pw.Expanded(
    child: pw.Container(
      height: 62,
      margin: pw.EdgeInsets.only(right: last ? 0 : 8),
      padding: const pw.EdgeInsets.all(11),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: _line),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          text(name, color: _soft),
          pw.SizedBox(height: 3),
          text('$unit ${sum(n)}', size: 17),
          pw.SizedBox(height: 2),
          text(note, size: 8, color: _soft),
        ],
      ),
    ),
  );
  String change(int now, int was) {
    if (was == 0) return ' ';
    final p = ((now - was) / was * 100).round();
    return p == 0
        ? tr('as in {0}', [before.month.name])
        : tr('{0}{1}% on {2}', [p > 0 ? '+' : '−', p.abs(), before.month.name]);
  }

  // While a month still runs, it is not held against a whole one.
  final whole = !month.has(m.now);
  final days = [for (final d in r.byDay) d.spent], most = days.fold(1, math.max);
  final chart = pw.SizedBox(
    height: 92,
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.end,
      children: [
        for (final (i, v) in days.indexed)
          pw.Expanded(
            child: pw.Column(
              mainAxisAlignment: pw.MainAxisAlignment.end,
              children: [
                if (v == most)
                  pw.SizedBox(
                    height: 11,
                    child: pw.OverflowBox(maxWidth: 80, child: text(sum(v), size: 7.5, color: _soft)),
                  ),
                pw.Container(
                  height: v == 0 ? .5 : math.max(1.5, 64 * v / most),
                  margin: const pw.EdgeInsets.symmetric(horizontal: 1.5),
                  decoration: pw.BoxDecoration(
                    color: v == 0 ? _line : spent,
                    borderRadius: v == 0 ? null : const pw.BorderRadius.vertical(top: pw.Radius.circular(2)),
                  ),
                ),
                pw.SizedBox(
                  height: 12,
                  child: pw.Center(child: i == 0 || (i + 1) % 5 == 0 ? text('${i + 1}', size: 7, color: _soft) : null),
                ),
              ],
            ),
          ),
      ],
    ),
  );

  final slices = r.categories(Side.expense);
  final old = {for (final s in before.categories(Side.expense)) s.of.id: s.amount};
  final top = [...r.txns.where((x) => x.counts && x.spent > 0)]..sort((a, b) => b.spent.compareTo(a.spent));
  String where(Txn x) => x.own
      ? tr('Between your accounts')
      : x.places.length > 1
      ? x.places.map((p) => p.$1.label).join(', ')
      : x.category.label;
  final accounts = [
    for (final a in m.ledger.accounts)
      if (r.txns.where((x) => x.account.id == a.id).toList() case final l when l.isNotEmpty)
        (
          m.nameOf(a),
          l.fold(0, (s, x) => s + (x.incoming ? x.p.amount : 0)),
          l.fold(0, (s, x) => s + (x.incoming ? 0 : x.p.total)),
          a.history.where((h) => h.$1.isBefore(month.end)).lastOrNull?.$2,
        ),
  ];
  pw.Widget dot(int color) => pw.Container(
    width: 7,
    height: 7,
    margin: const pw.EdgeInsets.only(right: 7),
    decoration: pw.BoxDecoration(
      color: PdfColor.fromInt(inks.palette[color % inks.palette.length]),
      borderRadius: const pw.BorderRadius.all(pw.Radius.circular(2)),
    ),
  );

  final doc = pw.Document(title: 'Lemad, ${month.label}', creator: 'Lemad');
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(42, 40, 42, 34),
      maxPages: 200,
      footer: (c) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 10),
        child: pw.Row(
          children: [
            pw.Expanded(child: text('Lemad · ${month.label}', size: 8, color: _soft)),
            text('${c.pageNumber} / ${c.pagesCount}', size: 8, color: _soft),
          ],
        ),
      ),
      build: (_) => [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  text(tr('Your month in money'), color: _soft, size: 10),
                  text(month.label, size: 27, color: accent),
                ],
              ),
            ),
            text(tr('Made on {0}', [dayLabel(m.now, kind, year: true)]), size: 8.5, color: _soft),
          ],
        ),
        pw.SizedBox(height: 14),
        pw.Row(
          children: [
            figure(tr('In'), t.earned, whole ? change(t.earned, before.totals.earned) : ' '),
            figure(tr('Out'), t.spent, whole ? change(t.spent, before.totals.spent) : ' '),
            figure(
              tr('Kept'),
              t.net,
              t.earned > 0 && t.net > 0 ? tr('{0}% of what came in', [(t.net / t.earned * 100).round()]) : ' ',
            ),
            figure(
              tr('Fees'),
              t.fees,
              t.spent > 0 ? tr('{0}% of what went out', [(t.fees / t.spent * 100).toStringAsFixed(1)]) : ' ',
              last: true,
            ),
          ],
        ),
        if (m.settings.budget case final b?)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 8),
            child: text(
              t.spent > b
                  ? tr('That is {0} more than the budget of {1}.', ['$unit ${sum(t.spent - b)}', '$unit ${sum(b)}'])
                  : tr('That is {0} less than the budget of {1}.', ['$unit ${sum(b - t.spent)}', '$unit ${sum(b)}']),
              color: _soft,
              lines: 2,
            ),
          ),
        if (t.spent > 0) ...[head(tr('Spent each day')), chart],
        if (slices.isNotEmpty) ...[
          head(tr('Where it went')),
          row([
            wide(''),
            number(month.name, 70, _soft),
            number('', 34),
            if (before.totals.spent > 0) number(before.month.name, 70, _soft),
          ]),
          for (final s in slices)
            row([
              dot(s.of.color),
              wide(s.of.label, 5),
              pw.Expanded(
                flex: 5,
                child: pw.LayoutBuilder(
                  builder: (_, box) => pw.Align(
                    alignment: pw.Alignment.centerLeft,
                    child: pw.Container(
                      height: 5,
                      width: math.max(4, box!.maxWidth * s.amount / slices.first.amount),
                      decoration: pw.BoxDecoration(
                        color: PdfColor.fromInt(inks.palette[s.of.color % inks.palette.length]),
                        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(2)),
                      ),
                    ),
                  ),
                ),
              ),
              number(sum(s.amount), 70),
              number('${(s.amount / t.spent * 100).round()}%', 34, _soft),
              if (before.totals.spent > 0) number(sum(old[s.of.id] ?? 0), 70, _soft),
            ], last: s == slices.last),
        ],
        if (!every && top.isNotEmpty) ...[
          head(tr('Largest payments')),
          for (final x in top.take(8))
            row([
              pw.SizedBox(width: 62, child: text(dayLabel(x.date, kind), color: _soft)),
              wide(x.title, 5),
              wide(where(x), 4, _soft),
              number(sum(x.spent, cents: true), 76),
            ], last: x == top.take(8).last),
        ],
        if (accounts.isNotEmpty) ...[
          head(tr('Accounts')),
          row([
            wide(''),
            number(tr('In'), 80, _soft),
            number(tr('Out'), 80, _soft),
            number(tr('Balance after'), 90, _soft),
          ]),
          for (final a in accounts)
            row([
              wide(a.$1),
              number(sum(a.$2), 80),
              number(sum(a.$3), 80),
              number(a.$4 == null ? '–' : sum(a.$4!), 90),
            ], last: a == accounts.last),
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 4),
            child: text(
              tr('Transfers between your own accounts are in here, and not in the sums above.'),
              size: 8,
              color: _soft,
            ),
          ),
        ],
        if (every && r.txns.isNotEmpty) ...[
          head(tr('Every transaction')),
          for (final x in r.txns.reversed)
            row([
              pw.SizedBox(width: 62, child: text(dayLabel(x.date, kind), color: _soft)),
              wide(x.title, 5),
              wide(where(x), 4, _soft),
              number('${x.incoming ? '+' : '−'}${sum(x.incoming ? x.p.amount : x.p.total, cents: true)}', 80),
            ], last: x == r.txns.first),
        ],
      ],
    ),
  );
  return doc.save();
}
