import 'model.dart';
import 'reader.dart';

/// Who wrote an extractor.
enum Origin { pack, learned, user }

/// Reads one format of message. The format is written as the message itself, with fields where it varies:
///
///     You have transferred ETB {amount} to {party} ({partyAccount}) on {*}. Your transaction number is {ref}.
///
/// `{*}` is anything. What comes after the end of the format is not looked at. As it is only text, a format can
/// be read, edited, shared and updated without a new version of the app.
class Extractor {
  Extractor({
    required this.id,
    required this.bank,
    required this.format,
    required this.flow,
    this.kind,
    this.version = 1,
    this.origin = Origin.pack,
    this.enabled = true,
    this.created,
    this.note,
    this.sample,
  });

  /// Versions of the same extractor share their [id]. Older ones stay, as older messages need them.
  final String id;
  final String bank;
  final String format;
  final Flow flow;

  /// Null leaves the kind to the words of the message.
  final Kind? kind;
  final int version;
  final Origin origin;
  final bool enabled;
  final DateTime? created;
  final String? note, sample;

  String get key => '$bank/$id@$version';

  /// The same for all versions, and what a transaction remembers.
  String get path => '$bank/$id';

  static const fields = ['amount', 'balance', 'fee', 'vat', 'levy', 'total', 'party', 'partyAccount', 'account', 'ref'];
  static const _money = {'amount', 'balance', 'fee', 'vat', 'levy', 'total'};
  static final _field = RegExp(r'\{(\*|[a-zA-Z]+)\}');

  late final (RegExp, List<String>, String)? _compiled = _compile();

  /// What is wrong with the format, or null.
  String? get problem {
    if (!format.contains('{amount}') && !format.contains('{total}')) return 'The format needs {amount} or {total}.';
    for (final m in _field.allMatches(format)) {
      if (m[1] != '*' && !fields.contains(m[1])) return '{${m[1]}} is not a field.';
    }
    if (RegExp(r'\}\s*\{(?!\*)').hasMatch(format)) return 'Two fields need text between them.';
    if (_words(format).length < 2) return 'The format needs more of the words of the message.';
    return _compiled == null ? 'The format cannot be read.' : null;
  }

  static List<String> _words(String f) =>
      f.replaceAll(_field, ' ').split(RegExp(r'[^A-Za-z]+')).where((w) => w.length > 1).toList();

  (RegExp, List<String>, String)? _compile() {
    final f = normalize(format);
    final names = <String>[];
    final out = StringBuffer('^');
    var at = 0, longest = '';
    var afterName = false;
    void text(String s) {
      final squeezed = s.replaceAll(' ', '').toLowerCase();
      if (squeezed.length > longest.length) longest = squeezed;
      // Spaces come and go between versions of the same message.
      for (final part in s.split(' ').indexed) {
        // Except behind a name, which would lose its end to a word like "on".
        if (part.$1 > 0)
          out.write(
            part.$1 == 1 && s.startsWith(' ') && afterName && RegExp('^[A-Za-z]').hasMatch(part.$2) ? r'\s+' : r'\s*',
          );
        out.write(RegExp.escape(part.$2));
      }
    }

    for (final m in _field.allMatches(f)) {
      text(f.substring(at, m.start));
      final name = m[1]!;
      final last = m.end == f.length;
      if (name == '*') {
        out.write(last ? '' : '.{0,160}?');
      } else {
        names.add(name);
        out.write(switch (name) {
          _ when _money.contains(name) => r'(\d[\d,]*(?:\.\d+)?|\.\d+)',
          'party' => last ? r'(.{2,90})' : r'(.{2,90}?)',
          'ref' => r'([A-Za-z0-9][A-Za-z0-9_-]{3,60})',
          _ => r'([A-Za-z]{0,4}[+\d*xX]{2,30})',
        });
        if (!last) out.write(r'\s*');
      }
      afterName = name == 'party';
      at = m.end;
    }
    text(f.substring(at));
    try {
      return (RegExp(out.toString(), caseSensitive: false), names, longest);
    } on FormatException {
      return null;
    }
  }

  /// The fields of a message that was put on one line with [normalize], or null if it has another format.
  Map<String, String>? match(String text, [String? squeezed]) {
    final c = _compiled;
    if (c == null) return null;
    if (!(squeezed ?? text.replaceAll(' ', '').toLowerCase()).contains(c.$3)) return null;
    final m = c.$1.firstMatch(text);
    if (m == null) return null;
    final out = <String, String>{};
    for (final (i, name) in c.$2.indexed) {
      out.putIfAbsent(name, () => m[i + 1]!.trim());
    }
    return out;
  }

  Parsed? parse(String text, [String? squeezed]) {
    final f = match(text, squeezed);
    if (f == null) return null;
    // Something that is no amount stands where one should: this is another format after all.
    if (_money.any((n) => f[n] != null && parseMoney(f[n]) == null)) return null;
    int of(String n) => parseMoney(f[n]) ?? 0;
    final vat = of('vat'), levy = of('levy');
    final s = settle(text, parseMoney(f['amount']), of('fee'), vat, levy, parseMoney(f['total']));
    if (s.amount <= 0 && s.fee + vat + levy <= 0) return null;
    return Parsed(
      flow: flow,
      kind: kind ?? readKind(text, flow),
      amount: s.amount,
      fee: s.fee,
      vat: vat,
      levy: levy,
      balance: parseMoney(f['balance']),
      party: cleanName(f['party']),
      partyAccount: f['partyAccount'],
      account: accountKey(f['account']) == null ? null : f['account'],
      ref: f['ref'] == null ? null : cleanRef(f['ref']!),
      owner: readOwner(text),
      extractor: '$bank/$id',
      extractorVersion: version,
    );
  }

  Extractor copyWith({
    String? id,
    String? format,
    Flow? flow,
    int? version,
    Origin? origin,
    bool? enabled,
    DateTime? created,
    String? note,
    String? sample,
  }) => Extractor(
    id: id ?? this.id,
    bank: bank,
    format: format ?? this.format,
    flow: flow ?? this.flow,
    kind: kind,
    version: version ?? this.version,
    origin: origin ?? this.origin,
    enabled: enabled ?? this.enabled,
    created: created ?? this.created,
    note: note ?? this.note,
    sample: sample ?? this.sample,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'bank': bank,
    'format': format,
    'flow': flow.name,
    if (kind != null) 'kind': kind!.name,
    'version': version,
    'origin': origin.name,
    if (!enabled) 'enabled': false,
    if (created != null) 'created': created!.toIso8601String(),
    if (note != null) 'note': note,
    if (sample != null) 'sample': sample,
  };

  factory Extractor.fromJson(Map<String, Object?> j) => Extractor(
    id: j['id'] as String,
    bank: j['bank'] as String,
    format: j['format'] as String,
    flow: j['flow'] == 'incoming' ? Flow.incoming : Flow.outgoing,
    kind: j['kind'] == null ? null : Kind.of(j['kind'] as String),
    version: (j['version'] as num? ?? 1).round(),
    origin: Origin.values.firstWhere((o) => o.name == j['origin'], orElse: () => Origin.pack),
    enabled: j['enabled'] as bool? ?? true,
    created: DateTime.tryParse(j['created'] as String? ?? ''),
    note: j['note'] as String?,
    sample: j['sample'] as String?,
  );
}
