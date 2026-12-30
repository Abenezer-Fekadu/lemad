import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' hide Category;
import 'package:flutter/services.dart';
import 'package:lemad_engine/lemad_engine.dart';

import '../platform/native.dart';
import 'groups.dart';
import 'pin.dart';
import 'plan.dart';
import 'sealed.dart';
import 'settings.dart';
import 'store.dart';
import 'store_memory.dart';

/// A message and what was made of it.
class Msg {
  Msg({
    required this.id,
    required this.sender,
    required this.body,
    required this.date,
    required this.status,
    this.source = 'inbox',
    this.bank,
    this.reason,
    this.parsed,
    this.edits = const Edits(),
    this.decided = false,
  });

  final String id, body, source;
  String sender;
  final DateTime date;
  Status status;
  String? bank, reason;
  Parsed? parsed;
  Edits edits;

  /// The user said what it is. Reading it again does not change that.
  bool decided;

  bool get manual => source == 'manual';

  Doc toJson() => {
    'sender': sender,
    'body': body,
    'date': date.millisecondsSinceEpoch,
    'source': source,
    'status': status.name,
    if (bank != null) 'bank': bank,
    if (reason != null) 'reason': reason,
    if (parsed != null) 'parsed': parsed!.toJson(),
    if (!edits.isEmpty) 'edits': edits.toJson(),
    if (decided) 'decided': true,
  };

  factory Msg.fromJson(String id, Doc j) => Msg(
    id: id,
    sender: j['sender'] as String,
    body: j['body'] as String,
    date: DateTime.fromMillisecondsSinceEpoch((j['date'] as num).round()),
    source: j['source'] as String? ?? 'inbox',
    status: Status.values.firstWhere((s) => s.name == j['status'], orElse: () => Status.review),
    bank: j['bank'] as String?,
    reason: j['reason'] as String?,
    parsed: j['parsed'] == null ? null : Parsed.fromJson((j['parsed'] as Map).cast()),
    edits: j['edits'] == null ? const Edits() : Edits.fromJson((j['edits'] as Map).cast()),
    decided: j['decided'] as bool? ?? false,
  );
}

class AccountMeta {
  const AccountMeta({
    this.name,
    this.number,
    this.color,
    this.counted = true,
    this.state,
    this.into,
    this.apart = false,
  });

  /// [number] is the whole of it, as the user wrote it: messages only show the end.
  final String? name, number;
  final int? color;

  /// Whether its balance is part of the total.
  final bool counted;

  /// 'closed' if it is only of the past, 'foreign' if it is of someone else.
  final String? state;

  /// The account that this number is as well, and whether Lemad may find that out by itself.
  final String? into;
  final bool apart;

  AccountMeta copyWith({
    Object? name = _keep,
    Object? number = _keep,
    Object? color = _keep,
    bool? counted,
    Object? state = _keep,
    Object? into = _keep,
    bool? apart,
  }) => AccountMeta(
    name: name == _keep ? this.name : name as String?,
    number: number == _keep ? this.number : number as String?,
    color: color == _keep ? this.color : color as int?,
    counted: counted ?? this.counted,
    state: state == _keep ? this.state : state as String?,
    into: into == _keep ? this.into : into as String?,
    apart: apart ?? this.apart,
  );
  static const _keep = Object();

  Doc toJson() => {
    if (name != null) 'name': name,
    if (number != null) 'number': number,
    if (color != null) 'color': color,
    'counted': counted,
    if (state != null) 'state': state,
    if (into != null) 'into': into,
    if (apart) 'apart': true,
  };
  factory AccountMeta.fromJson(Doc j) => AccountMeta(
    name: j['name'] as String?,
    number: j['number'] as String?,
    color: (j['color'] as num?)?.round(),
    counted: j['counted'] as bool? ?? true,
    state: j['state'] as String?,
    into: j['into'] as String?,
    apart: j['apart'] as bool? ?? false,
  );
}

/// Something that happened to the extractors, to look back at.
class Event {
  const Event(this.date, this.kind, this.title, this.text, {this.extractor});
  final DateTime date;
  final String kind, title, text;
  final String? extractor;
  Doc toJson() => {
    'date': date.millisecondsSinceEpoch,
    'kind': kind,
    'title': title,
    'text': text,
    if (extractor != null) 'extractor': extractor,
  };
  factory Event.fromJson(Doc j) => Event(
    DateTime.fromMillisecondsSinceEpoch((j['date'] as num).round()),
    j['kind'] as String,
    j['title'] as String,
    j['text'] as String,
    extractor: j['extractor'] as String?,
  );
}

/// How far a scan is, and what it found.
/// What came of reading everything anew.
class Redo {
  const Redo({
    required this.messages,
    required this.found,
    required this.before,
    required this.after,
    required this.open,
    required this.formats,
  });

  /// How many were read, how many of them the app did not have, and the transactions before and after.
  final int messages, found, before, after;

  /// How many are still to look at, and how many extractors there are now.
  final int open, formats;
}

class Scan {
  int done = 0, total = 0, transactions = 0, ignored = 0, review = 0, learned = 0;
  final banks = <String, int>{};
  bool finished = false;
}

const cashBank = Bank(id: 'cash', name: 'Cash', wallet: true, color: 0xff6b7a72);

