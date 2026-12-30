import 'model.dart';

/// Reads a message by what its words mean, without knowing its format. It backs up the extractors, and it is
/// what new extractors are written from.
class Reading {
  Reading(this.text, this.parsed, this.spans, this.confidence);
  final String text;
  final Parsed parsed;

  /// Where each field stands in [text].
  final Map<String, (int, int)> spans;
  final double confidence;
}

/// A message that is about no completed transaction, and why.
class NotTransaction {
  const NotTransaction(this.reason);
  final String reason;
}

RegExp _r(String s) => RegExp(s, caseSensitive: false);

/// Goes up when messages are read in another way, so that those that are there are read again.
const readerVersion = 2;

const currency = r'(?:ETB|Birr|Br\b\.?)';
final _money = _r(
  r'(?:(?<![A-Za-z])(ETB|Birr|Br\.?)\s*)?'
  r'((?:\d{1,3}(?:,\d{3})+|\d+)(?:\.\d+)?|\.\d+)(?:\s*(ETB|Birr|Br)(?![A-Za-z])'
  // In "to 500123 ETB 290.00" the currency belongs to what comes after it.
  r'(?!\.?\s*(?:\d{1,3}(?:,\d{3})+|\d+)(?:\.\d+)?(?![\d,.]*\d|\s?[/:-]\s?\d|\s*(?:ETB|Birr|Br)(?![A-Za-z]))))?',
);

// The label with the furthest end wins, and among equals the first here.
final _labels = <(String, RegExp)>[
  (
    'other',
    _r(r'(?:loan amount|loan balance|credit balance|saving balance|coin balance|credit limit|limit is|out of)'),
  ),
  ('levy', _r(r'(?:disaster[a-z ]*(?:\(\s*\d+%\s*\))?|EDD?RR?D?F)')),
  ('vat', _r(r'(?:VAT|\btax)(?:\s*\([^)]*\))?(?:\s+on the service fee)?')),
  (
    'fee',
    _r(
      r'(?:service charges?|services charge|s\.?\s?charge|service fee|transaction fee|transaction cost|commission|\bfee|\bcharge)'
      r'(?:\s*\(\s*including[^)]*\))?',
    ),
  ),
  ('balance', _r(r'(?:balance|\bbal\b\.?)')),
  ('total', _r(r'(?:total of|total amount|total)')),
];
final _bare = _r(
  r'(?:charge|fee|vat|edd?rr?d?f|disaster[a-z ]*|balance|bal\.?|total of|transaction cost)'
  r"\s*(?:\([^)]*\))?\s*(?:now)?\s*(?:is|of|:|-)?\s*$",
);

class _Money {
  _Money(this.start, this.end, this.value, this.label);
  final int start, end, value;
  final String? label;
}

List<_Money> _findMoney(String t) {
  final out = <_Money>[];
  var last = 0;
  for (final m in _money.allMatches(t)) {
    final hasCurrency = m[1] != null || m[3] != null;
    final numStart = m[1] != null ? t.indexOf(m[2]!, m.start + m[1]!.length) : m.start;
    final numEnd = numStart + m[2]!.length;
    final before = numStart > 0 ? t[numStart - 1] : ' ';
    final after = numEnd < t.length ? t[numEnd] : ' ';
    if (m[1] == null &&
        RegExp(r'[A-Za-z0-9*/:,\-.+]').hasMatch(before) &&
        !(before == '-' || before == ':' || before == '.')) {
      continue;
    }
    if (RegExp(r'[*/%]').hasMatch(after)) continue;
    if (after == ':' && numEnd + 1 < t.length && RegExp(r'\d').hasMatch(t[numEnd + 1])) continue;
    final left = t.substring(last > numStart - 80 ? last : (numStart - 80).clamp(0, numStart), m.start);
    if (!hasCurrency && !_bare.hasMatch(left)) continue;
    final v = parseMoney(m[2]);
    if (v == null) continue;
    String? label;
    var best = -1;
    for (final (name, re) in _labels) {
      for (final l in re.allMatches(left)) {
        final gap = left.substring(l.end);
        if (l.end <= best || gap.length > 32 || RegExp(r'[.;]\s*[A-Z]|\b(?:from|to|paid|for)\b').hasMatch(gap))
          continue;
        best = l.end;
        label = name;
      }
    }
    if (_r(r'^\W*(?:for|as)\s+(?:5%\s+)?disaster').hasMatch(t.substring(m.end))) label = 'levy';
    out.add(_Money(numStart, numEnd, v, label));
    last = m.end;
  }
  return out;
}

