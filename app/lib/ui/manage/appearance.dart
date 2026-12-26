import 'package:material_ui/material_ui.dart';
import 'package:lemad_engine/lemad_engine.dart';

import '../../data/settings.dart';
import '../bar.dart';
import '../parts.dart';
import '../theme.dart';

class AppearancePage extends StatelessWidget {
  const AppearancePage({super.key});
  @override
  Widget build(BuildContext context) {
    final m = context.model, s = m.settings;
    return Page2(title: 'Look', children: [
      Pick(value: s.look, options: const {Look.system: 'Device', Look.light: 'Light', Look.dark: 'Dark', Look.black: 'Black'}, onPick: (v) => m.save((s) => s.look = v)),
      const Head('Theme'),
      LayoutBuilder(builder: (context, box) {
        final w = (box.maxWidth - 20) / 3;
        return Wrap(spacing: 10, runSpacing: 10, children: [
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
                    gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [a.hero.$1, a.hero.$2]),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: s.accent == k ? context.hues.ink : Colors.transparent, width: 2.5),
                  ),
                  alignment: Alignment.bottomLeft,
                  child: Row(children: [
                    Expanded(child: Text(a.name, style: context.text.titleSmall!.copyWith(color: const Color(0xfff4f8f5)))),
                    if (s.accent == k) const Icon(Icons.check_rounded, size: 18, color: Color(0xfff4f8f5)),
                  ]),
                ),
              ),
            ),
        ]);
      }),
      const Head('Typeface'),
      Lines([
        for (final MapEntry(key: k, value: f) in typefaces.entries)
          Line(
            title: f.name,
            go: false,
            last: k == typefaces.keys.last,
            onTap: () => m.save((s) => s.font = k),
            leading: SizedBox(width: 54, child: Text('Ag', style: TextStyle(fontFamily: f.title, fontSize: 27, height: 1.1, fontVariations: const [FontVariation.weight(640)], fontWeight: FontWeight.w600, color: context.hues.ink))),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              Text('1,250.00', style: TextStyle(fontFamily: f.body, fontSize: 15, color: context.hues.soft, fontVariations: const [FontVariation.weight(500)], fontFeatures: const [FontFeature.tabularFigures()])),
              const SizedBox(width: 10),
              Icon(s.font == k ? Icons.check_circle_rounded : Icons.circle_outlined, color: s.font == k ? context.hues.accent : context.hues.line),
            ]),
          ),
      ]),
      const Head('Size of text'),
      Pick(value: s.textSize, options: {.9: 'Small', 1.0: 'Normal', 1.12: 'Large', 1.25: 'Larger'}, onPick: (v) => m.save((s) => s.textSize = v)),
      const Head('Bar below'),
      Pick(value: s.bar, options: const {'glass': 'Glass', 'solid': 'Solid', 'colour': 'Colour'}, onPick: (v) => m.save((s) => s.bar = v)),
      const SizedBox(height: 4),
      IgnorePointer(
        child: MediaQuery.removePadding(
          context: context,
          removeBottom: true,
          child: FloatingBar(tab: 1, onTab: (_) {}, small: false, style: s.bar, items: [for (final (i, n) in const [(Icons.home_rounded, 'Home'), (Icons.receipt_long_rounded, 'Activity'), (Icons.insights_rounded, 'Insights'), (Icons.tune_rounded, 'Manage')]) BarItem(i, n, () {})]),
        ),
      ),
      const Head('Calendar'),
      Pick(value: s.calendar, options: const {CalendarKind.gregorian: 'Gregorian', CalendarKind.ethiopian: 'Ethiopian'}, onPick: (v) => m.save((s) => s.calendar = v)),
      Padding(padding: const EdgeInsets.fromLTRB(4, 8, 4, 0), child: Text('Today is ${dayLabel(m.now, s.calendar, year: true)}. Months, budgets and charts follow it.', style: context.text.bodySmall)),
      const Head('Amounts'),
      Lines([
        Toggle(title: 'Show cents', on: s.cents, onChange: (v) => m.save((s) => s.cents = v)),
        Toggle(title: 'Hide amounts', text: 'For when others can see your screen', on: s.hideAmounts, onChange: (v) => m.save((s) => s.hideAmounts = v)),
        Line(
            title: 'Unit',
            value: s.currency,
            last: true,
            onTap: () async {
              final all = ['ETB', 'Br', 'ብር'];
              final v = await context.sheet<String>(Builder(
                  builder: (c) => Column(children: [
                        for (final x in all) Line(title: x, last: x == all.last, trailing: x == s.currency ? Icon(Icons.check_rounded, color: c.hues.accent) : null, go: false, onTap: () => Navigator.pop(c, x)),
                      ])));
              if (v != null) await m.save((s) => s.currency = v);
            }),
      ]),
      const Head('Motion'),
      Lines([Toggle(title: 'Animations', on: s.motion, last: true, onChange: (v) => m.save((s) => s.motion = v))]),
    ]);
  }
}

const _cards = {
  'quick': ('Shortcuts', Icons.apps_rounded),
  'flow': ('In and out', Icons.bar_chart_rounded),
  'accounts': ('Accounts', Icons.account_balance_wallet_rounded),
  'notes': ('What the month looks like', Icons.notes_rounded),
  'budget': ('Budget', Icons.track_changes_rounded),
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
      appBar: AppBar(title: const Text('Home page')),
      body: Wide(
        child: CustomScrollView(slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
            sliver: SliverToBoxAdapter(child: Text('Hold a card and drag it to where you want it.', style: context.text.bodyMedium!.copyWith(color: context.hues.soft))),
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
                      title: _cards[on[i]]!.$1,
                      last: true,
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        Switch(value: true, onChanged: (_) => m.save((s) => s.cards = [...s.cards]..remove(on[i]))),
                        ReorderableDragStartListener(index: i, child: Padding(padding: const EdgeInsets.all(8), child: Icon(Icons.drag_handle_rounded, color: context.hues.soft))),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (off.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
              sliver: SliverList.list(children: [
                const Head('Not shown'),
                Lines([for (final c in off) Toggle(title: _cards[c]!.$1, icon: _cards[c]!.$2, on: false, last: c == off.last, onChange: (_) => m.save((s) => s.cards = [...s.cards, c]))]),
              ]),
            ),
        ]),
      ),
    );
  }
}
