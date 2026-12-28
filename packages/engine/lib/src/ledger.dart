import 'banks.dart';
import 'categories.dart';
import 'model.dart';
import 'words.dart';

/// A part of a payment that belongs in a category of its own.
class Share {
  const Share(this.category, this.amount);
  final String category;
  final int amount;
}

/// What the user changed about a transaction. It is kept apart, so that reading the message again keeps it.
class Edits {
  const Edits({
    this.category,
    this.note,
    this.excluded,
    this.own,
    this.party,
    this.split = const [],
    this.fine = false,
  });
  final String? category, note, party;
  final bool? excluded, own;

  /// What is taken out of its category and put into others. The rest stays, so that it always adds up.
  final List<Share> split;

  /// It looked unusual, and the user said that it is right.
  final bool fine;

  Edits copyWith({
    Object? category = _keep,
    Object? note = _keep,
    Object? excluded = _keep,
    Object? own = _keep,
    Object? party = _keep,
    List<Share>? split,
    bool? fine,
  }) => Edits(
    category: category == _keep ? this.category : category as String?,
    note: note == _keep ? this.note : note as String?,
    excluded: excluded == _keep ? this.excluded : excluded as bool?,
    own: own == _keep ? this.own : own as bool?,
    party: party == _keep ? this.party : party as String?,
    split: split ?? this.split,
    fine: fine ?? this.fine,
  );
  static const _keep = Object();

  bool get isEmpty =>
      category == null && note == null && excluded == null && own == null && party == null && split.isEmpty && !fine;

  Map<String, Object?> toJson() => {
    if (category != null) 'category': category,
    if (note != null) 'note': note,
    if (excluded != null) 'excluded': excluded,
    if (own != null) 'own': own,
    if (party != null) 'party': party,
    if (split.isNotEmpty)
      'split': [
        for (final x in split) [x.category, x.amount],
      ],
    if (fine) 'fine': true,
  };
  factory Edits.fromJson(Map<String, Object?> j) => Edits(
    category: j['category'] as String?,
    note: j['note'] as String?,
    excluded: j['excluded'] as bool?,
    own: j['own'] as bool?,
    party: j['party'] as String?,
    split: [
      for (final x in (j['split'] as List?) ?? const [])
        if (x is List && x.length == 2 && x[0] is String && x[1] is num) Share(x[0] as String, (x[1] as num).round()),
    ],
    fine: j['fine'] as bool? ?? false,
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

  /// The categories that parts of it were put in, and how much.
  List<(Category, int)> _split = const [];

  /// What it takes from or adds to the month, by category: one of them, or several if it was split.
  late final List<(Category, int)> places = () {
    final all = incoming ? earned : spent;
    if (all == 0) return const <(Category, int)>[];
    if (_split.isEmpty || !counts) return [(incoming ? category : spentOn, all)];
    var rest = all;
    final out = <(Category, int)>[];
    for (final (c, n) in _split) {
      // A message that is read anew can turn out to be about less.
      final x = n < rest ? n : rest;
      if (x > 0) out.add((c, x));
      rest -= x;
    }
    return [if (rest > 0) (category, rest), ...out];
  }();

  /// How much of it is in the category [id].
  int within(String id) => places.fold(0, (s, x) => x.$1.id == id ? s + x.$2 : s);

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
  bool get excluded => entry.edits.excluded ?? account.foreign;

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
    for (final (c, _) in _split) '${c.name} ${c.label}',
    account.bank.name,
    account.label,
    p.ref,
    p.partyAccount,
    (p.amount / 100).toStringAsFixed(2),
    entry.body,
  ].nonNulls.join(' ').toLowerCase();
}

class Account {
  Account(this.bank, this.number, {String? id, this.parts = const [], this.foreign = false})
    : id = id ?? '${bank.id}:${number ?? 'main'}';
  final Bank bank;
  final String id;

  /// The other numbers that turned out to be this account.
  final List<AccountPart> parts;

