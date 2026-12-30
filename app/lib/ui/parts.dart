import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lemad_engine/lemad_engine.dart';
import 'glyphs.dart';

import '../data/model.dart';
import '../platform/updates.dart';
import 'icons.dart';
import 'theme.dart';

class Lemad extends InheritedNotifier<AppModel> {
  const Lemad({super.key, required AppModel model, required this.updates, required super.child})
    : super(notifier: model);
  final Updates updates;
}

extension Near on BuildContext {
  AppModel get model => dependOnInheritedWidgetOfExactType<Lemad>()!.notifier!;

  /// Without being built again when it changes.
  AppModel get still => getInheritedWidgetOfExactType<Lemad>()!.notifier!;
  Updates get updates => getInheritedWidgetOfExactType<Lemad>()!.updates;
  Hues get hues => Theme.of(this).extension<Hues>()!;
  TextTheme get text => Theme.of(this).textTheme;
  bool get moves => still.settings.motion && !MediaQuery.disableAnimationsOf(this);
  Duration ms(int n) => moves ? Duration(milliseconds: n) : Duration.zero;

  Future<T?> go<T>(Widget page) => Navigator.of(this).push<T>(MaterialPageRoute(builder: (_) => page));

  void say(String text, {String? action, VoidCallback? onAction}) => ScaffoldMessenger.of(this)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        // The steps at the start have their button at the bottom.
        margin: still.settings.onboarded || still.settings.demo ? null : const EdgeInsets.fromLTRB(16, 0, 16, 90),
        action: action == null ? null : SnackBarAction(label: action, onPressed: onAction!),
      ),
    );

  Future<bool> sure(String title, String text, String yes) async =>
      await showDialog<bool>(
        context: this,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Cancel'))),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(yes)),
          ],
        ),
      ) ??
      false;

  /// A sheet from below that grows with what is in it.
  Future<T?> sheet<T>(Widget child) => showModalBottomSheet<T>(
    context: this,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (c) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.paddingOf(c).bottom),
        child: child,
      ),
    ),
  );

  /// Asks for a line of text.
  Future<String?> ask(String title, {String value = '', String? hint, String? yes, TextInputType? keyboard}) {
    final field = TextEditingController(text: value)
      ..selection = TextSelection(baseOffset: 0, extentOffset: value.length);
    return showDialog<String>(
      context: this,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: field,
          autofocus: true,
          keyboardType: keyboard,
          decoration: InputDecoration(hintText: hint),
          onSubmitted: (v) => Navigator.pop(c, v.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, field.text.trim()), child: Text(yes ?? tr('Save'))),
        ],
      ),
    );
  }
}

/// A place for things that belong together.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(18), this.onTap, this.color});
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final box = Material(
      color: color ?? context.hues.surface,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
    return onTap == null ? box : Press(child: box);
  }
}

/// Takes the size of what is in it, gently.
class Grow extends StatelessWidget {
  const Grow({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => context.moves
      ? AnimatedSize(
          duration: context.ms(320),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: child,
        )
      : child;
}

/// Turns from one form of a chart into another.
class Swap extends StatelessWidget {
  const Swap(this.form, {super.key, required this.child});
  final Object form;
  final Widget child;
  @override
  Widget build(BuildContext context) => Grow(
    child: AnimatedSwitcher(
      duration: context.ms(420),
      switchInCurve: Curves.easeOutQuint,
      switchOutCurve: Curves.easeInQuint,
      layoutBuilder: (now, before) => Stack(alignment: Alignment.topCenter, children: [...before, ?now]),
      transitionBuilder: (child, a) => FadeTransition(
        opacity: a,
        child: ScaleTransition(scale: Tween(begin: .94, end: 1.0).animate(a), child: child),
      ),
      child: KeyedSubtree(key: ValueKey(form), child: child),
    ),
  );
}

/// Gives way under the finger, and springs back.
class Press extends StatefulWidget {
  const Press({super.key, required this.child, this.depth = .03});
  final Widget child;
  final double depth;
  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  bool _down = false;
  void _set(bool v) => _down == v || !mounted ? null : setState(() => _down = v);
  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _set(true),
    onPointerUp: (_) => _set(false),
    onPointerCancel: (_) => _set(false),
    child: AnimatedScale(
      scale: _down ? 1 - widget.depth : 1,
      duration: context.ms(_down ? 110 : 460),
      curve: _down ? Curves.easeOut : const Spring(),
      child: widget.child,
    ),
  );
}

/// Goes a little too far and settles, like something with weight.
class Spring extends Curve {
  const Spring([this.bounce = .55]);

