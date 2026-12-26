import 'model.dart';

/// A bank or wallet whose messages are read.
class Bank {
  const Bank({
    required this.id,
    required this.name,
    this.short,
    this.senders = const [],
    this.aliases = const [],
    this.wallet = false,
    this.color = 0xff257de0,
    this.discovered = false,
    this.enabled = true,
  });

  final String id, name;
  final String? short;

  /// Names and numbers its messages come from.
  final List<String> senders;

  /// What other banks call it, to see that money went to an account of one's own.
  final List<String> aliases;

  /// A wallet has one account, which its messages do not number.
  final bool wallet;
  final int color;

  /// Found in the messages, instead of known beforehand.
  final bool discovered;
  final bool enabled;

  String get label => short ?? name;

  Bank copyWith({String? name, List<String>? senders, int? color, bool? enabled, bool? wallet}) => Bank(
        id: id,
        name: name ?? this.name,
        short: name ?? short,
        senders: senders ?? this.senders,
        aliases: aliases,
        wallet: wallet ?? this.wallet,
        color: color ?? this.color,
        discovered: discovered,
        enabled: enabled ?? this.enabled,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        if (short != null) 'short': short,
        'senders': senders,
        'aliases': aliases,
        if (wallet) 'wallet': true,
        'color': color,
        if (discovered) 'discovered': true,
        if (!enabled) 'enabled': false,
      };

  factory Bank.fromJson(Map<String, Object?> j) => Bank(
        id: j['id'] as String,
        name: j['name'] as String,
        short: j['short'] as String?,
        senders: [...(j['senders'] as List? ?? const []).cast<String>()],
        aliases: [...(j['aliases'] as List? ?? const []).cast<String>()],
        wallet: j['wallet'] as bool? ?? false,
        color: j['color'] is String ? int.parse(j['color'] as String, radix: 16) | 0xff000000 : (j['color'] as num? ?? 0xff257de0).round(),
        discovered: j['discovered'] as bool? ?? false,
        enabled: j['enabled'] as bool? ?? true,
      );
}

String plainSender(String s) => s.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');

/// People's numbers are left alone.
bool isPerson(String sender) => RegExp(r'^\+?[\d\s()-]{9,}$').hasMatch(sender.trim());

/// Phone companies write about airtime, which is no money in an account.
const telecoms = {'994', '999', '8994', '980', '806', '804', 'ethiotelecom', 'ethiotel', 'safaricom', 'safaricomet'};

Bank? bankOfSender(String sender, Iterable<Bank> banks) {
  final s = plainSender(sender);
  if (s.isEmpty) return null;
  Bank? near;
  for (final b in banks) {
    for (final a in b.senders) {
      final x = plainSender(a);
      if (x == s) return b;
      if (x.length >= 5 && s.startsWith(x)) near ??= b;
    }
  }
  return near;
}

/// Which bank wrote a message that came without its sender, as when it is pasted.
Bank? bankOfBody(String body, Iterable<Bank> banks) {
  final t = normalize(body).toLowerCase();
  const signs = [
    (r'cbe ?birr', 'cbebirr'),
    (r'banking with cbe|\bcbe\.com\.et|\bcbe:', 'cbe'),
    (r'm-?pesa', 'mpesa'),
    (r'using telebirr|e-money account|telebirr account balance|current telebirr balance|ethiotelecom\.et|^telebirr', 'telebirr'),
    (r'bankofabyssinia|bank of abyssinia\.?\s*$', 'boa'),
    (r'awashbank\.com|awash bank', 'awash'),
    (r'dashen (?:bank|super)', 'dashen'),
    (r'zemen ?bank', 'zemen'),
  ];
  for (final (re, id) in signs) {
    if (RegExp(re).hasMatch(t)) {
      for (final b in banks) {
        if (b.id == id) return b;
      }
    }
  }
  for (final b in banks) {
    if (RegExp('bank(?:ing)? with ${RegExp.escape(b.label.toLowerCase())}|${RegExp.escape(b.name.toLowerCase())}\\W*\$').hasMatch(t)) return b;
  }
  return null;
}