final _promise = _r(r'[^.]*will never ask[^.]*\.?');
final _reversed = _r(r'\brevers(?:al|ed)\b|\brefund(?:ed)?\b');
final _failed = _r(
  r'\b(?:fail(?:ed|ure)?|insufficient|unsuccessful|declined|rejected|could not be|not successful|not been (?:completed|processed)'
  r'|will be (?:reversed|credited|debited|refunded|charged|deducted))\b',
);
final _reminder = _r(r'\boutstanding\b|\boverdue\b|\bplease (?:pay|repay|settle|deposit)\b|\bis due\b|\bdue date\b');
final _request = _r(r'\b(?:has requested|is requesting|payment request|requests? you to pay)\b');
final _code = _r(
  r'\b(?:otp|one[- ]?time (?:password|pin|passcode|code)|verification code|activation code|confirmation code|passcode)\b',
);
final _credit = _r(r'\byou have used\b.{0,30}\bcredit\b');

final _outgoing = _r(
  r'\bdebited|\bdebit transaction|\bpaid\b|\btransf?err?ed\b|\btransf?ered\b|\bsent\b|\bwithdr(?:aw|awn|awal|ew)\b|\bpurchase'
  r'|\bbought\b|\brecharged\b|\boutgoing\b|\brepaid\b|\btransfer of\b|\bdeducted\b',
);
final _incoming = _r(r'credited|\breceived\b|\bdeposited\b|\bcash deposit\b|\bdisbursed\b|\bincoming\b|\ba loan of\b');
final _toYou = _r(
  r'\bhas (?:transf?err?ed|transf?ered|sent)\b.{0,60}\bto your\b|\btransf?err?ed to your account|\binto your account',
);

Flow? readFlow(String t) {
  if (_r(r'\bdeposited\b.{0,40}\bto your saving').hasMatch(t)) return Flow.outgoing;
  if (_r(r'\bwithdr\w+\b.{0,40}\bfrom your saving').hasMatch(t)) return Flow.incoming;
  if (_reversed.hasMatch(t) && _r(r'credited|reversed to|refund').hasMatch(t)) return Flow.incoming;
  final o = _outgoing.firstMatch(t)?.start ?? 1 << 30;
  final i = _incoming.firstMatch(t)?.start ?? 1 << 30;
  if (_toYou.hasMatch(t) && !_r(r'\bdebited\b').hasMatch(t)) return Flow.incoming;
  if (o == i) return null;
  return o < i ? Flow.outgoing : Flow.incoming;
}

final _feeOnly = _r(
  r'(?:' +
      currency +
      r'\s*[\d,.]+|[\d,.]+\s*' +
      currency +
      r')\s*(?:for|as|being|of)\s+(?:the\s+|an?\s+|your\s+)?[\w /&-]{0,45}?'
          r'\b(?:maintenance fee|service charge|sms(?: service)? (?:charge|fee)|(?:monthly|annual|card|yearly|issuance|statement|cheque) (?:\w+ )?(?:fee|charge)|commission)\b',
);