  /// From 0, which is lively, to 1, which does not go too far at all.
  final double bounce;
  @override
  double transformInternal(double t) => 1 - math.exp(-7.5 * t) * math.cos((1 - bounce) * 14 * t) * (1 - t);
}

class Head extends StatelessWidget {
  const Head(
    this.title, {
    super.key,
    this.action,
    this.onAction,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(4, 26, 4, 10),
  });
  final String title;
  final String? action;
  final VoidCallback? onAction;
  final Widget? trailing;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Padding(
    padding: padding,
    child: Row(
      children: [
        Expanded(
          child: Semantics(header: true, child: Text(title, style: context.text.titleLarge)),
        ),
        ?trailing,
        if (action != null)
          InkWell(
            onTap: onAction,
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              child: Text(action!, style: context.text.labelMedium!.copyWith(color: context.hues.accent)),
            ),
          ),
      ],
    ),
  );
}

/// An icon on a tint of its colour.
class Badge2 extends StatelessWidget {
  const Badge2(this.icon, this.color, {super.key, this.size = 42});
  final IconData icon;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: context.hues.tint(color, .16), borderRadius: BorderRadius.circular(size * .34)),
    child: Glyph(icon, size: size * .52, color: Color.lerp(color, context.hues.ink, context.hues.dark ? .12 : .22)),
  );
}

class CategoryBadge extends StatelessWidget {
  const CategoryBadge(this.category, {super.key, this.size = 42});
  final Category category;
  final double size;
  @override
  Widget build(BuildContext context) => Badge2(iconOf(category.icon), context.hues.palette[category.color], size: size);
}

/// The banks with a logo, in assets/banks.
const logos = {
  'abay',
  'addis',
  'ahadu',
  'amhara',
  'awash',
  'berhan',
  'boa',
  'bunna',
  'cbe',
  'cbebirr',
  'coop',
  'dashen',
  'enat',
  'gadaa',
  'global',
  'hibret',
  'hijra',
  'kacha',
  'lion',
  'mpesa',
  'nib',
  'oromia',
  'siinqee',
  'telebirr',
  'tsedey',
  'tsehay',
  'wegagen',
  'zamzam',
  'zemen',
};

class BankBadge extends StatelessWidget {
  const BankBadge(this.bank, {super.key, this.size = 42, this.color});
  final Bank bank;
  final double size;
  final int? color;

  @override
  Widget build(BuildContext context) {
    final round = BorderRadius.circular(size * .34);
    if (withLogos && logos.contains(bank.id)) {
      // With a colour of its own, an account is told from another of the same bank by its ring.
      final own = color != null && color != bank.color;
      return ExcludeSemantics(
        child: Container(
          width: size,
          height: size,
          foregroundDecoration: BoxDecoration(
            borderRadius: round,
            border: Border.all(color: own ? Color(color!) : context.hues.line, width: own ? 2 : 1),
          ),
          decoration: BoxDecoration(borderRadius: round),
          clipBehavior: Clip.antiAlias,
          child: Image.asset(
            'assets/banks/${bank.id}.png',
            width: size,
            height: size,
            fit: BoxFit.cover,
            filterQuality: FilterQuality.medium,
            gaplessPlayback: true,
          ),
        ),
      );
    }
    final c = Color(color ?? bank.color);
    final label = bank.label;
    final short = label.length <= 4 ? label : label.split(RegExp(r'\s+')).map((w) => w[0]).take(2).join();
    final ink = c.computeLuminance() > .4 ? const Color(0xff13201b) : Colors.white;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(size * .13),
        decoration: BoxDecoration(color: c, borderRadius: round),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            short.length == 1 ? short.toUpperCase() : short,
            style: context.text.labelMedium!.w(700).copyWith(color: ink, fontSize: size * .34, height: 1),
          ),
        ),
      ),
    );
  }
}

