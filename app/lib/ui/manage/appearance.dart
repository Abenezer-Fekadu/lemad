import 'package:material_ui/material_ui.dart';
import 'package:lemad_engine/lemad_engine.dart';

import '../../data/settings.dart';
import '../../platform/native.dart';
import '../bar.dart';
import '../onboarding.dart' show LanguagePick;
import '../parts.dart';
import '../theme.dart';

class AppearancePage extends StatelessWidget {
  const AppearancePage({super.key});
  @override
  Widget build(BuildContext context) {
    final m = context.model, s = m.settings;
    return Page2(
      title: tr('Look'),
      children: [
        Pick(
          value: s.look,
          options: {Look.system: tr('Device'), Look.light: tr('Light'), Look.dark: tr('Dark'), Look.black: tr('Black')},
          onPick: (v) => m.save((s) => s.look = v),
        ),
        Head(tr('Theme')),
        LayoutBuilder(
          builder: (context, box) {
            final w = (box.maxWidth - 20) / 3;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final MapEntry(key: k, value: a) in accents.entries)
                  Semantics(
                    button: true,
                    selected: s.accent == k,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => m.save((s) => s.accent = k),
                      child: AnimatedContainer(
                        duration: context.ms(200),
                        width: w,
                        height: 82,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [a.hero.$1, a.hero.$2],
                          ),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: s.accent == k ? context.hues.ink : Colors.transparent, width: 2.5),
                        ),
                        alignment: Alignment.bottomLeft,
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                tr(a.name),
                                style: context.text.titleSmall!.copyWith(color: const Color(0xfff4f8f5)),
                              ),
                            ),
                            if (s.accent == k) const Icon(Icons.check_rounded, size: 18, color: Color(0xfff4f8f5)),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        Head(tr('Language')),
        const LanguagePick(),
        Head(tr('Typeface')),
        Lines([
          for (final MapEntry(key: k, value: f) in typefaces.entries)
            Line(
              title: tr(f.name),
              go: false,
              last: k == typefaces.keys.last,
              onTap: () => m.save((s) => s.font = k),
              leading: SizedBox(
                width: 54,
                child: Text(
                  'Ag',
                  style: TextStyle(
                    fontFamily: f.title,
                    fontSize: 27,
                    height: 1.1,
                    fontVariations: const [FontVariation.weight(640)],
                    fontWeight: FontWeight.w600,
                    color: context.hues.ink,
                  ),
                ),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '1,250.00',
                    style: TextStyle(
                      fontFamily: f.body,
                      fontSize: 15,
                      color: context.hues.soft,
                      fontVariations: const [FontVariation.weight(500)],
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Icon(
                    s.font == k ? Icons.check_circle_rounded : Icons.circle_outlined,
                    color: s.font == k ? context.hues.accent : context.hues.line,
                  ),
                ],
              ),
            ),
        ]),
        Head(tr('Size of text')),
        Pick(
          value: s.textSize,
          options: {.9: tr('Small'), 1.0: tr('Normal'), 1.12: tr('Large'), 1.25: tr('Larger')},
          onPick: (v) => m.save((s) => s.textSize = v),
        ),
        Head(tr('Bar below')),
        Pick(
          value: s.bar,
          options: {'glass': tr('Glass'), 'solid': tr('Solid'), 'colour': tr('Colour')},
          onPick: (v) => m.save((s) => s.bar = v),
        ),
        const SizedBox(height: 4),
        IgnorePointer(
          child: MediaQuery.removePadding(
            context: context,
            removeBottom: true,
            child: FloatingBar(
              tab: 1,
              onTab: (_) {},
              small: false,
              style: s.bar,
              items: [
                for (final (i, n) in [
                  (Icons.home_rounded, tr('Home')),
                  (Icons.receipt_long_rounded, tr('Activity')),
                  (Icons.insights_rounded, tr('Insights')),
                  (Icons.tune_rounded, tr('Manage')),
                ])
                  BarItem(i, n, () {}),
              ],
            ),
          ),
        ),
        Head(tr('Calendar')),
        Pick(
          value: s.calendar,
          options: {CalendarKind.gregorian: tr('Gregorian'), CalendarKind.ethiopian: tr('Ethiopian')},
          onPick: (v) => m.save((s) => s.calendar = v),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
          child: Text(
            tr('Today is {0}. Months, budgets and charts follow it.', [dayLabel(m.now, s.calendar, year: true)]),
            style: context.text.bodySmall,
          ),
        ),
        Head(tr('Amounts')),
        Lines([
          Toggle(title: tr('Show cents'), on: s.cents, onChange: (v) => m.save((s) => s.cents = v)),
          Toggle(
            title: tr('Hide amounts'),
            text: tr('For when others can see your screen'),
            on: s.hideAmounts,
            onChange: (v) => m.save((s) => s.hideAmounts = v),
          ),
          Line(
            title: tr('Unit'),
            value: s.currency,
            last: true,
            onTap: () async {
              final all = ['ETB', 'Br', 'ብር'];
              final v = await context.sheet<String>(
                Builder(
                  builder: (c) => Column(
                    children: [
                      for (final x in all)
                        Line(
                          title: x,
                          last: x == all.last,
                          trailing: x == s.currency ? Icon(Icons.check_rounded, color: c.hues.accent) : null,
                          go: false,
                          onTap: () => Navigator.pop(c, x),
                        ),
                    ],
                  ),
                ),
              );
              if (v != null) await m.save((s) => s.currency = v);
            },
          ),
        ]),
        Head(tr('Motion')),
        Lines([
          Toggle(title: tr('Animations'), on: s.motion, last: true, onChange: (v) => m.save((s) => s.motion = v)),
        ]),
      ],
    );
  }
}

