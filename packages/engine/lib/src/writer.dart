import 'extractor.dart';
import 'model.dart';
import 'reader.dart';

/// Writes extractors from messages.

final _greets = RegExp(
  r'^dear\s.{1,70}?(?=\b(?:you|your|a debit|a withdrawal|an atm|etb|birr|account|a/c|interest|telebirr transfer|have|please)\b)',
  caseSensitive: false,
);
final _varies = RegExp(
  r'https?:\S+|\d{1,4}[-/ ](?:\d{1,2}|[A-Za-z]{3,9})[-/, ]+\d{2,4}(?:,?\s*(?:at\s*)?:?\s*\d{1,2}:\d{2}(?::\d{2})?(?:\s*[AP]M\b)?)?'
  r'|\d{1,2}:\d{2}(?::\d{2})?(?:\s*[AP]M\b)?|\d+%|[A-Za-z]*[*xX]{2,}[\d*xX]+|(?:(?!(?:on|at|by|to|is|from|for)\d)[A-Za-z]+)?\d[\w*.,-]*\d[\w*]*|\d+',
  caseSensitive: false,
);

// The start of a link that a field follows is the same in every message.
final _link = RegExp(r'https?:\S*$', caseSensitive: false);

String _literal(String s) {
  final i = s.indexOf(_link);
  return i < 0 ? _plain(s) : _plain(s.substring(0, i)) + s.substring(i);
}

String _plain(String s) => s
    .replaceAllMapped(_varies, (m) => m[0]!.endsWith('%') ? m[0]! : '{*}')
    .replaceAll(RegExp(r'[{}](?!\*)(?<!\*\})'), '');

/// The format of the message behind [r], with a field wherever it says something of its own.
String writeFormat(Reading r) {
  final spans = r.spans.entries.toList()..sort((a, b) => a.value.$1.compareTo(b.value.$1));
  return _write(r.text, [for (final s in spans) (s.key, s.value.$1, s.value.$2)]);
}

/// A format from fields that the user marked, each with its start and end in [text].
String writeFormatFrom(String text, List<(String, int, int)> marks) =>
    _write(text, [...marks]..sort((a, b) => a.$2.compareTo(b.$2)));

String _write(String text, List<(String, int, int)> spans) {
  final out = StringBuffer();
  var at = 0;
  final hi = _greets.firstMatch(text);
  if (hi != null && (spans.isEmpty || spans.first.$2 >= hi.end)) {
    out.write('{*}');
    at = hi.end;
  }
  for (final (name, start, end) in spans) {
    if (start < at) continue;
    out.write(_literal(text.substring(at, start)));
    out.write('{$name}');
    at = end;
  }
  // A name in last place has no end without the words behind it. Numbers and references end by themselves.
  final rest = spans.isEmpty || spans.last.$1 != 'party'
      ? ''
      : RegExp(r'^[^\w{]{0,3}[A-Za-z]{0,12}').firstMatch(text.substring(at))?[0] ?? '';
  out.write(_literal(rest));
  // "telebirr Account 2519… - Abebe Kebede.": whose account it is does not belong in a format.
  return tidy(out.toString().replaceAllMapped(RegExp(r'(\{account\}\s*-\s*)[^.{}]{2,60}(?=\.)'), (m) => '${m[1]}{*}'));
}

String tidy(String f) =>
    f.replaceAll(RegExp(r'\{\*\}(?:[\s,.:;/-]*\{\*\})+'), '{*}').replaceAll(RegExp(r'\s+'), ' ').trim();

List<String> _tokens(String f) =>
    RegExp(r'\{[^}]*\}|[A-Za-z%]+|\d+|[^\sA-Za-z\d{}]').allMatches(f).map((m) => m[0]!).toList();
Set<String> _bag(String f) => _tokens(f).where((t) => t.length > 1 && t != '{*}').map((t) => t.toLowerCase()).toSet();

/// How much two formats have in common, from 0 to 1.
double similarity(String a, String b) {
  final x = _bag(a), y = _bag(b);
  if (x.isEmpty || y.isEmpty) return 0;
  return x.intersection(y).length / x.union(y).length;
}

/// One format for two that differ only in a few words, such as a name that was not known to be one.
String? generalize(String a, String b) {
  // Each with the space before it, to keep the look of the message.
  List<String> cut(String f) =>
      RegExp(r'\s*(?:\{[^}]*\}|[A-Za-z%]+|\d+|[^\sA-Za-z\d{}])').allMatches(f).map((m) => m[0]!).toList();
  final xs = cut(a), x = xs.map((t) => t.trim()).toList(), y = cut(b).map((t) => t.trim()).toList();
  final n = x.length, m = y.length;
  if (n * m > 90000) return null;
  final l = List.generate(n + 1, (_) => List.filled(m + 1, 0));
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      l[i][j] = x[i].toLowerCase() == y[j].toLowerCase()
          ? l[i + 1][j + 1] + 1
          : (l[i + 1][j] > l[i][j + 1] ? l[i + 1][j] : l[i][j + 1]);
    }
  }
  if (l[0][0] < .75 * (n > m ? n : m)) return null;
  final out = <String>[];
  var i = 0, j = 0;
  void any() {
    if (out.isEmpty || out.last != ' {*}') out.add(' {*}');
  }

  bool field(String t) => t.startsWith('{') && t != '{*}';
  while (i < n || j < m) {
    if (i < n && j < m && x[i].toLowerCase() == y[j].toLowerCase()) {
      x[i] == '{*}' ? any() : out.add(xs[i]);
      i++;
      j++;
    } else if (j >= m || (i < n && l[i + 1][j] >= l[i][j + 1])) {
      if (field(x[i])) return null;
      any();
      i++;
    } else {
      if (field(y[j])) return null;
      any();
      j++;
    }
  }
  return tidy(out.join());
}

/// Writes an extractor for [reading], and proves it on the message before it is used. Null if it would read the
/// message differently than it was read.
Extractor? write(
  String bank,
  Reading reading, {
  required String id,
  required DateTime now,
  int version = 1,
  String? format,
  String? note,
}) {
  final p = reading.parsed;
  final e = Extractor(
    id: id,
    bank: bank,
    format: format ?? writeFormat(reading),
    flow: p.flow,
    version: version,
    origin: Origin.learned,
    created: now,
    sample: reading.text,
    note: note,
  );
  if (e.problem != null) return null;
  return agrees(e, reading) ? e : null;
}

bool agrees(Extractor e, Reading r) {
  final a = e.parse(r.text), b = r.parsed;
  return a != null &&
      a.flow == b.flow &&
      a.amount == b.amount &&
      a.charges == b.charges &&
      a.balance == b.balance &&
      a.ref == b.ref &&
      accountKey(a.account) == accountKey(b.account) &&
      (a.party == b.party || (a.party == null && b.party == 'telebirr'));
}
