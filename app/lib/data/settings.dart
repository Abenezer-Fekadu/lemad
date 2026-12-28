import 'package:lemad_engine/lemad_engine.dart';

enum Look { system, light, dark, black }

/// Everything that can be set. It is read with defaults, so that an older or newer file still works.
class Settings {
  Settings([Map<String, Object?>? j]) {
    if (j == null) return;
    T pick<T extends Enum>(List<T> all, String key, T or) => all.firstWhere((v) => v.name == j[key], orElse: () => or);
    onboarded = j['onboarded'] as bool? ?? onboarded;
    demo = j['demo'] as bool? ?? demo;
    language = j['language'] as String? ?? language;
    look = pick(Look.values, 'look', look);
    accent = j['accent'] as String? ?? accent;
    calendar = pick(CalendarKind.values, 'calendar', calendar);
    hideAmounts = j['hideAmounts'] as bool? ?? hideAmounts;
    cents = j['cents'] as bool? ?? cents;
    currency = j['currency'] as String? ?? currency;
    motion = j['motion'] as bool? ?? motion;
    pin = j['pin'] as String?;
    salt = j['salt'] as String?;
    biometric = j['biometric'] as bool? ?? biometric;
    lockAfter = (j['lockAfter'] as num?)?.round() ?? lockAfter;
    secure = j['secure'] as bool? ?? secure;
    notifyTransactions = j['notifyTransactions'] as bool? ?? notifyTransactions;
    notifyDaily = j['notifyDaily'] as bool? ?? notifyDaily;
    dailyMinute = (j['dailyMinute'] as num?)?.round() ?? dailyMinute;
    notifyBudgets = j['notifyBudgets'] as bool? ?? notifyBudgets;
    notifyFormats = j['notifyFormats'] as bool? ?? notifyFormats;
    notifyBills = j['notifyBills'] as bool? ?? notifyBills;
    notifyUnusual = j['notifyUnusual'] as bool? ?? notifyUnusual;
    widgetAmounts = j['widgetAmounts'] as bool? ?? widgetAmounts;
    missed = (j['missed'] as num?)?.round() ?? missed;
    autoUpdate = j['autoUpdate'] as bool? ?? autoUpdate;
    autoExtractors = j['autoExtractors'] as bool? ?? autoExtractors;
    chart = j['chart'] as String? ?? chart;
    split = j['split'] as String? ?? split;
    font = j['font'] as String? ?? font;
    textSize = (j['textSize'] as num?)?.toDouble() ?? textSize;
    bar = j['bar'] as String? ?? bar;
    shareName = j['shareName'] as String?;
    shareId = j['shareId'] as String?;
    shareBudget = (j['shareBudget'] as num?)?.round();
    shareCategories = (j['shareCategories'] as List?)?.cast<String>();
    budget = (j['budget'] as num?)?.round();
    final cards = (j['cards'] as List?)?.cast<String>();
    if (cards != null) {
      this.cards = cards.where(allCards.contains).toList();
      // Cards that came with a later version are shown after the one that they follow, or at the end.
      final known = (j['knownCards'] as List?)?.cast<String>() ?? allCards;
      for (final (i, c) in allCards.indexed) {
        if (known.contains(c)) continue;
        final at = i == 0 ? -1 : this.cards.indexOf(allCards[i - 1]);
        at < 0 ? this.cards.add(c) : this.cards.insert(at + 1, c);
      }
    }
  }

  static const allCards = ['quick', 'flow', 'accounts', 'notes', 'budget', 'bills', 'goals', 'categories', 'recent'];

  bool onboarded = false, demo = false;

  /// 'system', or the code of one of [languages].
  String language = 'system';
  Look look = Look.system;
  String accent = 'highland';
  CalendarKind calendar = CalendarKind.gregorian;
  bool hideAmounts = false, cents = true, motion = true;
  String currency = 'ETB';

  String? pin, salt;
  bool biometric = false, secure = true;

  /// Seconds in the background before it locks.
  int lockAfter = 30;

  bool notifyTransactions = true, notifyDaily = true, notifyBudgets = true, notifyFormats = true;
  bool notifyBills = true, notifyUnusual = true;
  int dailyMinute = 21 * 60;

  /// With a PIN, whether the widget still shows amounts.
  bool widgetAmounts = false;

  /// Messages that were only found when the app was opened, since the user last looked into why.
  int missed = 0;
  bool autoUpdate = true, autoExtractors = true;

  /// The charts that were looked at last.
  String chart = 'bars', split = 'donut';
  int? budget;

  /// The typeface, the size of text against that of the device, and the bar at the bottom: glass, solid or colour.
  String font = 'lemad', bar = 'glass';
  double textSize = 1;

  /// The budget that is kept with others: who this is, how much for a month, and which categories count. Null is all.
  String? shareName, shareId;
  int? shareBudget;
  List<String>? shareCategories;
  List<String> cards = [...allCards];

  bool get locked => pin != null;

  Map<String, Object?> toJson() => {
    'onboarded': onboarded,
    'demo': demo,
    'language': language,
    'look': look.name,
    'accent': accent,
    'calendar': calendar.name,
    'hideAmounts': hideAmounts,
    'cents': cents,
    'currency': currency,
    'motion': motion,
    if (pin != null) 'pin': pin,
    if (salt != null) 'salt': salt,
    'biometric': biometric,
    'lockAfter': lockAfter,
    'secure': secure,
    'notifyTransactions': notifyTransactions,
    'notifyDaily': notifyDaily,
    'dailyMinute': dailyMinute,
    'notifyBudgets': notifyBudgets,
    'notifyFormats': notifyFormats,
    'notifyBills': notifyBills,
    'notifyUnusual': notifyUnusual,
    'widgetAmounts': widgetAmounts,
    'missed': missed,
    'autoUpdate': autoUpdate,
    'autoExtractors': autoExtractors,
    'chart': chart,
    'split': split,
    if (budget != null) 'budget': budget,
    'font': font,
    'textSize': textSize,
    'bar': bar,
    if (shareName != null) 'shareName': shareName,
    if (shareId != null) 'shareId': shareId,
    if (shareBudget != null) 'shareBudget': shareBudget,
    if (shareCategories != null) 'shareCategories': shareCategories,
    'cards': cards,
    'knownCards': allCards,
  };
}