/// Puts the widget on the home screen of the phone, where the phone can be asked to.
class _Widget extends StatefulWidget {
  const _Widget();
  @override
  State<_Widget> createState() => _WidgetState();
}

class _WidgetState extends State<_Widget> {
  bool _can = false;
  @override
  void initState() {
    super.initState();
    Native.instance.canPin().then((v) => mounted && v ? setState(() => _can = true) : null);
  }

  @override
  Widget build(BuildContext context) => !_can
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Panel(
            padding: EdgeInsets.zero,
            color: context.hues.tint(context.hues.accent),
            child: Line(
              icon: Icons.widgets_rounded,
              title: tr('A widget for your phone'),
              text: tr('What you spent today and what is left, without opening Lemad'),
              last: true,
              onTap: Native.instance.pin,
            ),
          ),
        );
}

const _cards = {
  'quick': ('Shortcuts', Icons.apps_rounded),
  'flow': ('In and out', Icons.bar_chart_rounded),
  'accounts': ('Accounts', Icons.account_balance_wallet_rounded),
  'notes': ('What the month looks like', Icons.notes_rounded),
  'budget': ('Budget', Icons.track_changes_rounded),
  'bills': ('Bills soon', Icons.event_repeat_rounded),
  'goals': ('Goals', Icons.savings_rounded),
  'categories': ('Where it went', Icons.sell_rounded),
  'recent': ('Latest transactions', Icons.receipt_long_rounded),
};

class HomeLayoutPage extends StatelessWidget {
  const HomeLayoutPage({super.key});
  @override
  Widget build(BuildContext context) {
    final m = context.model, on = m.settings.cards;
    final off = Settings.allCards.where((c) => !on.contains(c)).toList();
    return Scaffold(
      appBar: AppBar(title: Text(tr('Home page'))),
      body: Wide(
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
              sliver: SliverToBoxAdapter(
                child: Text(
                  tr('Hold a card and drag it to where you want it.'),
                  style: context.text.bodyMedium!.copyWith(color: context.hues.soft),
                ),
              ),
            ),
            const SliverPadding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 0),
              sliver: SliverToBoxAdapter(child: _Widget()),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverReorderableList(
                itemCount: on.length,
                onReorderItem: (a, b) => m.save((s) {
                  final c = s.cards.removeAt(a);
                  s.cards.insert(b, c);
                }),
                itemBuilder: (context, i) => ReorderableDelayedDragStartListener(
                  key: ValueKey(on[i]),
                  index: i,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Panel(
                      padding: EdgeInsets.zero,
                      child: Line(
                        icon: _cards[on[i]]!.$2,
                        title: tr(_cards[on[i]]!.$1),
                        last: true,
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Switch(value: true, onChanged: (_) => m.save((s) => s.cards = [...s.cards]..remove(on[i]))),
                            ReorderableDragStartListener(
                              index: i,
                              child: Padding(
                                padding: const EdgeInsets.all(8),
                                child: Icon(Icons.drag_handle_rounded, color: context.hues.soft),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (off.isNotEmpty)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                sliver: SliverList.list(
                  children: [
                    Head(tr('Not shown')),
                    Lines([
                      for (final c in off)
                        Toggle(
                          title: tr(_cards[c]!.$1),
                          icon: _cards[c]!.$2,
                          on: false,
                          last: c == off.last,
                          onChange: (_) => m.save((s) => s.cards = [...s.cards, c]),
                        ),
                    ]),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
