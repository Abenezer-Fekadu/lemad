import 'package:material_ui/material_ui.dart';
import 'package:lemad_engine/lemad_engine.dart';

import '../../data/model.dart';
import '../home.dart' show BudgetBar;
import '../icons.dart';
import '../parts.dart';
import '../txns.dart' show readAmount;

/// One of the categories, or a new one.
Future<Category?> pickCategory(BuildContext context, Side? side, {String? chosen}) => context.sheet<Category>(
  Builder(
    builder: (c) {
      final all = c.model.categories.where((x) => (side == null || x.side == side) && !x.hidden).toList();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('Category'), style: c.text.headlineSmall),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (c, box) {
              final n = (box.maxWidth / 92).floor().clamp(3, 7);
              final w = box.maxWidth / n;
              Widget cell(Widget badge, String name, VoidCallback onTap, {bool on = false}) => SizedBox(
                width: w,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: onTap,
                  child: Container(
                    decoration: BoxDecoration(
                      color: on ? c.hues.raised : null,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                    child: Column(
                      children: [
                        badge,
                        const SizedBox(height: 6),
                        SizedBox(
                          height: 32,
                          child: Text(
                            name,
                            maxLines: 2,
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                            style: c.text.labelSmall!.copyWith(color: c.hues.ink, height: 1.2),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
              return Wrap(
                children: [
                  for (final x in all)
                    cell(CategoryBadge(x, size: 46), x.label, () => Navigator.pop(c, x), on: x.id == chosen),
                  cell(Badge2(Icons.add_rounded, c.hues.accent, size: 46), tr('New'), () async {
                    final nav = Navigator.of(c);
                    final x = await c.go<Category>(CategoryPage(side: side ?? Side.expense));
                    if (x != null) nav.pop(x);
                  }),
                ],
              );
            },
          ),
        ],
      );
    },
  ),
);

class CategoriesPage extends StatefulWidget {
  const CategoriesPage({super.key});
  @override
  State<CategoriesPage> createState() => _CategoriesPageState();
}

class _CategoriesPageState extends State<CategoriesPage> {
  Side _side = Side.expense;
  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final all = m.categories.where((c) => c.side == _side).toList();
    final counts = <String, int>{};
    for (final t in m.ledger.txns) {
      counts.update(t.category.id, (n) => n + 1, ifAbsent: () => 1);
    }
    return Page2(
      title: tr('Categories'),
      floating: FloatingActionButton.extended(
        onPressed: () => context.go<Category>(CategoryPage(side: _side)),
        icon: const Icon(Icons.add_rounded),
        label: Text(tr('New category')),
      ),
      children: [
        Pick(
          value: _side,
          options: {Side.expense: tr('Expenses'), Side.income: tr('Income')},
          onPick: (v) => setState(() => _side = v),
        ),
        const SizedBox(height: 14),
        Lines([
          for (final c in all)
            Line(
              leading: Opacity(opacity: c.hidden ? .4 : 1, child: CategoryBadge(c)),
              title: c.label,
              text: [
                if (c.hidden) tr('hidden'),
                if (c.budget != null) tr('budget {0}', [m.money(c.budget!, cents: false)]),
                if (c.words.isNotEmpty) c.words.take(3).join(', '),
              ].join(' · ').ifEmpty,
              value: '${counts[c.id] ?? 0}',
              last: c == all.last,
              onTap: () => context.go<Category>(CategoryPage(category: c)),
            ),
        ]),
      ],
    );
  }
}

extension on String {
  String? get ifEmpty => isEmpty ? null : this;
}

class CategoryPage extends StatefulWidget {
  const CategoryPage({super.key, this.category, this.side = Side.expense});
  final Category? category;
  final Side side;
  @override
  State<CategoryPage> createState() => _CategoryPageState();
}

class _CategoryPageState extends State<CategoryPage> {
  late final _old = widget.category;
  late final _name = TextEditingController(text: _old?.label);
  late final _budget = TextEditingController(
    text: _old?.budget == null ? '' : AppModel.digits(_old!.budget!, cents: _old.budget! % 100 != 0),
  );
  final _word = TextEditingController();
  late Side _side = _old?.side ?? widget.side;
  late String _icon = _old?.icon ?? 'star';
  late int _color = _old?.color ?? 0;
  late final _words = [...?_old?.words];
  late bool _hidden = _old?.hidden ?? false;
  String? _wrong;

  @override
  void dispose() {
    _name.dispose();
    _budget.dispose();
    _word.dispose();
    super.dispose();
  }

  void _addWord() {
    final w = _word.text.trim().toLowerCase();
    if (w.isNotEmpty && !_words.contains(w)) setState(() => _words.add(w));
    _word.clear();
  }

  Future<void> _save() async {
    final typed = _name.text.trim();
    // A name that was not touched stays what it is, so that it is translated in another language too.
    final name = typed == _old?.label ? _old!.name : typed;
    if (name.isEmpty) return setState(() => _wrong = tr('Give it a name'));
    _addWord();
    final budget = readAmount(_budget.text);
    final c = Category(
      id: _old?.id ?? 'own-${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      side: _side,
      icon: _icon,
      color: _color,
      words: _words,
      budget: _side == Side.expense && (budget ?? 0) > 0 ? budget : null,
      custom: _old?.custom ?? true,
      hidden: _hidden,
    );
    final nav = Navigator.of(context);
    await context.still.putCategory(c);
    nav.pop(c);
  }

  @override
  Widget build(BuildContext context) {
    final h = context.hues, m = context.model;
    return Page2(
      title: _old == null ? tr('New category') : tr('Edit category'),
      actions: [
        if (_old?.custom ?? false)
          IconButton(
            tooltip: tr('Delete'),
            icon: const Icon(Icons.delete_rounded),
            onPressed: () async {
              if (!await context.sure(
                tr('Delete {0}?', [_old!.label]),
                tr('Its transactions go back to the categories Lemad picks.'),
                tr('Delete'),
              )) {
                return;
              }
              if (!context.mounted) return;
              Navigator.pop(context);
              await m.removeCategory(_old);
            },
          ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(64, 40)),
          onPressed: _save,
          child: Text(tr('Save')),
        ),
      ],
      children: [
        Row(
          children: [
            Badge2(iconOf(_icon), h.palette[_color], size: 58),
            const SizedBox(width: 14),
            Expanded(
              child: TextField(
                controller: _name,
                autofocus: _old == null,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(hintText: tr('Name'), errorText: _wrong),
                onChanged: (_) => _wrong == null ? null : setState(() => _wrong = null),
              ),
            ),
          ],
        ),
        if (_old?.custom ?? true) ...[
          const SizedBox(height: 14),
          Pick(
            value: _side,
            options: {Side.expense: tr('Expense'), Side.income: tr('Income')},
            onPick: (v) => setState(() => _side = v),
          ),
        ],
        Head(tr('Colour')),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final (i, c) in h.palette.indexed)
              Semantics(
                button: true,
                selected: i == _color,
                label: tr('Colour {0}', [i + 1]),
                child: InkWell(
                  borderRadius: BorderRadius.circular(15),
                  onTap: () => setState(() => _color = i),
                  child: Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(15)),
                    child: i == _color ? const Icon(Icons.check_rounded, color: Color(0xff13201b)) : null,
                  ),
                ),
              ),
          ],
        ),
        Head(tr('Icon')),
        Panel(
          padding: const EdgeInsets.all(10),
          child: Wrap(
            children: [
              for (final k in categoryIcons)
                IconButton(
                  tooltip: k,
                  isSelected: k == _icon,
                  style: IconButton.styleFrom(
                    backgroundColor: k == _icon ? h.tint(h.palette[_color], .25) : null,
                    minimumSize: const Size(50, 50),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                  ),
                  icon: Icon(iconOf(k), color: k == _icon ? h.ink : h.soft),
                  onPressed: () => setState(() => _icon = k),
                ),
            ],
          ),
        ),
        if (_side == Side.expense) ...[
          Head(tr('Budget for a month')),
          TextField(
            controller: _budget,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(prefixText: '${m.settings.currency} ', hintText: tr('None')),
          ),
        ],
        Head(tr('Words')),
        Text(
          tr('A transaction belongs here when the name of the other side has one of these words.'),
          style: context.text.bodySmall,
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _word,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _addWord(),
          decoration: InputDecoration(
            hintText: tr('Add a word'),
            suffixIcon: IconButton(tooltip: tr('Add'), icon: const Icon(Icons.add_rounded), onPressed: _addWord),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          children: [
            for (final w in _words)
              Pill(w, icon: Icons.close_rounded, on: false, onTap: () => setState(() => _words.remove(w))),
          ],
        ),
        if (_old != null) ...[
          const SizedBox(height: 14),
          Lines([
            Toggle(
              title: tr('Hide when choosing'),
              text: tr('What is in it stays there.'),
              on: _hidden,
              last: true,
              onChange: (v) => setState(() => _hidden = v),
            ),
          ]),
        ],
      ],
    );
  }
}

