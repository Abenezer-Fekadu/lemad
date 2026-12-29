import 'dart:convert';
import 'dart:math';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:lemad_engine/lemad_engine.dart';

/// What a group is for.
enum GroupKind {
  /// Everyone puts in what they paid for the home, against one budget a month.
  budget,

  /// Who paid for the others, and who owes whom.
  costs,
}

/// Someone in a group. They need not have Lemad themselves.
class Member {
  const Member(this.id, this.name, this.at, {this.gone = false, this.here = false});
  final String id, name;

  /// When the name was given, or the member taken out.
  final DateTime at;
  final bool gone;

  /// Has Lemad, and is in the group with it.
  final bool here;

  Member copyWith({String? name, DateTime? at, bool? gone, bool? here}) =>
      Member(id, name ?? this.name, at ?? this.at, gone: gone ?? this.gone, here: here ?? this.here);
}

/// A payment that someone chose to put into the group, or money that one gave back to another.
class Shared {
  const Shared({
    required this.id,
    required this.title,
    required this.amount,
    required this.date,
    required this.by,
    required this.at,
    this.among = const [],
    this.category = '',
    this.icon = 'other',
    this.color = 0,
    this.editor = '',
    this.n = 0,
    this.back = false,
    this.gone = false,
  });
  final String id, title, category, icon;
  final int amount, color;

  /// Who paid.
  final String by;
  final DateTime date, at;

  /// Those it was for, in equal parts.
  final List<String> among;

  /// Who wrote it down like this, and the how-manieth change of theirs it was.
  final String editor;
  final int n;

  /// Money that settles what was owed.
  final bool back, gone;

  /// What falls to each. What cannot be divided goes to the first ones, so that every phone gets the same sums.
  Map<String, int> get parts {
    final all = {...among}.toList()..sort();
    if (all.isEmpty) return const {};
    final each = amount ~/ all.length, more = amount - each * all.length;
    return {for (final (i, m) in all.indexed) m: each + (i < more ? 1 : 0)};
  }

  Shared copyWith({
    String? title,
    int? amount,
    DateTime? date,
    String? by,
    List<String>? among,
    DateTime? at,
    String? editor,
    int? n,
    bool? gone,
  }) => Shared(
    id: id,
    title: title ?? this.title,
    amount: amount ?? this.amount,
    date: date ?? this.date,
    by: by ?? this.by,
    among: among ?? this.among,
    category: category,
    icon: icon,
    color: color,
    at: at ?? this.at,
    editor: editor ?? this.editor,
    n: n ?? this.n,
    back: back,
    gone: gone ?? this.gone,
  );

  /// Of two versions, every phone keeps the same one.
  bool beats(Shared o) =>
      at != o.at ? at.isAfter(o.at) : (editor != o.editor ? editor.compareTo(o.editor) > 0 : n > o.n);
}

/// Several people who share some of what they pay. There is no server: every phone keeps its own copy, and the codes
/// that they send each other bring the copies together. Of each part the newest counts, so it does not matter in which
/// order codes arrive, or whether one is taken in twice.
///
/// Everyone numbers their own changes. A code says which numbers it covers, so a phone knows when one is missing.
class Group {
  const Group({
    required this.id,
    required this.kind,
    required this.name,
    required this.icon,
    required this.at,
    this.budget,
    this.members = const {},
    this.items = const {},
    this.known = const {},
    this.me = '',
    this.links = const {},
    this.told = 0,
    this.whole = true,
    this.looked,
    this.sent,
  });
  final String id, name, icon;
  final GroupKind kind;

  /// When the name, the picture or the budget was last changed.
  final DateTime at;

  /// For a month.
  final int? budget;
  final Map<String, Member> members;
  final Map<String, Shared> items;

  /// The changes of each one that are here, as spans of numbers: after the first, up to the second.
  final Map<String, List<(int, int)>> known;

  // What follows is of this phone only, and is told to nobody.

  final String me;

