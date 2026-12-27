import 'dart:convert';

import 'banks.dart';
import 'model.dart';

/// Messages from elsewhere than the inbox: pasted, collected by a shortcut on an iPhone, or a file of
/// "SMS Backup & Restore". [bodies] without a sender are told apart by [guess].
List<RawMessage> readMessages(String text, {required Iterable<Bank> banks, required DateTime now}) {
  final t = text.trim();
  if (t.startsWith('<')) return _xml(t);
  if (t.startsWith('[') || t.startsWith('{')) {
    try {
      final j = jsonDecode(t);
      if (j is List) {
        return [
          for (final m in j.whereType<Map<String, Object?>>())
            if ((m['body'] ?? m['text']) case final String body)
              RawMessage(
                sender: '${m['sender'] ?? m['address'] ?? bankOfBody(body, banks)?.senders.first ?? ''}',
                body: body,
                date: _when(m['date'], body, now),
              ),
        ];
      }
    } on FormatException {
      // Then it is text that happens to begin with a bracket.
    }
  }
  final out = <RawMessage>[];
  for (final block in t.split(RegExp(r'^\s*-{3,}\s*$', multiLine: true))) {
    String? sender, date;
    final lines = <String>[];
    for (final l in block.split('\n')) {
      final h = lines.isEmpty
          ? RegExp(r'^\s*(from|sender|date)\s*:\s*(.+)$', caseSensitive: false).firstMatch(l)
          : null;
      if (h == null) {
        if (l.trim().isNotEmpty || lines.isNotEmpty) lines.add(l);
      } else if (h[1]!.toLowerCase() == 'date') {
        date = h[2]!.trim();
      } else {
        sender = h[2]!.trim();
      }
    }
    // Messages under each other, with a line between them.
    final parts = lines.join('\n').split(RegExp(r'\n\s*\n'));
    final whole =
        parts
            .where((p) => RegExp(r'\d').hasMatch(p) && RegExp(r'ETB|Birr|\bBr\b', caseSensitive: false).hasMatch(p))
            .length <
        2;
    for (final body in whole ? [parts.join('\n')] : parts) {
      if (body.trim().isEmpty) continue;
      out.add(
        RawMessage(
          sender: sender != null && bankOfSender(sender, banks) != null
              ? sender
              : bankOfBody(body, banks)?.senders.first ?? sender ?? '',
          body: body.trim(),
          date: _when(date, body, now),
        ),
      );
    }
  }
  return out;
}

DateTime _when(Object? date, String body, DateTime now) {
  if (date is num) return DateTime.fromMillisecondsSinceEpoch(date.round());
  if (date is String) {
    final n = int.tryParse(date);
    if (n != null && n > 100000000000) return DateTime.fromMillisecondsSinceEpoch(n);
    final d = DateTime.tryParse(date)?.toLocal() ?? readDate(date);
    if (d != null) return d;
  }
  final d = readDate(body);
  return d == null || d.isAfter(now.add(const Duration(days: 1))) ? now : d;
}

const _months = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];

/// The first date in a text, with the day before the month, as the banks write it.
DateTime? readDate(String text) {
  int? y, m, d;
  var end = 0;
  final iso = RegExp(r'\b(20\d{2})[-/](\d{1,2})[-/](\d{1,2})').firstMatch(text);
  final own = RegExp(r'(?<!\d)(\d{1,2})[-/](\d{1,2})[-/](\d{4}|\d{2})(?!\d{3})').firstMatch(text);
  final named = RegExp(r'\b(\d{1,2})[- ]([A-Za-z]{3})[a-z]*[- ,]+(\d{4}|\d{2})\b').firstMatch(text);
  final american = RegExp(r'\b([A-Za-z]{3})[a-z]* (\d{1,2}), (\d{4})\b').firstMatch(text);
  if (iso != null) {
    (y, m, d, end) = (int.parse(iso[1]!), int.parse(iso[2]!), int.parse(iso[3]!), iso.end);
  } else if (own != null) {
    (y, m, d, end) = (int.parse(own[3]!), int.parse(own[2]!), int.parse(own[1]!), own.end);
  } else if (american != null && _months.contains(american[1]!.toLowerCase())) {
    (y, m, d, end) = (
      int.parse(american[3]!),
      _months.indexOf(american[1]!.toLowerCase()) + 1,
      int.parse(american[2]!),
      american.end,
    );
  } else if (named != null && _months.contains(named[2]!.toLowerCase())) {
    (y, m, d, end) = (
      int.parse(named[3]!),
      _months.indexOf(named[2]!.toLowerCase()) + 1,
      int.parse(named[1]!),
      named.end,
    );
  }
  // The day cannot be the month, so it was written the American way.
  if (m != null && d != null && m > 12 && d <= 12) (m, d) = (d, m);
  if (y == null || m! < 1 || m > 12 || d! < 1 || d > 31) return null;
  if (y < 100) y += 2000;
  final c = RegExp(
    r'^\W{0,3}(?:at\s*)?(\d{1,2}):(\d{2})(?::(\d{2}))?\s*([ap]m)?',
    caseSensitive: false,
  ).firstMatch(text.substring(end));
  var h = int.tryParse(c?[1] ?? '') ?? 12;
  if (c?[4] != null) h = h % 12 + (c![4]!.toLowerCase() == 'pm' ? 12 : 0);
  return DateTime(y, m, d, h, int.tryParse(c?[2] ?? '') ?? 0, int.tryParse(c?[3] ?? '') ?? 0);
}

List<RawMessage> _xml(String t) {
  String? attr(String tag, String name) {
    final v = RegExp('\\s$name=(?:"([^"]*)"|\'([^\']*)\')').firstMatch(tag);
    final s = v?[1] ?? v?[2];
    return s
        ?.replaceAllMapped(RegExp(r'&#(x?)([0-9a-fA-F]+);'), (m) {
          final c = int.tryParse(m[2]!, radix: m[1]!.isEmpty ? 10 : 16);
          return c == null || c > 0x10ffff ? '' : String.fromCharCode(c);
        })
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'")
        .replaceAll('&amp;', '&');
  }

  return [
    for (final m in RegExp(r'''<sms\b(?:"[^"]*"|'[^']*'|[^>"'])*>''').allMatches(t))
      if (attr(m[0]!, 'type') != '2')
        if ((attr(m[0]!, 'address'), attr(m[0]!, 'body'), int.tryParse(attr(m[0]!, 'date') ?? '')) case (
          final a?,
          final b?,
          final d?,
        ))
          RawMessage(sender: a, body: b, date: DateTime.fromMillisecondsSinceEpoch(d)),
  ];
}