class RulesPage extends StatelessWidget {
  const RulesPage({super.key});

  Future<void> _new(BuildContext context) async {
    final n = await context.ask(tr('Name'), hint: tr('As it is in your activity'), yes: tr('Next'));
    if (n == null || n.isEmpty || !context.mounted) return;
    final c = await pickCategory(context, null);
    if (c != null && context.mounted) await context.still.putRule(NameRule(n, c.id));
  }

  @override
  Widget build(BuildContext context) {
    final m = context.model;
    return Page2(
      title: tr('People and places'),
      lead: tr(
        'These names always go in the same category. You make such a rule by changing the category of a transaction and choosing all of them.',
      ),
      floating: FloatingActionButton.extended(
        onPressed: () => _new(context),
        icon: const Icon(Icons.add_rounded),
        label: Text(tr('New rule')),
      ),
      children: [
        if (m.rules.isEmpty)
          Empty(
            Icons.sell_rounded,
            tr('No rules yet'),
            tr('Lemad uses the words of each category until you say otherwise.'),
          )
        else
          Lines([
            for (final r in m.rules)
              Line(
                leading: CategoryBadge(m.category(r.category)),
                title: r.name,
                text: m.category(r.category).label,
                last: r == m.rules.last,
                onTap: () async {
                  final c = await pickCategory(context, m.category(r.category).side, chosen: r.category);
                  if (c != null) await m.putRule(NameRule(r.name, c.id));
                },
                trailing: IconButton(
                  tooltip: tr('Remove'),
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () => m.removeRule(r),
                ),
              ),
          ]),
      ],
    );
  }
}