  /// What was made from a transaction, by the id of the transaction.
  final Map<String, String> links;

  /// How many of one's own changes were sent.
  final int told;

  /// The next code has to have everything, as for someone new.
  final bool whole;

  /// When payments were last chosen, so that only later ones are offered.
  final DateTime? looked;
  final DateTime? sent;

  bool get splits => kind == GroupKind.costs;

  Group copyWith({
    String? name,
    String? icon,
    DateTime? at,
    int? Function()? budget,
    Map<String, Member>? members,
    Map<String, Shared>? items,
    Map<String, List<(int, int)>>? known,
    String? me,
    Map<String, String>? links,
    int? told,
    bool? whole,
    DateTime? looked,
    DateTime? sent,
  }) => Group(
    id: id,
    kind: kind,
    name: name ?? this.name,
    icon: icon ?? this.icon,
    at: at ?? this.at,
    budget: budget == null ? this.budget : budget(),
    members: members ?? this.members,
    items: items ?? this.items,
    known: known ?? this.known,
    me: me ?? this.me,
    links: links ?? this.links,
    told: told ?? this.told,
    whole: whole ?? this.whole,
    looked: looked ?? this.looked,
    sent: sent ?? this.sent,
  );

  /// Those who are in it now, oneself first.
  List<Member> get people => members.values.where((m) => !m.gone).toList()
    ..sort((a, b) {
      if ((a.id == me) != (b.id == me)) return a.id == me ? -1 : 1;
      final n = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      return n != 0 ? n : a.id.compareTo(b.id);
    });

  /// What counts, the newest first.
  List<Shared> get open => items.values.where((c) => !c.gone).toList()
    ..sort((a, b) {
      final d = b.date.compareTo(a.date), t = d != 0 ? d : b.at.compareTo(a.at);
      return t != 0 ? t : b.id.compareTo(a.id);
    });

  /// Whether someone did something in it, so that they cannot simply be taken out.
  bool uses(String member) => open.any((c) => c.by == member || c.among.contains(member));

  /// What each one is owed, or owes if it is below zero. Together it is always nothing.
  Map<String, int> get balances {
    final out = {for (final m in people) m.id: 0};
    for (final c in open) {
      if (c.parts.isEmpty) continue;
      out.update(c.by, (x) => x + c.amount, ifAbsent: () => c.amount);
      c.parts.forEach((m, n) => out.update(m, (x) => x - n, ifAbsent: () => -n));
    }
    return out;
  }

  /// Who pays whom so that nobody owes anything, in few payments.
  List<(String from, String to, int amount)> get settle {
    int most((String, int) a, (String, int) b) => b.$2 != a.$2 ? b.$2.compareTo(a.$2) : a.$1.compareTo(b.$1);
    final b = balances;
    final get = [
      for (final e in b.entries)
        if (e.value > 0) (e.key, e.value),
    ]..sort(most);
    final give = [
      for (final e in b.entries)
        if (e.value < 0) (e.key, -e.value),
    ]..sort(most);
    final out = <(String, String, int)>[];
    while (get.isNotEmpty && give.isNotEmpty) {
      final (to, a) = get.removeAt(0);
      final (from, o) = give.removeAt(0);
      final n = min(a, o);
      out.add((from, to, n));
      if (a > n) get.add((to, a - n));
      if (o > n) give.add((from, o - n));
      get.sort(most);
      give.sort(most);
    }
    return out;
  }

  /// The number of the last change that was made here.
  int get last => known[me]?.last.$2 ?? 0;
  int get waiting => items.values.where((x) => x.editor == me && x.n > told).length;

  /// Those of whom a code did not arrive.
  List<Member> get missing => [
    for (final e in known.entries)
      if (e.key != me && (e.value.length > 1 || e.value.first.$1 > 0)) ?members[e.key],
  ];