Kind readKind(String t, Flow flow) {
  bool has(String s) => _r(s).hasMatch(t);
  if (has(r'\bsaving(?:s)? account')) return Kind.savings;
  if (flow == Flow.incoming && _reversed.hasMatch(t)) return Kind.reversal;
  if (has(r'\bloan\b|\bendekise\b|\bmela\b|\brepaid\b')) return Kind.loan;
  if (flow == Flow.incoming && has(r'\binterest\b')) return Kind.interest;
  if (flow == Flow.incoming && has(r'\bsalary\b|\bpayroll\b|\bwages\b')) return Kind.salary;
  if (flow == Flow.outgoing) {
    if (_feeOnly.hasMatch(t) || has(r'\bone-time fee of\b')) return Kind.fee;
    if (has(r'\bairtime\b|\brecharged\b|\btop[- ]?up\b|\bfor package\b|\binternet package\b')) return Kind.airtime;
    if (has(r'\bwithdr(?:aw|awn|awal)\b|\batm\b|\bdebit(?:ed)?\b.{0,60}\bagent\b')) return Kind.withdrawal;
    if (has(r'\bpurchase|\bpos\b|\bmerchant\b')) return Kind.purchase;
    if (has(r'\bpaid\b|\bpayment to\b|\bbill\b|\bpayment for\b')) return Kind.payment;
  } else if (has(r'\bdeposit(?:ed)?\b|\bvia telebirr agent\b')) {
    return Kind.deposit;
  }
  return Kind.transfer;
}

const _n = r'(?<p>(?:(?!\bETB\b|\bBirr\b|\d:\d|\bon\s?\d)[^\n]){2,70}?)';
const _a = r'(?<a>[+\d*xX][\d*xX]{2,24})';
const _end =
    r'(?=\s*(?:\(|;|,|(?<!\b[A-Za-z])\.(?:\s|$|[A-Z])|\bon\s?(?:\d|:|\w+day)|\bat\s?\d|\bwith\b|\bRef\b|\busing\b|\bfrom\b|\bto your\b|\baccount\b'
    r'|\bby transaction\b|\bvia\b|\bhas been\b|\bYour\b|\bfor\b|\bReceipt\b|\bAvailable\b|\bCurrent balance\b|\bTransaction\b|$))';

final _outParty = [
  r'to account\s*'
      '$_a'
      r'\s*\((?<p>[^)]+)\)',
  r'to telebirr account\s*'
      '$_a'
      r'\s*\((?<p>[^)]+)\)',
  r'(?:purchased?|fee) from\s+(?:(?<a>\d+)\s*-\s*)?'
      '$_n$_end',
  r'for package\s+(?<p>.{2,80}?)\s+(?:purchase|made)\b',
  r'to pay bill for\s+'
      '$_n$_end',
  r'\bto\s*\(\s*'
      '$_a'
      r'\s*\)\s*-\s*'
      '$_n$_end',
  r'\bto\s*'
      '$_a'
      r'\s*-\s*'
      '$_n$_end',
  r'\bto\s+'
      '$_n'
      r'\s+-\s*'
      '$_a'
      r'\b',
  r'\bto\s+'
      '$_a'
      r'\s*\((?<p>[^)]+)\)',
  r'\bto\s+'
      '$_n'
      r'\s+account\s*(?:number|no)?\.?\s*'
      '$_a',
  r'\bto\s+'
      '$_n'
      r'\s*\(\s*(?:[a-z]+\s+)?'
      '$_a'
      r'\s*\)',
  r'\bBeneficiary:\s*'
      '$_n$_end',
  r'(?:purchase|payment)(?: transaction)?\s+(?:at|to)\s+'
      '$_n$_end',
  r'(?:withdrawal|debited)\b.{0,90}\bby\s+'
      '$_n'
      r'(?=\s*,|\s+for\s+\d|$)',
  r'\bmade a purchase of\b.{0,30}\bat\s+'
      '$_n$_end',
  r'(?<=[\d.]\s?(?:ETB|Birr|Br\.)?\s)(?:to|at|from)\s+(?:Merchant\s+)?'
      '$_n$_end',
  r'\b(?:to|at)\s+(?:Merchant\s+)?'
      '$_n$_end',
  r'\bfor\s+'
      '$_n$_end',
].map(_r).toList();

