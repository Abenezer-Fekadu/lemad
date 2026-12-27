import 'banks.dart';
import 'categories.dart';
import 'model.dart';
import 'words.dart';

/// What the user changed about a transaction. It is kept apart, so that reading the message again keeps it.
class Edits {
  const Edits({this.category, this.note, this.excluded, this.own, this.party});
  final String? category, note, party;
  final bool? excluded, own;

  bool get isEmpty => category == null && note == null && excluded == null && own == null && party == null;

  Map<String, Object?> toJson() => {
    if (category != null) 'category': category,
    if (note != null) 'note': note,
    if (excluded != null) 'excluded': excluded,
    if (own != null) 'own': own,
    if (party != null) 'party': party,
  };
  factory Edits.fromJson(Map<String, Object?> j) => Edits(
    category: j['category'] as String?,
    note: j['note'] as String?,
    excluded: j['excluded'] as bool?,
    own: j['own'] as bool?,
    party: j['party'] as String?,
  );
}

class Entry {
  const Entry({
    required this.id,
    required this.bank,
    required this.date,
    required this.parsed,
    this.body = '',
    this.sender = '',
    this.edits = const Edits(),
  });
  final String id, bank, body, sender;
  final DateTime date;
  final Parsed parsed;
  final Edits edits;
}

class Txn {
  Txn(this.entry, this.account);
  final Entry entry;
  final Account account;
  late Category category;

  /// The other half of a transfer between one's own accounts.
  Txn? pair;
  bool own = false;

  /// Some banks debit their fee in one sum with a transfer. What arrives on the other side gives it away.
  int hiddenFee = 0;

  /// Where [spent] belongs: of a transfer between one's own accounts, only the fee is spent.
  late Category _feeCategory;
  Category get spentOn => counts ? category : _feeCategory;

  /// Null if there was no balance to check against.
  bool? verified;

  /// What the balance moved by without a message about it, before this transaction.
  int gap = 0;

  String get id => entry.id;
  Parsed get p => entry.parsed;
  DateTime get date => entry.date;
  bool get incoming => p.flow == Flow.incoming;
  String? get party => entry.edits.party ?? p.party;
  String? get note => entry.edits.note;
  bool get excluded => entry.edits.excluded ?? false;

  /// Money that only moves between one's own accounts is no income and no spending. Its fees still are fees.
  bool get counts => !excluded && !own && p.kind != Kind.savings;

  /// What it takes from or adds to the month, fees included.
  int get spent => incoming || excluded ? 0 : (counts ? p.total : fees);
  int get earned => incoming && counts ? p.amount : 0;
  int get fees => excluded ? 0 : p.fees + hiddenFee;

  String get title =>
      party ??
      tr(switch (p.kind) {
        Kind.airtime => 'Airtime & data',
        Kind.withdrawal => 'Cash withdrawal',
        Kind.deposit => 'Cash deposit',
        Kind.fee => 'Bank fee',
        Kind.loan => incoming ? 'Loan received' : 'Loan repaid',
        Kind.interest => 'Interest',
        Kind.salary => 'Salary',
        Kind.savings => incoming ? 'From savings' : 'To savings',
        Kind.reversal => 'Refund',
        Kind.purchase => 'Purchase',
        Kind.payment => 'Payment',
        Kind.transfer => incoming ? 'Received' : 'Sent',
      });

  late final String haystack = [
    title,
    party,
    note,
    category.name,
    category.label,
    account.bank.name,
    account.label,
    p.ref,
    p.partyAccount,
    (p.amount / 100).toStringAsFixed(2),
    entry.body,
  ].nonNulls.join(' ').toLowerCase();
}

class Account {
  Account(this.bank, this.number);
  final Bank bank;

  /// The last digits, or null for a wallet or an account whose number was never said.
  final String? number;
  final txns = <Txn>[];
  int? balance;
  DateTime? updated;
  int gaps = 0;

  String get id => '${bank.id}:${number ?? 'main'}';
  String get label => number == null ? bank.label : '${bank.label} ·· $number';

  /// The balance after each day that it was told.
  List<(DateTime, int)> get history => [
    for (final t in txns)
      if (t.p.balance != null) (t.date, t.p.balance!),
  ];
}

class Ledger {
  Ledger._(this.txns, this.accounts, this.duplicates);

  /// Newest first.
  final List<Txn> txns;
  final List<Account> accounts;

  /// Messages that told the same transaction again.
  final int duplicates;

  int get checked => txns.where((t) => t.verified != null).length;
  int get verified => txns.where((t) => t.verified == true).length;

  static final empty = Ledger._(const [], const [], 0);