class BudgetsPage extends StatelessWidget {
  const BudgetsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final m = context.model, r = m.report(m.thisMonth);
    final by = {for (final s in r.categories(Side.expense)) s.of.id: s.amount};
    final all = m.categories.where((c) => c.side == Side.expense && !c.hidden).toList();
    final pace = r.daysSoFar(m.now) / r.month.days;
    Future<int?> amount(String title, int? now) async {
      final s = await context.ask(
        title,
        value: now == null ? '' : '${now ~/ 100}',
        hint: tr('Amount for a month'),
        keyboard: TextInputType.number,
      );
      return s == null ? null : readAmount(s.isEmpty ? '0' : s);
    }

    Future<void> set(Category c) async {
      final v = await amount(tr('Budget for {0}', [c.label]), c.budget);
      if (v != null) await m.putCategory(v == 0 ? c.copyWith(noBudget: true) : c.copyWith(budget: v));
    }

    Future<void> setAll() async {
      final v = await amount(tr('Budget for everything'), m.settings.budget);
      if (v != null) await m.save((s) => s.budget = v == 0 ? null : v);
    }

    final with_ = all.where((c) => c.budget != null).toList(), without = all.where((c) => c.budget == null).toList();
    return Page2(
      title: tr('Budgets'),
      lead: tr(
        'The mark on each bar is how much of {0} has passed. You are told at 80% and when a budget is used up.',
        [m.thisMonth.name],
      ),
      children: [
        Panel(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: m.settings.budget == null
              ? Line(icon: Icons.track_changes_rounded, title: tr('Budget for everything'), last: true, onTap: setAll)
              : BudgetBar(
                  name: tr('All spending'),
                  spent: r.totals.spent,
                  budget: m.settings.budget!,
                  pace: pace,
                  onTap: setAll,
                ),
        ),
        if (with_.isNotEmpty) ...[
          Head(tr('By category')),
          Panel(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Column(
              children: [
                for (final c in with_)
                  BudgetBar(
                    name: c.label,
                    leading: CategoryBadge(c, size: 36),
                    spent: by[c.id] ?? 0,
                    budget: c.budget!,
                    pace: pace,
                    onTap: () => set(c),
                  ),
              ],
            ),
          ),
        ],
        Head(tr('Without a budget')),
        Lines([
          for (final c in without)
            Line(
              leading: CategoryBadge(c, size: 36),
              title: c.label,
              value: by[c.id] == null ? null : m.money(by[c.id]!, cents: false),
              last: c == without.last,
              onTap: () => set(c),
            ),
        ]),
      ],
    );
  }
}
