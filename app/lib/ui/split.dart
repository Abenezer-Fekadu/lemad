import 'package:flutter/services.dart';
import 'package:lemad_engine/lemad_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../data/model.dart';
import 'manage/categories.dart';
import 'parts.dart';
import 'theme.dart';
import 'txns.dart';

/// Puts parts of a payment into other categories. What is left over stays where it was, so it always adds up.
Future<void> splitTxn(BuildContext context, Txn t) => context.sheet<void>(_Split(t));

class _Split extends StatefulWidget {
  const _Split(this.t);
  final Txn t;
  @override
  State<_Split> createState() => _SplitState();
}

class _SplitState extends State<_Split> {
  late final _parts = [
    for (final x in widget.t.entry.edits.split) (x.category, TextEditingController(text: _digits(x.amount))),
  ];
  static String _digits(int v) => AppModel.digits(v, cents: v % 100 != 0);

  @override
  void initState() {
    super.initState();
    // There is only one thing to do at first.
    if (_parts.isEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _add() : null);
  }

  @override
  void dispose() {
    for (final (_, c) in _parts) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _add() async {
    final c = await pickCategory(context, Side.expense);
    if (c == null || !mounted || c.id == widget.t.category.id || _parts.any((x) => x.$1 == c.id)) return;
    setState(() => _parts.add((c.id, TextEditingController())));
  }

  void _evenly() {
    final each = widget.t.spent ~/ (_parts.length + 1) ~/ 100 * 100;
    setState(() {
      for (final (_, c) in _parts) {
        c.text = _digits(each);
      }
    });
  }

  Future<void> _save(List<Share> parts) async {
    final m = context.still;
    Navigator.pop(context);
    await m.edit(widget.t.id, m.txn(widget.t.id)!.entry.edits.copyWith(split: parts));
  }

  @override
  Widget build(BuildContext context) {
    final m = context.model, h = context.hues, t = widget.t;
    final sums = [for (final (_, c) in _parts) readAmount(c.text) ?? 0];
    final rest = t.spent - sums.fold<int>(0, (a, b) => a + b);
    Widget row(Category c, Widget amount, {Widget? end}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          CategoryBadge(c, size: 38),
          const SizedBox(width: 12),
          Expanded(child: Text(c.label, style: context.text.titleSmall)),
          const SizedBox(width: 8),
          amount,
          SizedBox(width: 40, child: end),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(tr('Split the payment'), style: context.text.headlineSmall),
        const SizedBox(height: 4),
        Text(
          tr('{0} to {1}. Say what belongs elsewhere, and the rest stays.', [m.money(t.spent), t.title]),
          style: context.text.bodyMedium!.copyWith(color: h.soft),
        ),
        const SizedBox(height: 14),
        row(
          t.category,
          Text(
            m.money(rest, unit: false),
            style: context.text.titleMedium!.tabular.copyWith(color: rest < 0 ? h.bad : null),
          ),
        ),
        for (final (i, (id, c)) in _parts.indexed)
          row(
            m.category(id),
            SizedBox(
              width: 116,
              child: TextField(
                key: ValueKey(id),
                controller: c,
                autofocus: c.text.isEmpty,
                textAlign: TextAlign.right,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: context.text.titleMedium!.tabular,
                decoration: const InputDecoration(hintText: '0', isDense: true),
                onChanged: (_) => setState(() {}),
              ),
            ),
            end: IconButton(
              tooltip: tr('Remove'),
              icon: Icon(Icons.close_rounded, size: 19, color: h.soft),
              onPressed: () => setState(() => _parts.removeAt(i)),
            ),
          ),
        Wrap(
          spacing: 4,
          children: [
            TextButton.icon(
              onPressed: _add,
              icon: const Icon(Icons.add_rounded, size: 19),
              label: Text(tr('Another category')),
            ),
            if (_parts.isNotEmpty) TextButton(onPressed: _evenly, child: Text(tr('In equal parts'))),
          ],
        ),
        if (rest < 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              tr('That is {0} more than was paid.', [m.money(-rest)]),
              style: context.text.bodyMedium!.copyWith(color: h.bad),
            ),
          ),
        const SizedBox(height: 10),
        Row(
          spacing: 10,
          children: [
            if (t.entry.edits.split.isNotEmpty)
              Expanded(
                child: OutlinedButton(onPressed: () => _save(const []), child: Text(tr('Do not split'))),
              ),
            Expanded(
              child: FilledButton(
                onPressed: rest < 0 || sums.every((n) => n == 0)
                    ? null
                    : () {
                        HapticFeedback.lightImpact();
                        _save([
                          for (final (i, (id, _)) in _parts.indexed)
                            if (sums[i] > 0) Share(id, sums[i]),
                        ]);
                      },
                child: Text(tr('Save')),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
