import 'check.dart';
import 'ledger.dart';

/// What was read in the picture of a receipt, and what the banks wrote about it.
class Receipt {
  const Receipt({required this.refs, required this.amounts, required this.found, required this.alike});

  /// What looks like a reference, the most likely first.
  final List<String> refs;

  /// The sums of money, in the order in which they stand there.
  final List<int> amounts;

  /// What the banks wrote about one of the references.
  final List<Checked> found;

  /// Without any, payments of the same amount. They may be something else.
  final List<Checked> alike;

  bool get empty => refs.isEmpty && amounts.isEmpty;

  /// Whether the amount that the bank wrote stands in the picture. Null if no sum could be read in it.
  /// Someone who changes a screenshot changes the amount, and not the message of the bank.
  bool? agrees(Txn t) => amounts.isEmpty ? null : amounts.contains(t.p.amount) || amounts.contains(t.p.total);
}

/// Letters and digits that a camera mixes up are the same here.
String _alike(String s) {
  const same = {'O': '0', 'Q': '0', 'D': '0', 'I': '1', 'L': '1', 'S': '5', 'B': '8', 'Z': '2', 'G': '6'};
  return s.toUpperCase().split('').map((c) => same[c] ?? c).join();
}

final _token = RegExp(r'(?<![A-Za-z0-9])[A-Za-z0-9]{8,40}(?![A-Za-z0-9])');
final _month = RegExp('jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec', caseSensitive: false);
final _date = RegExp(r'^\d{0,4}(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\d{0,4}$', caseSensitive: false);
final _sum = RegExp(
  r'(?:(ETB|Birr|Br\.?|ብር)\s*)?(?<![\w.,/:-])(\d{1,3}(?:,\d{3})+|\d+)(\.\d{2})?(?![\w/:-]|[.,]\d)\s*(ETB|Birr|Br\b|ብር)?',
  caseSensitive: false,
);

/// Reads the text of a picture, and [codes] that were in it, like the QR code of a bank.
Receipt readReceipt(String text, List<Txn> txns, List<Failed> failed, {List<String> codes = const [], DateTime? now}) {
  final refs = <String>[];
  // Some banks put a long secret into their code, which only their own page can read.
  final all = [
    for (final c in codes)
      if (c.length <= 60 || c.startsWith('http')) c,
    text,
  ];
  for (final m in all.expand(_token.allMatches)) {
    final s = m[0]!;
    if (!s.contains(RegExp(r'\d')) || !s.contains(RegExp('[A-Za-z]')) || _date.hasMatch(s)) continue;
    // References are in capitals. A camera may take one letter for a small one, but not most of them.
    if (RegExp('[a-z]').allMatches(s).length * 3 > s.length) continue;
    if (!refs.contains(s)) refs.add(s);
  }
  int rank(String s) => (RegExp('^FT', caseSensitive: false).hasMatch(s) ? 0 : 1) + (_month.hasMatch(s) ? 1 : 0);
  refs.sort((a, b) => rank(a).compareTo(rank(b)));

  final amounts = <int>[];
  for (final m in _sum.allMatches(text)) {
    // Without cents or a currency it may be anything: a phone number, a year, a house.
    if (m[1] == null && m[3] == null && m[4] == null) continue;
    final n = double.tryParse('${m[2]!.replaceAll(',', '')}${m[3] ?? ''}');
    if (n == null || n <= 0 || n > 1e10) continue;
    final v = (n * 100).round();
    if (!amounts.contains(v)) amounts.add(v);
  }

  final keys = [for (final r in refs) _alike(r)];
  bool about(String? ref, String body) {
    final k = ref == null ? null : _alike(ref);
    // The code of a bank may have the account behind the reference.
    if (k != null && k.length >= 8 && keys.any((x) => x.contains(k))) return true;
    final words = [for (final m in _token.allMatches(body)) _alike(m[0]!)];
    return keys.any((x) => words.any((w) => w == x || x.length >= 10 && w.contains(x)));
  }

  Checked of(Txn t) => Checked(verdictOf(t, txns), txn: t, back: refundOf(t, txns));
  final found = [
    for (final f in failed)
      if (about(null, f.body)) Checked(Verdict.failed, failed: f),
    for (final t in txns)
      if (about(t.p.ref, t.entry.body)) of(t),
  ];
  final alike = found.isNotEmpty || amounts.isEmpty
      ? const <Checked>[]
      : [
          for (final t in txns)
            if ((now == null || now.difference(t.date).inDays <= 14) &&
                (amounts.contains(t.p.amount) || amounts.contains(t.p.total)))
              of(t),
        ].take(3).toList();
  return Receipt(refs: refs, amounts: amounts, found: found, alike: alike);
}