class AppModel extends ChangeNotifier {
  AppModel(this._store, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  Store _store;
  final DateTime Function() _clock;
  DateTime get now => _clock();

  Settings settings = Settings();
  Engine engine = Engine();
  Ledger ledger = Ledger.empty;
  final messages = <String, Msg>{};
  List<Category> categories = [...defaultCategories];
  List<NameRule> rules = [];
  Map<String, AccountMeta> accounts = {};
  List<Event> events = [];
  int packVersion = 0;
  Scan? scan;
  var _byPrint = <String, List<String>>{};
  Future<void> _queue = Future.value();

  /// What the device last allowed, as far as is known.
  bool inboxAllowed = false;

  // ---- loading

  static Future<AppModel> open() async {
    final m = AppModel(await Store.open());
    await m.load();
    return m;
  }

  Future<void> load() async {
    final meta = await _store.all(C.meta);
    settings = Settings(meta['settings']);
    groups = {};
    for (final g in (meta['groups']?['all'] as List?) ?? const []) {
      try {
        final x = Group.fromJson((g as Map).cast());
        groups[x.id] = x;
      } on Object {
        // One that cannot be read is left out.
      }
    }
    if (meta['groups'] == null) {
      try {
        if (Group.before(meta['people'], meta['settings'] ?? const {}) case final g?) groups[g.id] = g;
      } on Object {
        // Then there is none.
      }
    }
    plan = Plan(meta['plan']);
    vault = null;
    _sealer = null;
    if (meta['vault'] case final Doc v) {
      try {
        _sealer = Sealer.fromJson((v['key'] as Map).cast());
        vault = Vault.fromJson(v);
      } on Object {
        // It has to be set up again.
      }
    }
    _wrong = (meta['lock']?['wrong'] as num? ?? 0).round();
    lockedUntil = DateTime.fromMillisecondsSinceEpoch((meta['lock']?['until'] as num? ?? 0).round());
    _pack = (jsonDecode(await rootBundle.loadString('assets/pack.json')) as Map).cast();
    var pack = Pack.fromJson(_pack);
    if (meta['pack'] case final Doc saved) {
      try {
        final p = Pack.fromJson(saved);
        // What was fetched last also counts at the same version: a format can be put right without a new number.
        if (p.version >= pack.version) {
          pack = p;
          _pack = saved;
        }
      } on Object {
        // The one that came with the app does.
      }
    }
    await _useEngine(pack);
    final cats = (await _store.all(C.categories)).values.map(Category.fromJson).toList();
    final known = {for (final c in cats) c.id: c};
    categories = [for (final c in defaultCategories) known.remove(c.id) ?? c, ...known.values];
    rules = (await _store.all(C.rules)).values.map(NameRule.fromJson).toList();
    accounts = (await _store.all(C.accounts)).map((k, v) => MapEntry(k, AccountMeta.fromJson(v)));
    events = (await _store.all(C.events)).values.map(Event.fromJson).toList()..sort((a, b) => b.date.compareTo(a.date));
    messages
      ..clear()
      ..addAll((await _store.all(C.messages)).map((k, v) => MapEntry(k, Msg.fromJson(k, v))));
    _gone = {
      for (final MapEntry(:key, :value) in (meta['gone'] ?? const {}).entries)
        key: {for (final d in value! as List) (d as num).round()},
    };
    _byPrint = {};
    for (final m in messages.values) {
      (_byPrint[fingerprint(m.sender, m.body)] ??= []).add(m.id);
    }
    // A new way of reading reads everything again, and forgets what was learned in the old one.
    final reader = meta['readerVersion']?['version'];
    if (reader != readerVersion) {
      if (messages.isNotEmpty) {
        engine.extractors = engine.extractors.where((e) => e.origin != Origin.learned).toList();
        await _readAgain((_) => true);
      }
      await _store.put(C.meta, {
        'readerVersion': {'version': readerVersion},
      });
    }
    // So does a new version of the pack, with the app or without.
    final before = meta['packVersion']?['version'];
    packVersion = pack.version;
    if (before != packVersion) {
      await _store.put(C.meta, {
        'packVersion': {'version': packVersion},
      });
      if (before != null && messages.isNotEmpty) await _readAgain((_) => true);
    }
    inboxAllowed = await Native.instance.canReadSms();
    _rebuild();
  }

  Future<void> _useEngine(Pack pack) async {
    final saved = (await _store.all(C.extractors)).values.map(Extractor.fromJson).toList();
    final off = {
      for (final e in saved)
        if (e.origin == Origin.pack && !e.enabled) e.key,
    };
    final own = saved.where((e) => e.origin != Origin.pack).toList();
    final banks = {
      for (final b in pack.banks) b.id: b,
      for (final b in (await _store.all(C.banks)).values.map(Bank.fromJson)) b.id: b,
    };
    engine = Engine(
      banks: [...banks.values, cashBank],
      extractors: [
        for (final e in pack.extractors)
          if (!own.any((o) => o.key == e.key)) off.contains(e.key) ? e.copyWith(enabled: false) : e,
        ...own,
      ],
      clock: _clock,
    );
  }

  void _rebuild() {
    ledger = Ledger.build(
      [
        for (final m in messages.values)
          if (m.status == Status.transaction && m.parsed != null && m.bank != null)
            Entry(
              id: m.id,
              bank: m.bank!,
              date: m.date,
              parsed: m.parsed!,
              body: m.body,
              sender: m.sender,
              edits: m.edits,
            ),
      ],
      banks: {
        for (final b in engine.banks)
          if (b.enabled) b.id: b,
      },
      categorizer: Categorizer(categories, rules),
      rules: AccountRules(
        into: {for (final MapEntry(:key, :value) in accounts.entries) key: ?value.into},
        apart: {
          for (final MapEntry(:key, :value) in accounts.entries)
            if (value.apart) key,
        },
        foreign: {
          for (final MapEntry(:key, :value) in accounts.entries)
            if (value.state == 'foreign') key,
        },
      ),
    );
    _reports.clear();
    _dues = null;
    _odd = null;
    notifyListeners();
  }

  // ---- looking

  final _reports = <Month, MonthReport>{};
  MonthReport report(Month m) => _reports[m] ??= MonthReport(m, ledger.txns);
  Month get thisMonth => Month.of(now, settings.calendar);
  Month monthOf(DateTime d) => Month.of(d, settings.calendar);
  Month get firstMonth => ledger.txns.isEmpty ? thisMonth : monthOf(ledger.txns.last.date);

  List<Account> _accountsThat(bool Function(AccountMeta) f) =>
      ledger.accounts.where((a) => (a.balance != null || a.txns.isNotEmpty) && f(metaOf(a))).toList();
  List<Account> get openAccounts => _accountsThat((x) => x.state == null);

  /// Closed, or of someone else.
  List<Account> get awayAccounts => _accountsThat((x) => x.state != null);

  /// What the user said about it, maybe while it still went by another of its numbers.
  AccountMeta metaOf(Account a) =>
      accounts[a.id] ??
      [for (final p in a.parts) ?accounts[p.id]].where((x) => x.into == null).firstOrNull ??
      const AccountMeta();
  bool counted(Account a) => metaOf(a).counted;
  String nameOf(Account a) {
    final x = metaOf(a);
    return x.name ?? (x.number == null ? a.label : '${a.bank.label} ·· ${accountKey(x.number) ?? x.number}');
  }

  /// The end of its number, "·· 4821".
  String? numberOf(Account a) {
    final n = accountKey(metaOf(a).number) ?? a.number;
    return n == null ? null : '·· $n';
  }

  int colorOf(Account a) => metaOf(a).color ?? a.bank.color;
  int get total => openAccounts.where(counted).fold(0, (s, a) => s + (a.balance ?? 0));
  List<Msg> get toReview =>
      messages.values.where((m) => m.status == Status.review && !m.decided).toList()
        ..sort((a, b) => b.date.compareTo(a.date));
  Category category(String id) => categories.firstWhere((c) => c.id == id, orElse: () => categories.last);
  Txn? txn(String id) => ledger.txns.where((t) => t.id == id).firstOrNull;

  static String digits(int santim, {bool cents = true}) {
    final n = santim.abs();
    final whole = '${n ~/ 100}'.replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');
    return cents
        ? '$whole.${'${n % 100}'.padLeft(2, '0')}'
        : '${(n / 100).round()}'.replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');
  }

  /// "ETB 1,234.50", or dots if amounts are hidden.
  /// Without the cents if there are none, for a sentence.
  String short(int santim) => money(santim, cents: santim % 100 != 0);

  String money(int santim, {bool sign = false, bool? cents, bool unit = true}) {
    final u = unit ? '${settings.currency}\u00a0' : '';
    final s = santim < 0 ? '−' : (sign && santim > 0 ? '+' : '');
    if (settings.hideAmounts) return '$s$u••••';
    return '$s$u${digits(santim, cents: cents ?? settings.cents)}';
  }

  /// "12.9K", for the axis of a chart.
  String brief(int santim) {
    if (settings.hideAmounts) return '••';
    final n = santim.abs() / 100, s = santim < 0 ? '−' : '';
    String cut(double v) => v >= 100 || v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);
    if (n >= 999500) return '$s${cut(n / 1e6)}M';
    if (n >= 10000) return '$s${cut(n / 1000)}K';
    return '$s${n.round()}'.replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');
  }

  // ---- taking messages in

  /// One thing at a time: two scans at once would both take in the same message.
  Future<T> _inTurn<T>(Future<T> Function() work) {
    final r = _queue.then((_) => work());
    _queue = r.then((_) {}, onError: (_) {});
    return r;
  }

  bool _known(RawMessage m, String print) =>
      (_byPrint[print] ?? const []).any((id) => _near(messages[id]!.date, m.date)) ||
      (_gone[print] ?? const {}).any((d) => _near(DateTime.fromMillisecondsSinceEpoch(d), m.date));
  static bool _near(DateTime a, DateTime b) => a.difference(b).abs() < const Duration(days: 1);