final _inParty = [
  r'from account\s*'
      '$_a'
      r'\s*\((?<p>[^)]+)\)',
  r'\bfrom\s+'
      '$_a'
      r'\s*-\s*'
      '$_n$_end',
  r'\bfrom\s+'
      '$_a'
      r'\s*\((?<p>[^)]+)\)',
  r'\bfrom\s+'
      '$_n'
      r'\s*-\s*(?<a>2517[\d*]+)',
  r'\bfrom\s+'
      '$_n'
      r'\s*\(\s*'
      '$_a'
      r'\s*\)',
  r'^(?:dear customer\W+)?'
      '$_n'
      r'\s+has (?:transf|sent)',
  r'\bSender:\s*'
      '$_n$_end',
  r'\bfrom\s+'
      '$_n'
      r'(?:'
      '$_end'
      r'|(?=\s+wallet\b))',
  r'\bby\s*\(?\s*'
      '$_n'
      r'(?:\)|'
      '$_end'
      ')',
  r'\bfor\s+'
      '$_n$_end',
].map(_r).toList();

final _notName = _r(
  r'^(?:you|your|my|the bank|account|a/c|transaction|which|help|more|feedback|any|further|banking|using|own bank account)\b|^[\d*\s.,+xX/-]+$|\bprocoin|^telebirr$|^(?:download|package|(?:package |airtime )?purchase|(?:airtime )?recharge)\b(?: made)?$|https?:|^(?:\[|name$)|^\W+$|balance',
);

const _mask = r'(?<x>[A-Z]{0,4}[\d*xX]*[*xX\d]{2,}\d+|\d\*+\d+)';
final _ownAccount = _r(
  r'\bto your (?:[a-z]+\s+){0,3}?(?:account|A/C)\s*(?:number|no\.?)?\s*[\x27(]?\s*'
  '$_mask',
);
final _sent = [
  r'from account\s*'
      '$_mask'
      r'\s*(?:\.|,|$)',
  r'from account\s*(?:number\s*)?'
      '$_mask'
      r'\s+to\b',
].map(_r).toList();
final _account = [
  r'\bfrom\s+your\s+(?:[a-z]+\s+){0,3}?(?:account|A/C)\s*(?:number|no\.?)?\s*[\x27(]?\s*'
      '$_mask',
  r"\byour\s*(?:[a-z']+\s+){0,4}?(?:account|A/C)\s*(?:number|no\.?|No\.)?\s*(?:A/C\s*)?[\x27(]?\s*"
      '$_mask',
  r'\b(?:account|A/C)\s*(?:No\.?|number)?\s*[\x27(]?\s*'
      '$_mask'
      r"[\x27)]?\s*,?\s*(?:has|is|was|credited|debited)",
  r'\bA/C\s*(?:No\.?)?\s*'
      '$_mask',
  r'\bfrom\s+'
      '$_mask'
      r'\s*(?:/BANK|to\b)',
].map(_r).toList();

const _ref = r'(?<r>[A-Z0-9][A-Z0-9_-]{4,39})';
final _refs = [
  r'transaction\s*number\s*(?:is)?\s*:?\s*'
      '$_ref',
  r'Txn\.?\s*ID\s*:?\s*'
      '$_ref',
  r'\b(?:by )?Trans(?:action)?\.?\s*(?:ID|No|Ref)\.?\s*(?:is)?\s*:?\s*'
      '$_ref',
  r'\breference\s*(?:number|no)?\.?\s*(?:is)?\s*:?\s*'
      '$_ref',
  r'\bRef(?:erence)?\.?\s*(?:No|ID|number)?\.?\s*:?\s*'
      '$_ref',
  r'(?:[?&](?:trx|id)=|BranchReceipt/|/receipt/|\.et/|:\d{4}/-?)'
      '$_ref',
  r'^'
      '$_ref'
      r'\s+confirmed',
].map(_r).toList();

final _tail = _r(
  r'\bthank(?:s| you)\b|\bto download\b|\bto buy click|\bfor (?:any |more |further )?(?:feedback|help|reciept|receipt|complaint|information|assistance)\b|https?:',
);
final _toTelebirr = _r(r'\bto (?:the )?tele-?\s?birr\b');
final _greeting = _r(
  r"^dear\s+(?:(?:mr|mrs|ms|miss|dr)\.?\s+)?(?<o>[^,;:.\\]{2,60}?)\s*(?:[,;:.\\]|\b(?:you|your|a debit|a withdrawal|an atm|etb|account|have)\b)",
);

