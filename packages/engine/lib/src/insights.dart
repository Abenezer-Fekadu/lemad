import 'calendar.dart';
import 'categories.dart';
import 'ledger.dart';
import 'words.dart';

class Totals {
  int earned = 0, spent = 0, fees = 0, count = 0;
  int get net => earned - spent;
  void add(Txn t) {
    earned += t.earned;
    spent += t.spent;
    fees += t.fees;
    count++;
  }

  /// Only what of it is in the category [id].
  void addWithin(Txn t, String id) {
    final n = t.within(id);
    t.incoming ? earned += n : spent += n;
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
      if (_of(t, side) == 0) continue;
      for (final (c, a) in t.places) {
        final s = out.putIfAbsent(c.id, () => Slice(c));
        s.amount += a;
        s.count++;
      }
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
  int daysSoFar(DateTime now) =>
      month.has(now) ? daysBetween(month.start, now) + 1 : (now.isBefore(month.start) ? 0 : month.days);
}

/// What a month will have cost, [days] into it. What was still to come at this point of the month [before] says more
/// than an average, as rent is paid once.
int expectedSpending(MonthReport now, MonthReport before, int days) {
  final spent = now.totals.spent;
  final past = [for (final d in before.byDay.take(days)) d.spent].fold(0, (a, b) => a + b);
  return spent + (past > 0 ? before.totals.spent - past : spent ~/ days * (now.month.days - days));
}

/// Something worth knowing, in words. [mood] is above zero if it is good.
class Note {
  const Note(this.icon, this.text, [this.mood = 0]);
  final String icon, text;
  final int mood;
}

List<String> get _weekdays => [
  tr('Mondays'),
  tr('Tuesdays'),
  tr('Wednesdays'),
  tr('Thursdays'),
  tr('Fridays'),
  tr('Saturdays'),
  tr('Sundays'),
];

List<Note> describe(
  MonthReport now,
  MonthReport before, {
  required DateTime today,
  required String Function(int) money,
}) {
  final out = <Note>[];
  final t = now.totals;
  if (t.count == 0) return out;
  final current = now.month.has(today);
  final days = now.daysSoFar(today);

  int until(MonthReport r, int Function(Totals) f) => r.byDay.take(days).fold(0, (a, d) => a + f(d));
  final past = current ? until(before, (d) => d.spent) : before.totals.spent;
  if (past > 0 && t.spent > 0) {
    final change = ((t.spent - past) / past * 100).round();
    final than = current ? tr('you had by this day of {0}', [before.month.name]) : tr('in {0}', [before.month.name]);
    if (change.abs() < 5) {
      out.add(Note('trend', tr('You spent about as much as {0}.', [than])));
    } else {
      final by = change > 300
          ? tr('{0} times as much as', [(t.spent / past).toStringAsFixed(1)])
          : tr('{0}% {1} than', [change.abs(), change > 0 ? tr('more') : tr('less')]);
      out.add(Note(change > 0 ? 'up' : 'down', tr('You spent {0} {1}.', [by, than]), change > 0 ? -1 : 1));
    }
  }
  if (t.earned > 0 && !current) {
    final kept = (t.net / t.earned * 100).round();
    out.add(
      kept >= 0
          ? Note('save', tr('You kept {0}% of what came in.', [kept]), kept >= 10 ? 1 : 0)
          : Note('warn', tr('You spent {0} more than came in.', [money(-t.net)]), -1),
    );
  }
  if (current && days >= 5 && days < now.month.days) {
    out.add(
      Note(
        'forecast',
        tr('If the rest goes as usual, {0} ends at about {1}.', [
          now.month.name,
          money(expectedSpending(now, before, days)),
        ]),
      ),
    );
  }
  if (t.fees > 0) {
    final share = t.spent == 0 ? 0.0 : t.fees / t.spent * 100;
    out.add(
      Note(
        'fees',
        tr('Fees took {0}{1}.', [
          money(t.fees),
          share >= .1 ? tr(', {0}% of your spending', [share.toStringAsFixed(1)]) : '',
        ]),
        share > 2 ? -1 : 0,
      ),
    );
  }
  final cats = now.categories(Side.expense);
  if (cats.isNotEmpty && t.spent > 0) {
    final c = cats.first;
    out.add(
      Note(
        c.of.icon,
        tr('{0} is your largest expense, {1}% of the total.', [c.of.label, (c.amount / t.spent * 100).round()]),
      ),
    );
    final old = {for (final s in before.categories(Side.expense)) s.of.id: s.amount};
    if (!current) {
      final risen = cats
          .where(
            (s) =>
                (old[s.of.id] ?? 0) > 0 && s.amount > old[s.of.id]! * 1.5 && s.amount - old[s.of.id]! > t.spent ~/ 20,
          )
          .toList();
      if (risen.isNotEmpty)
        out.add(
          Note(
            'up',
            tr('{0} rose from {1} to {2}.', [
              risen.first.of.label,
              money(old[risen.first.of.id]!),
              money(risen.first.amount),
            ]),
            -1,
          ),
        );
    }
  }
  if (now.txns.where((x) => x.spent > 0).length >= 10) {
    var top = 0;
    for (var i = 1; i < 7; i++) {
      if (now.byWeekday[i].spent > now.byWeekday[top].spent) top = i;
    }
    out.add(Note('calendar', tr('{0} cost you most, {1} in all.', [_weekdays[top], money(now.byWeekday[top].spent)])));
  }
  final shops = now.parties(Side.expense).where((s) => s.count >= 3).toList()
    ..sort((a, b) => b.count.compareTo(a.count));
  if (shops.isNotEmpty)
    out.add(
      Note(
        'repeat',
        tr('{0} payments went to {1}, {2} together.', [shops.first.count, shops.first.of, money(shops.first.amount)]),
      ),
    );
  final quiet = now.byDay.take(days).where((d) => d.spent == 0).length;
  if (quiet >= 3) out.add(Note('calm', tr('On {0} days you spent nothing.', [quiet]), 1));
  return out;
}