  /// Takes in what is new among [raw]. [live] messages have just arrived, and are told about.
  Future<List<Msg>> ingest(List<RawMessage> raw, {String source = 'inbox', bool live = false, bool show = false}) =>
      _inTurn(() async {
        final s = Scan()..total = raw.length;
        if (show) {
          scan = s;
          notifyListeners();
        }
        final all = [...raw]..sort((a, b) => a.date.compareTo(b.date));
        final fresh = <Msg>[];
        final news = <Event>[];
        final clock = Stopwatch()..start();
        for (var r in all) {
          s.done++;
          if (r.sender.isEmpty) {
            if (bankOfBody(r.body, engine.banks) case final b? when b.senders.isNotEmpty) {
              r = RawMessage(sender: b.senders.first, body: r.body, date: r.date);
            }
          }
          final print = fingerprint(r.sender, r.body);
          if (r.body.trim().isEmpty || _known(r, print)) continue;
          final o = engine.process(r);
          // What people write is none of Lemad's business. Neither is what a stranger writes, unless it moves money.
          if (o.status == Status.unknown && o.parsed == null && o.reason != 'no sender') {
            s.ignored++;
            continue;
          }
          final id = messages.containsKey(print) ? '$print-${r.date.millisecondsSinceEpoch}' : print;
          final m = Msg(
            id: id,
            sender: r.sender,
            body: r.body,
            date: r.date,
            source: source,
            status: o.status,
            bank: o.bank?.id,
            reason: o.reason,
            parsed: o.parsed,
          );
          if (o.learned != null) s.learned++;
          news.addAll(_eventsOf(o));
          switch (o.status) {
            case Status.transaction:
              s.transactions++;
              s.banks.update(o.bank!.label, (n) => n + 1, ifAbsent: () => 1);
            case Status.review:
              s.review++;
            case Status.ignored || Status.unknown:
              s.ignored++;
          }
          messages[id] = m;
          (_byPrint[print] ??= []).add(id);
          fresh.add(m);
          if (clock.elapsedMilliseconds > 24) {
            // Leaves the screen its frame.
            if (show) notifyListeners();
            await Future<void>.delayed(Duration.zero);
            clock.reset();
          }
        }
        final before = ledger;
        if (fresh.isNotEmpty) {
          await _store.put(C.messages, {for (final m in fresh) m.id: m.toJson()});
          await _saveEngine();
          await _addEvents(news);
        }
        s.finished = true;
        _rebuild();
        if (live) await _tell(fresh, news, before);
        return fresh;
      });

  List<Event> _eventsOf(Outcome o) => [
    if (o.newBank != null)
      Event(
        now,
        'bank',
        tr('Found {0}', [o.newBank!.name]),
        tr('Its messages are read from now on. You can turn it off under Manage.'),
      ),
    if (o.learned != null)
      Event(
        now,
        o.replaced == null ? 'new' : 'changed',
        o.replaced == null
            ? tr('New kind of message from {0}', [o.bank!.label])
            : tr('{0} changed a message', [o.bank!.label]),
        tr('{0}An extractor for it was written, and it works.', [
          o.learned!.note == null ? '' : '${o.learned!.note}. ',
        ]),
        extractor: o.learned!.key,
      ),
  ];

  Future<void> _addEvents(List<Event> l) async {
    if (l.isEmpty) return;
    events = [...l.reversed, ...events];
    await _store.put(C.events, {for (final (i, e) in l.indexed) '${e.date.microsecondsSinceEpoch}-$i': e.toJson()});
  }

  Future<void> _saveEngine() async {
    final own = {
      for (final e in engine.extractors)
        if (e.origin != Origin.pack || !e.enabled) e.key: e.toJson(),
    };
    final old = (await _store.all(C.extractors)).keys.toSet();
    await _store.put(C.extractors, own);
    await _store.delete(C.extractors, old.difference(own.keys.toSet()));
    await _store.put(C.banks, {
      for (final b in engine.banks)
        if (b.discovered) b.id: b.toJson(),
    });
  }

  /// Messages that Android handed over as they came.
  Future<void> takeArrived() async {
    if (settings.demo) return;
    final raw = await Native.instance.drain();
    if (raw.isNotEmpty) await ingest(raw, live: true);
  }

  /// What Android asks for, whether or not there is a screen. Each of these can come twice, and does no harm then.
  Future<void> work(String task) async {
    if (!settings.onboarded || settings.demo) return;
    await takeActs();
    await takeArrived();
    if (task == 'messages') return showWidget();
    await catchUp(live: true);
    if (task == 'day' && await Native.instance.dayDue()) await tellDay();
    await backUp();
    await showWidget();
  }

  /// Looks through the inbox for what was missed, or through all of it the first time.
  /// With [live], what is found is told about as if it had just come: no one is looking at the app.
  Future<void> catchUp({bool everything = false, bool show = false, bool live = false}) async {
    if (settings.demo) return;
    inboxAllowed = await Native.instance.canReadSms();
    if (!inboxAllowed) return;
    final last = (await _store.all(C.meta))['inbox']?['date'] as num?;
    final since = everything || last == null
        ? DateTime.fromMillisecondsSinceEpoch(0)
        : DateTime.fromMillisecondsSinceEpoch(last.round()).subtract(const Duration(days: 2));
    final start = now;
    final raw = await Native.instance.readInbox(since);
    final found = await ingest(raw, show: show, live: live);
    if (!live && !everything && last != null) {
      // Those that Android should have handed over. The newest may just be on their way.
      final n = found
          .where((m) => m.status == Status.transaction && start.difference(m.date) > const Duration(minutes: 3))
          .length;
      if (n > 0) await save((s) => s.missed += n);
    }
    await _store.put(C.meta, {
      'inbox': {'date': start.millisecondsSinceEpoch},
    });
  }

  /// Text from elsewhere: pasted, shared, or a file.
  Future<List<Msg>> importText(String text) => ingest(
    readMessages(text, banks: engine.banks, now: now),
    source: 'import',
    show: false,
  );

  Future<void> _readAgain(bool Function(Msg) which) async {
    final docs = <String, Doc>{};
    final clock = Stopwatch()..start();
    final all = messages.values.where((m) => !m.manual && !m.decided && which(m)).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    for (final m in all) {
      final o = engine.process(RawMessage(sender: m.sender, body: m.body, date: m.date));
      m
        ..status = o.status
        ..bank = o.bank?.id
        ..reason = o.reason
        ..parsed = o.parsed;
      docs[m.id] = m.toJson();
      if (clock.elapsedMilliseconds > 24) {
        await Future<void>.delayed(Duration.zero);
        clock.reset();
      }
    }
    await _store.put(C.messages, docs);
    await _saveEngine();
  }

  /// Forgets the extractors that were learned, and reads every message again.
  Future<void> relearn() => _inTurn(() async {
    engine.extractors = engine.extractors.where((e) => e.origin != Origin.learned).toList();
    await _readAgain((_) => true);
    _rebuild();
  });

  // ---- telling

  static int _id(String s) => s.hashCode & 0x3fffffff | 0x100;

  (String, String) describeTxn(Txn t) {
    final n = t.incoming ? money(t.p.amount, sign: true) : money(-t.p.amount);
    return (
      '$n · ${t.title}',
      [
        t.own ? tr('Between your accounts') : t.category.label,
        nameOf(t.account),
        if (t.fees > 0 && t.p.kind != Kind.fee) tr('fee {0}', [money(t.fees)]),
        if (t.p.balance != null) tr('balance {0}', [money(t.p.balance!)]),
      ].join(' · '),
    );
  }