  /// Writes something down, or changes or removes it.
  Group put(Iterable<Shared> changes, DateTime now) {
    var n = last;
    final all = {...items};
    for (final x in changes) {
      final old = all[x.id];
      all[x.id] = x.copyWith(editor: me, n: ++n, at: after(now, old?.at));
    }
    return copyWith(items: all, known: _with(known, me, 0, n));
  }

  /// Now, but always later than what it replaces, whatever the clock of the other phone said.
  static DateTime after(DateTime now, DateTime? old) {
    final s = DateTime.fromMillisecondsSinceEpoch(now.millisecondsSinceEpoch ~/ 1000 * 1000);
    return old == null || s.isAfter(old) ? s : old.add(const Duration(seconds: 1));
  }

  static Map<String, List<(int, int)>> _with(Map<String, List<(int, int)>> to, String who, int a, int b) {
    if (b <= a) return to;
    final l = [...?to[who], (a, b)]..sort((x, y) => x.$1.compareTo(y.$1));
    final out = <(int, int)>[];
    for (final x in l) {
      if (out.isNotEmpty && x.$1 <= out.last.$2) {
        out.last = (out.last.$1, max(out.last.$2, x.$2));
      } else {
        out.add(x);
      }
    }
    return {...to, who: out};
  }

  /// This and what someone else sent, whichever is newer of each part.
  Group merge(Group o) {
    final m = {...members}, all = {...items};
    var spans = known, someone = false;
    for (final x in o.members.values) {
      final y = m[x.id];
      if (x.here && !(y?.here ?? false)) someone = true;
      final n = y == null || x.at.isAfter(y.at) ? x : y;
      m[x.id] = n.copyWith(here: x.here || (y?.here ?? false));
    }
    for (final x in o.items.values) {
      final y = all[x.id];
      if (y == null || x.beats(y)) all[x.id] = x;
    }
    for (final e in o.known.entries) {
      for (final (a, b) in e.value) {
        spans = _with(spans, e.key, a, b);
      }
    }
    final newer = o.at.isAfter(at);
    return copyWith(
      name: newer ? o.name : name,
      icon: newer ? o.icon : icon,
      budget: () => newer ? o.budget : budget,
      at: newer ? o.at : at,
      members: m,
      items: all,
      known: spans,
      // Someone new has none of what was sent before.
      whole: whole || someone && o.members.length > 1,
    );
  }

  /// How many payments [o] adds to this, or changes in it.
  int news(Group o) => o.items.values.where((x) => items[x.id] == null ? !x.gone : x.beats(items[x.id]!)).length;

  // ---- kept

  Map<String, Object?> toJson() => {
    'all': _wire(items.values, known),
    'me': me,
    if (links.isNotEmpty) 'links': links,
    'told': told,
    'whole': whole,
    if (looked != null) 'looked': looked!.millisecondsSinceEpoch,
    if (sent != null) 'sent': sent!.millisecondsSinceEpoch,
  };

  factory Group.fromJson(Map<String, Object?> j) {
    DateTime? at(Object? n) => n == null ? null : DateTime.fromMillisecondsSinceEpoch((n as num).round());
    return Group._read(j['all']! as List).copyWith(
      me: j['me'] as String,
      links: (j['links'] as Map?)?.cast<String, String>(),
      told: (j['told'] as num? ?? 0).round(),
      whole: j['whole'] as bool?,
      looked: at(j['looked']),
      sent: at(j['sent']),
    );
  }

  /// The one shared budget of the versions before groups. Phones that knew each other get the same group.
  static Group? before(Map<String, Object?>? people, Map<String, Object?> settings) {
    final id = settings['shareId'] as String?;
    final others = ((people?['all'] as List?) ?? const []).cast<Map<Object?, Object?>>();
    if (id == null || others.isEmpty) return null;
    final members = {
      id: Member(id, settings['shareName'] as String? ?? '', _zero, here: true),
      for (final p in others) p['id'] as String: Member(p['id'] as String, p['name'] as String, _zero, here: true),
    };
    return Group(
      id: sha256.convert(utf8.encode((members.keys.toList()..sort()).join(' '))).toString().substring(0, 8),
      kind: GroupKind.budget,
      name: tr('Shared budget'),
      icon: 'home',
      at: _zero,
      budget: (settings['shareBudget'] as num?)?.round(),
      members: members,
      me: id,
    );
  }

