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
import 'appearance.dart';
import 'categories.dart';
import 'data.dart';
import 'extractors.dart';
import 'messages.dart';
import 'phone.dart';
import 'publish.dart';
import 'restart.dart';
import 'tips.dart';
import 'together.dart';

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
      child: ListView(padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 14, 16, 32 + MediaQuery.paddingOf(context).bottom), children: [
        Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Text('Manage', style: context.text.headlineMedium)),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
          child: Text('$msgs messages read, $read transactions found${m.ledger.checked == 0 ? '' : ', ${(m.ledger.verified / m.ledger.checked * 100).floor()}% confirmed by the balance'}.', style: context.text.bodySmall),
        ),
        const SizedBox(height: 16),
        Panel(
          color: context.hues.tint(context.hues.accent),
          padding: EdgeInsets.zero,
          child: Line(icon: Icons.lightbulb_rounded, title: 'Good to know', text: 'What Lemad can do that is easy to miss', last: true, onTap: () => go(const TipsPage())),
        ),
        const Head('Money'),
        Lines([
          Line(icon: Icons.account_balance_wallet_rounded, title: 'Accounts', value: '${m.openAccounts.length}', onTap: () => go(const AccountsPage())),
          Line(icon: Icons.sell_rounded, title: 'Categories', value: '${m.categories.where((c) => !c.hidden).length}', onTap: () => go(const CategoriesPage())),
          Line(icon: Icons.track_changes_rounded, title: 'Budgets', onTap: () => go(const BudgetsPage())),
          Line(icon: Icons.group_rounded, title: 'Shared budget', text: 'With your partner, family or friends', value: m.people.isEmpty ? null : '${m.people.length + 1}', onTap: () => go(const TogetherPage())),
          Line(icon: Icons.percent_rounded, title: 'Fees and VAT', value: m.money(m.report(m.thisMonth).totals.fees, cents: false), onTap: () => go(const FeesPage())),
          Line(icon: Icons.calendar_month_rounded, title: 'Calendar', text: 'Day by day, and what is still to come', onTap: () => go(const CalendarPage())),
          Line(icon: Icons.verified_rounded, title: 'Check a payment', text: 'Did it go through, fail or come back?', onTap: () => go(const CheckPage())),
          Line(icon: Icons.person_search_rounded, title: 'People and places', text: 'Names that always go in one category', value: m.rules.isEmpty ? null : '${m.rules.length}', last: true, onTap: () => go(const RulesPage())),
        ]),
        const Head('Messages'),
        Lines([
          Line(icon: Icons.rule_rounded, title: 'To look at', text: review == 0 ? 'Every message was understood' : 'Lemad is not sure about these', value: review == 0 ? null : '$review', onTap: () => go(const ReviewPage())),
          Line(icon: Icons.restart_alt_rounded, title: 'Read everything again', text: 'When something was not detected', onTap: () => go(const RestartPage())),
          Line(icon: Icons.data_object_rounded, title: 'Extractors', text: learned == 0 ? 'How messages are read' : '$learned written by Lemad', value: '${m.engine.extractors.length}', onTap: () => go(const ExtractorsPage())),
          Line(icon: Icons.cloud_sync_rounded, title: 'Formats on GitHub', text: 'Take the newest, or give yours to everyone', value: m.own.isEmpty ? null : '${m.own.length} new', onTap: () => go(const PublishPage())),
          Line(icon: Icons.account_balance_rounded, title: 'Banks and senders', onTap: () => go(const BanksPage())),
          Line(icon: Icons.sms_rounded, title: 'All messages', text: 'And what became of each', value: '$msgs', onTap: () => go(const MessagesPage()), last: !Native.ios),
          if (Native.ios) Line(icon: Icons.bolt_rounded, title: 'Messages by themselves', text: 'Set up a shortcut on this iPhone', last: true, onTap: () => go(const PhonePage())),
        ]),
        const Head('App'),
        Lines([
          Line(icon: Icons.palette_rounded, title: 'Look', text: 'Colours, typeface, bar, calendar', onTap: () => go(const AppearancePage())),
          Line(icon: Icons.dashboard_customize_rounded, title: 'Home page', onTap: () => go(const HomeLayoutPage())),
          Line(icon: Icons.lock_rounded, title: 'Lock', value: m.settings.locked ? 'On' : 'Off', onTap: () => go(const SecurityPage())),
          if (Native.hasNotifications) Line(icon: Icons.notifications_rounded, title: 'Notifications', onTap: () => go(const NotificationsPage())),
          Line(icon: Icons.folder_rounded, title: 'Your data', text: 'Bring in, back up, export, erase', onTap: () => go(const DataPage())),
          ListenableBuilder(
            listenable: u,
            builder: (_, _) => Line(
                icon: Icons.system_update_rounded,
                title: 'Updates',
                text: const {UpdateState.available, UpdateState.ready, UpdateState.downloading}.contains(u.state) ? 'Version ${u.release!.version} is here' : null,
                value: version,
                onTap: () => go(const UpdatesPage())),
          ),
          Line(icon: Icons.info_rounded, title: 'About Lemad', last: true, onTap: () => go(const AboutPage())),
        ]),
      ]),
    );
  }
}