  /// Shows a transaction as a notification, with what can be done about it. [quiet] is for one that was changed there.
  Future<void> tellTxn(Txn t, {bool quiet = false}) {
    final (title, body) = describeTxn(t);
    final today = Totals();
    ledger.txns.where((x) => dayOf(x.date) == dayOf(t.date)).forEach(today.add);
    final odd = settings.notifyUnusual ? unusual(t, ledger.txns)?.text(t, (n) => money(n, cents: false)) : null;
    String act(String what, [Doc more = const {}]) => jsonEncode({'do': what, 'txn': t.id, ...more});
    return Native.instance.notify(
      id: _id(t.id),
      channel: 'transactions',
      title: title,
      body: odd ?? body,
      more: [
        ?odd,
        t.own ? tr('Between your accounts') : t.category.label,
        nameOf(t.account),
        if (t.fees > 0 && t.p.kind != Kind.fee) tr('Fee {0}', [money(t.fees)]),
        if (t.p.balance != null) tr('Balance {0}', [money(t.p.balance!)]),
        if (t.note != null) tr('Note: {0}', [t.note]),
        if (!t.incoming && today.spent > 0 && dayOf(t.date) == dayOf(now)) tr('Spent today: {0}', [money(today.spent)]),
      ].join('\n'),
      payload: 'txn:${t.id}',
      bank: t.account.bank.id,
      when: t.date,
      quiet: quiet,
      actions: [
        if (!t.own)
          if (_vague.contains(t.category.id))
            for (final c in likely(t)) NoteAction(c.label, act: act('category', {'to': c.id}))
          else
            NoteAction.open(tr('Change category'), 'category:${t.id}'),
        NoteAction(
          t.note == null ? tr('Add a note') : tr('Change the note'),
          act: act('note'),
          hint: tr('What was it for?'),
        ),
      ],
    );
  }

  /// Categories that say little, so a better one is offered.
  static const _vague = {'other-out', 'people', 'other-in', 'received'};

  /// The two categories that [t] most likely belongs in: what was chosen for this name before, then what is used most.
  List<Category> likely(Txn t) {
    final side = t.incoming ? Side.income : Side.expense;
    final score = <String, int>{
      if (side == Side.expense) ...{'food': 2, 'transport': 1} else ...{'salary': 2, 'business': 1},
    };
    for (final x in ledger.txns) {
      if (x.id == t.id || x.own || x.incoming != t.incoming) continue;
      final same = t.party != null && nameKey(x.party) == nameKey(t.party);
      score.update(x.category.id, (n) => n + (same ? 1000 : 3), ifAbsent: () => same ? 1000 : 3);
    }
    const never = {..._vague, 'cash', 'fees', 'loan-out', 'loan-in', 'deposit', 'interest', 'refund'};
    final fit = categories.where((c) => c.side == side && !never.contains(c.id)).toList();
    final order = {for (final (i, c) in fit.indexed) c.id: (score[c.id] ?? 0) * 100 - i};
    fit.sort((a, b) => order[b.id]!.compareTo(order[a.id]!));
    return fit.take(2).toList();
  }

  /// Does what was pressed in notifications, and shows there that it is done.
  Future<void> takeActs() async {
    if (settings.demo) return;
    for (final (act, text) in await Native.instance.drainActs()) {
      try {
        await doAct((jsonDecode(act) as Map).cast(), text);
      } on Object catch (e) {
        debugPrint('$e');
      }
    }
  }

  @visibleForTesting
  Future<void> doAct(Doc act, String text) async {
    if (act['do'] == 'dismiss') {
      final m = messages[act['msg']];
      if (m == null) return;
      if (m.status == Status.review) await decide(m, null);
      return Native.instance.cancel(_id(m.id));
    }
    final id = '${act['txn']}', t = txn(id);
    if (t == null) return Native.instance.cancel(_id(id));
    final e = t.entry.edits;
    switch (act['do']) {
      case 'category' when categories.any((c) => c.id == act['to']):
        await categorize(t, act['to'] as String);
      case 'note' when text.trim().isNotEmpty:
        await edit(id, e.copyWith(note: text.trim()));
    }
    // Android waits for this after a note was written.
    if (txn(id) case final t?) await tellTxn(t, quiet: true);
  }

  Future<void> _tell(List<Msg> fresh, List<Event> news, Ledger before) async {
    final n = Native.instance;
    // What is found late is told late, but not days after.
    fresh = fresh.where((m) => now.difference(m.date) < const Duration(days: 1)).toList();
    final ids = {for (final m in fresh) m.id};
    // The newest last, so that it is on top.
    for (final t in ledger.txns.where((t) => ids.contains(t.id) && !t.account.foreign).toList().reversed) {
      if (settings.notifyTransactions || settings.notifyUnusual && unusual(t, ledger.txns) != null) await tellTxn(t);
    }
    if (settings.notifyFormats) {
      for (final e in news) {
        await n.notify(id: _id(e.title), channel: 'extractors', title: e.title, body: e.text, payload: 'extractors');
      }
      for (final m in fresh.where((m) => m.status == Status.review)) {
        await n.notify(
          id: _id(m.id),
          channel: 'extractors',
          title: tr('A message from {0} needs a look', [m.sender]),
          body: tr('It may be a transaction, but Lemad is not sure.'),
          payload: 'review',
          when: m.date,
          actions: [
            NoteAction.open(tr('Have a look'), 'review'),
            NoteAction(tr('It is nothing'), act: jsonEncode({'do': 'dismiss', 'msg': m.id})),
          ],
        );
      }
    }
    if (settings.notifyBudgets) {
      for (final (title, body) in budgetNews(before)) {
        await n.notify(id: _id(title), channel: 'budgets', title: title, body: body, payload: 'budgets');
      }
    }
  }

  /// Budgets that passed 80% or 100% since [before].
  List<(String, String)> budgetNews(Ledger before) {
    final m = thisMonth;
    final was = MonthReport(m, before.txns), i = report(m);
    final out = <(String, String)>[];
    void check(String name, int? budget, int a, int b) {
      if (budget == null || budget <= 0) return;
      for (final (share, text) in [(100, tr('is used up')), (80, tr('is almost used up'))]) {
        if (a * 100 < budget * share && b * 100 >= budget * share) {
          out.add(('$name $text', tr('{0} of {1} spent in {2}.', [money(b), money(budget), m.name])));
          return;
        }
      }
    }

    Map<String, int> by(MonthReport r) => {for (final s in r.categories(Side.expense)) s.of.id: s.amount};
    final x = by(was), y = by(i);
    check(tr('Your budget'), settings.budget, was.totals.spent, i.totals.spent);
    for (final c in categories) {
      check(tr('The budget for {0}', [c.label]), c.budget, x[c.id] ?? 0, y[c.id] ?? 0);
    }
    return out;
  }

  /// The day in a title, a line, and what else there is to say about it.
  (String, String, String) daySummary(DateTime day) {
    final all = ledger.txns.where((x) => dayOf(x.date) == dayOf(day)).toList();
    final t = Totals(), before = Totals();
    all.forEach(t.add);
    final yesterday = dayOf(DateTime(day.year, day.month, day.day - 1));
    ledger.txns.where((x) => dayOf(x.date) == yesterday).forEach(before.add);
    final line = [
      if (all.isEmpty)
        tr('Nothing came in and nothing went out.')
      else
        tr('{0} transaction{1}', [all.length, all.length == 1 ? '' : 's']),
      if (t.earned > 0) tr('{0} came in', [money(t.earned)]),
      if (t.fees > 0) tr('{0} in fees', [money(t.fees)]),
    ].join(' · ');
    final by = <String, int>{};
    for (final x in all) {
      if (x.incoming) continue;
      for (final (c, a) in x.places) {
        by.update(c.label, (n) => n + a, ifAbsent: () => a);
      }
    }
    final top = by.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final month = report(monthOf(day)).totals.spent;
    return (
      t.spent == 0 ? tr('Nothing spent today') : tr('Spent today: {0}', [money(t.spent)]),
      line,
      [
        line,
        for (final x in top.take(3)) '${x.key}: ${money(x.value)}',
        if (top.length > 3) tr('{0} more: {1}', [top.length - 3, money(top.skip(3).fold(0, (s, x) => s + x.value))]),
        if (before.spent > 0) tr('Yesterday: {0}', [money(before.spent)]),
        tr('This month: {0}', [money(month)]),
        if (settings.budget case final b? when b > month) tr('Left of your budget: {0}', [money(b - month)]),
      ].join('\n'),
    );
  }