String? cleanName(String? raw) {
  if (raw == null) return null;
  var s = raw
      .replaceAll(RegExp(r'\s*-\s*B2C\b.*', caseSensitive: false), '')
      .replaceAll(RegExp(r'^\s*(?:\d+|[\d*]+)\s*-\s*'), '')
      .replaceAll(RegExp(r'\s+\d{5,}$'), '')
      .replaceAll(RegExp(r'^\s*the\s+(?=\S+\s+\S+\s+\S)', caseSensitive: false), '')
      .replaceAll(RegExp(r'^[\s\-:.,()]+|[\s\-:,(]+$'), '')
      .replaceAll(RegExp(r'\s+'), ' ');
  if (s.length < 2) return null;
  final letters = s.replaceAll(RegExp('[^A-Za-z]'), '');
  if (letters.length > 3 && (letters == letters.toUpperCase() || letters == letters.toLowerCase())) {
    s = s
        .split(' ')
        .map((w) {
          if (RegExp(
            r'^(?:PLC|SC|S\.C|CBE|BOA|SIM|ABC|ATM|POS|KFC|DSTV|TV|USSD|SMS|NGO|LTD|MB|GB)\.?$',
            caseSensitive: false,
          ).hasMatch(w))
            return w.toUpperCase();
          final i = w.indexOf(RegExp('[A-Za-z]'));
          return i < 0 ? w : w.substring(0, i) + w[i].toUpperCase() + w.substring(i + 1).toLowerCase();
        })
        .join(' ');
  }
  return s;
}

(int, int) _span(String t, RegExpMatch m, String group) {
  final g = m.namedGroup(group)!;
  // The group is looked for from where the match starts, after the words that lead to it.
  final whole = m[0]!;
  final i = whole.lastIndexOf(g);
  return (m.start + i, m.start + i + g.length);
}

String? readOwner(String t) {
  final o = _greeting.firstMatch(t)?.namedGroup('o');
  if (o == null || _r(r'^(?:customer|user|member|valued|sir|client)').hasMatch(o)) return null;
  return cleanName(o);
}

/// The reason why a message is about no transaction, or null if it may be about one.
String? whyNot(String t) {
  final s = t.replaceAll(_promise, '');
  final back =
      _reversed.hasMatch(s) &&
      _r(r'(?:been|is|was)\s*credited|is reversed|been reversed|successfully').hasMatch(s) &&
      !_r('will be').hasMatch(s);
  if (_failed.hasMatch(s) && !back) return 'failed';
  if (_reminder.hasMatch(s)) return 'reminder';
  if (_request.hasMatch(s)) return 'request';
  if (_credit.hasMatch(s)) return 'credit';
  if (_code.hasMatch(s) && !_r(r'\bbalance\b').hasMatch(s)) return 'code';
  return null;
}

/// Fees are on top of the amount in most messages and inside it in some; the total decides.
({int amount, int fee}) settle(String t, int? amount, int fee, int vat, int levy, int? total) {
  final f = fee + vat + levy;
  if (total != null) {
    if (amount == null) return (amount: total - f, fee: fee);
    if (f > 0 && total == amount) return (amount: amount - f, fee: fee);
    final rest = total - amount - f;
    // The total is what left the account; what it holds beyond the listed charges is a charge too.
    if (rest > 0 && rest <= amount ~/ 20 + 500) return (amount: amount, fee: fee + rest);
    return (amount: amount, fee: fee);
  }
  if (amount == null) return (amount: 0, fee: fee);
  if (f > 0 && f < amount && _r(r'including (?:a )?(?:service|s\.?) ?charge').hasMatch(t))
    return (amount: amount - f, fee: fee);
  return (amount: amount, fee: fee);
}

