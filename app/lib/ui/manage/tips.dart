import 'package:lemad_engine/lemad_engine.dart' show tr;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../../platform/native.dart';
import '../accounts.dart';
import '../activity.dart';
import '../calendar.dart';
import '../check.dart';
import '../fees.dart';
import '../parts.dart';
import 'about.dart';
import 'appearance.dart';
import 'categories.dart';
import 'messages.dart';
import 'publish.dart';
import 'restart.dart';
import 'groups.dart';
import 'vault.dart';

/// What one would not find by looking.
class TipsPage extends StatelessWidget {
  const TipsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final h = context.hues;
    Widget tip(IconData icon, int color, String title, String text, [Widget? page]) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(
        onTap: page == null ? null : () => context.go<void>(page),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Badge2(icon, h.palette[color]),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: context.text.titleMedium),
                  const SizedBox(height: 2),
                  Text(text, style: context.text.bodyMedium!.copyWith(color: h.soft)),
                  if (page != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(tr('Show me'), style: context.text.labelMedium!.copyWith(color: h.accent)),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return Page2(
      title: tr('Good to know'),
      lead: tr('Things that Lemad can do and that are easy to miss.'),
      children: [
        Head(tr('With a finger'), padding: EdgeInsets.fromLTRB(4, 0, 4, 10)),
        tip(
          Icons.swipe_rounded,
          0,
          tr('Slide along the bar'),
          tr('Put a finger on the bar below and move it. The pages follow.'),
        ),
        tip(
          Icons.touch_app_rounded,
          6,
          tr('Hold a part of the bar'),
          tr('Home hides your amounts, Activity adds cash, Insights opens the fees, and Manage opens the look.'),
        ),
        tip(
          Icons.bar_chart_rounded,
          1,
          tr('Touch any chart'),
          tr('It says what that day or month was. Touch the label to open its transactions.'),
        ),
        tip(
          Icons.water_rounded,
          0,
          tr('Play with the charts'),
          tr(
            'Run a finger around the ring, touch a stream of the river twice to open it, and stir what is left of your budget.',
          ),
        ),
        if (Native.hasInbox)
          tip(Icons.refresh_rounded, 2, tr('Pull the home page down'), tr('It looks for messages that were missed.')),
        tip(
          Icons.dashboard_customize_rounded,
          3,
          tr('Arrange the home page'),
          tr('Hold a card to move it, or turn it off.'),
          const HomeLayoutPage(),
        ),
        if (Native.android)
          tip(
            Icons.widgets_rounded,
            6,
            tr('A widget for your phone'),
            tr('What you spent today and what is left, without opening Lemad'),
            const HomeLayoutPage(),
          ),
        Head(tr('To find things')),
        tip(
          Icons.search_rounded,
          0,
          tr('Search for more than names'),
          tr(
            'An amount like 1,500, a reference, a bank, a kind like airtime, or a word of the message. Several words narrow it down: “cbe food”.',
          ),
          const _Search(),
        ),
        tip(
          Icons.account_balance_wallet_rounded,
          5,
          tr('One account, by category'),
          tr('Choose an account in Activity. Its categories appear below, with what each one took.'),
          const AccountsPage(),
        ),
        tip(
          Icons.event_repeat_rounded,
          6,
          tr('What is still to come'),
          tr('The calendar knows what returns every month, and marks the day it is expected.'),
          const CalendarPage(),
        ),
        tip(
          Icons.verified_rounded,
          2,
          tr('Was it really paid?'),
          tr('Paste a receipt or a reference. Lemad looks whether your bank wrote about it.'),
          const CheckPage(),
        ),
        tip(
          Icons.percent_rounded,
          3,
          tr('Fees that nobody mentions'),
          tr('Some banks take a fee without a word. Lemad finds it in the balance.'),
          const FeesPage(),
        ),
        Head(tr('To make it yours')),
        tip(
          Icons.call_split_rounded,
          1,
          tr('One payment, several categories'),
          tr('Open a transaction and choose Split. Each part counts in its own category.'),
        ),
        tip(
          Icons.sell_rounded,
          4,
          tr('Teach a category once'),
          tr('Change the category of a transaction and choose all of them. That name always goes there.'),
          const RulesPage(),
        ),
        tip(
          Icons.data_object_rounded,
          0,
          tr('Teach a message'),
          tr(
            'Open a message that was read wrongly, choose what to mark, and tap the words. An extractor is written from it.',
          ),
          const ReviewPage(),
        ),
        tip(
          Icons.group_rounded,
          2,
          tr('Split a dinner'),
          tr('Make a group, choose the payments that belong in it, and send the link. Lemad works out who owes whom.'),
          const GroupsPage(),
        ),
        tip(
          Icons.calendar_month_rounded,
          5,
          tr('The Ethiopian calendar'),
          tr('Months, budgets and charts can follow it.'),
          const AppearancePage(),
        ),
        tip(
          Icons.text_fields_rounded,
          6,
          tr('Another typeface'),
          tr('And larger text, nine colours, and three kinds of bar.'),
          const AppearancePage(),
        ),
        Head(tr('If something is wrong')),
        if (Native.android)
          tip(
            Icons.sync_rounded,
            2,
            tr('Automatic backup'),
            tr('To a folder that you choose, locked with a password.'),
            const VaultPage(),
          ),
        tip(
          Icons.restart_alt_rounded,
          1,
          tr('Something was not detected'),
          tr('Read everything again. Your own changes stay.'),
          const RestartPage(),
        ),
        tip(
          Icons.cloud_upload_rounded,
          0,
          tr('A bank changed its messages'),
          tr('The format that your phone learned can be given to all others.'),
          const PublishPage(),
        ),
        tip(
          Icons.swap_horiz_rounded,
          5,
          tr('A transfer to yourself'),
          tr(
            'It counts as neither income nor spending. If Lemad does not see it, open it and turn on Between my accounts.',
          ),
        ),
        if (!kIsWeb)
          tip(
            Icons.lock_rounded,
            7,
            tr('A look over your shoulder'),
            tr('A PIN or a fingerprint opens Lemad, and it stays out of screenshots.'),
            const SecurityPage(),
          ),
      ],
    );
  }
}

class _Search extends StatelessWidget {
  const _Search();
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(tr('Search'))),
    body: const ActivityPage(),
  );
}