  /// Shows what was spent today. The alarm does it once a day, and with [again] so does a button.
  Future<void> tellDay({bool again = false}) async {
    if (!again) {
      await Native.instance.dayTold();
      await tellBills();
    }
    if (!settings.notifyDaily && !again) return;
    final (title, body, more) = daySummary(now);
    await Native.instance.notify(
      id: 2,
      channel: 'daily',
      title: title,
      body: body,
      more: more,
      payload: 'day',
      actions: [
        NoteAction.open(tr('See the day'), 'day'),
        // The only spending that no bank writes about.
        NoteAction.open(tr('Add cash'), 'cash'),
      ],
    );
  }

  /// What the widget on the home screen of the phone says, in words that are ready to be shown.
  Map<String, Object?> get widget {
    final hide = settings.hideAmounts || settings.locked && !settings.widgetAmounts;
    String sum(int n) => hide ? '${settings.currency}\u00a0••••' : money(n, cents: false);
    final today = Totals(), month = report(thisMonth).totals.spent;
    ledger.txns.takeWhile((t) => !t.date.isBefore(dayOf(now))).forEach(today.add);
    final budget = settings.budget;
    return {
      'day': _date(now),
      'title': tr('Spent today'),
      'amount': sum(today.spent),
      // For the next day, until Lemad has looked at it.
      'zero': sum(0),
      'line': budget == null
          ? tr('This month: {0}', [sum(month)])
          : month > budget
          ? tr('{0} over your budget', [sum(month - budget)])
          : tr('{0} left in {1}', [sum(budget - month), thisMonth.name]),
      'share': budget == null || budget == 0 ? -1 : (month * 100 ~/ budget).clamp(0, 100),
      'over': budget != null && month > budget,
      'add': tr('Add cash'),
    };
  }

  String? _shown;
  Future<void> showWidget() async {
    if (!Native.android || settings.demo || !settings.onboarded) return;
    final w = widget, s = jsonEncode(w);
    if (s == _shown) return;
    _shown = s;
    await Native.instance.widget(w);
  }

  /// The alarm also looks for missed messages and updates, so it stays on without the summary.
  Future<void> applySchedule() => Native.instance.schedule(
    on: settings.onboarded && (settings.notifyDaily || Native.android),
    minute: settings.dailyMinute,
  );

  // ---- changing

  Future<void> save(void Function(Settings s) change) async {
    final cal = settings.calendar;
    change(settings);
    if (cal != settings.calendar) _reports.clear();
    _odd = null;
    notifyListeners();
    await _store.put(C.meta, {'settings': settings.toJson()});
  }

  // ---- planning

  Plan plan = Plan();
  Future<void> _savePlan() async {
    _dues = null;
    notifyListeners();
    await _store.put(C.meta, {'plan': plan.toJson()});
  }

  (DateTime, List<Due>)? _dues;

  /// What is to be paid, the next first.
  List<Due> get dues {
    final today = dayOf(now);
    if (_dues case (final d, final l) when d == today) return l;
    final l = bills(
      ledger.txns,
      own: [...plan.bills.values],
      hidden: {...plan.hidden.keys},
      now: now,
      category: category,
    );
    _dues = (today, l);
    return l;
  }

  Future<void> putBill(Bill b) {
    plan.bills[b.id] = b;
    return _savePlan();
  }

  Future<void> removeBill(Bill b) {
    plan.bills.remove(b.id);
    return _savePlan();
  }

  /// For what a bank does not write about, like cash.
  Future<void> payBill(Due d) => putBill(
    Bill(
      id: d.own!.id,
      name: d.own!.name,
      amount: d.own!.amount,
      first: d.own!.first,
      every: d.own!.every,
      category: d.own!.category,
      done: d.step + 1,
      paid: now,
    ),
  );

  /// Comes back each month, but is no bill. With false it is one again.
  Future<void> hideBill(String key, String name, {bool hide = true}) {
    hide ? plan.hidden[key] = name : plan.hidden.remove(key);
    return _savePlan();
  }

  /// Bills are told two days before, once for each time that they are due.
  static const billDays = 2;
  Future<void> tellBills() async {
    if (!settings.notifyBills || settings.demo) return;
    final soon = [
      for (final d in dues)
        if (d.days(now) case final n when n >= 0 && n <= billDays)
          if (plan.told[d.key] != _date(d.next)) d,
    ];
    if (soon.isEmpty) return;
    for (final d in soon) {
      plan.told[d.key] = _date(d.next);
    }
    await _savePlan();
    String line(Due d) => '${d.name}: ${money(d.amount, cents: false)}, ${untilDay(d.next)}';
    await Native.instance.notify(
      id: 4,
      channel: 'budgets',
      title: soon.length == 1
          ? tr('{0} is due {1}', [soon.single.name, untilDay(soon.single.next)])
          : tr('{0} bills are due soon', [soon.length]),
      body: soon.length == 1 ? money(soon.single.amount, cents: false) : soon.map((d) => d.name).join(', '),
      more: soon.length == 1 ? null : soon.map(line).join('\n'),
      payload: 'bills',
    );
  }

  static String _date(DateTime d) => d.toIso8601String().substring(0, 10);

  /// "today", "in 3 days", or "2 days late".
  String untilDay(DateTime d) {
    final n = daysBetween(now, d);
    if (n == 0) return tr('today');
    if (n == 1) return tr('tomorrow');
    return n > 0 ? tr('in {0} days', [n]) : tr('{0} day{1} late', [-n, n == -1 ? '' : 's']);
  }

  Future<void> putGoal(Goal g) {
    plan.goals[g.id] = g;
    return _savePlan();
  }

  Future<void> removeGoal(Goal g) {
    plan.goals.remove(g.id);
    return _savePlan();
  }

  /// The goals and how far they are, those with the nearest day first.
  List<Progress> get goals {
    final by = {
      for (final a in ledger.accounts) a.id: a,
      for (final a in ledger.accounts)
        for (final p in a.parts) p.id: a,
    };
    return [
      for (final g in plan.goals.values) Progress(g, g.account == null ? g.put : by[g.account]?.balance ?? 0, now),
    ]..sort((a, b) {
      if (a.done != b.done) return a.done ? 1 : -1;
      final x = a.goal.by, y = b.goal.by;
      return x == null || y == null ? (x == null ? 1 : 0) - (y == null ? 1 : 0) : x.compareTo(y);
    });
  }

  /// What was left over in a month lately, or null if there is not enough to go by.
  int? get kept {
    final all = [
      for (var i = 1; i <= 3; i++)
        if (thisMonth.plus(-i).index > firstMonth.index) report(thisMonth.plus(-i)).totals.net,
    ];
    return all.length < 2 ? null : all.reduce((a, b) => a + b) ~/ all.length;
  }

  // ---- what stands out

  (DateTime, Ledger, List<(Account, FeeTip)>)? _tips;

  /// How transfers from each account can cost less, where enough is known to say so.
  List<(Account, FeeTip)> get feeTips {
    final today = dayOf(now);
    if (_tips case (final d, final l, final tips) when d == today && identical(l, ledger)) return tips;
    final open = [
      for (final a in ledger.accounts)
        if (!a.foreign && metaOf(a).state != 'closed') a,
    ];
    final tips = [
      for (final a in open)
        if (feeTip(a, others: open, now: now, nameOf: nameOf) case final t?) (a, t),
    ];
    _tips = (today, ledger, tips);
    return tips;
  }

  (DateTime, List<(Txn, Unusual)>)? _odd;

  /// Payments of the last three days that are worth a second look.
  List<(Txn, Unusual)> get odd {
    final today = dayOf(now);
    if (_odd case (final d, final l) when d == today) return l;
    final l = [
      if (settings.notifyUnusual)
        for (final t in ledger.txns.takeWhile((t) => daysBetween(t.date, now) <= 3))
          if (unusual(t, ledger.txns) case final u?) (t, u),
    ];
    _odd = (today, l);
    return l;
  }