/// Reads one message: a [Reading], or a [NotTransaction].
Object read(String body) {
  final t = normalize(body);
  final why = whyNot(t);
  if (why != null) return NotTransaction(why);
  final money = _findMoney(t);
  if (money.isEmpty) return const NotTransaction('no money');
  final flow = readFlow(t);
  if (flow == null) return const NotTransaction('no movement');

  final spans = <String, (int, int)>{};
  int? pick(String label, {bool last = false}) {
    final all = money.where((m) => m.label == label).toList();
    if (all.isEmpty) return null;
    final m = last ? all.last : all.first;
    spans[label] = (m.start, m.end);
    return m.value;
  }

  final plain = money.where((m) => m.label == null).toList();
  int? amount;
  if (plain.isNotEmpty) {
    amount = plain.first.value;
    spans['amount'] = (plain.first.start, plain.first.end);
  }
  final balance = pick('balance', last: true);
  final total = pick('total');
  var fee = pick('fee') ?? 0;
  final vat = pick('vat') ?? 0;
  final levy = pick('levy') ?? 0;
  if (amount == null && total == null) {
    // "You have paid a one-time fee of ETB 100": the fee is the amount.
    if (fee == 0) return const NotTransaction('no amount');
    amount = fee;
    fee = 0;
    spans['amount'] = spans.remove('fee')!;
  }
  final s = settle(t, amount, fee, vat, levy, total);
  if (s.amount <= 0 && s.fee + vat + levy <= 0) return const NotTransaction('no amount');

  bool free((int, int) a) => spans.values.every((b) => a.$2 <= b.$1 || a.$1 >= b.$2);

  String? account;
  for (final re in [if (flow == Flow.incoming) _ownAccount else ..._sent, ..._account]) {
    final m = re.firstMatch(t);
    if (m == null) continue;
    final x = m.namedGroup('x')!;
    if (accountKey(x) == null) continue;
    final sp = _span(t, m, 'x');
    if (!free(sp)) continue;
    account = x;
    spans['account'] = sp;
    break;
  }

  // What follows is thanks, links and advice.
  final cut = _tail.firstMatch(t)?.start ?? t.length;
  final core = t.substring(0, cut);
  String? party, partyAccount;
  for (final re in flow == Flow.outgoing ? _outParty : _inParty) {
    for (final m in re.allMatches(core)) {
      final raw = m.namedGroup('p')!;
      final name = cleanName(raw);
      if (name == null || _notName.hasMatch(name)) continue;
      final sp = _span(t, m, 'p');
      if (!free(sp)) continue;
      party = name;
      spans['party'] = sp;
      if (m.groupNames.contains('a') && m.namedGroup('a') != null) {
        final ap = _span(t, m, 'a');
        if (free(ap)) {
          partyAccount = m.namedGroup('a');
          spans['partyAccount'] = ap;
        }
      }
      break;
    }
    if (party != null) break;
  }

  if (party == null && flow == Flow.outgoing && _toTelebirr.hasMatch(core)) party = 'telebirr';

  String? ref;
  for (final re in _refs) {
    for (final m in re.allMatches(t)) {
      final r = m.namedGroup('r')!;
      if (!RegExp(r'\d').hasMatch(r)) continue;
      final sp = _span(t, m, 'r');
      if (!free(sp)) continue;
      ref = cleanRef(r);
      spans['ref'] = sp;
      break;
    }
    if (ref != null) break;
  }

  var c = 0.55;
  if (balance != null) c += .2;
  if (ref != null) c += .1;
  if (account != null) c += .1;
  if (party != null) c += .05;
  if (total != null && amount != null && total != amount + fee + vat + levy && total != amount) c -= .15;
  // Money that no label or rule accounts for.
  c -= .05 * (plain.length - 1).clamp(0, 3);

  return Reading(
    t,
    Parsed(
      flow: flow,
      kind: readKind(t, flow),
      amount: s.amount,
      fee: s.fee,
      vat: vat,
      levy: levy,
      balance: balance,
      party: party,
      partyAccount: partyAccount,
      account: account,
      ref: ref,
      owner: readOwner(t),
      confidence: c.clamp(0, 1).toDouble(),
    ),
    spans,
    c.clamp(0, 1).toDouble(),
  );
}

/// Links repeat the reference with the end of the account number behind it.
String cleanRef(String r) =>
    RegExp(r'^FT\d{5}[A-Z0-9]{5}', caseSensitive: false).hasMatch(r) ? r.substring(0, 12).toUpperCase() : r;
