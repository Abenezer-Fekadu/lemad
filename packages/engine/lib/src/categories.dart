import 'model.dart';
import 'words.dart';

enum Side { expense, income }

/// Where money goes or comes from. Users add their own beside these.
class Category {
  const Category({
    required this.id,
    required this.name,
    required this.side,
    required this.icon,
    required this.color,
    this.words = const [],
    this.budget,
    this.custom = false,
    this.hidden = false,
  });

  final String id, name;

  /// The name as it is shown: those that Lemad comes with are translated.
  String get label => custom ? name : tr(name);
  final Side side;
  final String icon;

  /// A place in the palette of the charts, from 0 to 7.
  final int color;

  /// A transaction with one of these in the name of the other side belongs here.
  final List<String> words;

  /// What may be spent on it in a month.
  final int? budget;
  final bool custom, hidden;

  Category copyWith({
    String? name,
    Side? side,
    String? icon,
    int? color,
    List<String>? words,
    int? budget,
    bool noBudget = false,
    bool? hidden,
  }) => Category(
    id: id,
    name: name ?? this.name,
    side: side ?? this.side,
    icon: icon ?? this.icon,
    color: color ?? this.color,
    words: words ?? this.words,
    budget: noBudget ? null : budget ?? this.budget,
    custom: custom,
    hidden: hidden ?? this.hidden,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'side': side.name,
    'icon': icon,
    'color': color,
    'words': words,
    if (budget != null) 'budget': budget,
    if (custom) 'custom': true,
    if (hidden) 'hidden': true,
  };

  factory Category.fromJson(Map<String, Object?> j) => Category(
    id: j['id'] as String,
    name: j['name'] as String,
    side: j['side'] == 'income' ? Side.income : Side.expense,
    icon: j['icon'] as String? ?? 'other',
    color: (j['color'] as num? ?? 0).round() % 8,
    words: [...(j['words'] as List? ?? const []).cast<String>()],
    budget: (j['budget'] as num?)?.round(),
    custom: j['custom'] as bool? ?? false,
    hidden: j['hidden'] as bool? ?? false,
  );
}

const defaultCategories = <Category>[
  Category(
    id: 'food',
    name: 'Eating out',
    side: Side.expense,
    icon: 'food',
    color: 1,
    words: [
      'restaurant',
      'cafe',
      'coffee',
      'kitchen',
      'burger',
      'pizza',
      'juice',
      'bakery',
      'pastry',
      'kaldis',
      'tomoca',
      'food',
      'lounge',
      'bar',
      'grill',
      'chicken',
      'deliver addis',
      'beu delivery',
      'kurt',
      'megeb',
      'butchery',
      'catering',
    ],
  ),
  Category(
    id: 'groceries',
    name: 'Groceries',
    side: Side.expense,
    icon: 'groceries',
    color: 5,
    words: [
      'supermarket',
      'mini market',
      'minimarket',
      'market',
      'grocery',
      'mart',
      'shoa',
      'queens',
      'fresh corner',
      'fruit',
      'vegetable',
      'suk',
    ],
  ),
  Category(
    id: 'transport',
    name: 'Transport',
    side: Side.expense,
    icon: 'transport',
    color: 0,
    words: [
      'ride',
      'rides',
      'feres',
      'yango',
      'zayride',
      'taxi',
      'transport',
      'bus',
      'driver',
      'parking',
      'seregela',
      'anbessa',
      'sheger',
      'light rail',
    ],
  ),
  Category(
    id: 'fuel',
    name: 'Fuel',
    side: Side.expense,
    icon: 'fuel',
    color: 3,
    words: [
      'fuel',
      'total energies',
      'totalenergies',
      'noc',
      'oilibya',
      'ola energy',
      'yetebaberut',
      'gas station',
      'petroleum',
      'kobil',
      'charging station',
    ],
  ),
  Category(
    id: 'airtime',
    name: 'Airtime & data',
    side: Side.expense,
    icon: 'airtime',
    color: 2,
    words: ['airtime', 'ethio telecom', 'ethiotelecom', 'safaricom', 'internet package', 'top up', 'package'],
  ),
  Category(
    id: 'bills',
    name: 'Bills & utilities',
    side: Side.expense,
    icon: 'bills',
    color: 6,
    words: [
      'electric',
      'electricity',
      'water and sewerage',
      'water',
      'utility',
      'dstv',
      'canal',
      'websprix',
      'internet',
      'wifi',
      'bill',
      'postpaid',
      'insurance',
    ],
  ),
  Category(
    id: 'shopping',
    name: 'Shopping',
    side: Side.expense,
    icon: 'shopping',
    color: 4,
    words: [
      'shop',
      'store',
      'boutique',
      'fashion',
      'electronics',
      'mall',
      'trading',
      'cosmetics',
      'furniture',
      'shopping',
      'clothing',
      'zmall',
      'jumia',
    ],
  ),
  Category(
    id: 'home',
    name: 'Rent & home',
    side: Side.expense,
    icon: 'home',
    color: 7,
    words: ['rent', 'house rent', 'real estate', 'landlord', 'condominium', 'housing'],
  ),
  Category(
    id: 'health',
    name: 'Health',
    side: Side.expense,
    icon: 'health',
    color: 7,
    words: [
      'hospital',
      'clinic',
      'pharmacy',
      'medical',
      'health',
      'dental',
      'laboratory',
      'drug store',
      'gym',
      'fitness',
    ],
  ),
  Category(
    id: 'education',
    name: 'Education',
    side: Side.expense,
    icon: 'education',
    color: 0,
    words: ['school', 'university', 'college', 'academy', 'tuition', 'training', 'books', 'library', 'kindergarten'],
  ),
  Category(
    id: 'fun',
    name: 'Entertainment',
    side: Side.expense,
    icon: 'fun',
    color: 6,
    words: [
      'cinema',
      'streaming',
      'netflix',
      'spotify',
      'game',
      'bet',
      'betting',
      'lottery',
      'event',
      'ticket',
      'telegram',
    ],
  ),
  Category(
    id: 'travel',
    name: 'Travel',
    side: Side.expense,
    icon: 'travel',
    color: 2,
    words: ['airlines', 'airways', 'hotel', 'resort', 'travel', 'tour', 'guest house', 'pension', 'visa'],
  ),
  Category(
    id: 'giving',
    name: 'Giving',
    side: Side.expense,
    icon: 'giving',
    color: 4,
    words: [
      'church',
      'mosque',
      'charity',
      'donation',
      'mekedonia',
      'foundation',
      'relief',
      'association',
      'edir',
      'iddir',
    ],
  ),
  Category(
    id: 'government',
    name: 'Government & fines',
    side: Side.expense,
    icon: 'government',
    color: 3,
    words: [
      'authority',
      'ministry',
      'customs',
      'revenue',
      'penalty',
      'traffic management',
      'immigration',
      'office of',
      'municipality',
      'fayda',
      'tax',
    ],
  ),
  Category(id: 'people', name: 'Sent to people', side: Side.expense, icon: 'people', color: 1),
  Category(id: 'cash', name: 'Cash withdrawn', side: Side.expense, icon: 'cash', color: 5),
  Category(id: 'fees', name: 'Bank fees', side: Side.expense, icon: 'fees', color: 7),
  Category(id: 'loan-out', name: 'Loan repaid', side: Side.expense, icon: 'loan', color: 3),
  Category(id: 'other-out', name: 'Other spending', side: Side.expense, icon: 'other', color: 6),
  Category(
    id: 'salary',
    name: 'Salary',
    side: Side.income,
    icon: 'salary',
    color: 2,
    words: ['salary', 'payroll', 'wage', 'wages'],
  ),
  Category(
    id: 'business',
    name: 'Business',
    side: Side.income,
    icon: 'business',
    color: 0,
    words: ['plc', 'trading', 'company', 'enterprise', 'consult', 'studio', 'technologies', 's.c'],
  ),
  Category(id: 'received', name: 'From people', side: Side.income, icon: 'people', color: 3),
  Category(id: 'deposit', name: 'Cash deposited', side: Side.income, icon: 'cash', color: 5),
  Category(id: 'interest', name: 'Interest', side: Side.income, icon: 'interest', color: 6),
  Category(id: 'refund', name: 'Refunds', side: Side.income, icon: 'refund', color: 4),
  Category(id: 'loan-in', name: 'Loan received', side: Side.income, icon: 'loan', color: 7),
  Category(id: 'other-in', name: 'Other income', side: Side.income, icon: 'other', color: 1),
];