  Future<void> _put(Msg m) async {
    await _store.put(C.messages, {m.id: m.toJson()});
    _rebuild();
  }

  Future<void> edit(String id, Edits e) async {
    final m = messages[id];
    if (m != null) await _put(m..edits = e);
  }

  /// Puts a transaction in a category, and with [always] everything with the same name.
  Future<void> categorize(Txn t, String category, {bool always = false}) async {
    final e = t.entry.edits;
    if (always && t.party != null) {
      await putRule(NameRule(t.party!, category));
      await edit(t.id, e.copyWith(category: null));
    } else {
      await edit(t.id, e.copyWith(category: category));
    }
  }

  Future<void> putRule(NameRule r) async {
    rules = [...rules.where((x) => nameKey(x.name) != nameKey(r.name)), r];
    await _store.put(C.rules, {nameKey(r.name): r.toJson()});
    _rebuild();
  }

  Future<void> removeRule(NameRule r) async {
    rules = rules.where((x) => x != r).toList();
    await _store.delete(C.rules, [nameKey(r.name)]);
    _rebuild();
  }

  Future<void> putCategory(Category c) async {
    final i = categories.indexWhere((x) => x.id == c.id);
    categories = [...categories];
    i < 0 ? categories.add(c) : categories[i] = c;
    await _store.put(C.categories, {c.id: c.toJson()});
    _rebuild();
  }

  Future<void> removeCategory(Category c) async {
    categories = categories.where((x) => x.id != c.id).toList();
    await _store.delete(C.categories, [c.id]);
    for (final r in rules.where((r) => r.category == c.id).toList()) {
      await removeRule(r);
    }
    _rebuild();
  }

  Future<void> putAccount(Account a, AccountMeta m) => _putAccounts({a.id: m});

  Future<void> _putAccounts(Map<String, AccountMeta> all) async {
    accounts = {...accounts, ...all};
    await _store.put(C.accounts, all.map((k, v) => MapEntry(k, v.toJson())));
    _rebuild();
  }

  /// Makes [others] and [main] one account. It keeps the name of [main].
  Future<void> joinAccounts(Account main, Iterable<Account> others) => _putAccounts({
    main.id: metaOf(main).copyWith(into: null, apart: false),
    for (final o in others)
      if (o.id != main.id) ...{
        o.id: (accounts[o.id] ?? const AccountMeta()).copyWith(into: main.id, apart: false, state: null),
        for (final p in o.parts)
          p.id: (accounts[p.id] ?? const AccountMeta()).copyWith(into: main.id, apart: false, state: null),
      },
  });

  /// Makes one of the numbers of an account an account again, and leaves it one.
  Future<void> partAccount(AccountPart p) =>
      _putAccounts({p.id: (accounts[p.id] ?? const AccountMeta()).copyWith(into: null, apart: true)});

  Future<void> putBank(Bank b) => _inTurn(() async {
    engine.putBank(b);
    await _store.put(C.banks, {b.id: b.toJson()});
    await _readAgain((m) => m.bank == b.id || m.status == Status.unknown || m.reason == 'bank off');
    _rebuild();
    // A new sender may have written before.
    unawaited(catchUp(everything: true));
  });

  /// Someone looked at a message: [parsed] says what it is, and null that it is nothing.
  Future<void> decide(Msg m, Parsed? parsed) => _put(
    m
      ..decided = true
      ..status = parsed == null ? Status.ignored : Status.transaction
      ..reason = parsed == null ? 'dismissed' : null
      ..parsed = parsed ?? m.parsed,
  );

  /// For a message that does not say which bank it is from.
  Future<void> cameFrom(Msg m, Bank b) => _inTurn(() async {
    m.sender = b.senders.first;
    await _readAgain((x) => x.id == m.id);
    _rebuild();
  });

  Future<void> undecide(Msg m) => _inTurn(() async {
    m.decided = false;
    await _readAgain((x) => x.id == m.id);
    _rebuild();
  });

  Future<void> putExtractor(Extractor e, {String? instead}) => _inTurn(() async {
    if (instead != null && instead != e.key) engine.remove(instead);
    engine.put(e);
    await _readAgain((m) => m.bank == e.bank);
    await _saveEngine();
    _rebuild();
  });

  Future<void> removeExtractor(Extractor e) => _inTurn(() async {
    engine.remove(e.key);
    await _readAgain((m) => m.bank == e.bank);
    await _saveEngine();
    _rebuild();
  });

  /// Which messages of its bank an extractor would read.
  List<Msg> matches(Extractor e) => e.problem != null
      ? const []
      : messages.values.where((m) => m.bank == e.bank && !m.manual && e.match(normalize(m.body)) != null).toList();

  Future<void> addCash({
    required Flow flow,
    required int amount,
    required String name,
    required String category,
    required DateTime date,
    String? note,
  }) async {
    final id = 'cash-${now.microsecondsSinceEpoch}';
    final m = Msg(
      id: id,
      sender: tr('Cash'),
      body: '',
      date: date,
      source: 'manual',
      status: Status.transaction,
      bank: 'cash',
      decided: true,
      parsed: Parsed(
        flow: flow,
        kind: flow == Flow.incoming ? Kind.transfer : Kind.purchase,
        amount: amount,
        party: name.isEmpty ? null : name,
      ),
      edits: Edits(category: category, note: note),
    );
    messages[id] = m;
    await _put(m);
  }

  Future<void> removeMessage(String id) => removeMessages([messages[id]!]);

  /// Removes messages for good: they are not taken in again, although they still are in the inbox of the phone.
  Future<void> removeMessages(Iterable<Msg> some) => _inTurn(() async {
    final all = some.where((m) => messages.containsKey(m.id)).toList();
    for (final m in all) {
      messages.remove(m.id);
      final print = fingerprint(m.sender, m.body);
      _byPrint[print]?.remove(m.id);
      // Nothing of what it said is kept, only that it was there.
      if (!m.manual) (_gone[print] ??= {}).add(m.date.millisecondsSinceEpoch);
    }
    await _store.delete(C.messages, [for (final m in all) m.id]);
    await _saveGone();
    _rebuild();
  });

  /// Puts back what was just removed.
  Future<void> putBack(Iterable<Msg> some) => _inTurn(() async {
    for (final m in some) {
      messages[m.id] = m;
      final print = fingerprint(m.sender, m.body);
      (_byPrint[print] ??= []).add(m.id);
      final days = _gone[print]?..remove(m.date.millisecondsSinceEpoch);
      if (days?.isEmpty ?? false) _gone.remove(print);
    }
    await _store.put(C.messages, {for (final m in some) m.id: m.toJson()});
    await _saveGone();
    _rebuild();
  });

  /// How many messages were removed, and looking for them in the inbox again.
  int get removed => _gone.values.fold(0, (n, days) => n + days.length);
  Future<void> bringBack() async {
    await _inTurn(() async {
      _gone.clear();
      await _saveGone();
      notifyListeners();
    });
    await catchUp(everything: true);
  }

  /// When the removed messages came, by their fingerprints.
  var _gone = <String, Set<int>>{};
  Future<void> _saveGone() => _store.put(C.meta, {
    'gone': {for (final MapEntry(:key, :value) in _gone.entries) key: value.toList()},
  });

  /// A pack from GitHub. True if it was newer.
  Future<bool> usePack(Doc json) => _inTurn(() async {
    final p = Pack.fromJson(json);
    if (p.version < packVersion || p.banks.isEmpty || p.extractors.isEmpty) return false;
    if (jsonEncode(_pack) == jsonEncode(json)) return false;
    final old = Pack.fromJson(_pack), known = {for (final e in old.extractors) (e.key, e.format)};
    final fresh = p.extractors.where((e) => !known.contains((e.key, e.format))).length;
    await _store.put(C.meta, {
      'pack': json,
      'packVersion': {'version': p.version},
    });
    packVersion = p.version;
    _pack = json;
    await _useEngine(p);
    await _readAgain((_) => true);
    await _addEvents([
      Event(
        now,
        'pack',
        tr('Extractors were updated'),
        tr('{0}Lemad now knows {1} formats of {2} banks.', [
          fresh == 0 ? '' : tr('{0} new or changed. ', [fresh]),
          p.extractors.length,
          p.banks.length,
        ]),
      ),
    ]);
    _rebuild();
    return true;
  });

