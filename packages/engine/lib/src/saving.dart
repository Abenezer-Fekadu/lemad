import 'categories.dart';
import 'ledger.dart';
import 'model.dart';
import 'words.dart';

/// How the next transfer from an account can cost less.
enum Tip {
  /// Several to one name on one day, where a single one was cheaper.
  once,

  /// Another account of one's own took less for as much.
  other,

  /// The fee was the same for small and large amounts.
  flat,

  /// The fee was the same part of every amount.
  share,

  /// There was none.
  free,
}

/// Goes only by what the banks really took, as their price lists change and differ by where the money goes.
class FeeTip {
  const FeeTip(
    this.tip, {
    this.name,
    this.from,
    this.count = 0,
    this.sent = 0,
    this.fee = 0,
    this.to = 0,
    this.less = 0,
    this.saved = 0,
    this.rate = 0,
  });
  final Tip tip;

  /// Who got it.
  final String? name;

  /// What the user calls the cheaper account.
  final String? from;

  /// How many transfers it is about.
  final int count;

  /// What was sent for [fee], and what [less] was enough for. If it is [Tip.flat], from [sent] up to [to].
  final int sent, fee, to, less;

  /// What it would have saved in half a year.
  final int saved;

  /// In percent.
  final double rate;

  String get title => switch (tip) {
    Tip.once => tr('Send it all at once'),
    Tip.other => tr('Cheaper from {0}', [from]),
    Tip.flat => tr('One large transfer, not many small ones'),
    Tip.share => tr('At once or in parts, it costs the same'),
    Tip.free => tr('No fee so far'),
  };

  String text(String Function(int) money) => switch (tip) {
    Tip.once => tr('{0} got {1} in {2} transfers on one day, for {3} in fees. A single one of {4} cost {5}.', [
      name,
      money(sent),
      count,
      money(fee),
      money(to),
      money(less),
    ]),
    Tip.other => tr('For {0}, {1} cost {2} in fees from here, and {3} cost {4} from there.', [
      name,
      money(sent),
      money(fee),
      money(to),
      money(less),
    ]),
    Tip.flat => tr('Each one cost you {0}, whether it was {1} or {2}.', [money(fee), money(sent), money(to)]),
    Tip.share => tr('The fee was about {0}% of what you sent.', [rate.toStringAsFixed(2)]),
    Tip.free => tr('Lemad saw no fee on your last {0} transfers from here.', [count]),
  };
}

/// The one thing worth knowing about transfers from [a], or null while too little is known. [others] are the accounts
/// that could be used instead, and [nameOf] is what they are called.
FeeTip? feeTip(
  Account a, {
  required Iterable<Account> others,
  required DateTime now,
  required String Function(Account) nameOf,
}) {
  final since = now.subtract(const Duration(days: 183));
  // The newest first, as only the latest price counts.
  List<Txn> sent(Account x) => [
    for (final t in x.txns)
      if (!t.incoming &&
          !t.excluded &&
          t.p.kind == Kind.transfer &&
          _net(t) > 0 &&
          t.date.isAfter(since) &&
          // Without a word about a fee, only the balance shows that there was none.
          (t.fees > 0 || t.verified == true))
        t,
  ]..sort((x, y) => y.date.compareTo(x.date));
  final mine = sent(a);
  if (mine.length < 3) return null;

  FeeTip? best;
  void offer(FeeTip t) {
    if (t.saved >= 200 && t.saved > (best?.saved ?? 0)) best = t;
  }

  // The same message is the same way: within the bank, or to another one.
  final ways = <String?, List<Txn>>{};
  for (final t in mine) {
    (ways[t.p.extractor] ??= []).add(t);
  }
  for (final way in ways.values) {
    final days = <(String, DateTime), List<Txn>>{};
    for (final t in way) {
      if (t.party == null) continue;
      (days[(nameKey(t.party), DateTime(t.date.year, t.date.month, t.date.day))] ??= []).add(t);
    }
    for (final l in days.values) {
      if (l.length < 2) continue;
      final sum = l.fold(0, (n, t) => n + _net(t)), fees = l.fold(0, (n, t) => n + t.fees);
      final one = way.where((t) => _net(t) >= sum).firstOrNull;
      // If more money cost less, it went another way after all.
      if (one == null || l.any((t) => t.fees > one.fees)) continue;
      offer(
        FeeTip(
          Tip.once,
          name: l.first.title,
          count: l.length,
          sent: sum,
          fee: fees,
          to: _net(one),
          less: one.fees,
          saved: fees - one.fees,
        ),
      );
    }
  }

  // Only transfers to the same name are held against each other: what it costs depends on the bank it goes to.
  final names = <String, List<Txn>>{};
  for (final t in mine) {
    if (t.party != null) (names[nameKey(t.party)] ??= []).add(t);
  }
  for (final o in others) {
    if (o.id == a.id || o.foreign) continue;
    final there = sent(o);
    for (final MapEntry(key: name, value: l) in names.entries) {
      final t = l.first;
      final x = there.where((x) => nameKey(x.party) == name && _net(x) >= _net(t)).firstOrNull;
      if (l.length < 2 || x == null || x.fees >= t.fees) continue;
      offer(
        FeeTip(
          Tip.other,
          name: t.title,
          from: nameOf(o),
          count: l.length,
          sent: _net(t),
          fee: t.fees,
          to: _net(x),
          less: x.fees,
          saved: (t.fees - x.fees) * l.length,
        ),
      );
    }
  }
  if (best != null) return best;

  if (mine.every((t) => t.fees == 0)) return FeeTip(Tip.free, count: mine.length);

  FeeTip? flat;
  for (final way in ways.values) {
    final fee = way.first.fees;
    // Up to where it last was another one, which can have been before the price changed.
    final amounts = [for (final t in way.takeWhile((t) => t.fees == fee)) _net(t)]..sort();
    if (fee == 0 || amounts.length < 3 || amounts.last < amounts.first * 2) continue;
    if (amounts.length <= (flat?.count ?? 0)) continue;
    flat = FeeTip(Tip.flat, count: amounts.length, sent: amounts.first, to: amounts.last, fee: fee);
  }
  if (flat != null) return flat;

  for (final way in ways.values) {
    // Of small fees, too much is lost by rounding.
    final l = way.where((t) => t.fees >= 50).toList();
    if (l.length < 4 || l.length < way.length * .8) continue;
    final amounts = [for (final t in l) _net(t)]..sort();
    if (amounts.last < amounts.first * 3) continue;
    final rates = [for (final t in l) t.fees / _net(t)]..sort();
    if (rates.last > rates.first * 1.08) continue;
    return FeeTip(Tip.share, count: l.length, rate: rates[rates.length ~/ 2] * 100);
  }
  return null;
}

/// What arrived. A fee that a bank debits in one sum with it is not part of that.
int _net(Txn t) => t.p.amount - t.hiddenFee;
