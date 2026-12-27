import 'words.dart';

enum CalendarKind { gregorian, ethiopian }

const _gregorian = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];
const _ethiopian = [
  'Meskerem',
  'Tikimt',
  'Hidar',
  'Tahsas',
  'Tir',
  'Yekatit',
  'Megabit',
  'Miyazya',
  'Ginbot',
  'Sene',
  'Hamle',
  'Nehase',
  'Pagume',
];

int _jdn(DateTime d) => DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 86400000 + 2440588;
DateTime _day(int jdn) {
  final u = DateTime.fromMillisecondsSinceEpoch((jdn - 2440588) * 86400000, isUtc: true);
  return DateTime(u.year, u.month, u.day);
}

/// Year, month and day in the Ethiopian calendar.
(int, int, int) toEthiopian(DateTime d) {
  final j = _jdn(d) - 1723856;
  final r = j % 1461;
  final n = r % 365 + 365 * (r ~/ 1460);
  return (4 * (j ~/ 1461) + r ~/ 365 - r ~/ 1460, n ~/ 30 + 1, n % 30 + 1);
}

DateTime fromEthiopian(int year, int month, int day) =>
    _day(1723856 + 365 * year + year ~/ 4 + 30 * (month - 1) + day - 1);

DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);
int daysBetween(DateTime a, DateTime b) => _jdn(b) - _jdn(a);

/// A month in either calendar. Pagume, of five or six days, belongs to Nehase, so that months can be compared.
class Month {
  Month._(this.kind, this.year, this.month, this.start, this.end);

  factory Month(CalendarKind kind, int year, int month) {
    if (kind == CalendarKind.gregorian)
      return Month._(kind, year, month, DateTime(year, month), DateTime(year, month + 1));
    return Month._(
      kind,
      year,
      month,
      fromEthiopian(year, month, 1),
      month == 12 ? fromEthiopian(year + 1, 1, 1) : fromEthiopian(year, month + 1, 1),
    );
  }

  factory Month.of(DateTime d, CalendarKind kind) {
    if (kind == CalendarKind.gregorian) return Month(kind, d.year, d.month);
    final (y, m, _) = toEthiopian(d);
    return Month(kind, y, m > 12 ? 12 : m);
  }

  final CalendarKind kind;
  final int year, month;
  final DateTime start, end;

  int get days => daysBetween(start, end);
  bool has(DateTime d) => !d.isBefore(start) && d.isBefore(end);
  String get name => tr((kind == CalendarKind.gregorian ? _gregorian : _ethiopian)[month - 1]);
  String get short => _short(name);
  String get label => '$name $year';

  Month plus(int n) {
    final i = year * 12 + month - 1 + n;
    return Month(kind, i ~/ 12, i % 12 + 1);
  }

  int get index => year * 12 + month - 1;

  @override
  bool operator ==(Object other) => other is Month && other.kind == kind && other.index == index;
  @override
  int get hashCode => Object.hash(kind, index);
}

String _short(String name) => name.length <= 3 ? name : name.substring(0, 3);

/// "26 Dec" or "17 Tahsas".
String dayLabel(DateTime d, CalendarKind kind, {bool year = false}) {
  if (kind == CalendarKind.gregorian)
    return '${d.day} ${_short(tr(_gregorian[d.month - 1]))}${year ? ' ${d.year}' : ''}';
  final (y, m, day) = toEthiopian(d);
  return '$day ${tr(_ethiopian[m - 1])}${year ? ' $y' : ''}';
}