  /// What the pack in use was read from.
  Doc _pack = const {};

  /// The extractors that this phone wrote or was taught, and that others could use.
  List<Extractor> get own => engine.extractors.where((e) => e.origin != Origin.pack && e.enabled).toList();

  /// The pack with some of the own extractors in it, as the text of app/assets/pack.json.
  String packWith(Set<String> keys) {
    final json = {..._pack};
    final add = own.where((e) => keys.contains(e.key)).toList();
    final banks = [...(json['banks'] as List).cast<Map<Object?, Object?>>()];
    for (final id in {for (final e in add) e.bank}) {
      final b = engine.bank(id);
      if (b != null && !banks.any((x) => x['id'] == id)) banks.add(b.toJson());
    }
    final all = [
      for (final e in (json['extractors'] as List).cast<Map<Object?, Object?>>())
        if (!add.any((a) => a.id == e['id'] && a.bank == e['bank'] && a.version == e['version'])) e,
      for (final e in add)
        {
          'id': e.id,
          'bank': e.bank,
          'version': e.version,
          'flow': e.flow.name,
          if (e.kind != null) 'kind': e.kind!.name,
          'format': e.format,
        },
    ];
    json
      ..['version'] = (json['version'] as num).round() + (add.isEmpty ? 0 : 1)
      ..['banks'] = banks
      ..['extractors'] = all;
    return '${const JsonEncoder.withIndent('  ').convert(json)}\n';
  }

  /// Begins with reading anew: every message on the phone, also those that were passed over, and with [forget]
  /// without the extractors that the app wrote. What the user changed stays.
  Future<Redo> startOver({bool forget = true}) async {
    final before = ledger.txns.length, had = messages.length;
    if (forget) {
      await relearn();
    } else {
      await _inTurn(() async {
        await _readAgain((_) => true);
        _rebuild();
      });
    }
    await catchUp(everything: true, show: true);
    return Redo(
      messages: messages.values.where((m) => !m.manual).length,
      found: messages.length - had,
      before: before,
      after: ledger.txns.length,
      open: toReview.length,
      formats: engine.extractors.length,
    );
  }

  // ---- checking

  List<Failed> get failures => [
    for (final m in messages.values)
      if (m.reason == 'failed' && m.status != Status.transaction) Failed(m.id, m.body, m.date),
  ]..sort((a, b) => b.date.compareTo(a.date));

  List<Checked> check(String query) => checkPayment(query, ledger.txns, failures);

  // ---- groups

  Map<String, Group> groups = {};

  Future<void> putGroup(Group g) => _putGroups({...groups, g.id: g});
  Future<void> leaveGroup(String id) => _putGroups({...groups}..remove(id));

  Future<void> _putGroups(Map<String, Group> l) async {
    groups = l;
    await _store.put(C.meta, {
      'groups': {
        'all': [for (final g in groups.values) g.toJson()],
      },
    });
    notifyListeners();
  }

  Future<Group> newGroup({
    required GroupKind kind,
    required String name,
    required String icon,
    required String myName,
    List<String> others = const [],
    int? budget,
  }) async {
    final me = Group.newId(), at = Group.after(now, null);
    final g = Group(
      id: Group.newId(),
      kind: kind,
      name: name,
      icon: icon,
      at: at,
      budget: budget,
      me: me,
      looked: DateTime(now.year, now.month),
      members: {
        me: Member(me, myName, at, here: true),
        for (final o in others.map((o) => o.trim()).where((o) => o.isNotEmpty))
          for (final id in [Group.newId()]) id: Member(id, o, at),
      },
    );
    if (settings.shareName == null) await save((s) => s.shareName = myName);
    await putGroup(g);
    return g;
  }

  /// Takes in what someone sent for a group that is here. Returns how many payments are new or changed.
  Future<int> takeGroup(Group o) async {
    final g = groups[o.id]!, n = g.news(o);
    await putGroup(g.merge(o));
    return n;
  }

  /// Becomes part of a group that someone sent, as one of those who are named in it or as someone new.
  Future<Group> joinGroup(Group o, {String? as, String? name}) async {
    final me = as ?? Group.newId(), old = o.members[me];
    final g = o.copyWith(
      me: me,
      looked: DateTime(now.year, now.month),
      members: {
        ...o.members,
        me: old == null ? Member(me, name!, Group.after(now, null), here: true) : old.copyWith(here: true),
      },
    );
    if (settings.shareName == null) await save((s) => s.shareName = g.members[me]!.name);
    // What this person did before, on another phone, was sent then.
    await putGroup(g.copyWith(told: g.last));
    return groups[o.id]!;
  }

  Future<void> tellGroup(Group g) => putGroup(g.copyWith(told: g.last, whole: false, sent: now));

  /// Puts chosen payments into a group. Of each only its name, category, day and sum are told.
  Future<void> shareTxns(Group g, Iterable<Txn> l, {List<String>? among}) async {
    final links = {...g.links}, add = <Shared>[];
    for (final t in l) {
      if (isShared(g, t)) continue;
      final id = links[t.id] = Group.newId();
      add.add(
        Shared(
          id: id,
          title: t.title,
          amount: t.spent > 0 ? t.spent : t.p.total,
          date: DateTime(t.date.year, t.date.month, t.date.day),
          by: g.me,
          among: g.splits ? among ?? [for (final m in g.people) m.id] : const [],
          category: t.category.name,
          icon: t.category.icon,
          color: t.category.color,
          at: now,
        ),
      );
    }
    await putGroup(g.put(add, now).copyWith(links: links, looked: now));
  }

  bool isShared(Group g, Txn t) => switch (g.items[g.links[t.id]]) {
    final x? => !x.gone,
    _ => false,
  };

  /// What can be put into a group, the newest first.
  List<Txn> shareable(Group g) => [
    for (final t in ledger.txns)
      if (!t.incoming && !t.own && t.p.amount > 0 && !isShared(g, t)) t,
  ];

  /// Later payments like the ones that were put in before: of the same name.
  List<Txn> alike(Group g) {
    final since = g.looked;
    if (since == null) return const [];
    final names = {
      for (final x in g.open)
        if (x.by == g.me && !x.back) nameKey(x.title),
    };
    return names.isEmpty
        ? const []
        : [
            for (final t in shareable(g))
              if (t.date.isAfter(since) && t.counts && names.contains(nameKey(t.title))) t,
          ];
  }

  // ---- the lock

  int _wrong = 0;
  DateTime lockedUntil = DateTime(0);

  Future<void> tried(bool ok) async {
    _wrong = ok ? 0 : _wrong + 1;
    lockedUntil = ok ? DateTime(0) : now.add(waitAfter(_wrong));
    await _store.put(C.meta, {
      'lock': {'wrong': _wrong, 'until': lockedUntil.millisecondsSinceEpoch},
    });
  }

  // ---- keeping

  Future<String> backup() async => jsonEncode({
    'lemad': 1,
    'date': now.toIso8601String(),
    for (final c in C.every)
      c: {
        for (final e in (await _store.all(c)).entries)
          // The PIN, the folder and its key belong to this device.
          if (c != C.meta || e.key != 'vault')
            e.key: c == C.meta && e.key == 'settings'
                ? ({...e.value}..removeWhere((k, _) => const {'pin', 'salt', 'biometric'}.contains(k)))
                : e.value,
      },
  });

