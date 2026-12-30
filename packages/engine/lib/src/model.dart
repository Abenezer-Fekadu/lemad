/// Money is kept in santim (1/100 birr) as whole numbers, so sums are exact.
library;

enum Flow { incoming, outgoing }

enum Kind {
  transfer,
  payment,
  purchase,
  airtime,
  withdrawal,
  deposit,
  fee,
  loan,
  interest,
  salary,
  savings,
  reversal;

  static Kind of(String? name) => Kind.values.firstWhere((k) => k.name == name, orElse: () => Kind.transfer);
}

class RawMessage {
  const RawMessage({required this.sender, required this.body, required this.date});
  final String sender;
  final String body;
  final DateTime date;
}

/// What a message says about one transaction.
class Parsed {
  const Parsed({
    required this.flow,
    required this.kind,
    required this.amount,
    this.fee = 0,
    this.vat = 0,
    this.levy = 0,
    this.balance,
    this.party,
    this.partyAccount,
    this.account,
    this.ref,
    this.owner,
    this.confidence = 1,
    this.extractor,
    this.extractorVersion,
  });

  final Flow flow;
  final Kind kind;

  /// What was sent or received, without fees.
  final int amount;

  /// Service charge, VAT and disaster recovery levy.
  final int fee, vat, levy;
  final int? balance;
  final String? party, partyAccount, account, ref, owner;
  final double confidence;
  final String? extractor;
  final int? extractorVersion;

  int get charges => fee + vat + levy;

  /// What the transaction cost in fees. A fee that is debited on its own is all fee.
  int get fees => kind == Kind.fee && flow == Flow.outgoing ? amount + charges : charges;

  /// What the balance changed by, without its sign.
  int get total => flow == Flow.outgoing ? amount + charges : amount;
  int get signed => flow == Flow.outgoing ? -total : total;

  Parsed copyWith({
    Flow? flow,
    Kind? kind,
    int? amount,
    int? fee,
    int? vat,
    int? levy,
    String? party,
    String? account,
    double? confidence,
    String? extractor,
    int? extractorVersion,
  }) => Parsed(
    flow: flow ?? this.flow,
    kind: kind ?? this.kind,
    amount: amount ?? this.amount,
    fee: fee ?? this.fee,
    vat: vat ?? this.vat,
    levy: levy ?? this.levy,
    balance: balance,
    party: party ?? this.party,
    partyAccount: partyAccount,
    account: account ?? this.account,
    ref: ref,
    owner: owner,
    confidence: confidence ?? this.confidence,
    extractor: extractor ?? this.extractor,
    extractorVersion: extractorVersion ?? this.extractorVersion,
  );

  Map<String, Object?> toJson() => {
    'flow': flow.name,
    'kind': kind.name,
    'amount': amount,
    if (fee != 0) 'fee': fee,
    if (vat != 0) 'vat': vat,
    if (levy != 0) 'levy': levy,
    if (balance != null) 'balance': balance,
    if (party != null) 'party': party,
    if (partyAccount != null) 'partyAccount': partyAccount,
    if (account != null) 'account': account,
    if (ref != null) 'ref': ref,
    if (owner != null) 'owner': owner,
    'confidence': confidence,
    if (extractor != null) 'extractor': extractor,
    if (extractorVersion != null) 'extractorVersion': extractorVersion,
  };

  factory Parsed.fromJson(Map<String, Object?> j) => Parsed(
    flow: j['flow'] == 'incoming' ? Flow.incoming : Flow.outgoing,
    kind: Kind.of(j['kind'] as String?),
    amount: (j['amount'] as num).round(),
    fee: (j['fee'] as num? ?? 0).round(),
    vat: (j['vat'] as num? ?? 0).round(),
    levy: (j['levy'] as num? ?? 0).round(),
    balance: (j['balance'] as num?)?.round(),
    party: j['party'] as String?,
    partyAccount: j['partyAccount'] as String?,
    account: j['account'] as String?,
    ref: j['ref'] as String?,
    owner: j['owner'] as String?,
    confidence: (j['confidence'] as num? ?? 1).toDouble(),
    extractor: j['extractor'] as String?,
    extractorVersion: (j['extractorVersion'] as num?)?.round(),
  );
}

// Some carriers drop the space where they break a message.
final _glued = RegExp(r'(?<=[a-z])ETB');
final _spaces = RegExp(r'[\s\u00a0\u200b\u200e\u200f\u202f\ufeff]+');

/// One line, single spaces: carriers break messages at different places.
String normalize(String body) => body.replaceAll(_spaces, ' ').replaceAll(_glued, ' ETB').trim();

final _number = RegExp(r'^\d{9,}$');

/// In santim, or null if it is no amount: a long number that is written in one piece is that of an account, a phone or a
/// receipt, and nobody moves a billion birr by message.
int? parseMoney(String? text) {
  if (text == null || _number.hasMatch(text.trim())) return null;
  final v = double.tryParse(text.replaceAll(',', ''));
  return v == null || v >= 1e9 ? null : (v * 100).round();
}

/// The part of an account number that is the same however a bank masks it: up to its last four digits.
String? accountKey(String? raw) {
  if (raw == null) return null;
  final m = RegExp(r'(\d+)\D*$').firstMatch(raw);
  if (m == null) return null;
  final d = m[1]!;
  return d.length > 4 ? d.substring(d.length - 4) : d;
}

/// A short, stable name for a message, to not take in the same one twice.
String fingerprint(String sender, String body) {
  var a = 0x811c9dc5, b = 0x1000193;
  for (final c in '${sender.toLowerCase()}|${normalize(body)}'.codeUnits) {
    a = ((a ^ c) * 0x01000193) & 0xffffffff;
    b = ((b * 33) + c) & 0xffffffff;
  }
  return a.toRadixString(36) + b.toRadixString(36);
}