/// The bank of a transaction, small, on the corner of its badge.
class WithBank extends StatelessWidget {
  const WithBank(this.bank, {super.key, required this.child, this.color});
  final Bank bank;
  final int? color;
  final Widget child;
  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      child,
      Positioned(
        right: -5,
        bottom: -5,
        child: Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(color: context.hues.surface, borderRadius: BorderRadius.circular(9)),
          child: BankBadge(bank, size: 19, color: color),
        ),
      ),
    ],
  );
}

/// An amount that runs from the last one to the new one.
class Amount extends StatelessWidget {
  const Amount(this.value, {super.key, this.style, this.sign = false, this.cents});
  final int value;
  final TextStyle? style;
  final bool sign;
  final bool? cents;

  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final style = (this.style ?? context.text.titleMedium!).tabular;
    return Semantics(
      label: m.money(value, sign: sign, cents: cents),
      excludeSemantics: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.toDouble()),
        duration: context.ms(700),
        curve: Curves.easeOutQuart,
        builder: (context, v, _) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            m.money(v.round(), sign: sign, cents: cents),
            style: style,
            maxLines: 1,
          ),
        ),
      ),
    );
  }
}

/// Fades and slides in once.
class Enter extends StatefulWidget {
  const Enter({super.key, required this.child, this.order = 0});
  final Widget child;
  final int order;
  @override
  State<Enter> createState() => _EnterState();
}

class _EnterState extends State<Enter> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
  late final _a = CurvedAnimation(parent: _c, curve: Curves.easeOutQuint);
  bool _begun = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_begun) return;
    _begun = true;
    if (!context.moves) {
      _c.value = 1;
    } else {
      Future<void>.delayed(Duration(milliseconds: 45 * widget.order.clamp(0, 8)), () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _a.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _a,
    child: AnimatedBuilder(
      animation: _a,
      builder: (_, child) => Transform.translate(offset: Offset(0, 22 * (1 - _a.value)), child: child),
      child: widget.child,
    ),
  );
}

/// One of a few, side by side.
class Pick<T> extends StatelessWidget {
  const Pick({super.key, required this.value, required this.options, required this.onPick, this.dense = false});
  final T value;
  final Map<T, Object> options; // A String or an (IconData, String).
  final ValueChanged<T> onPick;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final h = context.hues;
    final keys = options.keys.toList(), at = keys.indexOf(value);
    final row = Row(
      children: [
        for (final MapEntry(key: k, value: o) in options.entries)
          Expanded(
            child: () {
              final on = k == value;
              final name = o is String ? o : (o as (IconData, String)).$2;
              final color = on ? h.ink : h.soft;
              return Semantics(
                button: true,
                selected: on,
                label: name,
                excludeSemantics: true,
                child: Tooltip(
                  message: o is String ? '' : name,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onPick(k);
                    },
                    child: Container(
                      height: dense ? 34 : 38,
                      alignment: Alignment.center,
                      padding: EdgeInsets.symmetric(horizontal: dense ? 11 : 6),
                      child: o is String
                          ? AnimatedDefaultTextStyle(
                              duration: context.ms(200),
                              style: context.text.labelMedium!.copyWith(color: color),
                              child: Text(o, maxLines: 1, overflow: TextOverflow.ellipsis),
                            )
                          : Glyph((o as (IconData, String)).$1, size: 18, color: color),
                    ),
                  ),
                ),
              );
            }(),
          ),
      ],
    );
    // One thumb that slides from one to the other.
    final body = Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          if (at >= 0)
            Positioned.fill(
              child: AnimatedAlign(
                alignment: AlignmentDirectional(keys.length < 2 ? 0 : at / (keys.length - 1) * 2 - 1, 0),
                duration: context.ms(420),
                curve: const Spring(.7),
                child: FractionallySizedBox(
                  widthFactor: 1 / keys.length,
                  heightFactor: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: h.surface, borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ),
          row,
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: h.raised, borderRadius: BorderRadius.circular(13)),
      child: dense ? IntrinsicWidth(child: body) : body,
    );
  }
}

