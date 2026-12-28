import 'package:lemad_engine/lemad_engine.dart';

/// Something to save for.
class Goal {
  const Goal({
    required this.id,
    required this.name,
    required this.target,
    required this.start,
    this.icon = 'star',
    this.color = 0,
    this.by,
    this.account,
    this.moves = const [],
  });
  final String id, name, icon;
  final int color, target;
  final DateTime start;

  /// When it should be there.
  final DateTime? by;

  /// The account whose balance is what is saved. Without one, the user says what was put aside.
  final String? account;

  /// What was put aside or taken back, the oldest first.
  final List<(DateTime, int)> moves;

  int get put => moves.fold(0, (s, x) => s + x.$2);

  Goal copyWith({List<(DateTime, int)>? moves}) => Goal(
    id: id,
    name: name,
    target: target,
    start: start,
    icon: icon,
    color: color,
    by: by,
    account: account,
    moves: moves ?? this.moves,
  );

  Map<String, Object?> toJson() => {
    'name': name,
    'icon': icon,
    'color': color,
    'target': target,
    'start': start.millisecondsSinceEpoch,
    if (by != null) 'by': by!.millisecondsSinceEpoch,
    if (account != null) 'account': account,
    if (moves.isNotEmpty)
      'moves': [
        for (final (d, n) in moves) [d.millisecondsSinceEpoch, n],
      ],
  };
  factory Goal.fromJson(String id, Map<String, Object?> j) {
    DateTime date(Object? n) => DateTime.fromMillisecondsSinceEpoch((n! as num).round());
    return Goal(
      id: id,
      name: j['name'] as String,
      icon: j['icon'] as String? ?? 'star',
      color: (j['color'] as num? ?? 0).round(),
      target: (j['target'] as num).round(),
      start: date(j['start']),
      by: j['by'] == null ? null : date(j['by']),
      account: j['account'] as String?,
      moves: [
        for (final x in (j['moves'] as List? ?? const []).cast<List<Object?>>()) (date(x[0]), (x[1]! as num).round()),
      ],
    );
  }
}

/// Where a goal stands.
class Progress {
  Progress(this.goal, this.saved, DateTime now)
    : left = goal.target > saved ? goal.target - saved : 0,
      months = goal.by == null ? null : _months(now, goal.by!);
  final Goal goal;
  final int saved, left;

  /// How many times something can still be put aside, once a month. Null if there is no hurry, 0 if the day has passed.
  final int? months;

  bool get done => left == 0;
  double get share => goal.target <= 0 ? 1 : (saved / goal.target).clamp(0, 1);

  /// What has to be put aside each month, in whole birr.
  int? get monthly => done || months == null || months == 0 ? null : (left / months! / 100).ceil() * 100;

  static int _months(DateTime now, DateTime by) {
    final days = daysBetween(now, by);
    return days < 0 ? 0 : (days / 30.44).ceil().clamp(1, 1200);
  }
}

/// What the user plans: bills, goals, and what Lemad already told about them.
class Plan {
  Plan([Map<String, Object?>? j]) {
    void each(Object? all, void Function(String, Map<String, Object?>) f) {
      for (final MapEntry(:key, :value) in ((all as Map?) ?? const {}).entries) {
        try {
          f(key as String, (value as Map).cast());
        } on Object {
          // One that cannot be read is left out.
        }
      }
    }

    each(j?['bills'], (k, v) => bills[k] = Bill.fromJson(k, v));
    each(j?['goals'], (k, v) => goals[k] = Goal.fromJson(k, v));
    each(j?['hidden'], (k, v) => hidden[k] = v['name']! as String);
    told = {for (final MapEntry(:key, :value) in ((j?['told'] as Map?) ?? const {}).entries) '$key': '$value'};
  }
  final bills = <String, Bill>{};
  final goals = <String, Goal>{};

  /// What comes back each month and is no bill, with its name.
  final hidden = <String, String>{};

  /// The day of each bill that was last told about.
  Map<String, String> told = {};

  Map<String, Object?> toJson() => {
    'bills': {for (final b in bills.values) b.id: b.toJson()},
    'goals': {for (final g in goals.values) g.id: g.toJson()},
    'hidden': {
      for (final MapEntry(:key, :value) in hidden.entries) key: {'name': value},
    },
    'told': told,
  };
}

/// A folder that backups go to by themselves.
class Vault {
  const Vault({required this.folder, required this.name, this.days = 1, this.last, this.problem = false});

  /// How Android calls the folder, and its name.
  final String folder, name;

  /// How many days there are from one to the next.
  final int days;
  final DateTime? last;

  /// The last time it did not work.
  final bool problem;

  Vault copyWith({int? days, DateTime? last, bool? problem}) => Vault(
    folder: folder,
    name: name,
    days: days ?? this.days,
    last: last ?? this.last,
    problem: problem ?? this.problem,
  );
  Map<String, Object?> toJson() => {
    'folder': folder,
    'name': name,
    'days': days,
    if (last != null) 'last': last!.millisecondsSinceEpoch,
    if (problem) 'problem': true,
  };
  factory Vault.fromJson(Map<String, Object?> j) => Vault(
    folder: j['folder'] as String,
    name: j['name'] as String,
    days: (j['days'] as num? ?? 1).round(),
    last: j['last'] == null ? null : DateTime.fromMillisecondsSinceEpoch((j['last'] as num).round()),
    problem: j['problem'] == true,
  );
}
