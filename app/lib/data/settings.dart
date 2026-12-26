import 'package:lemad_engine/lemad_engine.dart';

enum Look { system, light, dark, black }

/// Everything that can be set. It is read with defaults, so that an older or newer file still works.
class Settings {
  Settings([Map<String, Object?>? j]) {
    if (j == null) return;
    T pick<T extends Enum>(List<T> all, String key, T or) => all.firstWhere((v) => v.name == j[key], orElse: () => or);
    onboarded = j['onboarded'] as bool? ?? onboarded;
    demo = j['demo'] as bool? ?? demo;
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
    autoUpdate = j['autoUpdate'] as bool? ?? autoUpdate;
    autoExtractors = j['autoExtractors'] as bool? ?? autoExtractors;
    chart = j['chart'] as String? ?? chart;
    split = j['split'] as String? ?? split;
    budget = (j['budget'] as num?)?.round();
    final cards = (j['cards'] as List?)?.cast<String>();
    if (cards != null) {
      this.cards = cards.where(allCards.contains).toList();
      // Cards that came with a later version are shown at the end.
      final known = (j['knownCards'] as List?)?.cast<String>() ?? allCards;
      this.cards.addAll(allCards.where((c) => !known.contains(c)));
    }
  }

  static const allCards = ['flow', 'accounts', 'notes', 'budget', 'categories', 'recent'];

  bool onboarded = false, demo = false;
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
  int dailyMinute = 21 * 60;
  bool autoUpdate = true, autoExtractors = true;

  /// The charts that were looked at last.
  String chart = 'bars', split = 'donut';
  int? budget;
  List<String> cards = [...allCards];

  bool get locked => pin != null;

  Map<String, Object?> toJson() => {
        'onboarded': onboarded,
        'demo': demo,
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
        'autoUpdate': autoUpdate,
        'autoExtractors': autoExtractors,
        'chart': chart,
        'split': split,
        if (budget != null) 'budget': budget,
        'cards': cards,
        'knownCards': allCards,
      };
}
