import 'categories.dart';
import 'ledger.dart';
import 'model.dart';
import 'words.dart';

/// Why a payment is worth a second look.
enum Why {
  /// The same amount went to the same name just before.
  twice,

  /// Far more than this name, or this category, ever took.
  large,

  /// The bank took more for it than it did for as much before.
  fee,
}

class Unusual {
  const Unusual(this.why, {this.other, this.usual = 0, this.name});
  final Why why;

  /// The payment before, if it was paid twice.
  final Txn? other;

  /// The most that it was until now.
  final int usual;

  /// Whom or what [usual] is about.
  final String? name;

  String text(Txn t, String Function(int) money) => switch (why) {
    Why.twice => tr('{0} took the same amount shortly before. Did you pay twice?', [t.title]),
    Why.large => tr('Much more than usual for {0}. Until now it was {1} at most.', [name, money(usual)]),
    Why.fee when usual == 0 => tr('{0} took a fee of {1} that it did not take before.', [
      t.account.bank.label,
      money(t.fees),
    ]),
    Why.fee => tr('The fee of {0} is higher than before. Until now it was {1} at most.', [money(t.fees), money(usual)]),
  };
}

/// Whether [t] stands out from what came before it. [all] is every transaction, the newest first.
///
/// A warning that is often wrong is soon passed over, so this holds a payment against the most that there was in half a
/// year, and says nothing while there is little to go by.
Unusual? unusual(Txn t, List<Txn> all) {
  if (t.incoming || !t.counts || t.entry.edits.fine) return null;
  final at = all.indexOf(t);
  if (at < 0) return null;
  final since = t.date.subtract(const Duration(days: 183));
  final past = all.skip(at + 1).takeWhile((x) => x.date.isAfter(since)).toList();
  final name = t.party == null ? null : nameKey(t.party);
  bool same(Txn x) => name != null && !x.incoming && x.counts && nameKey(x.party) == name;
  int most(Iterable<Txn> l, int Function(Txn) f) => l.fold(0, (n, x) => f(x) > n ? f(x) : n);

  // Two bus tickets are no mistake if that is what one does.
  if (name != null) {
    final before = past.where((x) => same(x) && x.p.amount == t.p.amount).toList();
    bool soon(Txn a, Txn b) => a.date.difference(b.date).inMinutes < 15;
    if (before.isNotEmpty && soon(t, before.first)) {
      var habit = false;
      for (var i = 0; i + 1 < before.length; i++) {
        if (soon(before[i], before[i + 1])) habit = true;
      }
      if (!habit) return Unusual(Why.twice, other: before.first);
    }
  }

  const plain = {Kind.payment, Kind.purchase, Kind.airtime, Kind.transfer};
  if (plain.contains(t.p.kind)) {
    final known = past.where(same).toList();
    if (known.length >= 4) {
      final top = most(known, (x) => x.p.amount);
      if (t.p.amount >= 50000 && t.p.amount > top * 5 ~/ 2) return Unusual(Why.large, usual: top, name: t.title);
    } else if (!const {'other-out', 'people'}.contains(t.category.id)) {
      final like = past.where((x) => !x.incoming && x.counts && x.category.id == t.category.id).toList();
      final top = most(like, (x) => x.p.amount);
      if (like.length >= 15 && t.p.amount >= 100000 && t.p.amount > top * 2) {
        return Unusual(Why.large, usual: top, name: t.category.label);
      }
    }
  }

  if (t.fees >= 100 && t.p.extractor != null) {
    final like = past
        .where((x) => !x.incoming && x.account.bank.id == t.account.bank.id && x.p.extractor == t.p.extractor)
        .toList();
    final top = most(like, (x) => x.fees);
    // Fees grow with the amount, so as much has to have been paid before for less.
    final more = like.where((x) => x.p.amount >= t.p.amount).length;
    if (more >= 6 && t.fees - top >= 100 && t.fees * 5 > top * 6) return Unusual(Why.fee, usual: top);
  }
  return null;
}
