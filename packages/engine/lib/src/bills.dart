import 'calendar.dart';
import 'categories.dart';
import 'check.dart';
import 'ledger.dart';
import 'model.dart';

/// How often something is paid.
enum Every {
  week,
  month,
  quarter,
  year;

  /// The day [n] times after [first]. What is due on the 31st is due on the last day of a shorter month.
  DateTime after(DateTime first, int n) {
    if (this == week) return DateTime(first.year, first.month, first.day + 7 * n);
    final m = first.month + n * (this == Every.month ? 1 : (this == quarter ? 3 : 12));
    final end = DateTime(first.year, m + 1, 0).day;
    return DateTime(first.year, m, first.day > end ? end : first.day);
  }

  /// How many days before its day a payment still is for that day.
  int get early => switch (this) {
    week => 3,
    month => 10,
    quarter => 20,
    year => 30,
  };

  /// What [amount] comes to in a month.
  int monthly(int amount) => switch (this) {
    week => (amount * 52 / 12).round(),
    month => amount,
    quarter => (amount / 3).round(),
    year => (amount / 12).round(),
  };
}

/// Something to pay that the user wrote down.
class Bill {
  const Bill({
    required this.id,
    required this.name,
    required this.amount,
    required this.first,
    this.every = Every.month,
    this.category = 'bills',
    this.done = 0,
    this.paid,
  });
  final String id, name, category;
  final int amount;

  /// The first day that it is due, and how often from then on.
  final DateTime first;
  final Every every;

  /// How many times the user said that it is paid, and when the last was.
  final int done;
  final DateTime? paid;

  Map<String, Object?> toJson() => {
    'name': name,
    'amount': amount,
    'first': first.millisecondsSinceEpoch,
    'every': every.name,
    'category': category,
    if (done > 0) 'done': done,
    if (paid != null) 'paid': paid!.millisecondsSinceEpoch,
  };
  factory Bill.fromJson(String id, Map<String, Object?> j) => Bill(
    id: id,
    name: j['name'] as String,
    amount: (j['amount'] as num).round(),
    first: dayOf(DateTime.fromMillisecondsSinceEpoch((j['first'] as num).round())),
    every: Every.values.firstWhere((e) => e.name == j['every'], orElse: () => Every.month),
    category: j['category'] as String? ?? 'bills',
    done: (j['done'] as num?)?.round() ?? 0,
    paid: j['paid'] == null ? null : DateTime.fromMillisecondsSinceEpoch((j['paid'] as num).round()),
  );
}

/// Something that comes back, and when it does next.
class Due {
  const Due({
    required this.key,
    required this.name,
    required this.amount,
    required this.next,
    required this.category,
    this.every = Every.month,
    this.last,
    this.own,
    this.months = 0,
    this.incoming = false,
    this.paid,
    this.step = 0,
  });

  /// The same for as long as it comes back, to hide it or to remember that it was told.
  final String key;
  final String name;
  final int amount;
  final DateTime next;
  final Category category;
  final Every every;

  /// The last payment of it that a bank wrote about.
  final Txn? last;

  /// What the user wrote down, or null if Lemad found it.
  final Bill? own;

  /// In how many months in a row it was found.
  final int months;
  final bool incoming;

  /// When it was paid last.
  final DateTime? paid;

  /// Which of its days [next] is, counted from the first.
  final int step;

  int days(DateTime now) => daysBetween(now, next);
}

/// What is to be paid: what the user wrote down, and what Lemad found to come back each month. What comes first is first.
List<Due> bills(
  List<Txn> txns, {
  List<Bill> own = const [],
  Set<String> hidden = const {},
  required DateTime now,
  required Category Function(String id) category,
}) {
  final names = {for (final b in own) nameKey(b.name)};
  const never = {Kind.fee, Kind.withdrawal, Kind.savings};
  return [
    for (final b in own) _own(b, txns, category),
    for (final x in regulars(txns, now))
      if (!x.last.incoming && !never.contains(x.last.p.kind))
        if (nameKey(x.name) case final key when !hidden.contains(key) && !names.contains(key)) _found(x),
  ]..sort((a, b) => a.next.compareTo(b.next));
}

/// The income that comes back each month, like a salary.
List<Due> pays(List<Txn> txns, DateTime now) => [
  for (final x in regulars(txns, now))
    if (x.last.incoming) _found(x),
];

Due _found(Regular x) => Due(
  key: nameKey(x.name),
  name: x.name,
  amount: x.amount,
  next: x.next,
  category: x.last.category,
  last: x.last,
  months: x.months,
  incoming: x.last.incoming,
  paid: x.last.date,
);

Due _own(Bill b, List<Txn> txns, Category Function(String) category) {
  final key = nameKey(b.name);
  final last = txns.where((t) => !t.incoming && t.counts && nameKey(t.title) == key).firstOrNull;
  DateTime from(int n) {
    final d = b.every.after(b.first, n);
    return DateTime(d.year, d.month, d.day - b.every.early);
  }

  var step = b.done;
  if (last != null && !last.date.isBefore(from(0))) {
    // The last of its days that this payment can be for.
    var n = 0;
    while (n < 2000 && !last.date.isBefore(from(n + 1))) {
      n++;
    }
    if (n + 1 > step) step = n + 1;
  }
  final paid = [?b.paid, ?last?.date];
  return Due(
    key: b.id,
    name: b.name,
    amount: b.amount,
    next: b.every.after(b.first, step),
    category: category(b.category),
    every: b.every,
    last: last,
    own: b,
    paid: paid.isEmpty ? null : paid.reduce((x, y) => x.isAfter(y) ? x : y),
    step: step,
  );
}
