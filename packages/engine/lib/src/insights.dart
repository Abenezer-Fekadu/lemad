import 'calendar.dart';
import 'categories.dart';
import 'ledger.dart';

class Totals {
  int earned = 0, spent = 0, fees = 0, count = 0;
  int get net => earned - spent;
  void add(Txn t) {
    earned += t.earned;
    spent += t.spent;
    fees += t.fees;
    count++;
  }
}

class Slice<T> {
  Slice(this.of);
  final T of;
  int amount = 0, count = 0;
}

/// One month of activity.
class MonthReport {
  MonthReport(this.month, Iterable<Txn> all) : txns = all.where((t) => month.has(t.date)).toList() {
    byDay = List.generate(month.days, (_) => Totals());
    byWeekday = List.generate(7, (_) => Totals());
    byHour = List.generate(24, (_) => Totals());
    for (final t in txns) {
      totals.add(t);
      byDay[daysBetween(month.start, t.date)].add(t);
      byWeekday[t.date.weekday - 1].add(t);
      byHour[t.date.hour].add(t);
      service += t.excluded ? 0 : t.fees - t.p.vat - t.p.levy;
      vat += t.excluded ? 0 : t.p.vat;
      levy += t.excluded ? 0 : t.p.levy;
    }
  }

  final Month month;
  final List<Txn> txns;
  final totals = Totals();
  late final List<Totals> byDay, byWeekday, byHour;
  int service = 0, vat = 0, levy = 0;

  int _of(Txn t, Side side) => side == Side.income ? t.earned : t.spent;

  List<Slice<Category>> categories(Side side) {
    final out = <String, Slice<Category>>{};
    for (final t in txns) {
      final a = _of(t, side);
      if (a == 0) continue;
      final c = side == Side.expense ? t.spentOn : t.category;
      final s = out.putIfAbsent(c.id, () => Slice(c));
      s.amount += a;
      s.count++;
    }
    return out.values.toList()..sort((a, b) => b.amount.compareTo(a.amount));
  }

  List<Slice<String>> parties(Side side) {
    final out = <String, Slice<String>>{};
    for (final t in txns) {
      final a = _of(t, side);
      if (a == 0 || !t.counts) continue;
      final s = out.putIfAbsent(nameKey(t.title), () => Slice(t.title));
      s.amount += a;
      s.count++;
    }
    return out.values.toList()..sort((a, b) => b.amount.compareTo(a.amount));
  }

  List<Slice<Account>> feesByAccount() {
    final out = <String, Slice<Account>>{};
    for (final t in txns) {
      if (t.fees == 0) continue;
      final s = out.putIfAbsent(t.account.id, () => Slice(t.account));
      s.amount += t.fees;
      s.count++;
    }
    return out.values.toList()..sort((a, b) => b.amount.compareTo(a.amount));
  }

  /// How many of its days have begun.
  int daysSoFar(DateTime now) => month.has(now) ? daysBetween(month.start, now) + 1 : (now.isBefore(month.start) ? 0 : month.days);
}

/// Something worth knowing, in words. [mood] is above zero if it is good.
class Note {
  const Note(this.icon, this.text, [this.mood = 0]);
  final String icon, text;
  final int mood;
}

const _weekdays = ['Mondays', 'Tuesdays', 'Wednesdays', 'Thursdays', 'Fridays', 'Saturdays', 'Sundays'];

List<Note> describe(MonthReport now, MonthReport before, {required DateTime today, required String Function(int) money}) {
  final out = <Note>[];
  final t = now.totals;
  if (t.count == 0) return out;
  final current = now.month.has(today);
  final days = now.daysSoFar(today);

  int until(MonthReport r, int Function(Totals) f) => r.byDay.take(days).fold(0, (a, d) => a + f(d));
  final past = current ? until(before, (d) => d.spent) : before.totals.spent;
  if (past > 0 && t.spent > 0) {
    final change = ((t.spent - past) / past * 100).round();
    final than = current ? 'you had by this day of ${before.month.name}' : 'in ${before.month.name}';
    if (change.abs() < 5) {
      out.add(Note('trend', 'You spent about as much as $than.'));
    } else {
      final by = change > 300 ? '${(t.spent / past).toStringAsFixed(1)} times as much as' : '${change.abs()}% ${change > 0 ? 'more' : 'less'} than';
      out.add(Note(change > 0 ? 'up' : 'down', 'You spent $by $than.', change > 0 ? -1 : 1));
    }
  }
  if (t.earned > 0 && !current) {
    final kept = (t.net / t.earned * 100).round();
    out.add(kept >= 0 ? Note('save', 'You kept $kept% of what came in.', kept >= 10 ? 1 : 0) : Note('warn', 'You spent ${money(-t.net)} more than came in.', -1));
  }
  if (current && days >= 5 && days < now.month.days) {
    // What was still to come at this point last month says more than an average, as rent is paid once.
    final rest = past > 0 ? before.totals.spent - past : t.spent ~/ days * (now.month.days - days);
    out.add(Note('forecast', 'If the rest goes as usual, ${now.month.name} ends at about ${money(t.spent + rest)}.'));
  }
  if (t.fees > 0) {
    final share = t.spent == 0 ? 0.0 : t.fees / t.spent * 100;
    out.add(Note('fees', 'Fees took ${money(t.fees)}${share >= .1 ? ', ${share.toStringAsFixed(1)}% of your spending' : ''}.', share > 2 ? -1 : 0));
  }
  final cats = now.categories(Side.expense);
  if (cats.isNotEmpty && t.spent > 0) {
    final c = cats.first;
    out.add(Note(c.of.icon, '${c.of.name} is your largest expense, ${(c.amount / t.spent * 100).round()}% of the total.'));
    final old = {for (final s in before.categories(Side.expense)) s.of.id: s.amount};
    if (!current) {
      final risen = cats.where((s) => (old[s.of.id] ?? 0) > 0 && s.amount > old[s.of.id]! * 1.5 && s.amount - old[s.of.id]! > t.spent ~/ 20).toList();
      if (risen.isNotEmpty) out.add(Note('up', '${risen.first.of.name} rose from ${money(old[risen.first.of.id]!)} to ${money(risen.first.amount)}.', -1));
    }
  }
  if (now.txns.where((x) => x.spent > 0).length >= 10) {
    var top = 0;
    for (var i = 1; i < 7; i++) {
      if (now.byWeekday[i].spent > now.byWeekday[top].spent) top = i;
    }
    out.add(Note('calendar', '${_weekdays[top]} cost you most, ${money(now.byWeekday[top].spent)} in all.'));
  }
  final shops = now.parties(Side.expense).where((s) => s.count >= 3).toList()..sort((a, b) => b.count.compareTo(a.count));
  if (shops.isNotEmpty) out.add(Note('repeat', '${shops.first.count} payments went to ${shops.first.of}, ${money(shops.first.amount)} together.'));
  final quiet = now.byDay.take(days).where((d) => d.spent == 0).length;
  if (quiet >= 3) out.add(Note('calm', 'On $quiet days you spent nothing.', 1));
  return out;
}
