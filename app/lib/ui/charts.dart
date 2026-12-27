import 'dart:math' as math;

import 'package:lemad_engine/lemad_engine.dart' show tr;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'live.dart';
import 'parts.dart';
import 'theme.dart';

class Serie {
  const Serie(this.name, this.color, this.values, {this.below = false, this.dashed = false});
  final String name;
  final Color color;

  /// Null where there is nothing yet, like the days still to come.
  final List<double?> values;

  /// Drawn downwards, so that what goes out hangs under what comes in.
  final bool below, dashed;
}

enum PlotKind { bars, lines, area }

/// Bars or lines over time, with an axis, a legend, and the numbers under the finger.
class Plot extends StatefulWidget {
  const Plot({
    super.key,
    required this.kind,
    required this.labels,
    required this.series,
    required this.format,
    required this.brief,
    this.names,
    this.height = 210,
    this.onOpen,
    this.every,
    this.fromZero = true,
    this.legend = true,
  });
  final PlotKind kind;

  /// Under the axis, and in full in the tooltip.
  final List<String> labels;
  final List<String>? names;
  final List<Serie> series;
  final String Function(double) format, brief;
  final double height;

  /// Every how many labels one is shown.
  final int? every;
  final ValueChanged<int>? onOpen;
  final bool fromZero, legend;

  @override
  State<Plot> createState() => _PlotState();
}

class _PlotState extends State<Plot> with SingleTickerProviderStateMixin, Sees {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
  List<Serie>? _from;
  int? _at;

  /// Where the finger was last, for the light that goes out there.
  int _last = 0;

  @override
  void onSeen() => context.moves ? _c.forward() : _c.value = 1;

