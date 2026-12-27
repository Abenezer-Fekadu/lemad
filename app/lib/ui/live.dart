import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:lemad_engine/lemad_engine.dart' show tr;
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'charts.dart';
import 'parts.dart';
import 'theme.dart';

/// Begins when the widget is scrolled into sight, so that nothing plays where nobody looks.
mixin Sees<T extends StatefulWidget> on State<T> {
  bool seen = false;
  ScrollPosition? _over;

  /// Once. What moves should start here; without motion it comes before the first build.
  void onSeen() {}

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (seen) return;
    final over = Scrollable.maybeOf(context)?.position;
    if (!context.moves || over == null || over.axis != Axis.vertical) {
      seen = true;
      onSeen();
      return;
    }
    if (over != _over) {
      _over?.removeListener(_look);
      _over = over..addListener(_look);
    }
    SchedulerBinding.instance.addPostFrameCallback((_) => _look());
  }

  void _look() {
    if (!mounted || seen) return;
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) => _look());
      return;
    }
    final box = context.findRenderObject();
    final view = RenderAbstractViewport.maybeOf(box);
    if (box is! RenderBox || !box.hasSize || view == null) return;
    final top = view.getOffsetToReveal(box, 0).offset - _over!.pixels;
    // The bar covers the lowest part.
    if (top > _over!.viewportDimension - 90 - math.min(70, box.size.height * .35)) return;
    _over!.removeListener(_look);
    setState(() => seen = true);
    onSeen();
  }

  @override
  void dispose() {
    _over?.removeListener(_look);
    super.dispose();
  }
}

/// Comes up like a bubble, after those before it.
class Pop extends StatefulWidget {
  const Pop({super.key, required this.child, this.order = 0});
  final Widget child;
  final int order;
  @override
  State<Pop> createState() => _PopState();
}

class _PopState extends State<Pop> with SingleTickerProviderStateMixin, Sees {
  late final _wait = 28 * widget.order.clamp(0, 30);
  late final _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: 520 + _wait),
  );
  late final _in = CurveTween(curve: Interval(_wait / (520 + _wait), 1));

  @override
  void onSeen() => context.moves ? _c.forward() : _c.value = 1;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, child) {
      final t = _in.transform(_c.value);
      return Opacity(
        opacity: (t * 3).clamp(0, 1),
        child: Transform.scale(scale: .55 + .45 * const Spring(.62).transform(t), child: child),
      );
    },
    child: widget.child,
  );
}

/// Something that moves for a while when it is seen or touched, and then rests, to spare the battery.
mixin Stirs<T extends StatefulWidget> on State<T>, TickerProviderStateMixin<T>, Sees<T> {
  late final stirring = AnimationController(vsync: this, duration: const Duration(seconds: 7));

  /// How strongly it still moves, from 1 to 0.
  double get force => stirring.isAnimating ? math.pow(1 - stirring.value, 1.6).toDouble() : 0;
  double get clock => stirring.value * 7;

  void stir() => context.moves ? stirring.forward(from: 0) : null;

  @override
  void dispose() {
    stirring.dispose();
    super.dispose();
  }
}

/// What is left of a budget, as water that sinks as it is spent. A finger stirs it.
class Tank extends StatefulWidget {
  const Tank({
    super.key,
    required this.level,
    required this.color,
    required this.child,
    this.pace,
    this.height = 138,
    this.onTap,
    this.label,
  });

  /// What is left, and what would be left if each day took the same, from 0 to 1.
  final double level;
  final double? pace;
  final Color color;
  final double height;
  final Widget child;
  final VoidCallback? onTap;
  final String? label;
  @override
  State<Tank> createState() => _TankState();
}

class _TankState extends State<Tank> with TickerProviderStateMixin, Sees, Stirs {
  double _touch = .5;

  @override
  void onSeen() => stir();

