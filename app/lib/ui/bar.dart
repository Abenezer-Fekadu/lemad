import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'glyphs.dart';
import 'parts.dart';

class BarItem {
  const BarItem(this.icon, this.name, this.hold);
  final IconData icon;
  final String name;

  /// What holding it does.
  final VoidCallback hold;
}

/// The bar that floats over the page. A drop runs to the part that is open: its front hurries ahead and its end
/// follows, so it stretches on the way. While one reads on, the bar draws in and leaves the page its room.
class FloatingBar extends StatefulWidget {
  const FloatingBar({
    super.key,
    required this.tab,
    required this.items,
    required this.onTab,
    required this.small,
    required this.style,
  });
  final int tab;
  final List<BarItem> items;
  final ValueChanged<int> onTab;
  final bool small;
  final String style;

  static const height = 62.0;

  @override
  State<FloatingBar> createState() => _FloatingBarState();
}

class _FloatingBarState extends State<FloatingBar> with TickerProviderStateMixin {
  late final _run = AnimationController(vsync: this, duration: const Duration(milliseconds: 620), value: 1);
  late final _draw = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
    value: widget.small ? 1 : 0,
  );

  /// Where each end of the drop started from, as a part of the bar, and how wide open each part was.
  late double _left = widget.tab.toDouble(), _right = widget.tab.toDouble();
  late List<double> _open = [for (var i = 0; i < widget.items.length; i++) i == widget.tab ? 1 : 0];

  static const _spring = Spring(.62);
  @override
  void didUpdateWidget(FloatingBar old) {
    super.didUpdateWidget(old);
    if (old.tab != widget.tab) {
      // From wherever it is now, also in the middle of the way.
      final now = _endsFor(old.tab);
      _open = _openedFor(old.tab);
      _left = now.$1;
      _right = now.$2;
      context.moves ? _run.forward(from: 0) : _run.value = 1;
    }
    if (old.small != widget.small) {
      final d = widget.small ? 1.0 : 0.0;
      context.moves ? _draw.animateTo(d, curve: Curves.easeInOutCubic) : _draw.value = d;
    }
  }

  (double, double) _endsFor(int to) {
    final t = _run.value;
    final quick = _spring.transform((t * 1.25).clamp(0, 1)),
        slow = Curves.easeInOutCubic.transform((t * 1.12).clamp(0, 1));
    final right = to >= (_left + _right) / 2;
    return (lerpDouble(_left, to, right ? slow : quick)!, lerpDouble(_right, to, right ? quick : slow)!);
  }

  List<double> _openedFor(int to) {
    final t = Curves.easeInOutCubic.transform((_run.value * 1.15).clamp(0, 1));
    return [for (final (i, o) in _open.indexed) lerpDouble(o, i == to ? 1 : 0, t)!];
  }

  @override
  void dispose() {
    _run.dispose();
    _draw.dispose();
    super.dispose();
  }

  void _pick(int i) {
    if (i == widget.tab) return;
    HapticFeedback.selectionClick();
    widget.onTab(i);
  }

  @override
  Widget build(BuildContext context) {
    final h = context.hues, n = widget.items.length;
    final colour = widget.style == 'colour', glass = widget.style == 'glass';
    final rest = colour ? Colors.white.withValues(alpha: .78) : h.soft, on = colour ? Colors.white : h.accent;
    final style = context.text.labelLarge!.copyWith(color: on, height: 1.1, fontSize: 14);
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.25);
    final words = [
      for (final i in widget.items)
        (TextPainter(
          text: TextSpan(text: i.name, style: style),
          textDirection: TextDirection.ltr,
          textScaler: scaler,
        )..layout()).width,
    ];
    final bottom = MediaQuery.paddingOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 8, 16, math.max(14, bottom + 6)),
      child: LayoutBuilder(
        builder: (context, box) {
          final most = math.min(box.maxWidth, 460.0);
          return AnimatedBuilder(
            animation: Listenable.merge([_run, _draw]),
            builder: (context, _) {
              final small = _draw.value, opened = _openedFor(widget.tab);
              final (l, r) = _endsFor(widget.tab);
              const edge = 7.0;
              final width = lerpDouble(most, 58.0 * n + edge * 2, small)!,
                  height = lerpDouble(FloatingBar.height, 50, small)!;
              // What the open part needs more than the others: its word.
              final inner = width - edge * 2, even = inner / n;
              double extra(int i) => math.max(0, 24 + 9 + words[i] + 34 - even) * opened[i] * (1 - small);
              final more = [for (var i = 0; i < n; i++) extra(i)], all = more.fold(0.0, (a, b) => a + b);
              final widths = [for (var i = 0; i < n; i++) (inner - all) / n + more[i]];
              final starts = <double>[edge];
              for (final w in widths) {
                starts.add(starts.last + w);
              }
              double at(double p, int side) {
                final i = p.floor().clamp(0, n - 1), j = (i + 1).clamp(0, n - 1), f = p - i;
                return lerpDouble(starts[i + side], starts[j + side], f)!;
              }

              final left = at(l, 0).clamp(4.0, width - 20), right = at(r, 1).clamp(left + 16, width - 4);
              final stretch = ((r - l).abs()).clamp(0.0, 1.0);
              final squeeze = 7 + 6 * stretch;

              return Align(
                alignment: Alignment.bottomCenter,
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(height / 2),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: h.dark ? .5 : .13),
                        blurRadius: 30,
                        offset: const Offset(0, 10),
                      ),
                      BoxShadow(
                        color: Colors.black.withValues(alpha: h.dark ? .3 : .05),
                        blurRadius: 4,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(height / 2),
                    child: _Glass(
                      on: glass,
                      child: Container(
                        width: width,
                        height: height,
                        foregroundDecoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(height / 2),
                          border: Border.all(
                            color: colour
                                ? Colors.white.withValues(alpha: .14)
                                : h.line.withValues(alpha: glass ? .8 : 1),
                          ),
                        ),
                        decoration: BoxDecoration(
                          color: colour ? null : h.surface.withValues(alpha: glass ? .74 : 1),
                          gradient: colour ? LinearGradient(colors: [h.hero.$1, h.hero.$2]) : null,
                        ),
                        child: GestureDetector(
                          // A finger that slides along takes the drop with it.
                          onHorizontalDragUpdate: (d) {
                            final x = d.localPosition.dx;
                            for (var i = 0; i < n; i++) {
                              if (x >= starts[i] && x < starts[i + 1]) _pick(i);
                            }
                          },
                          child: Stack(
                            children: [
                              Positioned(
                                left: left,
                                width: right - left,
                                top: squeeze,
                                bottom: squeeze,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: colour
                                        ? Colors.white.withValues(alpha: .2)
                                        : h.accent.withValues(alpha: h.dark ? .24 : .14),
                                    borderRadius: BorderRadius.circular(height),
                                  ),
                                ),
                              ),
                              for (final (i, item) in widget.items.indexed)
                                Positioned(
                                  left: starts[i],
                                  width: widths[i],
                                  top: 0,
                                  bottom: 0,
                                  child: Semantics(
                                    button: true,
                                    selected: i == widget.tab,
                                    label: item.name,
                                    excludeSemantics: true,
                                    onTap: () => _pick(i),
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () => _pick(i),
                                      onLongPress: () {
                                        HapticFeedback.mediumImpact();
                                        item.hold();
                                      },
                                      child: () {
                                        final o = opened[i], word = o * (1 - small);
                                        final hop = i == widget.tab ? math.sin(math.pi * _run.value.clamp(0, 1)) : 0.0;
                                        return Row(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            Transform.translate(
                                              offset: Offset(0, -4 * hop),
                                              child: Transform.scale(
                                                scale: 1 + .16 * hop,
                                                child: Glyph(
                                                  item.icon,
                                                  size: 24,
                                                  color: Color.lerp(rest, on, o),
                                                  on: i == widget.tab ? 1 : 0,
                                                ),
                                              ),
                                            ),
                                            ClipRect(
                                              child: SizedBox(
                                                width: (words[i] + 9) * word,
                                                child: Opacity(
                                                  opacity: ((word - .35) / .65).clamp(0, 1),
                                                  child: OverflowBox(
                                                    alignment: Alignment.centerLeft,
                                                    minWidth: 0,
                                                    maxWidth: words[i] + 12,
                                                    child: Padding(
                                                      padding: const EdgeInsets.only(left: 9),
                                                      child: Text(
                                                        item.name,
                                                        textScaler: scaler,
                                                        style: style,
                                                        maxLines: 1,
                                                        softWrap: false,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        );
                                      }(),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _Glass extends StatelessWidget {
  const _Glass({required this.on, required this.child});
  final bool on;
  final Widget child;
  @override
  Widget build(BuildContext context) =>
      on ? BackdropFilter(filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22), child: child) : child;
}
