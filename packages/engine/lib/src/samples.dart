import 'dart:math';

import 'model.dart';

String _m(int santim) {
  final s = (santim / 100).toStringAsFixed(2);
  final dot = s.indexOf('.');
  return s.substring(0, dot).replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},') + s.substring(dot);
}

String _two(int n) => '$n'.padLeft(2, '0');
String _date(DateTime d) => '${_two(d.day)}/${_two(d.month)}/${d.year}';
String _time(DateTime d) => '${_two(d.hour)}:${_two(d.minute)}:${_two(d.second)}';

/// Half a year of messages of someone who does not exist, for a look around without an inbox. They have the
/// formats of real ones, and go through the same engine.
List<RawMessage> sampleMessages(DateTime now, {int months = 6, int seed = 7}) {
  final r = Random(seed);
  final out = <RawMessage>[];
  var cbe = 1845000, tele = 236000, boa = 6420000;
  const letters = 'ABCDEFGHJKLMNPQRSTUVWXYZ0123456789';
  String code(int n) => List.generate(n, (_) => letters[r.nextInt(letters.length)]).join();
  String teleRef() => 'D${code(7)}${r.nextInt(90) + 10}';
  String ft(DateTime d) =>
      'FT${d.year % 100}${'${d.difference(DateTime(d.year)).inDays + 1}'.padLeft(3, '0')}${code(4)}${r.nextInt(10)}';
  const link =
      'To download your payment information please click this link: https://transactioninfo.ethiotelecom.et/receipt/';
  const thanks = ' Thank you for using telebirr Ethio telecom';

  void say(String who, DateTime d, String body) {
    if (!d.isAfter(now)) out.add(RawMessage(sender: who, body: body, date: d));
  }

  (int, int, int) charges(int amount) {
    final fee = amount < 100000 ? 50 : (amount < 1000000 ? 300 : 1000);
    return (fee, (fee * .15).round(), (fee * .05).round());
  }

  // CBE added its disaster recovery charge and a new wording on the way.
  final changed = DateTime(now.year, now.month - 3, 9);

  bool cbeOut(DateTime d, int amount, String to, String number) {
    final (f, v, l0) = charges(amount);
    final l = d.isBefore(changed) ? 0 : l0;
    final total = amount + f + v + l;
    if (cbe < total || d.isAfter(now)) return false;
    cbe -= total;
    say(
      'CBE',
      d,
      d.isBefore(changed)
          ? 'Dear Abebe, You have transfered ETB ${_m(amount)} to $to on ${_date(d)} at ${_time(d)} from your account 1*****4821. Your account has been debited with a S.charge of ETB ${_m(f)} and  15% VAT of ETB${_m(v)}, with a total of ETB${_m(total)}. Your Current Balance is ETB ${_m(cbe)}. Thank you for Banking with CBE! https://apps.cbe.com.et:100/?id=${ft(d)}14824821'
          : 'Dear Abebe Kebede Tadesse You have successfully transferred ETB ${_m(amount)} from account 1********4821 to account $number ($to). Service charge of ETB ${_m(f)} and VAT(15%) of ETB${_m(v)} and Disaster Recovery(5%) of ${_m(l)} with total of ETB${_m(total)} .Your current balance is ETB${_m(cbe)}. Thanks for Banking with CBE. https://mbreciept.cbe.com.et/v2-${code(16)}  for feedback: https://forms.gle/${code(12)}',
    );
    return true;
  }

  void cbeIn(DateTime d, int amount, String from) {
    if (d.isAfter(now)) return;
    cbe += amount;
    say(
      'CBE',
      d,
      'Dear Abebe your Account 1*****4821 has been Credited with ETB ${_m(amount)} from $from, on ${_date(d)} at ${_time(d)} with Ref No ${ft(d)} Your Current Balance is ETB ${_m(cbe)}. Thank you for Banking with CBE!',
    );
  }

  void pay(DateTime d, int amount, String Function(String when) what) {
    if (tele < amount || d.isAfter(now)) return;
    tele -= amount;
    final ref = teleRef();
    say(
      '127',
      d,
      'Dear Abebe \nYou have paid ETB ${_m(amount)} ${what('${_date(d)} ${_time(d)}')}. Your transaction number is $ref. Your current balance is ETB ${_m(tele)}.\n$link$ref$thanks',
    );
  }

  void send(DateTime d, int amount, String to, String phone) {
    final f = amount < 10000 ? 87 : 174, v = (f * .15).round();
    if (tele < amount + f + v || d.isAfter(now)) return;
    tele -= amount + f + v;
    final ref = teleRef();
    say(
      '127',
      d,
      'Dear Abebe \nYou have transferred ETB ${_m(amount)} to $to ($phone) on ${_date(d)} ${_time(d)}. Your transaction number is $ref. The service fee is  ETB ${_m(f)} and  15% VAT on the service fee is ETB ${_m(v)}. Your current E-Money Account  balance is ETB ${_m(tele)}. $link$ref$thanks',
    );
  }

  // Balances only add up if things happen in the order of their time.
  final plan = <(DateTime, void Function())>[];
  void then(DateTime d, void Function() f) {
    if (!d.isAfter(now)) plan.add((d, f));
  }

  void doAt(DateTime d, void Function(DateTime) f) => then(d, () => f(d));

  final shops = [
    ('Kaldis Coffee Bole', 180, 420),
    ('Tomoca Coffee', 90, 260),
    ('Lime Tree Restaurant', 450, 1100),
    ('Shoa Supermarket', 600, 2600),
    ('Queens Supermarket', 400, 1900), //
    ('Gishen Pharmacy', 150, 900),
    ('Century Cinema', 250, 500),
    ('Selam Bakery', 60, 180),
    ('Merkato Electronics', 900, 3800),
    ('Bole Fashion Store', 800, 2900),
  ];

  for (var back = months - 1; back >= 0; back--) {
    final first = DateTime(now.year, now.month - back);
    DateTime at(int day, int h, int m) => DateTime(first.year, first.month, day, h, m, r.nextInt(60));
    final days = DateTime(first.year, first.month + 1, 0).day;
    for (var day = 1; day <= days; day++) {
      final weekend = DateTime(first.year, first.month, day).weekday >= 5;
      if (day == 1) {
        final d = at(1, 9, 12);
        then(d, () {
          boa += 3850000;
          say(
            'BOA',
            d,
            'Dear Abebe, your account 9*****27 was credited with ETB 38,500.00 by Blue Nile Software PLC Salary. Available Balance: ETB ${_m(boa)}. Receipt: https://cs.bankofabyssinia.com/slip/?trx=${ft(d)}34127 Link your Fayda: https://cs.bankofabyssinia.com/fayda_connect For help, call 8397 (24/7 Toll-Free). Bank of Abyssinia.',
          );
        });
      }
      if (day == 2 || day == 15) {
        // Between one's own accounts: neither income nor spending.
        final d = at(day, 10, 3), n = day == 2 ? 1500000 : 600000;
        then(d, () {
          boa -= n + 575;
          say(
            'BOA',
            d,
            'Dear Abebe, your account 9*****27 was debited with ETB ${_m(n + 575)}. Available Balance: ETB ${_m(boa)}. Receipt: https://cs.bankofabyssinia.com/slip/?trx=${ft(d)}34127 Link your Fayda: https://cs.bankofabyssinia.com/fayda_connect For help, call 8397 (24/7 Toll-Free). Bank of Abyssinia.',
          );
          cbeIn(d.add(const Duration(minutes: 1)), n, 'Abebe Kebede Tadesse');
        });
      }
      if (day == 3) doAt(at(3, 8, 40), (d) => cbeOut(d, 900000, 'Almaz Girma Rent', '1********7730'));
      if (const [3, 10, 18, 25].contains(day)) {
        final d = at(day, 12, 20), n = 200000 + r.nextInt(3) * 50000;
        then(d, () {
          if (!cbeOut(d, n, 'telebirr account 251911000000', '0911000000')) return;
          tele += n;
          final when = d.add(const Duration(seconds: 40));
          say(
            '127',
            when,
            'Dear Abebe, \nYou have received ETB ${_m(n)} by transaction number ${teleRef()} on ${when.year}-${_two(when.month)}-${_two(when.day)} ${_time(when)} from Commercial Bank of Ethiopia to your telebirr Account 251911000000 - Abebe Kebede Tadesse. Your current balance is ETB ${_m(tele)}. Thank you for using telebirr Ethio telecom',
          );
        });
      }
      if (day == 5)
        doAt(
          at(5, 19, 5),
          (d) => pay(
            d,
            65000 + r.nextInt(30000),
            (w) => 'to Ethiopian Electric Utility with Payment number 100000000001 on $w',
          ),
        );
      if (day == 7 || day == 21)
        doAt(
          at(day, 8, 15),
          (d) => pay(d, 19900, (w) => 'for package Monthly Internet Package 6GB purchase made for 911000000 on $w'),
        );
      if (day == 12)
        doAt(at(12, 18, 44), (d) => pay(d, 50000, (w) => 'to Ethiopian Orthodox Tewahedo Church(77777) on $w'));
      if (day == 20) doAt(at(20, 14, 9), (d) => cbeIn(d, 350000 + r.nextInt(8) * 25000, 'Hana Bekele Alemu'));
      if (day == 28) {
        final d = at(28, 6, 0);
        then(d, () {
          boa -= 575;
          say(
            'BOA',
            d,
            'Dear Abebe, your account 9*****27 was debited with ETB 5.75 for the Mobile Banking Monthly Maintenance Fee, including 15% VAT and 5% Disaster Fund. Available balance: ETB ${_m(boa)}. Receipt: https://cs.bankofabyssinia.com/slip/?trx=${ft(d)}34127 For help, call 8397. Bank of Abyssinia.',
          );
        });
      }
      if (day == 14) {
        final d = at(14, 17, 30);
        then(d, () {
          cbe -= 201200;
          say(
            'CBE',
            d,
            'Dear Abebe Kebede Tadesse, an ATM withdrawal of ETB2,000.00 was made from your account 1********4821. If you authorized this transaction, no further action is required. If not, please contact the bank immediately. Service charge of ETB 10.00 and VAT(15%) of ETB1.50 and Disaster Recovery(5%) of 0.50 with total of ETB2,012.00 .Your current balance is ETB${_m(cbe)}. Thanks for Banking with CBE. https://mbreciept.cbe.com.et/v2-${code(16)}  for feedback: https://forms.gle/${code(12)}',
          );
        });
      }
      if (r.nextDouble() < .62) {
        doAt(
          at(day, 7 + r.nextInt(2), r.nextInt(60)),
          (d) => pay(d, 9000 + r.nextInt(28) * 1000, (w) => 'to Feres Transport(70011) on $w'),
        );
      }
      if (r.nextDouble() < (weekend ? .85 : .42)) {
        final (name, lo, hi) = shops[r.nextInt(shops.length)];
        doAt(
          at(day, weekend ? 15 + r.nextInt(6) : 12 + r.nextInt(8), r.nextInt(60)),
          (d) => pay(
            d,
            (lo + r.nextInt(hi - lo)) * 100,
            (w) => 'for goods purchased from ${500000 + name.length * 137} - ${name.toUpperCase()} on $w',
          ),
        );
      }
      if (r.nextDouble() < .12)
        doAt(
          at(day, 20, r.nextInt(60)),
          (d) => send(
            d,
            (100 + r.nextInt(9) * 50) * 100,
            const ['Dawit Alemu', 'Sara Tesfaye', 'Yonas Haile'][r.nextInt(3)],
            '2519****${1000 + r.nextInt(3) * 1111}',
          ),
        );
      if (day == 17) {
        say(
          '127',
          at(17, 11, 0),
          'Dear Customer, your one time password (OTP) is 482913. Do not share it with anyone. telebirr',
        );
        say('CBE', at(17, 11, 30), 'Dear Customer, your transfer of ETB 300.00 failed due to insufficient balance.');
      }
    }
  }
  plan.sort((a, b) => a.$1.compareTo(b.$1));
  for (final (_, f) in plan) {
    f();
  }
  return out..sort((a, b) => a.date.compareTo(b.date));
}