  /// Replaces everything by a backup. Throws a [FormatException] if it is none, and then leaves everything as it was.
  Future<void> restore(String text) => _inTurn(() async {
    final Object? j;
    try {
      j = jsonDecode(text);
    } on FormatException {
      throw FormatException(tr('This file is no backup of Lemad.'));
    }
    if (j is! Map || j['lemad'] is! num) throw FormatException(tr('This file is no backup of Lemad.'));
    if ((j['lemad'] as num) > 1) throw FormatException(tr('This backup is from a newer version of Lemad.'));
    final data = <String, Map<String, Doc>>{};
    try {
      for (final c in C.every) {
        data[c] = {
          for (final e in ((j[c] ?? const <String, Object?>{}) as Map).entries)
            e.key as String: (e.value as Map).cast<String, Object?>(),
        };
      }
      data[C.messages]!.forEach(Msg.fromJson);
      data[C.extractors]!.values.forEach(Extractor.fromJson);
      data[C.categories]!.values.forEach(Category.fromJson);
    } on Object {
      throw FormatException(tr('This backup is damaged.'));
    }
    final pin = settings;
    final s = Settings(data[C.meta]!['settings'])
      ..pin = pin.pin
      ..salt = pin.salt
      ..biometric = pin.biometric
      ..onboarded = true;
    data[C.meta]!['settings'] = s.toJson();
    data[C.meta]!.remove('vault');
    if (vault != null && _sealer != null) data[C.meta]!['vault'] = {...vault!.toJson(), 'key': _sealer!.toJson()};
    for (final c in C.every) {
      await _store.clear(c);
      await _store.put(c, data[c]!);
    }
    await load();
  });

  /// The folder that backups go to by themselves, and the key that they are written with.
  Vault? vault;
  Sealer? _sealer;

  Future<void> _saveVault(Vault? v) async {
    vault = v;
    notifyListeners();
    v == null
        ? await _store.delete(C.meta, ['vault'])
        : await _store.put(C.meta, {
            'vault': {...v.toJson(), 'key': _sealer!.toJson()},
          });
  }

  /// Begins to write backups into a folder. False if the first one did not work, and then nothing has changed.
  Future<bool> openVault(Vault v, Sealer key) async {
    final old = (vault, _sealer);
    vault = v;
    _sealer = key;
    if (await _writeVault()) return true;
    vault = old.$1;
    _sealer = old.$2;
    return false;
  }

  Future<void> closeVault() async {
    _sealer = null;
    await _saveVault(null);
  }

  Future<void> changeVault({required int days}) => _saveVault(vault!.copyWith(days: days));

  Future<bool> _writeVault() async {
    final at = now;
    String two(int n) => '$n'.padLeft(2, '0');
    final name = 'lemad-${_date(at)}-${two(at.hour)}${two(at.minute)}${two(at.second)}.lemad';
    var ok = false;
    try {
      ok = await Native.instance.keep(vault!.folder, name, await _sealer!.seal(await backup()));
    } on Object catch (e) {
      debugPrint('$e');
    }
    if (ok) await _saveVault(vault!.copyWith(last: at, problem: false));
    return ok;
  }

  /// Writes a backup if it is time for one, or at once.
  Future<bool> backUp({bool force = false}) => _inTurn(() async {
    final v = vault;
    if (v == null || settings.demo) return false;
    if (!force && v.last != null && daysBetween(v.last!, now) < v.days && !v.problem) return false;
    if (await _writeVault()) return true;
    // Said once, and not every day.
    if (!v.problem && !force) {
      await Native.instance.notify(
        id: 5,
        channel: 'updates',
        title: tr('The backup did not work'),
        body: tr('Lemad could not write to the folder {0}. Choose it again.', [v.name]),
        payload: 'vault',
      );
    }
    await _saveVault(v.copyWith(problem: true));
    return false;
  });

  String csv() {
    String cell(Object? v) {
      var s = '${v ?? ''}';
      // A spreadsheet would run a cell that begins with one of these.
      if (RegExp(r'^[=+@\t]|^-(?!\d)').hasMatch(s)) s = "'$s";
      return RegExp('[",\n]').hasMatch(s) ? '"${s.replaceAll('"', '""')}"' : s;
    }

    String m(int n) => (n / 100).toStringAsFixed(2);
    return [
      'Date,Account,Direction,Kind,Name,Category,Amount,Service fee,VAT,Disaster levy,Balance,Reference,Counted,Note',
      for (final t in ledger.txns)
        [
          t.date.toIso8601String().substring(0, 19).replaceFirst('T', ' '),
          nameOf(t.account),
          t.incoming ? 'in' : 'out',
          t.p.kind.name,
          t.title,
          t.places.length < 2 ? t.category.label : [for (final (c, n) in t.places) '${c.label} ${m(n)}'].join(' + '),
          m(t.p.amount),
          m(t.p.fee + t.hiddenFee),
          m(t.p.vat),
          m(t.p.levy),
          t.p.balance == null ? '' : m(t.p.balance!),
          t.p.ref,
          t.counts ? 'yes' : 'no',
          t.note,
        ].map(cell).join(','),
    ].join('\n');
  }

  Future<void> eraseAll() => _inTurn(() async {
    for (final c in C.every) {
      await _store.clear(c);
    }
    await load();
  });

  // ---- a look around

  Future<void> startDemo() async {
    final look = settings;
    _real ??= _store;
    _store = MemoryStore();
    await load();
    settings = Settings(look.toJson())
      ..demo = true
      ..onboarded = true
      ..pin = null
      ..budget = 3000000;
    categories = [
      for (final c in categories)
        c.id == 'food'
            ? c.copyWith(budget: 400000)
            : c.id == 'transport'
            ? c.copyWith(budget: 250000)
            : c,
    ];
    plan
      ..goals['demo-1'] = Goal(
        id: 'demo-1',
        name: tr('New laptop'),
        icon: 'tools',
        color: 1,
        target: 9500000,
        start: DateTime(now.year, now.month - 4, 2),
        by: DateTime(now.year, now.month + 4, 1),
        moves: [
          for (final (i, n) in const [1200000, 900000, 1500000, 1000000].indexed)
            (DateTime(now.year, now.month - 4 + i, 2), n),
        ],
      )
      ..goals['demo-2'] = Goal(
        id: 'demo-2',
        name: tr('For emergencies'),
        icon: 'saving',
        color: 2,
        target: 5000000,
        start: DateTime(now.year, now.month - 6, 2),
        moves: [(DateTime(now.year, now.month - 6, 2), 1500000), (DateTime(now.year, now.month - 1, 2), 1600000)],
      );
    await ingest(sampleMessages(now), source: 'demo');
    final day = DateTime(now.year, now.month, now.day);
    const me = 'demo-me', hana = 'demo-hana', dawit = 'demo-dawit';
    Shared one(String title, int amount, int ago, String by, String category) {
      final c = categories.firstWhere((c) => c.id == category);
      return Shared(
        id: 'demo-$title',
        title: title,
        amount: amount,
        date: day.subtract(Duration(days: ago)),
        by: by,
        among: const [me, hana, dawit],
        category: c.name,
        icon: c.icon,
        color: c.color,
        at: now,
      );
    }

    await putGroup(
      Group(
        id: 'demo',
        kind: GroupKind.costs,
        name: tr('Weekend in Hawassa'),
        icon: 'travel',
        at: day,
        me: me,
        members: {
          me: Member(me, 'Sara', day, here: true),
          hana: Member(hana, 'Hana', day, here: true),
          dawit: Member(dawit, 'Dawit', day),
        },
      ).put([
        one('Lewi Resort', 630000, 6, hana, 'travel'),
        one('Total Energies', 180000, 7, me, 'fuel'),
        one('Fish at the lake', 96000, 5, dawit, 'food'),
      ], now),
    );
  }

  Store? _real;
  Future<void> leaveDemo() async {
    if (_real == null) return;
    _store = _real!;
    _real = null;
    scan = null;
    await load();
  }
}