  /// Of someone else whose messages come to this phone: nothing of it counts.
  final bool foreign;

  /// The last digits, or null for a wallet or an account whose number was never said.
  final String? number;
  final txns = <Txn>[];
  int? balance;
  DateTime? updated;
  int gaps = 0;

  bool called(String n) => n == number || parts.any((p) => p.number == n);
  String get label => number == null ? bank.label : '${bank.label} ·· $number';

  /// The balance after each day that it was told.
  List<(DateTime, int)> get history => [
    for (final t in txns)
      if (t.p.balance != null) (t.date, t.p.balance!),
  ];
}

class AccountPart {
  const AccountPart(this.id, this.number, this.count, {required this.found});
  final String id, number;
  final int count;

  /// Lemad noticed it by the balances. Otherwise the user said so.
  final bool found;
}

/// What the user said about the accounts, by id: which is [into] which, which are to stay [apart], and which are
/// [foreign].
class AccountRules {
  const AccountRules({this.into = const {}, this.apart = const {}, this.foreign = const {}});
  final Map<String, String> into;
  final Set<String> apart, foreign;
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

  factory Ledger.build(
    Iterable<Entry> entries, {
    required Map<String, Bank> banks,
    required Categorizer categorizer,
    AccountRules rules = const AccountRules(),
  }) {
    final all = entries.where((e) => banks.containsKey(e.bank)).toList();
    // Dart's sort does not keep the order of equals.
    final order = {for (final (i, e) in all.indexed) e.id: i};
    all.sort((a, b) {
      final d = a.date.compareTo(b.date);
      return d != 0 ? d : order[a.id]!.compareTo(order[b.id]!);
    });

    final numbers = _numbers(all, banks);
    final names = _join(all, numbers, banks, rules);
    final accounts = <String, Account>{};
    final refs = <String, Txn>{};
    final out = <Txn>[];
    var duplicates = 0;
    for (final e in all) {
      final bank = banks[e.bank]!;
      final p = e.parsed;
      final number = numbers(e), raw = '${bank.id}:${number ?? 'main'}';
      var account = accounts.putIfAbsent(names[raw]?.id ?? raw, () => names[raw] ?? Account(bank, number));
      if (p.account == null && p.balance != null && account.balance != p.balance! - p.signed) {
        // It does not say which account it is about, but its balance does.
        final fits = accounts.values
            .where((a) => a.bank == bank && (a.balance ?? 0) >= 100 && a.balance == p.balance! - p.signed)
            .toList();
        if (fits.length == 1) account = fits.single;
      }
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
      t._split = [
        for (final x in t.entry.edits.split)
          if (categorizer.byId[x.category] case final c? when x.amount > 0 && c.id != t.category.id) (c, x.amount),
      ];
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

  /// The accounts that go by more than one number, by the id of each number.
  ///
  /// Banks do not always show the same digits of an account. If the balance of one number goes on where the other
  /// stopped, again and again, both are one account.
  static Map<String, Account> _join(
    List<Entry> all,
    String? Function(Entry) numbers,
    Map<String, Bank> banks,
    AccountRules rules,
  ) {
    final by = <String, Map<String, List<(int, Entry)>>>{};
    for (final (i, e) in all.indexed) {
      if (accountKey(e.parsed.account) == null) continue;
      if (numbers(e) case final n?) ((by[e.bank] ??= {})[n] ??= []).add((i, e));
    }
    final out = <String, Account>{};
    by.forEach((bank, groups) {
      final ids = {for (final n in groups.keys) '$bank:$n': n};
      final parent = <String, String>{};
      String top(String x) {
        while (parent[x] != null) {
          x = parent[x]!;
        }
        return x;
      }

      void unite(String a, String b) {
        final x = top(a), y = top(b);
        if (x != y) parent[x] = y;
      }

      for (final id in ids.keys) {
        if (rules.into[id] case final to?) unite(id, to);
      }
      final free = ids.keys.where((x) => !rules.apart.contains(x) && !rules.foreign.contains(x)).toList();
      if (free.length > 1 && free.length <= 16) {
        for (final (i, a) in free.indexed) {
          for (final b in free.skip(i + 1)) {
            if (top(a) != top(b) && _goesOn(groups[ids[a]]!, groups[ids[b]]!)) unite(a, b);
          }
        }
      }
      final sets = <String, List<String>>{};
      for (final id in ids.keys) {
        (sets[top(id)] ??= []).add(id);
      }
      int count(String id) => groups[ids[id]]!.length;
      for (final set in sets.values) {
        // What the user joined others to gives the name, or else the number that is used most.
        final own = set.where((x) => rules.into[x] == null || !set.contains(rules.into[x])).toList();
        final main = (own.isEmpty ? set : own).reduce((a, b) => count(b) > count(a) ? b : a);
        final account = Account(
          banks[bank]!,
          ids[main],
          foreign: rules.foreign.contains(main),
          parts: [
            for (final x in set)
              if (x != main) AccountPart(x, ids[x]!, count(x), found: rules.into[x] == null),
          ],
        );
        for (final x in set) {
          out[x] = account;
        }
      }
    });
    return out;
  }

  static bool _goesOn(List<(int, Entry)> a, List<(int, Entry)> b) {
    final all = [for (final (i, e) in a) (i, 0, e.parsed), for (final (i, e) in b) (i, 1, e.parsed)]
      ..sort((x, y) => x.$1.compareTo(y.$1));
    var points = 0, fits = 0, against = 0;
    final balance = <int?>[null, null];
    int? last;
    for (final (_, side, p) in all) {
      final now = p.balance, other = balance[1 - side];
      if (now != null && last == 1 - side && p.signed != 0) {
        bool from(int? b) => b != null && b >= 100 && (b + p.signed - now).abs() <= 1;
        // It went on as if nothing had happened in the other one.
        if (from(balance[side]) && balance[side] != other) {
          against++;
        } else if (from(other)) {
          // An empty account says nothing, and two can both hold a round sum, like the least that a bank asks for.
          fits++;
          points += other! % 100 == 0 ? 1 : 2;
        }
      }
      // Without a balance, nothing is known until the next one.
      balance[side] = now;
      last = side;
    }
    return points >= 2 && fits > against * 2;
  }

  static String? _two(String? name) {
    final w = nameKey(name).split(' ').where((x) => x.length > 1).toList();
    return w.length < 2 ? null : '${w[0]} ${w[1]}';
  }

  static void _pair(List<Txn> txns) {
    final owners = {
      for (final t in txns)
        if (!t.account.foreign) ?_two(t.p.owner),
    };
    bool named(Txn t) => owners.contains(_two(t.p.party));
    bool hint(Txn a, Txn b) {
      final s = '${nameKey(a.p.party)} ${a.entry.body.toLowerCase()}';
      final n = a.p.partyAccount == null ? null : accountKey(a.p.partyAccount);
      return b.account.bank.aliases.any((x) => s.contains(x.toLowerCase())) ||
          (n != null && n.length > 2 && b.account.called(n));
    }

    const plain = {Kind.transfer, Kind.deposit, Kind.payment, Kind.withdrawal};
    for (final (i, t) in txns.indexed) {
      if (t.pair != null || t.incoming || t.account.foreign || !plain.contains(t.p.kind)) continue;
      Txn? best;
      var gap = const Duration(minutes: 31);
      for (final step in const [1, -1]) {
        for (var j = i + step; j >= 0 && j < txns.length; j += step) {
          final o = txns[j];
          final d = o.date.difference(t.date).abs();
          if (d > const Duration(minutes: 30)) break;
          if (!o.incoming || o.pair != null || o.account.foreign || o.account == t.account || !plain.contains(o.p.kind))
            continue;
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
      t.own = t.entry.edits.own ?? (t.pair != null || (!t.account.foreign && named(t) && plain.contains(t.p.kind)));
    }
  }
}
