import 'calendar.dart';
import 'categories.dart';
import 'ledger.dart';
import 'model.dart';

/// What became of a payment, going by what the bank wrote.
enum Verdict {
  /// There is a message about it, and the balance moved by just that.
  confirmed,

  /// There is a message about it, but no balance to hold it against.
  written,

  /// There is a message about it, and the balance moved by something else as well.
  unclear,

  /// It came back afterwards.
  returned,

  /// The bank wrote that it did not go through.
  failed,
}

/// A message about something that did not go through.
class Failed {
  const Failed(this.id, this.body, this.date);
  final String id, body;
  final DateTime date;
}

class Checked {
  const Checked(this.verdict, {this.txn, this.failed, this.back});
  final Verdict verdict;
  final Txn? txn, back;
  final Failed? failed;
}

/// The refund of a payment, if there is one: of the same reference, or of the same amount within two weeks.
Txn? refundOf(Txn t, List<Txn> all) {
  if (t.incoming) return null;
  for (final r in all) {
    if (!r.incoming || r.p.kind != Kind.reversal || r.account.id != t.account.id) continue;
    if (t.p.ref != null && r.p.ref == t.p.ref) return r;
    final after = r.date.difference(t.date);
    if (!after.isNegative && after.inDays <= 14 && (r.p.amount == t.p.amount || r.p.amount == t.p.total)) return r;
  }
  return null;
}

Verdict verdictOf(Txn t, List<Txn> all) => refundOf(t, all) != null
    ? Verdict.returned
    : (t.verified == null ? Verdict.written : (t.verified! ? Verdict.confirmed : Verdict.unclear));

final _ref = RegExp(r'\b(?=[A-Za-z0-9-]*\d)(?=[A-Za-z0-9-]*[A-Za-z])[A-Za-z0-9-]{8,}\b');
final _number = RegExp(r'(?<![\w.])\d[\d,]*(?:\.\d{1,2})?(?![\w])');

/// Looks for a payment by its reference, by its amount, by a name, or by the whole text of a receipt.
/// A reference decides alone. Of an amount, the newest come first.
List<Checked> checkPayment(String query, List<Txn> txns, List<Failed> failed) {
  final q = normalize(query);
  if (q.isEmpty) return const [];
  Checked of(Txn t) => Checked(verdictOf(t, txns), txn: t, back: refundOf(t, txns));
  bool within(String body, String ref) => body.toLowerCase().contains(ref);

  final refs = {for (final m in _ref.allMatches(q)) m[0]!.toLowerCase()};
  if (refs.isNotEmpty) {
    final hits = [
      for (final f in failed)
        if (refs.any((r) => within(f.body, r))) Checked(Verdict.failed, failed: f),
      for (final t in txns)
        if (refs.any((r) => t.p.ref?.toLowerCase() == r || within(t.entry.body, r))) of(t),
    ];
    // A receipt with a reference that nobody wrote about is no reason to show others of the same amount.
    if (hits.isNotEmpty || refs.length == 1) return hits;
  }
  final amounts = {for (final m in _number.allMatches(q)) (double.parse(m[0]!.replaceAll(',', '')) * 100).round()}
    ..remove(0);
  final words = q.toLowerCase().split(RegExp(r'[^a-z]+')).where((w) => w.length > 2).toList();
  final long = q.length > 40;
  bool named(String s) => words.isEmpty || long || words.every(s.toLowerCase().contains);
  if (amounts.isEmpty && (words.isEmpty || long)) return const [];
  final hits = <(DateTime, Checked)>[
    for (final f in failed)
      if (named(f.body) &&
          (amounts.isEmpty ||
              _number
                  .allMatches(f.body)
                  .any((m) => amounts.contains((double.parse(m[0]!.replaceAll(',', '')) * 100).round()))))
        (f.date, Checked(Verdict.failed, failed: f)),
    for (final t in txns)
      if ((amounts.isEmpty || amounts.contains(t.p.amount) || amounts.contains(t.p.total)) &&
          named('${t.title} ${t.entry.body}'))
        (t.date, of(t)),
  ]..sort((a, b) => b.$1.compareTo(a.$1));
  return [for (final h in hits.take(20)) h.$2];
}

/// Something that comes back every month: rent, a salary, a subscription.
class Regular {
  const Regular(this.name, this.last, this.amount, this.months, this.next);
  final String name;
  final Txn last;

  /// What it usually is.
  final int amount;

  /// In how many months in a row.
  final int months;
  final DateTime next;
}

/// What came or went once a month, at about the same day, for three months or more, and is still going on.
List<Regular> regulars(List<Txn> txns, DateTime now) {
  final by = <(String, bool), List<Txn>>{};
  for (final t in txns) {
    if (t.party == null && !const {Kind.fee, Kind.salary, Kind.interest, Kind.loan, Kind.savings}.contains(t.p.kind))
      continue;
    if (t.earned > 0 || t.counts && t.spent > 0) (by[(nameKey(t.title), t.incoming)] ??= []).add(t);
  }
  final out = <Regular>[];
  for (final l in by.values) {
    l.sort((a, b) => b.date.compareTo(a.date));
    // Going back from the last one, a month at a time.
    final chain = [l.first];
    for (final t in l.skip(1)) {
      final gap = daysBetween(t.date, chain.last.date);
      if (gap < 24) {
        // More than once a month is a habit, but not a date.
        if (gap > 3) break;
        continue;
      }
      if (gap > 37) break;
      chain.add(t);
    }
    if (chain.length < 3 || daysBetween(l.first.date, now) > 40) continue;
    final sums = [for (final t in chain) t.p.amount]..sort();
    if (sums.last > sums.first * 2) continue;
    final d = l.first.date;
    final end = DateTime(d.year, d.month + 2, 0).day;
    out.add(
      Regular(
        l.first.title,
        l.first,
        sums[sums.length ~/ 2],
        chain.length,
        DateTime(d.year, d.month + 1, d.day > end ? end : d.day),
      ),
    );
  }
  return out..sort((a, b) => a.next.compareTo(b.next));
}
