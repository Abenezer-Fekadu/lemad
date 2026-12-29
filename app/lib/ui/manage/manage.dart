import 'package:material_ui/material_ui.dart';
import 'package:lemad_engine/lemad_engine.dart';

import '../../platform/native.dart';
import '../../platform/updates.dart';
import '../accounts.dart';
import '../calendar.dart';
import '../check.dart';
import '../fees.dart';
import '../parts.dart';
import 'about.dart';
import 'updates.dart';
import 'appearance.dart';
import 'bills.dart';
import 'budgets.dart';
import 'categories.dart';
import 'data.dart';
import 'extractors.dart';
import 'goals.dart';
import 'messages.dart';
import 'phone.dart';
import 'publish.dart';
import 'restart.dart';
import 'tips.dart';
import 'groups.dart';

/// The place to go over everything.
class ManagePage extends StatelessWidget {
  const ManagePage({super.key});

  @override
  Widget build(BuildContext context) {
    final m = context.model, u = context.updates;
    final msgs = m.messages.values.where((x) => !x.manual).length;
    final read = m.messages.values.where((x) => x.status == Status.transaction).length;
    final learned = m.engine.extractors.where((e) => e.origin == Origin.learned).length;
    final review = m.toReview.length;
    void go(Widget p) => context.go<void>(p);
    return Wide(
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          MediaQuery.paddingOf(context).top + 14,
          16,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(tr('Manage'), style: context.text.headlineMedium),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
            child: Text(
              tr('{0} messages read, {1} transactions found{2}.', [
                msgs,
                read,
                m.ledger.checked == 0
                    ? ''
                    : tr(', {0}% confirmed by the balance', [(m.ledger.verified / m.ledger.checked * 100).floor()]),
              ]),
              style: context.text.bodySmall,
            ),
          ),
          const SizedBox(height: 16),
          Panel(
            color: context.hues.tint(context.hues.accent),
            padding: EdgeInsets.zero,
            child: Line(
              icon: Icons.lightbulb_rounded,
              title: tr('Good to know'),
              text: tr('What Lemad can do that is easy to miss'),
              last: true,
              onTap: () => go(const TipsPage()),
            ),
          ),
          Head(tr('Money')),
          Lines([
            Line(
              icon: Icons.account_balance_wallet_rounded,
              title: tr('Accounts'),
              value: '${m.openAccounts.length}',
              onTap: () => go(const AccountsPage()),
            ),
            Line(
              icon: Icons.sell_rounded,
              title: tr('Categories'),
              value: '${m.categories.where((c) => !c.hidden).length}',
              onTap: () => go(const CategoriesPage()),
            ),
            Line(
              icon: Icons.person_search_rounded,
              title: tr('People and places'),
              text: tr('Names that always go in one category'),
              value: m.rules.isEmpty ? null : '${m.rules.length}',
              onTap: () => go(const RulesPage()),
            ),
            Line(
              icon: Icons.percent_rounded,
              title: tr('Fees and VAT'),
              value: m.money(m.report(m.thisMonth).totals.fees, cents: false),
              onTap: () => go(const FeesPage()),
            ),
            Line(icon: Icons.calendar_month_rounded, title: tr('Calendar'), onTap: () => go(const CalendarPage())),
            Line(
              icon: Icons.verified_rounded,
              title: tr('Check a payment'),
              text: tr('Did it go through, fail or come back?'),
              last: true,
              onTap: () => go(const CheckPage()),
            ),
          ]),
          Head(tr('Plan')),
          Lines([
            Line(icon: Icons.track_changes_rounded, title: tr('Budgets'), onTap: () => go(const BudgetsPage())),
            Line(
              icon: Icons.event_repeat_rounded,
              title: tr('Bills'),
              text: m.dues.isEmpty
                  ? tr('What you pay again and again')
                  : '${m.dues.first.name}, ${m.untilDay(m.dues.first.next)}',
              value: m.dues.isEmpty ? null : '${m.dues.length}',
              onTap: () => go(const BillsPage()),
            ),
            Line(
              icon: Icons.savings_rounded,
              title: tr('Goals'),
              text: m.goals.isEmpty ? tr('Save for something, step by step') : null,
              value: m.goals.isEmpty ? null : '${m.goals.length}',
              onTap: () => go(const GoalsPage()),
            ),
            Line(
              icon: Icons.group_rounded,
              title: tr('Groups'),
              text: m.groups.isEmpty ? tr('Share some payments with family or friends') : null,
              value: m.groups.isEmpty ? null : '${m.groups.length}',
              last: true,
              onTap: () => go(const GroupsPage()),
            ),
          ]),
          Head(tr('Messages')),
          Lines([
            Line(
              icon: Icons.rule_rounded,
              title: tr('To look at'),
              text: review == 0 ? tr('Every message was understood') : tr('Lemad is not sure about these'),
              value: review == 0 ? null : '$review',
              onTap: () => go(const ReviewPage()),
            ),
            Line(
              icon: Icons.restart_alt_rounded,
              title: tr('Read everything again'),
              text: tr('When something was not detected'),
              onTap: () => go(const RestartPage()),
            ),
            Line(
              icon: Icons.data_object_rounded,
              title: tr('Extractors'),
              text: learned == 0 ? tr('How messages are read') : tr('{0} written by Lemad', [learned]),
              value: '${m.engine.extractors.length}',
              onTap: () => go(const ExtractorsPage()),
            ),
            Line(
              icon: Icons.cloud_sync_rounded,
              title: tr('Formats on GitHub'),
              text: tr('Take the newest, or give yours to everyone'),
              value: m.own.isEmpty ? null : tr('{0} new', [m.own.length]),
              onTap: () => go(const PublishPage()),
            ),
            Line(
              icon: Icons.account_balance_rounded,
              title: tr('Banks and senders'),
              onTap: () => go(const BanksPage()),
            ),
            Line(
              icon: Icons.sms_rounded,
              title: tr('All messages'),
              text: tr('And what became of each'),
              value: '$msgs',
              onTap: () => go(const MessagesPage()),
              last: !Native.ios,
            ),
            if (Native.ios)
              Line(
                icon: Icons.bolt_rounded,
                title: tr('Messages by themselves'),
                text: tr('Set up a shortcut on this iPhone'),
                last: true,
                onTap: () => go(const PhonePage()),
              ),
          ]),
          Head(tr('App')),
          Lines([
            Line(
              icon: Icons.palette_rounded,
              title: tr('Look'),
              text: tr('Colours, typeface, bar, calendar'),
              onTap: () => go(const AppearancePage()),
            ),
            Line(
              icon: Icons.dashboard_customize_rounded,
              title: tr('Home page'),
              onTap: () => go(const HomeLayoutPage()),
            ),
            Line(
              icon: Icons.lock_rounded,
              title: tr('Lock'),
              value: m.settings.locked ? tr('On') : tr('Off'),
              onTap: () => go(const SecurityPage()),
            ),
            if (Native.hasNotifications)
              Line(
                icon: Icons.notifications_rounded,
                title: tr('Notifications'),
                onTap: () => go(const NotificationsPage()),
              ),
            Line(
              icon: Icons.folder_rounded,
              title: tr('Your data'),
              text: tr('Bring in, back up, export, erase'),
              onTap: () => go(const DataPage()),
            ),
            ListenableBuilder(
              listenable: u,
              builder: (_, _) => Line(
                icon: Icons.system_update_rounded,
                title: tr('Updates'),
                text: const {UpdateState.available, UpdateState.ready, UpdateState.downloading}.contains(u.state)
                    ? tr('Version {0} is here', [u.release!.version])
                    : null,
                value: version,
                onTap: () => go(const UpdatesPage()),
              ),
            ),
            Line(icon: Icons.info_rounded, title: tr('About Lemad'), last: true, onTap: () => go(const AboutPage())),
          ]),
        ],
      ),
    );
  }
}