  // ---- sent

  static final _zero = DateTime(2020);
  static final _start = DateTime.utc(2020);
  static int _seconds(DateTime d) => d.difference(_start).inSeconds;

  /// Short, as it has to fit into a message.
  List<Object?> _wire(Iterable<Shared> of, Map<String, List<(int, int)>> spans) {
    final cats = <String>[], table = <List<Object>>[];
    final who = members.keys.toList()..sort();
    int person(String id) {
      if (!who.contains(id)) who.add(id);
      return who.indexOf(id);
    }

    int category(Shared x) {
      final k = '${x.category}\n${x.icon}\n${x.color}';
      if (!cats.contains(k)) {
        cats.add(k);
        table.add([x.category, x.icon, x.color]);
      }
      return cats.indexOf(k);
    }

    final list = [...of]..sort((a, b) => a.id.compareTo(b.id));
    final written = [
      for (final x in list)
        [
          x.id,
          person(x.editor),
          x.n,
          _seconds(x.at),
          (x.gone ? 1 : 0) + (x.back ? 2 : 0),
          if (!x.gone) ...[
            x.title,
            x.amount,
            daysBetween(_zero, x.date),
            person(x.by),
            (x.among.map(person).toList()..sort()).join(','),
            category(x),
          ],
        ],
    ];
    final covers = [
      for (final id in spans.keys.toList()..sort())
        for (final (a, b) in spans[id]!) [person(id), a, b],
    ];
    return [
      id,
      kind.index,
      name,
      icon,
      budget,
      _seconds(at),
      who,
      [
        for (final m in members.values.toList()..sort((a, b) => a.id.compareTo(b.id)))
          [m.name, _seconds(m.at), (m.gone ? 1 : 0) + (m.here ? 2 : 0)],
      ],
      table,
      covers,
      written,
    ];
  }

  factory Group._read(List<Object?> j) {
    final far = DateTime.now().add(const Duration(days: 2));
    int number(Object? n) => (n! as num).round();
    // A phone whose clock is years ahead would win forever.
    DateTime at(Object? n) {
      final d = _start.add(Duration(seconds: number(n))).toLocal();
      return d.isAfter(far) ? DateTime.fromMillisecondsSinceEpoch(far.millisecondsSinceEpoch ~/ 1000 * 1000) : d;
    }

    String text(Object? s, [int most = 60]) {
      final t = (s! as String).trim();
      return t.length > most ? t.substring(0, most) : t;
    }

    int sum(Object? n) {
      final v = number(n);
      if (v < 0 || v > 1000000000000) throw const FormatException();
      return v;
    }

    final who = (j[6]! as List).cast<String>(), table = (j[8]! as List).cast<List<Object?>>();
    var known = const <String, List<(int, int)>>{};
    for (final x in (j[9]! as List).cast<List<Object?>>()) {
      known = _with(known, who[number(x[0])], max(0, number(x[1])), number(x[2]));
    }
    return Group(
      id: j[0]! as String,
      kind: GroupKind.values[number(j[1])],
      name: text(j[2]),
      icon: j[3]! as String,
      budget: j[4] == null ? null : sum(j[4]),
      at: at(j[5]),
      known: known,
      members: {
        for (final (i, x) in (j[7]! as List).cast<List<Object?>>().indexed)
          who[i]: Member(who[i], text(x[0], 40), at(x[1]), gone: number(x[2]).isOdd, here: number(x[2]) & 2 > 0),
      },
      items: {
        for (final x in (j[10]! as List).cast<List<Object?>>())
          x[0]! as String: number(x[4]).isOdd
              ? Shared(
                  id: x[0]! as String,
                  editor: who[number(x[1])],
                  n: number(x[2]),
                  at: at(x[3]),
                  gone: true,
                  title: '',
                  amount: 0,
                  date: _zero,
                  by: '',
                )
              : Shared(
                  id: x[0]! as String,
                  editor: who[number(x[1])],
                  n: number(x[2]),
                  at: at(x[3]),
                  back: number(x[4]) & 2 > 0,
                  title: text(x[5]),
                  amount: sum(x[6]),
                  date: DateTime(2020, 1, 1 + number(x[7])),
                  by: who[number(x[8])],
                  among: [
                    for (final i in (x[9]! as String).split(','))
                      if (i.isNotEmpty) who[int.parse(i)],
                  ],
                  category: text(table[number(x[10])][0]),
                  icon: table[number(x[10])][1]! as String,
                  color: number(table[number(x[10])][2]).clamp(0, 7),
                ),
      },
    );
  }