  factory Ledger.build(Iterable<Entry> entries, {required Map<String, Bank> banks, required Categorizer categorizer}) {
    final all = entries.where((e) => banks.containsKey(e.bank)).toList();
    // Dart's sort does not keep the order of equals.
    final order = {for (final (i, e) in all.indexed) e.id: i};
    all.sort((a, b) {
      final d = a.date.compareTo(b.date);
      return d != 0 ? d : order[a.id]!.compareTo(order[b.id]!);
    });

    final numbers = _numbers(all, banks);
    final accounts = <String, Account>{};
    final refs = <String, Txn>{};
    final out = <Txn>[];
    var duplicates = 0;
    for (final e in all) {
      final bank = banks[e.bank]!;
      final number = numbers(e);
      final account = accounts.putIfAbsent('${bank.id}:${number ?? 'main'}', () => Account(bank, number));
      final p = e.parsed;
      final ref = p.ref == null ? null : '${bank.id}|${p.ref!.toUpperCase()}|${p.flow.name}|${p.total}';
      final last = account.txns.lastOrNull;
      final again =
          (ref != null && refs.containsKey(ref)) ||
          (last != null &&
              p.balance != null &&
              last.p.balance == p.balance &&
              last.p.flow == p.flow &&
              last.p.total == p.total &&
              p.total > 0 &&
              (last.p.ref == null || p.ref == null) &&
              e.date.difference(last.date).inHours < 24);
      if (again) {
        duplicates++;
        continue;
      }
      final t = Txn(e, account);
      _check(account, t);
      account.txns.add(t);
      if (ref != null) refs[ref] = t;
      out.add(t);
    }

    _pair(out);
    for (final t in out) {
      final chosen = categorizer.byId[t.entry.edits.category];
      t._feeCategory = categorizer.byId['fees'] ?? categorizer.categories.first;
      t.category =
          chosen ?? categorizer.pick(t.entry.edits.party == null ? t.p : t.p.copyWith(party: t.entry.edits.party));
    }
    final list = accounts.values.toList()..sort((a, b) => (b.balance ?? 0).compareTo(a.balance ?? 0));
    return Ledger._(out.reversed.toList(), list, duplicates);
  }

  static void _check(Account a, Txn t) {
    final now = t.p.balance;
    final before = a.balance;
    if (now == null) {
      // Until the bank says so itself.
      if (before != null) a.balance = before + t.p.signed;
    } else {
      if (before != null) {
        t.gap = now - (before + t.p.signed);
        t.verified = t.gap.abs() <= 1;
        if (t.verified!) {
          t.gap = 0;
        } else {
          a.gaps++;
        }
      }
      a.balance = now;
    }
    a.updated = t.date;
  }

  /// Which account each entry is about: banks mask numbers differently, and some messages leave them out.
  static String? Function(Entry) _numbers(List<Entry> all, Map<String, Bank> banks) {
    final counts = <String, Map<String, int>>{};
    for (final e in all) {
      final k = accountKey(e.parsed.account);
      if (k != null && !banks[e.bank]!.wallet) (counts[e.bank] ??= {}).update(k, (n) => n + 1, ifAbsent: () => 1);
    }
    final same = <String, Map<String, String>>{};
    final usual = <String, String>{};
    counts.forEach((bank, keys) {
      for (final k in keys.keys) {
        final longer = keys.keys.where((x) => x.length > k.length && x.endsWith(k)).toList();
        (same[bank] ??= {})[k] = longer.length == 1 ? longer.single : k;
      }
      usual[bank] = same[bank]![keys.entries.reduce((a, b) => b.value > a.value ? b : a).key]!;
    });
    return (e) {
      if (banks[e.bank]!.wallet) return null;
      final k = accountKey(e.parsed.account);
      return k == null ? usual[e.bank] : same[e.bank]![k];
    };
  }

  static String? _two(String? name) {
    final w = nameKey(name).split(' ').where((x) => x.length > 1).toList();
    return w.length < 2 ? null : '${w[0]} ${w[1]}';
  }

  static void _pair(List<Txn> txns) {
    final owners = {for (final t in txns) ?_two(t.p.owner)};
    bool named(Txn t) => owners.contains(_two(t.p.party));
    bool hint(Txn a, Txn b) {
      final s = '${nameKey(a.p.party)} ${a.entry.body.toLowerCase()}';
      final n = a.p.partyAccount == null ? null : accountKey(a.p.partyAccount);
      return b.account.bank.aliases.any((x) => s.contains(x.toLowerCase())) ||
          (n != null && n.length > 2 && n == b.account.number);
    }

    const plain = {Kind.transfer, Kind.deposit, Kind.payment, Kind.withdrawal};
    for (final (i, t) in txns.indexed) {
      if (t.pair != null || t.incoming || !plain.contains(t.p.kind)) continue;
      Txn? best;
      var gap = const Duration(minutes: 31);
      for (final step in const [1, -1]) {
        for (var j = i + step; j >= 0 && j < txns.length; j += step) {
          final o = txns[j];
          final d = o.date.difference(t.date).abs();
          if (d > const Duration(minutes: 30)) break;
          if (!o.incoming || o.pair != null || o.account == t.account || !plain.contains(o.p.kind)) continue;
          final more = t.p.amount - o.p.amount;
          if (more < 0 || (more > 0 && (t.p.charges > 0 || more > 1500 + t.p.amount ~/ 200))) continue;
          if (o.entry.edits.own == false || t.entry.edits.own == false) continue;
          if (d < gap && (named(t) || named(o) || hint(t, o) || hint(o, t))) {
            best = o;
            gap = d;
          }
        }
      }
      if (best != null) {
        t.pair = best;
        best.pair = t;
        t.hiddenFee = t.p.amount - best.p.amount;
      }
    }
    for (final t in txns) {
      t.own = t.entry.edits.own ?? (t.pair != null || (named(t) && plain.contains(t.p.kind)));
    }
  }
}