/// A filter that is on or off.
class Pill extends StatelessWidget {
  const Pill(this.label, {super.key, required this.on, required this.onTap, this.icon, this.menu = false, this.ground});
  final String label;
  final bool on, menu;

  /// Where it does not lie on the ground of a page.
  final Color? ground;
  final VoidCallback onTap;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final h = context.hues, color = on ? h.onAccent : h.ink;
    return Semantics(
      button: true,
      selected: on,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: AnimatedContainer(
          duration: context.ms(180),
          decoration: BoxDecoration(
            color: on ? h.accent : ground ?? h.surface,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[Glyph(icon!, size: 17, color: color), const SizedBox(width: 6)],
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 170),
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.labelMedium!.copyWith(color: color),
                      ),
                    ),
                    if (menu) ...[const SizedBox(width: 2), Icon(Icons.expand_more_rounded, size: 18, color: color)],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A line of a list that leads somewhere or holds a switch.
class Line extends StatelessWidget {
  const Line({
    super.key,
    required this.title,
    this.text,
    this.leading,
    this.icon,
    this.trailing,
    this.value,
    this.onTap,
    this.last = false,
    this.danger = false,
    this.go = true,
  });
  final String title;
  final String? text, value;
  final Widget? leading, trailing;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool last, danger, go;

  @override
  Widget build(BuildContext context) {
    final h = context.hues;
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 60),
        margin: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          border: last ? null : Border(bottom: BorderSide(color: h.line)),
        ),
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            if (leading != null || icon != null) ...[
              leading ?? Glyph(icon!, size: 23, color: danger ? h.bad : h.accent),
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: context.text.titleMedium!.w(540).copyWith(color: danger ? h.bad : null)),
                  if (text != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Text(text!, style: context.text.bodySmall),
                    ),
                ],
              ),
            ),
            if (value != null)
              Padding(
                padding: const EdgeInsets.only(left: 10),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .36),
                  child: Text(value!, textAlign: TextAlign.right, style: context.text.bodySmall!.w(560).tabular),
                ),
              ),
            if (trailing != null) Padding(padding: const EdgeInsets.only(left: 10), child: trailing),
            if (trailing == null && onTap != null && go) Icon(Icons.chevron_right_rounded, size: 20, color: h.soft),
          ],
        ),
      ),
    );
  }
}

class Toggle extends StatelessWidget {
  const Toggle({
    super.key,
    required this.title,
    this.text,
    this.icon,
    required this.on,
    required this.onChange,
    this.last = false,
  });
  final String title;
  final String? text;
  final IconData? icon;
  final bool on, last;
  final ValueChanged<bool> onChange;
  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Line(
      title: title,
      text: text,
      icon: icon,
      last: last,
      onTap: () => onChange(!on),
      trailing: Switch(value: on, onChanged: onChange),
    ),
  );
}

/// Lines in one panel.
class Lines extends StatelessWidget {
  const Lines(this.children, {super.key});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Panel(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Column(children: children),
  );
}

