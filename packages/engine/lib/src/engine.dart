import 'banks.dart';
import 'extractor.dart';
import 'model.dart';
import 'reader.dart';
import 'writer.dart';
import 'words.dart';

enum Status {
  /// Read, and counted.
  transaction,

  /// About no completed transaction.
  ignored,

  /// Looks like a transaction, but someone should look at it.
  review,

  /// From a sender that is not known as a bank.
  unknown,
}

class Outcome {
  const Outcome(this.status, {this.bank, this.parsed, this.reason, this.learned, this.replaced, this.newBank});
  final Status status;
  final Bank? bank;
  final Parsed? parsed;
  final String? reason;

  /// The extractor that was written for this message.
  final Extractor? learned;

  /// The one whose format the bank had changed.
  final Extractor? replaced;
  final Bank? newBank;
}

/// What is published for every phone: banks and the formats of their messages.
class Pack {
  const Pack(this.version, this.banks, this.extractors);
  final int version;
  final List<Bank> banks;
  final List<Extractor> extractors;

  factory Pack.fromJson(Map<String, Object?> j) {
    if ((j['schema'] as num? ?? 1) > 1) throw const FormatException('This pack needs a newer version of the app.');
    return Pack(
      (j['version'] as num).round(),
      [for (final b in j['banks'] as List) Bank.fromJson((b as Map).cast())],
      [
        for (final e in j['extractors'] as List)
          if (Extractor.fromJson((e as Map).cast()) case final x when x.problem == null) x,
      ],
    );
  }
}

/// Turns messages into transactions. It knows banks and extractors, and writes more extractors as it goes.
class Engine {
  Engine({
    Iterable<Bank> banks = const [],
    Iterable<Extractor> extractors = const [],
    DateTime Function()? clock,
    this.variants = false,
  }) : _clock = clock ?? DateTime.now {
    for (final b in banks) {
      _banks[b.id] = b;
    }
    this.extractors = extractors.toList();
  }

  final DateTime Function() _clock;

  /// Every new format becomes an extractor of its own, instead of a version of one that is like it.
  final bool variants;
  final _banks = <String, Bank>{};
  var _extractors = <Extractor>[];
  final _byBank = <String, List<Extractor>>{};

  List<Bank> get banks => _banks.values.toList();
  Bank? bank(String id) => _banks[id];
  void putBank(Bank b) => _banks[b.id] = b;
  void removeBank(String id) => _banks.remove(id);

  List<Extractor> get extractors => List.unmodifiable(_extractors);
  set extractors(List<Extractor> all) {
    _extractors = all;
    _byBank.clear();
  }

  void put(Extractor e) => extractors = [..._extractors.where((x) => x.key != e.key), e];
  void remove(String key) => extractors = _extractors.where((x) => x.key != key).toList();

  /// Those that a user wrote come first, then those that say most about a message.
  List<Extractor> of(String bank) => _byBank.putIfAbsent(bank, () {
    int fields(Extractor e) => Extractor.fields.where((f) => e.format.contains('{$f}')).length;
    return _extractors.where((e) => e.bank == bank && e.enabled).toList()..sort((a, b) {
      if ((a.origin == Origin.user) != (b.origin == Origin.user)) return a.origin == Origin.user ? -1 : 1;
      final f = fields(b).compareTo(fields(a));
      return f != 0 ? f : b.format.length.compareTo(a.format.length);
    });
  });

  static const sure = .69, enough = .65, certain = .85;

  Outcome process(RawMessage m, {bool learn = true}) {
    var bank = bankOfSender(m.sender, _banks.values);
    if (bank != null && !bank.enabled) return Outcome(Status.ignored, bank: bank, reason: 'bank off');
    if (bank == null && (isPerson(m.sender) || telecoms.contains(plainSender(m.sender)))) {
      return const Outcome(Status.unknown, reason: 'person');
    }
    final text = normalize(m.body);
    final reading = read(text);

    Bank? found;
    if (bank == null) {
      if (reading is! Reading) return Outcome(Status.unknown, reason: (reading as NotTransaction).reason);
      if (reading.confidence < certain || !learn)
        return Outcome(Status.unknown, parsed: reading.parsed, reason: 'new sender');
      final id = plainSender(m.sender);
      if (id.isEmpty) return const Outcome(Status.unknown, reason: 'no sender');
      found = bank = Bank(
        id: id,
        name: m.sender.trim(),
        senders: [m.sender.trim()],
        discovered: true,
        color: _color(id),
      );
      putBank(bank);
    }

    // What the reader knows not to be a transaction, like a payment that failed, is not offered to the extractors, except
    // those of the user. Where it only does not understand, one from the pack can know better.
    final lost = reading is NotTransaction && const {'no movement', 'no amount'}.contains(reading.reason);
    final squeezed = text.replaceAll(' ', '').toLowerCase();
    Extractor? outdated;
    for (final e in of(bank.id)) {
      if (reading is NotTransaction && e.origin != Origin.user && !(lost && e.origin == Origin.pack)) continue;
      final p = e.parse(text, squeezed);
      if (p == null) continue;
      if (e.origin != Origin.user && reading is Reading && reading.confidence >= sure && _saysMore(reading.parsed, p)) {
        // The bank tells something that this extractor does not take out: its format has changed.
        outdated ??= e;
        continue;
      }
      return Outcome(Status.transaction, bank: bank, parsed: p, newBank: found);
    }

    if (reading is NotTransaction) {
      final odd = lost && RegExp(r'\bbalance\b', caseSensitive: false).hasMatch(text);
      return Outcome(odd ? Status.review : Status.ignored, bank: bank, reason: reading.reason, newBank: found);
    }
    reading as Reading;
    if (reading.confidence < enough) {
      return Outcome(Status.review, bank: bank, parsed: reading.parsed, reason: 'unsure', newBank: found);
    }
    if (reading.confidence < sure || !learn) {
      return Outcome(Status.transaction, bank: bank, parsed: reading.parsed, newBank: found);
    }
    final (learned, replaced) = _learn(bank.id, reading, outdated);
    return Outcome(
      Status.transaction,
      bank: bank,
      parsed: learned == null
          ? reading.parsed
          : reading.parsed.copyWith(
              extractor: '${learned.bank}/${learned.id}',
              extractorVersion: learned.version,
              confidence: reading.confidence,
            ),
      learned: learned,
      replaced: replaced,
      newBank: found,
    );
  }