/// What the user said about one name: from then on, it always belongs to the category.
class NameRule {
  const NameRule(this.name, this.category);
  final String name, category;
  Map<String, Object?> toJson() => {'name': name, 'category': category};
  factory NameRule.fromJson(Map<String, Object?> j) => NameRule(j['name'] as String, j['category'] as String);
}

String nameKey(String? s) => (s ?? '').toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

class Categorizer {
  Categorizer(this.categories, Iterable<NameRule> rules)
    : _rules = {for (final r in rules) nameKey(r.name): r.category} {
    for (final c in categories) {
      byId[c.id] = c;
      if (c.hidden) continue;
      for (final w in c.words) {
        final x = nameKey(w);
        if (x.isNotEmpty) _words.add((x, RegExp('(?:^|[^a-z0-9])${RegExp.escape(x)}(?:[^a-z0-9]|\$)'), c));
      }
    }
    // Those of the user first, then the longest: "water and sewerage authority" is no authority.
    _words.sort((a, b) => a.$3.custom != b.$3.custom ? (a.$3.custom ? -1 : 1) : b.$1.length.compareTo(a.$1.length));
  }

  final List<Category> categories;
  final byId = <String, Category>{};
  final Map<String, String> _rules;
  final _words = <(String, RegExp, Category)>[];

  Category pick(Parsed p) {
    final side = p.flow == Flow.incoming ? Side.income : Side.expense;
    Category at(String id) =>
        byId[id] ?? categories.firstWhere((c) => c.side == side, orElse: () => defaultCategories.last);
    final name = nameKey(p.party);
    final ruled = byId[_rules[name]];
    if (ruled != null && ruled.side == side) return ruled;

    switch ((p.kind, p.flow)) {
      case (Kind.fee, Flow.outgoing):
        return at('fees');
      case (Kind.airtime, Flow.outgoing):
        return at('airtime');
      case (Kind.withdrawal, Flow.outgoing):
        return at('cash');
      case (Kind.loan, Flow.outgoing):
        return at('loan-out');
      case (Kind.loan, Flow.incoming):
        return at('loan-in');
      case (Kind.salary, Flow.incoming):
        return at('salary');
      case (Kind.interest, Flow.incoming):
        return at('interest');
      case (Kind.reversal, Flow.incoming):
        return at('refund');
      default:
    }
    if (name.isNotEmpty) {
      for (final (_, re, c) in _words) {
        if (c.side == side && re.hasMatch(name)) return c;
      }
    }
    if (p.kind == Kind.deposit) return at('deposit');
    final person = p.party != null && p.kind == Kind.transfer;
    if (side == Side.income) return at(person ? 'received' : 'other-in');
    return at(person ? 'people' : 'other-out');
  }
}