  @override
  void didUpdateWidget(Plot old) {
    super.didUpdateWidget(old);
    bool same(Plot a, Plot b) =>
        a.kind == b.kind &&
        a.series.length == b.series.length &&
        [for (final (i, s) in a.series.indexed) listEquals2(s.values, b.series[i].values)].every((x) => x);
    if (same(old, widget)) return;
    _at = null;
    _from = old.kind == widget.kind && old.series.length == widget.series.length ? old.series : null;
    if (seen) context.moves ? _c.forward(from: 0) : _c.value = 1;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _touch(double x, double left, double width) {
    final n = widget.labels.length;
    if (n == 0) return;
    final i = ((x - left) / (width / n)).floor().clamp(0, n - 1);
    if (i != _at) {
      HapticFeedback.selectionClick();
      setState(() => _at = _last = i);
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = context.hues, w = widget;
    var top = 0.0, low = 0.0;
    double? least;
    for (final s in w.series) {
      for (final v in s.values.nonNulls) {
        s.below ? low = math.max(low, v) : top = math.max(top, v);
        if (v < 0 && !s.below) low = math.max(low, -v);
        least = least == null ? v : math.min(least, v);
      }
    }
    final ticks = ticksFor(-low, top, w.fromZero || least == null || least < 0 ? null : least);
    final small = context.text.labelSmall!.tabular;
    const left = 44.0, bottom = 20.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (w.legend && w.series.length > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Legend([for (final s in w.series) (s.name, s.color, s.dashed)]),
          ),
        LayoutBuilder(
          builder: (context, box) {
            final width = box.maxWidth - left;
            final n = w.labels.length;
            return MouseRegion(
              onHover: (e) => _touch(e.localPosition.dx, left, width),
              onExit: (_) => setState(() => _at = null),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) => _touch(d.localPosition.dx, left, width),
                onHorizontalDragStart: (d) => _touch(d.localPosition.dx, left, width),
                onHorizontalDragUpdate: (d) => _touch(d.localPosition.dx, left, width),
                child: Semantics(
                  label: [
                    for (final s in w.series)
                      '${s.name}: ${[for (final (i, v) in s.values.indexed)
                        if (v != null && v != 0) '${w.names?[i] ?? w.labels[i]} ${w.format(v)}'].take(12).join(', ')}',
                  ].join('. '),
                  child: SizedBox(
                    height: w.height,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          child: AnimatedBuilder(
                            animation: _c,
                            builder: (_, _) => TweenAnimationBuilder<(double, double)>(
                              tween: _Glide((_last.toDouble(), _at == null ? 0.0 : 1.0)),
                              duration: context.ms(180),
                              curve: Curves.easeOutCubic,
                              builder: (_, glide, _) => CustomPaint(
                                painter: _PlotPainter(
                                  kind: w.kind,
                                  labels: w.labels,
                                  series: w.series,
                                  from: _from,
                                  t: _c.value,
                                  at: _at,
                                  glide: glide.$1,
                                  heat: glide.$2,
                                  ticks: ticks,
                                  brief: w.brief,
                                  left: left,
                                  bottom: bottom,
                                  every: w.every ?? (n <= 12 ? 1 : 5),
                                  text: small,
                                  hues: h,
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (_at case final i? when i < n)
                          () {
                            const tip = 168.0;
                            final x = left + width / n * (i + .5);
                            return AnimatedPositioned(
                              duration: context.ms(120),
                              left: (x - tip / 2).clamp(0.0, math.max(0.0, box.maxWidth - tip)),
                              top: -6,
                              width: tip,
                              child: _Tip(
                                title: w.names?[i] ?? w.labels[i],
                                rows: [
                                  for (final s in w.series)
                                    if (s.values[i] != null) (s.name, s.color, w.format(s.values[i]!)),
                                ],
                                onOpen: w.onOpen == null ? null : () => w.onOpen!(i),
                              ),
                            );
                          }(),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _Glide extends Tween<(double, double)> {
  _Glide((double, double) end) : super(end: end);
  @override
  (double, double) lerp(double t) => (begin!.$1 + (end!.$1 - begin!.$1) * t, begin!.$2 + (end!.$2 - begin!.$2) * t);
}

/// A curve through all points that never goes higher or lower than they do, and its height at any place.
(Path, double Function(double)) smooth(List<Offset> p) {
  final path = Path()..moveTo(p.first.dx, p.first.dy);
  final n = p.length;
  if (n == 1) return (path, (_) => p.first.dy);
  final d = [for (var i = 0; i < n - 1; i++) (p[i + 1].dy - p[i].dy) / (p[i + 1].dx - p[i].dx)];
  final m = List.filled(n, 0.0);
  m[0] = d[0];
  m[n - 1] = d[n - 2];
  for (var i = 1; i < n - 1; i++) {
    m[i] = d[i - 1] * d[i] <= 0 ? 0 : 2 * d[i - 1] * d[i] / (d[i - 1] + d[i]);
  }
  for (var i = 0; i < n - 1; i++) {
    final w = (p[i + 1].dx - p[i].dx) / 3;
    path.cubicTo(
      p[i].dx + w,
      p[i].dy + m[i] * w,
      p[i + 1].dx - w,
      p[i + 1].dy - m[i + 1] * w,
      p[i + 1].dx,
      p[i + 1].dy,
    );
  }
  return (
    path,
    (x) {
      if (x <= p.first.dx) return p.first.dy;
      if (x >= p.last.dx) return p.last.dy;
      var i = 0;
      while (i < n - 2 && p[i + 1].dx < x) {
        i++;
      }
      final w = p[i + 1].dx - p[i].dx, t = (x - p[i].dx) / w, t2 = t * t, t3 = t2 * t;
      return p[i].dy * (2 * t3 - 3 * t2 + 1) +
          m[i] * w * (t3 - 2 * t2 + t) +
          p[i + 1].dy * (3 * t2 - 2 * t3) +
          m[i + 1] * w * (t3 - t2);
    },
  );
}

bool listEquals2(List<Object?> a, List<Object?> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Three to six round numbers that hold everything between [low] and [high].
List<double> ticksFor(double low, double high, [double? from]) {
  final base = from == null ? low : from * .96;
  final range = math.max(high - base, 1.0);
  final raw = range / 4;
  final mag = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
  final step = [1, 2, 2.5, 5, 10].map((m) => m * mag).firstWhere((s) => s >= raw * .999);
  final a = (base / step).floor(), b = (high / step).ceil();
  return [for (var i = a; i <= math.max(b, a + 1); i++) i * step];
}

class _Tip extends StatelessWidget {
  const _Tip({required this.title, required this.rows, this.onOpen});
  final String title;
  final List<(String, Color, String)> rows;
  final VoidCallback? onOpen;
  @override
  Widget build(BuildContext context) {
    final h = context.hues;
    final small = context.text.labelSmall!;
    return Material(
      color: h.surface,
      elevation: 6,
      shadowColor: Colors.black38,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(11, 8, 9, 9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text(title, style: small)),
                  if (onOpen != null) Icon(Icons.chevron_right_rounded, size: 16, color: h.soft),
                ],
              ),
              for (final (name, color, value) in rows)
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 3,
                      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(name, style: small, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                    Text(value, style: context.text.labelMedium!.tabular),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class Legend extends StatelessWidget {
  const Legend(this.items, {super.key});
  final List<(String, Color, bool)> items;
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 16,
    runSpacing: 4,
    children: [
      for (final (name, color, dashed) in items)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (dashed)
              Row(
                children: [
                  for (var i = 0; i < 2; i++)
                    Container(width: 5, height: 3, margin: const EdgeInsets.only(right: 2), color: color),
                ],
              )
            else
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
              ),
            const SizedBox(width: 6),
            Text(name, style: context.text.labelSmall),
          ],
        ),
    ],
  );
}

class _PlotPainter extends CustomPainter {
  _PlotPainter({
    required this.kind,
    required this.labels,
    required this.series,
    required this.from,
    required this.t,
    required this.at,
    required this.glide,
    required this.heat,
    required this.ticks,
    required this.brief,
    required this.left,
    required this.bottom,
    required this.every,
    required this.text,
    required this.hues,
  });
  final PlotKind kind;
  final List<String> labels;
  final List<Serie> series;
  final List<Serie>? from;
  final double t, left, bottom;

  /// Where the light of the finger is between the places, and how bright.
  final double glide, heat;
  final int? at;
  final List<double> ticks;
  final String Function(double) brief;
  final int every;
  final TextStyle text;
  final Hues hues;

  void _say(Canvas c, String s, Offset at, {double align = 0, Color? color}) {
    final p = TextPainter(
      text: TextSpan(
        text: s,
        style: color == null ? text : text.copyWith(color: color),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    p.paint(c, at.translate(-p.width * align, -p.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final n = labels.length;
    if (n == 0) return;
    const head = 8.0;
    final plot = Rect.fromLTRB(left, head, size.width, size.height - bottom);
    final lo = ticks.first, hi = ticks.last;
    double y(double v) => plot.bottom - (v - lo) / (hi - lo) * plot.height;
    final slot = plot.width / n;
    double x(int i) => plot.left + slot * (i + .5);

    final grid = Paint()
      ..color = hues.line
      ..strokeWidth = 1;
    final zero = Paint()
      ..color = Color.lerp(hues.line, hues.soft, .5)!
      ..strokeWidth = 1;
    for (final v in ticks) {
      canvas.drawLine(Offset(plot.left, y(v)), Offset(plot.right, y(v)), v == 0 ? zero : grid);
      _say(canvas, brief(v.abs()), Offset(plot.left - 8, y(v)), align: 1);
    }
    final hot = at;
    for (var i = 0; i < n; i += every) {
      // The last label would touch the one of the end.
      _say(canvas, labels[i], Offset(x(i), size.height - 6), align: .5, color: i == hot ? hues.ink : null);
    }
    final light = plot.left + slot * (glide + .5);
    if (heat > 0 && glide < n) {
      if (kind == PlotKind.bars) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(light, plot.center.dy), width: math.max(slot, 10), height: plot.height),
            const Radius.circular(8),
          ),
          Paint()..color = hues.ink.withValues(alpha: .06 * heat),
        );
      } else {
        canvas.drawLine(
          Offset(light, plot.top),
          Offset(light, plot.bottom),
          Paint()
            ..color = zero.color.withValues(alpha: heat)
            ..strokeWidth = 1,
        );
      }
    }

    // Bars come up one after the other, like a wave.
    double turn(int i) {
      const spread = .55;
      final u = ((t - spread * i / n) / (1 - spread)).clamp(0.0, 1.0);
      return from == null ? const Cubic(.2, 1.2, .4, 1).transform(u) : Curves.easeInOutCubic.transform(u);
    }

    final even = Curves.easeInOutCubic.transform(t);

    double? value(int s, int i) {
      final v = series[s].values[i];
      if (v == null) return null;
      final old = from?[s].values;
      final a = old != null && i < old.length ? old[i] ?? 0 : (kind == PlotKind.bars || from != null ? 0.0 : v);
      return a + (v - a) * (kind == PlotKind.bars ? turn(i) : even);
    }

    if (kind == PlotKind.bars) {
      final up = [
            for (final (i, s) in series.indexed)
              if (!s.below) i,
          ],
          down = [
            for (final (i, s) in series.indexed)
              if (s.below) i,
          ];
      for (final group in [up, down]) {
        if (group.isEmpty) continue;
        final w = math.min(20.0, (slot * .72 - 2.0 * (group.length - 1)) / group.length).clamp(1.5, 20.0);
        final all = w * group.length + 2 * (group.length - 1);
        for (final (k, s) in group.indexed) {
          final color = series[s].color;
          for (var i = 0; i < n; i++) {
            final v = value(s, i);
            if (v == null || v == 0) continue;
            final signed = series[s].below ? -v : v;
            // The one under the finger stands out and the others step back.
            final near = (1 - (i - glide).abs()).clamp(0.0, 1.0);
            final tone = Color.lerp(color, hues.surface, .6 * heat * (1 - near))!;
            final l = x(i) - all / 2 + k * (w + 2);
            final a = y(0), b = y(signed);
            final r = Radius.circular(math.min(4, w / 2));
            final rect = Rect.fromLTRB(l, math.min(a, b), l + w, math.max(a, b));
            if (rect.height < 1) {
              canvas.drawRect(Rect.fromLTWH(l, signed > 0 ? a - 1.5 : a, w, 1.5), Paint()..color = tone);
            } else {
              final paint = Paint()
                ..shader = LinearGradient(
                  begin: signed > 0 ? Alignment.topCenter : Alignment.bottomCenter,
                  end: signed > 0 ? Alignment.bottomCenter : Alignment.topCenter,
                  colors: [tone, Color.lerp(tone, hues.surface, .22)!],
                ).createShader(rect);
              canvas.drawRRect(
                signed > 0
                    ? RRect.fromRectAndCorners(rect, topLeft: r, topRight: r)
                    : RRect.fromRectAndCorners(rect, bottomLeft: r, bottomRight: r),
                paint,
              );
            }
          }
        }
      }
      return;
    }

    canvas.save();
    final tip = from == null ? plot.left + plot.width * even : double.infinity;
    if (from == null) canvas.clipRect(Rect.fromLTRB(0, 0, tip, size.height));
    final dots = <(Offset, Color)>[];
    for (var s = 0; s < series.length; s++) {
      final points = [
        for (var i = 0; i < n; i++)
          if (value(s, i) case final v?) Offset(x(i), y(v)),
      ];
      if (points.isEmpty) continue;
      final (path, height) = smooth(points);
      final color = series[s].color;
      if (!series[s].dashed) {
        final base = y(math.max(lo, math.min(0, hi)));
        canvas.drawPath(
          Path.from(path)
            ..lineTo(points.last.dx, base)
            ..lineTo(points.first.dx, base)
            ..close(),
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                color.withValues(alpha: kind == PlotKind.area ? .3 : .13),
                color.withValues(alpha: 0),
              ],
            ).createShader(plot),
        );
      }
      final paint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round;
      if (series[s].dashed) {
        for (final m in path.computeMetrics()) {
          for (var d = 0.0; d < m.length; d += 8) {
            canvas.drawPath(m.extractPath(d, math.min(d + 4, m.length)), paint);
          }
        }
      } else {
        canvas.drawPath(path, paint);
      }
      // A dot rides at the end while the line is drawn, and goes to the finger.
      final end = math.min(points.last.dx, tip);
      final touched = heat > 0 && light <= points.last.dx + slot / 2;
      if (series[s].dashed && !touched) continue;
      final dx = touched ? end + (light.clamp(points.first.dx, points.last.dx) - end) * heat : end;
      dots.add((Offset(dx, height(dx)), color));
    }
    canvas.restore();
    for (final (p, color) in dots) {
      // A ring goes out from it when the line has arrived.
      final ring = ((t - .8) / .2).clamp(0.0, 1.0);
      if (from == null && ring > 0 && ring < 1) {
        canvas.drawCircle(p, 4 + 16 * ring, Paint()..color = color.withValues(alpha: .35 * (1 - ring)));
      }
      canvas.drawCircle(p, 9, Paint()..color = color.withValues(alpha: .18));
      canvas.drawCircle(p, 6, Paint()..color = hues.surface);
      canvas.drawCircle(p, 4, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_PlotPainter o) =>
      o.t != t ||
      o.at != at ||
      o.glide != glide ||
      o.heat != heat ||
      o.series != series ||
      o.hues != hues ||
      o.kind != kind;
}

class Part {
  const Part(this.name, this.amount, this.color, {this.icon, this.id, this.count = 0});
  final String name;
  final int amount, count;
  final Color color;
  final IconData? icon;
  final String? id;
}

/// The first six and the rest, each in a colour of its own: two categories can have been given the same.
List<Part> partsOf(List<Part> all, Hues h, {int most = 7}) {
  final used = <Color>{};
  Color own(Color c) {
    if (used.add(c)) return c;
    return h.palette.firstWhere((x) => !used.contains(x) && used.add(x), orElse: () => c);
  }

  final head = all.length <= most ? all : all.take(most - 1).toList();
  final out = [for (final p in head) Part(p.name, p.amount, own(p.color), icon: p.icon, id: p.id, count: p.count)];
  if (all.length > most) {
    final rest = all.skip(most - 1);
    out.add(
      Part(
        tr('{0} more', [rest.length]),
        rest.fold(0, (s, p) => s + p.amount),
        h.soft,
        count: rest.fold(0, (s, p) => s + p.count),
      ),
    );
  }
  return out;
}

class Donut extends StatefulWidget {
  const Donut({super.key, required this.parts, required this.money, required this.label, this.size = 210});
  final List<Part> parts;
  final String Function(int) money;
  final String label;
  final double size;
  @override
  State<Donut> createState() => _DonutState();
}

class _DonutState extends State<Donut> with TickerProviderStateMixin, Sees {
  late final _draw = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
  late final _warm = AnimationController(vsync: this, duration: const Duration(milliseconds: 260), value: 1);

  /// How much each part stood out before, and whether any did.
  List<double> _was = const [];
  int? _at;

  @override
  void onSeen() => context.moves ? _draw.forward() : _draw.value = 1;

  List<double> get _now => [
    for (var i = 0; i < widget.parts.length; i++)
      (i < _was.length ? _was[i] : 0) +
          ((i == _at ? 1 : 0) - (i < _was.length ? _was[i] : 0)) * const Spring(.6).transform(_warm.value),
  ];

  void _pick(int? i) {
    if (i == _at) return;
    if (i != null) HapticFeedback.selectionClick();
    _was = _now;
    setState(() => _at = i);
    context.moves ? _warm.forward(from: 0) : _warm.value = 1;
  }

  @override
  void didUpdateWidget(Donut old) {
    super.didUpdateWidget(old);
    if (listEquals2([for (final p in old.parts) p.amount], [for (final p in widget.parts) p.amount])) return;
    _at = null;
    _was = const [];
    if (seen) context.moves ? _draw.forward(from: 0) : _draw.value = 1;
  }

  @override
  void dispose() {
    _draw.dispose();
    _warm.dispose();
    super.dispose();
  }

  int? _under(Offset p, int total) {
    final c = p - Offset(widget.size / 2, widget.size / 2);
    if (total == 0) return null;
    final a = (math.atan2(c.dy, c.dx) + math.pi / 2) % (2 * math.pi);
    var sum = 0.0;
    for (final (i, p) in widget.parts.indexed) {
      sum += p.amount / total * 2 * math.pi;
      if (a <= sum) return i;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.parts.fold(0, (s, p) => s + p.amount);
    final p = _at == null ? null : widget.parts[_at!];
    return Center(
      child: SizedBox.square(
        dimension: widget.size,
        child: GestureDetector(
          onTapUp: (d) {
            final near = (d.localPosition - Offset(widget.size / 2, widget.size / 2)).distance < widget.size * .28;
            final i = near ? null : _under(d.localPosition, total);
            _pick(i == _at ? null : i);
          },
          // A finger can go around the ring.
          onHorizontalDragStart: (d) => _pick(_under(d.localPosition, total)),
          onHorizontalDragUpdate: (d) => _pick(_under(d.localPosition, total)),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: Listenable.merge([_draw, _warm]),
                  builder: (_, _) => CustomPaint(
                    painter: _DonutPainter(
                      widget.parts,
                      total,
                      Curves.easeInOutCubic.transform(_draw.value),
                      _now,
                      context.hues,
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: widget.size * .52,
                child: AnimatedSwitcher(
                  duration: context.ms(220),
                  transitionBuilder: (child, a) => FadeTransition(
                    opacity: a,
                    child: ScaleTransition(scale: Tween(begin: .85, end: 1.0).animate(a), child: child),
                  ),
                  child: Column(
                    key: ValueKey(_at),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (p?.icon != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Icon(p!.icon, size: 20, color: p.color),
                        ),
                      Text(
                        p?.name ?? widget.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall,
                      ),
                      FittedBox(
                        child: Text(
                          widget.money(p?.amount ?? total),
                          style: context.text.titleLarge!
                              .copyWith(fontFamily: context.text.bodyLarge!.fontFamily)
                              .tabular,
                        ),
                      ),
                      if (p != null && total > 0)
                        Text('${(p.amount / total * 100).toStringAsFixed(1)}%', style: context.text.bodySmall),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.parts, this.total, this.t, this.heat, this.hues);
  final List<Part> parts;
  final int total;
  final double t;
  final List<double> heat;
  final Hues hues;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero), out = size.width / 2 - 8, width = size.width * .125, mid = out - width / 2;
    canvas.drawCircle(
      c,
      mid,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = hues.line.withValues(alpha: total == 0 ? 1 : .35)
        ..strokeWidth = total == 0 ? width : width * .5,
    );
    if (total == 0) return;
    final any = heat.fold(0.0, math.max).clamp(0.0, 1.0);
    final end = -math.pi / 2 + 2 * math.pi * t;
    var a = -math.pi / 2;
    for (final (i, p) in parts.indexed) {
      final full = p.amount / total * 2 * math.pi, sweep = math.min(full, end - a);
      if (sweep <= 0) break;
      final hot = heat[i], w = width + 9 * hot;
      final color = Color.lerp(p.color, hues.surface, .62 * (any - hot).clamp(0.0, 1.0))!;
      final gap = parts.length < 2 ? 0.0 : 3 / mid;
      if (parts.length < 2 || (sweep - gap) * (mid - w / 2) < 9) {
        if (sweep > gap) {
          canvas.drawArc(
            Rect.fromCircle(center: c, radius: mid),
            a + gap / 2,
            sweep - gap,
            false,
            Paint()
              ..style = PaintingStyle.stroke
              ..color = color
              ..strokeWidth = w,
          );
        }
      } else {
        // Drawn smaller, with a round line around it, for soft corners.
        const r = 4.0;
        final outer = mid + w / 2 - r, inner = mid - w / 2 + r;
        final from = a + gap / 2, to = a + sweep - gap / 2;
        final path = Path()
          ..arcTo(Rect.fromCircle(center: c, radius: outer), from + r / outer, to - from - 2 * r / outer, true)
          ..arcTo(Rect.fromCircle(center: c, radius: inner), to - r / inner, -(to - from - 2 * r / inner), false)
          ..close();
        canvas.drawPath(path, Paint()..color = color);
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = r * 2
            ..color = color,
        );
      }
      a += full;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter o) => o.t != t || !listEquals2(o.heat, heat) || o.parts != parts || o.hues != hues;
}

/// Names with bars, longest first.
class Ranking extends StatelessWidget {
  const Ranking({super.key, required this.parts, required this.money, this.onOpen, this.total});
  final List<Part> parts;
  final String Function(int) money;
  final ValueChanged<Part>? onOpen;
  final int? total;

  @override
  Widget build(BuildContext context) {
    final h = context.hues;
    final most = parts.fold(1, (m, p) => math.max(m, p.amount));
    final sum = total ?? parts.fold<int>(0, (s, p) => s + p.amount);
    return Column(
      children: [
        for (final (i, p) in parts.indexed)
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onOpen == null || p.id == null ? null : () => onOpen!(p),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  if (p.icon != null)
                    Padding(padding: const EdgeInsets.only(right: 12), child: Badge2(p.icon!, p.color, size: 36)),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                p.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.text.titleSmall!.w(560),
                              ),
                            ),
                            Text(money(p.amount), style: context.text.titleSmall!.tabular),
                            if (sum > 0)
                              SizedBox(
                                width: 44,
                                child: Text(
                                  '${(p.amount / sum * 100).round()}%',
                                  textAlign: TextAlign.right,
                                  style: context.text.bodySmall!.tabular,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Meter(p.amount / most, p.color, track: h.tint(p.color, .1), height: 7, order: i),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// A bar that fills when it is seen, with a light at its end while it moves.
class Meter extends StatefulWidget {
  const Meter(this.share, this.color, {super.key, this.track, this.height = 6, this.order = 0});
  final double share, height;
  final Color color;
  final Color? track;

  /// Of several, how many go before it.
  final int order;
  @override
  State<Meter> createState() => _MeterState();
}

class _MeterState extends State<Meter> with SingleTickerProviderStateMixin, Sees {
  late final _c = AnimationController(vsync: this);
  double _from = 0;
  int _wait = 0;

  double get _t => ((_c.value * (800 + _wait) - _wait) / 800).clamp(0.0, 1.0);
  double get _at => _from + (widget.share.clamp(0.0, 1.0) - _from) * Curves.easeOutQuart.transform(_t);

  void _play(int wait) {
    _wait = wait;
    if (!context.moves) {
      _c.value = 1;
      return;
    }
    _c
      ..duration = Duration(milliseconds: 800 + wait)
      ..forward(from: 0);
  }

  @override
  void onSeen() => _play(70 * widget.order.clamp(0, 10));

  @override
  void didUpdateWidget(Meter old) {
    super.didUpdateWidget(old);
    if (old.share == widget.share || !seen) return;
    _from = _from + (old.share.clamp(0.0, 1.0) - _from) * Curves.easeOutQuart.transform(_t);
    _play(0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: widget.height,
    width: double.infinity,
    child: CustomPaint(
      painter: _MeterPainter(
        _c,
        () => (_at, _t),
        widget.color,
        widget.track ?? context.hues.raised,
        context.hues.surface,
      ),
    ),
  );
}

class _MeterPainter extends CustomPainter {
  _MeterPainter(Listenable moves, this.now, this.color, this.track, this.surface) : super(repaint: moves);
  final (double, double) Function() now;
  final Color color, track, surface;

  @override
  void paint(Canvas canvas, Size size) {
    final (share, t) = now();
    final round = Radius.circular(size.height / 2);
    canvas.drawRRect(RRect.fromRectAndRadius(Offset.zero & size, round), Paint()..color = track);
    if (share <= 0) return;
    final bar = Rect.fromLTWH(0, 0, math.max(size.height, size.width * share), size.height);
    canvas.drawRRect(
      RRect.fromRectAndRadius(bar, round),
      Paint()..shader = LinearGradient(colors: [Color.lerp(color, surface, .3)!, color]).createShader(bar),
    );
    final glow = math.sin(t * math.pi);
    if (glow > .01) {
      final end = Offset(bar.right - size.height / 2, size.height / 2);
      canvas.drawCircle(end, size.height * .95, Paint()..color = color.withValues(alpha: .3 * glow));
      canvas.drawCircle(end, size.height * .28, Paint()..color = Colors.white.withValues(alpha: .9 * glow));
    }
  }

  @override
  bool shouldRepaint(_MeterPainter o) => o.color != color || o.track != track || o.surface != surface;
}

/// A map of rectangles, each as large as its share.
class Tiles extends StatelessWidget {
  const Tiles({super.key, required this.parts, required this.money, this.onOpen, this.height = 240});
  final List<Part> parts;
  final String Function(int) money;
  final ValueChanged<Part>? onOpen;
  final double height;

  /// Splits where both halves are closest to equal, along the longer side.
  static List<Rect> layout(List<int> v, Rect r) {
    if (v.isEmpty) return const [];
    if (v.length == 1) return [r];
    final sum = v.fold(0, (a, b) => a + b);
    var a = 0, k = 0;
    while (k < v.length - 1 && (k == 0 || (a + v[k] - sum / 2).abs() < (a - sum / 2).abs())) {
      a += v[k++];
    }
    final f = sum == 0 ? .5 : a / sum;
    final (x, y) = r.width >= r.height
        ? (
            Rect.fromLTWH(r.left, r.top, r.width * f, r.height),
            Rect.fromLTRB(r.left + r.width * f, r.top, r.right, r.bottom),
          )
        : (
            Rect.fromLTWH(r.left, r.top, r.width, r.height * f),
            Rect.fromLTRB(r.left, r.top + r.height * f, r.right, r.bottom),
          );
    return [...layout(v.sublist(0, k), x), ...layout(v.sublist(k), y)];
  }

  @override
  Widget build(BuildContext context) {
    final h = context.hues, shown = parts.where((p) => p.amount > 0).toList();
    return SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (context, box) {
          final rects = layout([for (final p in shown) p.amount], Offset.zero & box.biggest);
          return Stack(
            children: [
              for (final (i, p) in shown.indexed)
                AnimatedPositioned(
                  key: ValueKey(p.id ?? p.name),
                  duration: context.ms(450),
                  curve: Curves.easeOutCubic,
                  left: rects[i].left,
                  top: rects[i].top,
                  width: rects[i].width,
                  height: rects[i].height,
                  child: Pop(
                    order: i * 2,
                    child: Padding(
                      padding: const EdgeInsets.all(1),
                      child: Tooltip(
                        message: '${p.name}\n${money(p.amount)}',
                        child: Material(
                          color: h.tint(p.color, .3),
                          borderRadius: BorderRadius.circular(8),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: onOpen == null || p.id == null ? null : () => onOpen!(p),
                            child: rects[i].width < 58 || rects[i].height < 40
                                ? (rects[i].shortestSide < 24
                                      ? null
                                      : Icon(p.icon ?? Icons.more_horiz_rounded, size: 16, color: h.ink))
                                : Padding(
                                    padding: const EdgeInsets.all(9),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          p.name,
                                          maxLines: rects[i].height > 80 ? 2 : 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: context.text.labelMedium!.copyWith(height: 1.15),
                                        ),
                                        if (rects[i].height > 56)
                                          Text(
                                            money(p.amount),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: context.text.labelSmall!.copyWith(color: h.ink).tabular,
                                          ),
                                      ],
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// A month as a calendar: the darker, the more.
class DayMap extends StatelessWidget {
  const DayMap({
    super.key,
    required this.start,
    required this.values,
    required this.numbers,
    required this.color,
    required this.format,
    required this.onDay,
  });
  final DateTime start;
  final List<int?> values;
  final List<String> numbers;
  final Color color;
  final String Function(int) format;
  final ValueChanged<int> onDay;

  @override
  Widget build(BuildContext context) {
    final h = context.hues;
    final most = values.nonNulls.fold(0, math.max);
    final lead = start.weekday - 1;
    // One day of rent would make all others look alike.
    double share(int v) => most == 0 ? 0 : math.sqrt(v / most);
    return Column(
      children: [
        Row(
          children: [
            for (final d in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
              Expanded(
                child: Center(child: Text(d, style: context.text.labelSmall)),
              ),
          ],
        ),
        const SizedBox(height: 6),
        for (var w = 0; w * 7 < lead + values.length; w++)
          Row(
            children: [
              for (var d = 0; d < 7; d++)
                Expanded(
                  child: () {
                    final i = w * 7 + d - lead;
                    if (i < 0 || i >= values.length) return const SizedBox(height: 40);
                    final v = values[i];
                    return Semantics(
                      button: true,
                      label: '${numbers[i]}, ${v == null ? tr('still to come') : format(v)}',
                      excludeSemantics: true,
                      child: Pop(
                        order: w * 2 + d,
                        child: Padding(
                          padding: const EdgeInsets.all(1.5),
                          child: Material(
                            color: v == null
                                ? Colors.transparent
                                : (v == 0 ? h.raised.withValues(alpha: .6) : h.tint(color, .12 + .6 * share(v))),
                            borderRadius: BorderRadius.circular(9),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(9),
                              onTap: v == null ? null : () => onDay(i),
                              child: SizedBox(
                                height: 38,
                                child: Center(
                                  child: Text(
                                    numbers[i],
                                    style: context.text.labelMedium!.tabular.copyWith(
                                      color: v == null || v == 0 ? h.soft : h.ink,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }(),
                ),
            ],
          ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(tr('Less'), style: context.text.labelSmall),
            const SizedBox(width: 6),
            for (final s in const [.0, .25, .5, .75, 1.0])
              Container(
                width: 14,
                height: 14,
                margin: const EdgeInsets.only(right: 2),
                decoration: BoxDecoration(
                  color: s == 0 ? h.raised : h.tint(color, .12 + .6 * s),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            const SizedBox(width: 4),
            Text(tr('More'), style: context.text.labelSmall),
          ],
        ),
      ],
    );
  }
}

/// Fine turning lines, as on a banknote.
class Guilloche extends CustomPainter {
  Guilloche(this.color, this.t);
  final Color color;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .7
      ..isAntiAlias = true
      ..color = color;
    final c = Offset(size.width * .86, size.height * .36);
    final reach = size.shortestSide * .78;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (var ring = 0; ring < 9; ring++) {
      final path = Path();
      final r = reach * (.34 + ring * .083), wave = reach * .115;
      const steps = 540;
      final end = steps * t;
      for (var i = 0; i <= end; i++) {
        final a = i / steps * 2 * math.pi;
        final d = r + wave * math.sin(9 * a + ring * .55) + wave * .22 * math.sin(18 * a - ring * .4);
        final p = c + Offset(math.cos(a + ring * .06), math.sin(a + ring * .06)) * d;
        i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, paint);
    }
    for (var l = 0; l < 6; l++) {
      final path = Path();
      for (var x = 0.0; x <= size.width * t; x += 4) {
        final y = size.height * .9 + math.sin(x / 21 + l * .5) * 9 + math.sin(x / 63) * 6 + l * 1.5;
        x == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
      }
      canvas.drawPath(path, paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(Guilloche o) => o.t != t || o.color != color;
}

/// The mark of the app: a coin of nine petals.
class Rosette extends CustomPainter {
  Rosette(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero), u = size.width / 64;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 2 * u
      ..color = color;
    for (var ring = 0; ring < 3; ring++) {
      final path = Path();
      for (var i = 0; i <= 180; i++) {
        final a = i / 180 * 2 * math.pi;
        final d = (20.0 - ring * 5) * u + math.sin(9 * a + ring * math.pi) * (3.2 - ring * .7) * u;
        final p = c + Offset(math.cos(a), math.sin(a)) * d;
        i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path..close(), paint);
    }
    canvas.drawCircle(c, 3 * u, Paint()..color = color);
  }

  @override
  bool shouldRepaint(Rosette o) => o.color != color;
}