  @override
  Widget build(BuildContext context) {
    final h = context.hues;
    return Semantics(
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (d) {
          HapticFeedback.lightImpact();
          _touch = d.localPosition.dx / (context.size?.width ?? 1);
          stir();
        },
        onTap: widget.onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(
            height: widget.height,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 1, end: seen ? widget.level.clamp(0, 1) : 1),
              duration: context.ms(1500),
              curve: Curves.easeInOutCubic,
              builder: (_, level, child) => AnimatedBuilder(
                animation: stirring,
                builder: (_, child) => CustomPaint(
                  painter: _TankPainter(level, widget.pace, widget.color, h, clock, force, _touch),
                  child: child,
                ),
                child: child,
              ),
              child: Padding(padding: const EdgeInsets.all(16), child: widget.child),
            ),
          ),
        ),
      ),
    );
  }
}

class _TankPainter extends CustomPainter {
  _TankPainter(this.level, this.pace, this.color, this.hues, this.clock, this.force, this.touch);
  final double level, clock, force, touch;
  final double? pace;
  final Color color;
  final Hues hues;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = hues.tint(color, .1));
    final y = size.height * (1 - level);
    if (level > 0) {
      for (final (depth, speed, long, shade) in const [(1.0, 2.1, 1.15, .2), (.7, -2.9, .8, .3)]) {
        final path = Path()..moveTo(0, size.height);
        for (var x = 0.0; x <= size.width + 4; x += 4) {
          final u = x / size.width;
          final near = 1 + 1.6 * math.exp(-18 * (u - touch) * (u - touch));
          // At rest a gentle swell stays.
          final high = (2.2 + 7 * force * near) * depth;
          path.lineTo(x, y + high * math.sin(u * 2 * math.pi / long + clock * speed) + (depth < 1 ? 3 : 0));
        }
        path
          ..lineTo(size.width, size.height)
          ..close();
        canvas.drawPath(
          path,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [hues.tint(color, shade), hues.tint(color, shade + .16)],
            ).createShader(Rect.fromLTRB(0, y - 10, size.width, size.height)),
        );
      }
    }
    if (pace case final p?) {
      final at = size.height * (1 - p);
      final line = Paint()
        ..color = hues.ink.withValues(alpha: .45)
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round;
      for (var x = size.width - 34; x < size.width - 6; x += 7) {
        canvas.drawLine(Offset(x, at), Offset(x + 3.5, at), line);
      }
    }
  }

  @override
  bool shouldRepaint(_TankPainter o) =>
      o.level != level || o.clock != clock || o.color != color || o.hues != hues || o.pace != pace;
}

/// Money as a river: from where it came, on the left, to where it went.
class River extends StatefulWidget {
  const River({super.key, required this.from, required this.to, required this.money, this.onOpen, this.names});
  final List<Part> from, to;
  final String Function(int) money;
  final ValueChanged<Part>? onOpen;
  final (String, String)? names;
  @override
  State<River> createState() => _RiverState();
}