class Empty extends StatelessWidget {
  const Empty(this.icon, this.title, this.text, {super.key, this.action, this.onAction});
  final IconData icon;
  final String title, text;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 56),
    child: Column(
      children: [
        Glyph(icon, size: 44, color: context.hues.soft),
        const SizedBox(height: 14),
        Text(title, style: context.text.titleLarge, textAlign: TextAlign.center),
        const SizedBox(height: 6),
        Text(
          text,
          style: context.text.bodyMedium!.copyWith(color: context.hues.soft),
          textAlign: TextAlign.center,
        ),
        if (action != null)
          Padding(
            padding: const EdgeInsets.only(top: 18),
            child: FilledButton(onPressed: onAction, child: Text(action!)),
          ),
      ],
    ),
  );
}

/// A page behind another one, with a title that stays.
class Page2 extends StatelessWidget {
  const Page2({super.key, required this.title, required this.children, this.actions, this.floating, this.lead});
  final String title;
  final String? lead;
  final List<Widget> children;
  final List<Widget>? actions;
  final Widget? floating;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title), actions: [...?actions, const SizedBox(width: 8)]),
    floatingActionButton: floating,
    body: Wide(
      child: ListView(
        padding: EdgeInsets.fromLTRB(16, 4, 16, (floating == null ? 32 : 100) + MediaQuery.paddingOf(context).bottom),
        children: [
          if (lead != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
              child: Text(lead!, style: context.text.bodyMedium!.copyWith(color: context.hues.soft)),
            ),
          // The first ones come in one after the other. What is scrolled to is simply there.
          for (final (i, c) in children.indexed) i < 9 ? Enter(order: i, child: c) : c,
        ],
      ),
    ),
  );
}

/// Keeps lines short on a large screen.
class Wide extends StatelessWidget {
  const Wide({super.key, required this.child, this.width = 720});
  final Widget child;
  final double width;
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: width),
      child: child,
    ),
  );
}

/// Goes from month to month.
class MonthBar extends StatelessWidget {
  const MonthBar({super.key, required this.month, required this.onMonth});
  final Month month;
  final ValueChanged<Month> onMonth;

  @override
  Widget build(BuildContext context) {
    final m = context.model;
    final first = m.firstMonth.index, now = m.thisMonth.index;
    Widget arrow(IconData i, int by, String tip, bool can) => IconButton(
      icon: Icon(i),
      tooltip: tip,
      onPressed: can ? () => onMonth(month.plus(by)) : null,
      visualDensity: VisualDensity.compact,
    );
    return Row(
      children: [
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () async {
              final c = await pickMonth(context, month);
              if (c != null) onMonth(c);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: AnimatedSwitcher(
                      duration: context.ms(220),
                      layoutBuilder: (now, before) =>
                          Stack(alignment: Alignment.centerLeft, children: [...before, ?now]),
                      child: Text(
                        month.label,
                        key: ValueKey(month),
                        style: context.text.headlineSmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  Icon(Icons.expand_more_rounded, color: context.hues.soft),
                ],
              ),
            ),
          ),
        ),
        arrow(Icons.chevron_left_rounded, -1, tr('Month before'), month.index > first),
        arrow(Icons.chevron_right_rounded, 1, tr('Next month'), month.index < now),
      ],
    );
  }
}

Future<Month?> pickMonth(BuildContext context, Month? now) {
  final m = context.still;
  final all = [for (var i = m.thisMonth; i.index >= m.firstMonth.index; i = i.plus(-1)) i];
  return context.sheet<Month>(
    Builder(
      builder: (c) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('Choose a month'), style: c.text.headlineSmall),
          const SizedBox(height: 12),
          for (final x in all)
            Line(
              title: x.label,
              value: tr('{0} out', [m.money(m.report(x).totals.spent, cents: false)]),
              trailing: x == now ? Icon(Icons.check_rounded, color: c.hues.accent) : null,
              last: x == all.last,
              onTap: () => Navigator.pop(c, x),
            ),
        ],
      ),
    ),
  );
}