  bool _saysMore(Parsed reader, Parsed extractor) =>
      (extractor.charges == 0 && reader.charges > 0) || (extractor.balance == null && reader.balance != null);

  (Extractor?, Extractor?) _learn(String bank, Reading reading, Extractor? outdated) {
    final now = _clock();
    final format = writeFormat(reading);
    final flow = reading.parsed.flow;
    final all = _extractors.where((e) => e.bank == bank && e.flow == flow).toList();

    // One of its own that differs in a word or two is widened.
    for (final e in all.where((e) => !variants && e.origin == Origin.learned && e.sample != null && e.enabled)) {
      final wide = generalize(e.format, format);
      if (wide == null) continue;
      final before = read(e.sample!);
      final x = e.copyWith(format: wide, version: e.version + 1, created: now, note: 'Widened to fit more messages');
      if (x.problem != null || before is! Reading || !agrees(x, before) || !agrees(x, reading)) continue;
      extractors = [..._extractors.where((o) => o.key != e.key), x];
      return (x, null);
    }

    Extractor? nearest = outdated;
    var best = .6;
    if (nearest == null && !variants) {
      for (final e in all) {
        final s = similarity(e.format, format);
        if (s >= best) {
          best = s;
          nearest = e;
        }
      }
    }
    if (_extractors.where((e) => e.bank == bank && e.origin == Origin.learned).length >= 80) return (null, null);
    final Extractor? e;
    if (variants) nearest = null;
    if (nearest != null) {
      final id = nearest.id;
      final version = all.where((x) => x.id == id).fold(0, (v, x) => x.version > v ? x.version : v) + 1;
      e = write(
        bank,
        reading,
        id: id,
        now: now,
        version: version,
        format: format,
        note: describeChange(nearest.format, format),
      );
    } else {
      e = write(bank, reading, id: _name(reading.parsed, all), now: now, format: format);
    }
    if (e == null) return (null, null);
    put(e);
    return (e, nearest);
  }

  String _name(Parsed p, List<Extractor> all) {
    final base = '${p.kind.name}-${p.flow == Flow.incoming ? 'in' : 'out'}';
    var id = base;
    for (var i = 2; all.any((e) => e.id == id); i++) {
      id = '$base-$i';
    }
    return id;
  }

  static int _color(String id) {
    const colors = [0xff257de0, 0xfff47230, 0xff00b894, 0xfff2a600, 0xffee7fac, 0xff008a17, 0xff6a4ce2, 0xffec4647];
    return colors[id.codeUnits.fold(0, (a, b) => (a * 31 + b) & 0xffff) % colors.length];
  }
}

const fieldNames = {
  'amount': 'amount',
  'balance': 'balance',
  'fee': 'service fee',
  'vat': 'VAT',
  'levy': 'disaster levy',
  'total': 'total',
  'party': 'name',
  'partyAccount': "other side's number",
  'account': 'account',
  'ref': 'reference',
};

/// What is different between two formats, in a sentence.
String describeChange(String before, String after) {
  bool has(String f, String k) => f.contains('{$k}');
  final added = [
    for (final k in fieldNames.keys)
      if (!has(before, k) && has(after, k)) tr(fieldNames[k]!),
  ];
  final gone = [
    for (final k in fieldNames.keys)
      if (has(before, k) && !has(after, k)) tr(fieldNames[k]!),
  ];
  if (added.isEmpty && gone.isEmpty) return tr('The wording changed');
  return [
    if (added.isNotEmpty) tr('Now says the {0}', [added.join(', ')]),
    if (gone.isNotEmpty) tr(added.isEmpty ? 'No longer says the {0}' : 'no longer says the {0}', [gone.join(', ')]),
  ].join('; ');
}