class _RiverState extends State<River> with TickerProviderStateMixin, Sees, Stirs {
  late final _grow = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300));
  Part? _on;

  @override
  void onSeen() => _play();

  void _play() {
    if (!context.moves) {
      _grow.value = 1;
      return;
    }
    _grow.forward(from: 0);
    stir();
  }

  @override
  void didUpdateWidget(River old) {
    super.didUpdateWidget(old);
    String sum(List<Part> l) => l.map((p) => '${p.id}${p.amount}').join();
    if (sum(old.from) + sum(old.to) != sum(widget.from) + sum(widget.to)) {
      _on = null;
      if (seen) _play();
    }
  }

  @override
  void dispose() {
    _grow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context), row = scale.scale(34);
    final height = math.max(230.0, math.max(widget.from.length, widget.to.length) * (row + 10));
    return LayoutBuilder(
      builder: (context, box) {
        final size = Size(box.maxWidth, height), bed = _Bed(widget.from, widget.to, size, row);
        return Semantics(
          label: [
            for (final p in widget.from) tr('From {0} {1}', [p.name, widget.money(p.amount)]),
            for (final p in widget.to) tr('To {0} {1}', [p.name, widget.money(p.amount)]),
          ].join(', '),
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) {
              HapticFeedback.selectionClick();
              final p = bed.at(d.localPosition);
              // The first touch lights it up, the second opens it.
              if (p != null && p == _on && p.id != null) widget.onOpen?.call(p);
              setState(() => _on = p == _on ? null : p);
              stir();
            },
            child: AnimatedBuilder(
              animation: Listenable.merge([_grow, stirring]),
              builder: (_, _) => CustomPaint(
                size: size,
                painter: _RiverPainter(
                  bed,
                  context.hues,
                  Curves.easeInOutCubic.transform(_grow.value),
                  clock,
                  force,
                  _on,
                  widget.money,
                  context.text.labelMedium!,
                  context.text.labelSmall!.tabular,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// One stream: where it touches the edge, and where it touches the middle.
class _Stream {
  _Stream(this.part, this.left, this.edge, this.mid, this.thick, this.slot);
  final Part part;
  final bool left;
  final double edge, mid, thick, slot;
}

class _Bed {
  _Bed(List<Part> from, List<Part> to, this.size, double row) : text = math.min(row * 3.2, size.width * .31) {
    final total = math.max(from.fold<int>(0, (s, p) => s + p.amount), to.fold<int>(0, (s, p) => s + p.amount));
    if (total == 0) return;
    // As thick as fits when even the thinnest keeps the room for its name.
    double tall(List<Part> l, double k) =>
        l.fold(0.0, (s, p) => s + math.max(row, p.amount * k)) + 8.0 * (l.length - 1);
    var k = (size.height - 8) / total;
    while (math.max(tall(from, k), tall(to, k)) > size.height && k > 1e-9) {
      k *= .94;
    }
    trunk = total * k;
    for (final (left, list) in [(true, from), (false, to)]) {
      var y = (size.height - tall(list, k)) / 2, m = (size.height - trunk) / 2;
      for (final p in list) {
        final t = p.amount * k, slot = math.max(row, t);
        streams.add(_Stream(p, left, y + slot / 2, m + t / 2, math.max(1.5, t), slot));
        y += slot + 8;
        m += t;
      }
    }
  }
  final Size size;

  /// The room for the names on either side.
  final double text;
  final streams = <_Stream>[];
  double trunk = 0;
  double get middle => size.width * .47;
  double get start => text;
  double get end => size.width - text;

  Part? at(Offset p) {
    for (final s in streams) {
      if (s.left == p.dx < middle && (p.dy - s.edge).abs() <= s.slot / 2 + 4) return s.part;
    }
    return null;
  }

  /// The middle line of a stream, in the direction of the money.
  Path line(_Stream s) {
    final a = s.left ? Offset(start, s.edge) : Offset(middle, s.mid),
        b = s.left ? Offset(middle, s.mid) : Offset(end, s.edge);
    final c = (b.dx - a.dx) * .5;
    return Path()
      ..moveTo(a.dx, a.dy)
      ..cubicTo(a.dx + c, a.dy, b.dx - c, b.dy, b.dx, b.dy);
  }
}

class _RiverPainter extends CustomPainter {
  _RiverPainter(this.bed, this.hues, this.t, this.clock, this.force, this.on, this.money, this.name, this.small);
  final _Bed bed;
  final Hues hues;
  final double t, clock, force;
  final Part? on;
  final String Function(int) money;
  final TextStyle name, small;

  @override
  void paint(Canvas canvas, Size size) {
    final mid = bed.middle;
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(0, 0, bed.start - 5 + (bed.end - bed.start + 10) * t, size.height));
    for (final s in bed.streams) {
      final c = s.part.color, dim = on != null && on != s.part;
      final path = bed.line(s);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = s.thick
          ..shader = LinearGradient(
            colors: s.left
                ? [hues.tint(c, dim ? .12 : .42), hues.tint(c, dim ? .08 : .24)]
                : [hues.tint(c, dim ? .08 : .24), hues.tint(c, dim ? .12 : .46)],
          ).createShader(s.left ? Rect.fromLTRB(bed.start, 0, mid, 1) : Rect.fromLTRB(mid, 0, bed.end, 1)),
      );
      if (force > 0 && !dim) _drops(canvas, path.computeMetrics().first, s, c);
      final x = s.left ? bed.start - 5 : bed.end;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, s.edge - math.max(4, s.thick) / 2, 5, math.max(4, s.thick)),
          const Radius.circular(2.5),
        ),
        Paint()..color = dim ? hues.tint(c, .35) : c,
      );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(mid, size.height / 2), width: 4, height: bed.trunk),
        const Radius.circular(2),
      ),
      Paint()..color = hues.surface,
    );
    canvas.restore();
    for (final s in bed.streams) {
      final seen = ((s.left ? t * 3 : t * 3 - 2)).clamp(0.0, 1.0);
      if (seen == 0) continue;
      final faded = on != null && on != s.part ? .35 : 1.0;
      final room = bed.text - 12;
      TextPainter title(double scale) => TextPainter(
        text: TextSpan(
          text: s.part.name,
          style: name.copyWith(
            fontSize: name.fontSize! * scale,
            height: 1.1,
            color: hues.ink.withValues(alpha: seen * faded),
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      );
      // A long name gets smaller before it is cut.
      final wants = (title(1)..layout()).width;
      final a = title(wants > room ? math.max(.78, room / wants * .99) : 1)..layout(maxWidth: room);
      final b = TextPainter(
        text: TextSpan(
          text: money(s.part.amount),
          style: small.copyWith(height: 1.1, color: hues.ink.withValues(alpha: seen * faded * .8)),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      final y = s.edge - (a.height + b.height) / 2, move = 8 * (1 - seen);
      double x(TextPainter p) => s.left ? bed.start - 11 - p.width - move : bed.end + 11 + move;
      a.paint(canvas, Offset(x(a), y));
      b.paint(canvas, Offset(x(b), y + a.height));
    }
  }

  /// Light on the water.
  void _drops(Canvas canvas, PathMetric m, _Stream s, Color c) {
    final n = s.thick > 18 ? 3 : 1;
    for (var i = 0; i < n; i++) {
      final at = (clock * .42 + i / n + s.edge * .013) % 1;
      final p = m.getTangentForOffset(m.length * at)!;
      final side = n == 1 ? 0.0 : (i - 1) * s.thick * .26;
      final r = math.min(3.2, math.max(1.2, s.thick / 5));
      final fade = math.sin(at * math.pi) * math.min(1, force * 2.5);
      final o = p.position + Offset(0, side);
      canvas.drawLine(
        o - p.vector * 9,
        o,
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = r
          ..color = Color.lerp(c, hues.dark ? Colors.white : c, .4)!.withValues(alpha: .55 * fade),
      );
    }
  }

  @override
  bool shouldRepaint(_RiverPainter o) =>
      o.t != t ||
      o.clock != clock ||
      o.on != on ||
      o.hues != hues ||
      o.bed.size != bed.size ||
      o.bed.streams.length != bed.streams.length ||
      (t == 1 && force == 0);
}

/// Circles, as large as what they stand for, that gather around the largest.
class Bubbles extends StatelessWidget {
  const Bubbles({super.key, required this.parts, required this.money, this.onOpen, this.height = 270});
  final List<Part> parts;
  final String Function(int) money;
  final ValueChanged<Part>? onOpen;
  final double height;

  /// Each circle goes where it touches two others and is closest to the middle.
  static List<(Offset, double)> pack(List<int> amounts, Size box) {
    if (amounts.isEmpty) return const [];
    final most = amounts.reduce(math.max);
    final radii = [for (final a in amounts) math.max(math.sqrt(a / most), .16)];
    const gap = .035;
    final wide = box.width / box.height;
    final out = <(Offset, double)>[];
    for (final r in radii) {
      if (out.isEmpty) {
        out.add((Offset.zero, r));
        continue;
      }
      if (out.length == 1) {
        out.add((Offset(out[0].$2 + r + gap, 0), r));
        continue;
      }
      Offset? best;
      var least = double.infinity;
      for (var i = 0; i < out.length; i++) {
        for (var j = i + 1; j < out.length; j++) {
          final (a, ra) = out[i];
          final (b, rb) = out[j];
          final da = ra + r + gap, db = rb + r + gap, d = (b - a).distance;
          if (d > da + db || d == 0) continue;
          final x = (d * d + da * da - db * db) / (2 * d), y2 = da * da - x * x;
          if (y2 < 0) continue;
          final u = (b - a) / d, y = math.sqrt(y2);
          for (final way in [1, -1]) {
            final p = a + u * x + Offset(-u.dy, u.dx) * (y * way);
            final far = math.sqrt(p.dx * p.dx / (wide * wide) + p.dy * p.dy);
            if (far < least && out.every((o) => (o.$1 - p).distance >= o.$2 + r + gap * .9)) {
              least = far;
              best = p;
            }
          }
        }
      }
      out.add((best ?? Offset(out.map((o) => o.$1.dx + o.$2).reduce(math.max) + r + gap, 0), r));
    }
    var all = Rect.fromCircle(center: out.first.$1, radius: out.first.$2);
    for (final (c, r) in out) {
      all = all.expandToInclude(Rect.fromCircle(center: c, radius: r));
    }
    final k = math.min(math.min(box.width / all.width, box.height / all.height), box.shortestSide * .29);
    return [for (final (c, r) in out) ((c - all.center) * k + box.center(Offset.zero), r * k)];
  }

  @override
  Widget build(BuildContext context) {
    final h = context.hues, shown = parts.where((p) => p.amount > 0).toList();
    return SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (context, box) {
          final at = pack([for (final p in shown) p.amount], box.biggest);
          return Stack(
            children: [
              for (final (i, p) in shown.indexed)
                AnimatedPositioned(
                  key: ValueKey(p.id ?? p.name),
                  duration: context.ms(800),
                  curve: const Spring(.7),
                  left: at[i].$1.dx - at[i].$2,
                  top: at[i].$1.dy - at[i].$2,
                  width: at[i].$2 * 2,
                  height: at[i].$2 * 2,
                  child: Pop(
                    order: i * 2,
                    child: Tooltip(
                      message: '${p.name}\n${money(p.amount)}',
                      child: Semantics(
                        button: true,
                        label: '${p.name}, ${money(p.amount)}',
                        excludeSemantics: true,
                        child: GestureDetector(
                          onTap: onOpen == null || p.id == null
                              ? null
                              : () {
                                  HapticFeedback.lightImpact();
                                  onOpen!(p);
                                },
                          child: Press(
                            depth: .12,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: RadialGradient(
                                  center: const Alignment(-.4, -.5),
                                  radius: 1.1,
                                  colors: [h.tint(p.color, .2), h.tint(p.color, .46)],
                                ),
                              ),
                              child: Padding(
                                padding: EdgeInsets.all(at[i].$2 * (at[i].$2 < 33 ? .55 : .16)),
                                child: FittedBox(
                                  child: at[i].$2 < 33
                                      ? Icon(p.icon ?? Icons.more_horiz_rounded, color: h.ink)
                                      : Column(
                                          children: [
                                            Icon(p.icon ?? Icons.more_horiz_rounded, size: 20, color: h.ink),
                                            Text(
                                              p.name,
                                              style: context.text.labelMedium!.copyWith(color: h.ink, height: 1.3),
                                            ),
                                            Text(
                                              money(p.amount),
                                              style: context.text.labelSmall!.tabular.copyWith(color: h.ink),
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
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
