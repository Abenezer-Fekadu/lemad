import 'dart:convert';

import 'package:lemad_engine/lemad_engine.dart';

/// What someone else spent, day by day and category by category. No names, no accounts and no messages.
class Person {
  const Person(this.id, this.name, this.sent, this.days);
  final String id, name;
  final DateTime sent;

  /// The amounts of a day by the name of the category.
  final Map<DateTime, Map<String, int>> days;

  Map<String, int> of(Month m) {
    final out = <String, int>{};
    for (final MapEntry(key: d, value: v) in days.entries) {
      if (m.has(d)) v.forEach((k, a) => out.update(k, (x) => x + a, ifAbsent: () => a));
    }
    return out;
  }

  Map<String, Object?> toJson() => {
    'v': 1,
    'id': id,
    'name': name,
    'sent': sent.millisecondsSinceEpoch,
    'days': {for (final e in days.entries) '${_number(e.key)}': e.value},
  };

  factory Person.fromJson(Map<String, Object?> j) {
    if ((j['v'] as num) > 1) throw FormatException(tr('This comes from a newer version of Lemad. Update yours first.'));
    final name = (j['name'] as String).trim();
    return Person(
      j['id'] as String,
      name.length > 40 ? name.substring(0, 40) : name,
      DateTime.fromMillisecondsSinceEpoch((j['sent'] as num).round()),
      {
        for (final e in (j['days'] as Map).cast<String, Object?>().entries)
          _zero.add(Duration(days: int.parse(e.key), hours: 12)).day0: {
            for (final x in (e.value as Map).cast<String, num>().entries)
              if (x.value > 0) x.key: x.value.round(),
          },
      },
    );
  }

  static const _mark = 'lemad1:';
  static final _zero = DateTime(2020);
  static int _number(DateTime d) => daysBetween(_zero, d);

  /// Text that can be sent through any app. It is not encrypted.
  String get code => '$_mark${base64Url.encode(utf8.encode(jsonEncode(toJson())))}';

  /// Finds the code in a message, whatever is written around it.
  static Person read(String text) {
    final m = RegExp('$_mark([A-Za-z0-9_=-]+)').firstMatch(text.replaceAll(RegExp(r'\s+(?=[A-Za-z0-9_=-]{40,})'), ''));
    if (m == null) throw FormatException(tr('There is no code of Lemad in it. Copy the whole message.'));
    try {
      return Person.fromJson((jsonDecode(utf8.decode(base64Url.decode(m[1]!))) as Map).cast());
    } on FormatException catch (e) {
      if (e.message.startsWith('This comes')) rethrow;
      throw FormatException(tr('The code is not whole. Copy the whole message.'));
    } on Object {
      throw FormatException(tr('The code is damaged. Ask for a new one.'));
    }
  }

  /// What is told of one's own spending: the last hundred days, and only of the chosen categories.
  factory Person.of(
    List<Txn> txns, {
    required String id,
    required String name,
    required DateTime now,
    required bool Function(Category) shares,
  }) {
    final days = <DateTime, Map<String, int>>{};
    for (final t in txns) {
      if (t.spent <= 0 || daysBetween(t.date, now) > 100) continue;
      for (final (c, n) in t.places) {
        if (shares(c)) (days[t.date.day0] ??= {}).update(c.name, (v) => v + n, ifAbsent: () => n);
      }
    }
    return Person(id, name, now, days);
  }
}

extension on DateTime {
  DateTime get day0 => DateTime(year, month, day);
}