  static const site = 'https://lemad.vercel.app/g';
  static String _pack(Object? j) =>
      base64Url.encode(const ZLibEncoder().encode(utf8.encode(jsonEncode(j)), level: 9)).replaceAll('=', '');

  /// The links that bring others up to date. Mostly all of the group fits into one, and then everything is in it, so
  /// that nothing can be missed. Of a larger one, only one's own changes since the last code are sent, unless [all] is
  /// asked for. Messengers cut long messages and links, so what is too much for one link goes into several. Each can
  /// be opened alone, and in any order.
  List<String> codes({bool all = false, int most = 2400}) {
    final full = _split(items.values, known, most);
    if (full.length == 1 || all || whole || waiting == 0) return full;
    return _split(items.values.where((x) => x.editor == me && x.n > told), {
      me: [(told, last)],
    }, most);
  }

  List<String> _split(Iterable<Shared> of, Map<String, List<(int, int)>> spans, int most) {
    final out = <String>[];
    var part = <Shared>[], covers = <String, List<(int, int)>>{};
    String link() => '$site#2.${_pack(_wire(part, covers))}';
    for (final MapEntry(key: who, value: l) in spans.entries) {
      for (final (a, b) in l) {
        var from = a;
        final own = of.where((x) => x.editor == who && x.n > a && x.n <= b).toList()
          ..sort((x, y) => x.n.compareTo(y.n));
        for (final x in own) {
          part.add(x);
          if (part.length > 1 && link().length > most) {
            part.removeLast();
            covers = _with(covers, who, from, x.n - 1);
            out.add(link());
            part = [x];
            covers = {};
            from = x.n - 1;
          }
        }
        covers = _with(covers, who, from, b);
      }
    }
    return out..add(link());
  }

  static final _find = RegExp(r'g#2\.([A-Za-z0-9_-]+)');

  /// Whether there is a group in a text.
  static bool within(String text) => _find.hasMatch(text);

  /// The group in a message, whatever is written around it. A message may have several parts of one.
  static Group read(String text) {
    final all = _find.allMatches(text).toList();
    if (all.isEmpty) {
      throw FormatException(
        text.contains('lemad1:')
            ? tr('This code is from an older Lemad. Ask them to update it, and to send a new one.')
            : tr('There is no code of Lemad in it. Copy the whole message.'),
      );
    }
    try {
      Group? g;
      for (final m in all) {
        final s = m[1]!;
        final plain = const ZLibDecoder().decodeBytes(base64Url.decode(s.padRight((s.length + 3) ~/ 4 * 4, '=')));
        final x = Group._read(jsonDecode(utf8.decode(plain)) as List);
        g = g == null || g.id != x.id ? x : g.merge(x);
      }
      return g!;
    } on Object {
      throw FormatException(tr('The code is not whole. Copy the whole message.'));
    }
  }

  static String newId([int bytes = 5]) {
    final r = Random.secure();
    return base64Url.encode([for (var i = 0; i < bytes; i++) r.nextInt(256)]).replaceAll('=', '');
  }
}
