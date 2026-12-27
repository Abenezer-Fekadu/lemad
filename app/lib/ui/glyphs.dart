import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'parts.dart';

/// The icons that Lemad draws itself: a line with a soft fill, on a grid of 24. Those that are not here come from Material.
/// [on] is how far a glyph is open or chosen, from 0 to 1. It moves there by itself.
class Glyph extends StatelessWidget {
  const Glyph(this.icon, {super.key, this.size, this.color, this.on = 1});
  final IconData icon;
  final double? size;
  final Color? color;
  final double on;

  @override
  Widget build(BuildContext context) {
    final draw = _glyphs[icon];
    if (draw == null) return Icon(icon, size: size, color: color);
    final theme = IconTheme.of(context);
    final side = size ?? theme.size ?? 24, ink = color ?? theme.color ?? context.hues.ink;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: on),
      duration: context.ms(420),
      curve: Curves.easeInOutCubic,
      builder: (context, v, _) => ExcludeSemantics(
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: CustomPaint(size: Size.square(side), painter: _GlyphPainter(draw, ink, v)),
        ),
      ),
    );
  }
}

typedef _Draw = void Function(_Pen p, double on);

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.draw, this.color, this.on);
  final _Draw draw;
  final Color color;
  final double on;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / 24);
    draw(_Pen(canvas, color), on);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GlyphPainter old) => old.color != color || old.on != on || old.draw != draw;
}

class _Pen {
  _Pen(this.canvas, this.color);
  final Canvas canvas;
  final Color color;

  void soft(Path p, [double strength = 1]) =>
      canvas.drawPath(p, Paint()..color = color.withValues(alpha: color.a * .26 * strength.clamp(0, 1)));

  void line(Path p, {double width = 1.8, double strength = 1}) => canvas.drawPath(
    p,
    Paint()
      ..color = color.withValues(alpha: color.a * strength.clamp(0, 1))
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round,
  );

  void both(Path p, [double strength = 1]) {
    soft(p, strength);
    line(p);
  }

  void dot(double x, double y, double r, [double strength = 1]) =>
      canvas.drawCircle(Offset(x, y), r, Paint()..color = color.withValues(alpha: color.a * strength.clamp(0, 1)));
}

Path _way(List<(double, double)> points, {bool close = false}) =>
    Path()..addPolygon([for (final (x, y) in points) Offset(x, y)], close);
Path _box(double l, double t, double r, double b, double corner) =>
    Path()..addRRect(RRect.fromLTRBR(l, t, r, b, Radius.circular(corner)));
Path _ring(double x, double y, double r) => Path()..addOval(Rect.fromCircle(center: Offset(x, y), radius: r));

/// A spark with four points.
Path _spark(double x, double y, double r) {
  final k = r * .22;
  return Path()
    ..moveTo(x, y - r)
    ..quadraticBezierTo(x + k, y - k, x + r, y)
    ..quadraticBezierTo(x + k, y + k, x, y + r)
    ..quadraticBezierTo(x - k, y + k, x - r, y)
    ..quadraticBezierTo(x - k, y - k, x, y - r)
    ..close();
}

/// An eye with a coin in it. Shut, the lid lies over it and shows its lashes.
void _eye(_Pen p, double on) {
  final top = 18 - 14.6 * on; // Where the upper lid is drawn to.
  final eye = Path()
    ..moveTo(2.2, 12.4)
    ..quadraticBezierTo(12, top, 21.8, 12.4)
    ..quadraticBezierTo(12, 21.4, 2.2, 12.4)
    ..close();
  p.soft(eye);
  p.canvas
    ..save()
    ..clipPath(eye);
  p
    ..dot(12, 12.2, 3.6, on * 1.4)
    ..canvas.drawCircle(const Offset(13.2, 11), 1, Paint()..color = Colors.white.withValues(alpha: .9 * on));
  p.canvas.restore();
  p.line(eye);
  // Lashes: up when it is open, down when it is shut.
  final up = ((on - .6) / .4).clamp(0.0, 1.0), down = ((.4 - on) / .4).clamp(0.0, 1.0);
  for (final (x, y, dx) in const [(6.2, 7.0, -1.3), (12.0, 5.2, 0.0), (17.8, 7.0, 1.3)]) {
    if (up > 0) p.line(_way([(x, y), (x + dx * up, y - 2.2 * up)]), width: 1.6, strength: up);
  }
  for (final (x, y, dx) in const [(5.8, 16.4, -1.2), (12.0, 18.2, 0.0), (18.2, 16.4, 1.2)]) {
    if (down > 0) p.line(_way([(x, y), (x + dx * down, y + 2.4 * down)]), width: 1.6, strength: down);
  }
}

/// A round house with a roof of thatch.
void _house(_Pen p, double on) {
  final roof = Path()
    ..moveTo(12, 3.4)
    ..quadraticBezierTo(15.4, 9, 21.4, 11.4)
    ..quadraticBezierTo(12, 14.6, 2.6, 11.4)
    ..quadraticBezierTo(8.6, 9, 12, 3.4)
    ..close();
  p
    ..both(roof, on)
    ..line(_way([(12, 3.4), (12, 1.8)]))
    ..line(_way([(5, 12.8), (5, 20.6), (19, 20.6), (19, 12.8)]));
  final door = Path()
    ..moveTo(9.8, 20.6)
    ..lineTo(9.8, 17.8)
    ..arcToPoint(const Offset(14.2, 17.8), radius: const Radius.circular(2.2))
    ..lineTo(14.2, 20.6);
  p
    ..soft(door, on * 2)
    ..line(door, width: 1.6);
}

/// A slip of paper with what came in and went out.
void _slip(_Pen p, double on) {
  final paper = _way([
    (5, 3),
    (19, 3),
    (19, 21),
    (16.7, 19.2),
    (14.3, 21),
    (12, 19.2),
    (9.7, 21),
    (7.3, 19.2),
    (5, 21),
  ], close: true);
  p
    ..both(paper, on)
    ..line(_way([(8.6, 8), (8.6 + 3.6, 8)]))
    ..line(_way([(8.6, 13), (8.6 + 2 + 1.6 * on, 13)]))
    ..dot(15.4, 8, 1.2)
    ..dot(15.4, 13, 1.2);
}

/// A line that climbs to a spark.
void _pulse(_Pen p, double on) {
  final hill = _way([(2.8, 18), (8, 11.6), (12.4, 15.2), (17.4, 9)]);
  p
    ..soft(
      Path.from(hill)
        ..lineTo(17.4, 21)
        ..lineTo(2.8, 21)
        ..close(),
      on,
    )
    ..line(hill)
    ..dot(2.8, 18, 1.5)
    ..dot(8, 11.6, 1.5)
    ..dot(12.4, 15.2, 1.5)
    ..canvas.drawPath(_spark(18.6, 5.4, 3 + .8 * on), Paint()..color = p.color);
}

/// Three strings of beads, moved when it is open.
void _beads(_Pen p, double on) {
  for (final (y, a, b) in const [(6.0, 8.0, 15.6), (12.0, 16.0, 8.4), (18.0, 7.0, 13.4)]) {
    final x = a + (b - a) * on;
    p.line(_way([(3, y), (x - 2.6, y)]), strength: x > 5.8 ? 1 : 0);
    p.line(_way([(x + 2.6, y), (21, y)]));
    p.both(_ring(x, y, 2.6));
  }
}

/// The page of a month, with a sun on its day.
void _month(_Pen p, double on) {
  p
    ..line(_box(3.4, 4.6, 20.6, 20.8, 4))
    ..soft(
      Path()..addRRect(
        RRect.fromLTRBAndCorners(
          3.4,
          4.6,
          20.6,
          9.6,
          topLeft: const Radius.circular(4),
          topRight: const Radius.circular(4),
        ),
      ),
      1.4,
    )
    ..line(_way([(3.4, 9.6), (20.6, 9.6)]), width: 1.5)
    ..line(_way([(8, 2.8), (8, 6)]))
    ..line(_way([(16, 2.8), (16, 6)]))
    ..dot(12, 15.2, 2.1);
  for (var i = 0; i < 8; i++) {
    final a = i * math.pi / 4, c = math.cos(a), s = math.sin(a);
    p.line(_way([(12 + c * 3.3, 15.2 + s * 3.3), (12 + c * 3.9, 15.2 + s * 3.9)]), width: 1.2);
  }
}

/// A coin with a slice taken out of it.
void _slice(_Pen p, double on) {
  Path pie(double x, double y, double r, double from, double sweep) => Path()
    ..moveTo(x, y)
    ..arcTo(Rect.fromCircle(center: Offset(x, y), radius: r), from, sweep, false)
    ..close();
  p
    ..both(pie(11, 13, 8.2, 0, math.pi * 1.5))
    ..canvas.drawPath(pie(13.8, 10.2, 7, -math.pi / 2, math.pi / 2), Paint()..color = p.color)
    ..dot(8, 11, 1.1)
    ..dot(12, 17, 1.1);
}

/// A seal with a tick.
void _seal(_Pen p, double on) {
  final edge = Path();
  for (var i = 0; i <= 72; i++) {
    final a = i / 72 * 2 * math.pi, r = 9 + math.cos(a * 8) * .85;
    final x = 12 + math.cos(a) * r, y = 12 + math.sin(a) * r;
    i == 0 ? edge.moveTo(x, y) : edge.lineTo(x, y);
  }
  p
    ..both(edge..close())
    ..line(_way([(8, 12.4), (10.9, 15.2), (16.2, 9.4)]), width: 2.1);
}

/// Two people under one arm.
void _pair(_Pen p, double on) {
  Path body(double x, double w, double top) => Path()
    ..moveTo(x - w, 20)
    ..quadraticBezierTo(x - w, top, x, top)
    ..quadraticBezierTo(x + w, top, x + w, 20)
    ..close();
  p
    ..both(_ring(8.4, 7.6, 3.4))
    ..both(body(8.4, 5.8, 13.4))
    ..dot(16.8, 9.2, 2.7)
    ..line(
      Path()
        ..moveTo(16.4, 14.6)
        ..quadraticBezierTo(21.4, 14.6, 21.4, 20)
        ..lineTo(17.4, 20),
      width: 1.8,
    );
}

/// A purse with a coin going in.
void _purse(_Pen p, double on) {
  p
    ..both(_box(3, 7.6, 21, 20.6, 3.6))
    ..line(
      Path()
        ..moveTo(3.4, 9.6)
        ..quadraticBezierTo(3.6, 6, 7, 5.2)
        ..lineTo(15.4, 3.4)
        ..quadraticBezierTo(17.6, 3.2, 17.8, 5.6)
        ..lineTo(17.8, 7.6),
    )
    ..line(_way([(21, 12), (16.6, 12), (15, 14.1), (16.6, 16.2), (21, 16.2)]), width: 1.6)
    ..dot(17.4, 14.1, 1);
}

/// A tag with a loop of thread.
void _tag(_Pen p, double on) {
  final tag = _way([(11.6, 3.6), (20.4, 3.6), (20.4, 12.4), (12, 20.8), (3.2, 12)], close: true);
  p
    ..both(tag)
    ..dot(16.2, 7.8, 1.6)
    ..line(_way([(8.4, 12), (12, 15.6)]), width: 1.6);
}

/// A jar that is partly full.
void _jar(_Pen p, double on) {
  final jar = _box(4.4, 7, 19.6, 21, 4.6);
  p.canvas
    ..save()
    ..clipPath(jar);
  p.soft(
    Path()
      ..moveTo(3, 13.6)
      ..quadraticBezierTo(7.8, 11, 12, 13.6)
      ..quadraticBezierTo(16.2, 16.2, 21, 13.6)
      ..lineTo(21, 22)
      ..lineTo(3, 22)
      ..close(),
    2,
  );
  p.canvas.restore();
  p
    ..line(jar)
    ..line(_way([(6.8, 3.6), (17.2, 3.6)]), width: 2.2)
    ..line(_way([(8, 3.8), (8, 7)]), width: 1.5)
    ..line(_way([(16, 3.8), (16, 7)]), width: 1.5)
    ..line(
      Path()
        ..moveTo(4.6, 13.6)
        ..quadraticBezierTo(7.8, 11, 12, 13.6)
        ..quadraticBezierTo(16.2, 16.2, 19.4, 13.6),
      width: 1.5,
    );
}

/// A message that holds a coin.
void _message(_Pen p, double on) {
  final bubble = Path()
    ..moveTo(7, 3.8)
    ..lineTo(17, 3.8)
    ..quadraticBezierTo(21.2, 3.8, 21.2, 8)
    ..lineTo(21.2, 12.8)
    ..quadraticBezierTo(21.2, 17, 17, 17)
    ..lineTo(10.4, 17)
    ..lineTo(5.6, 20.8)
    ..lineTo(5.8, 16.8)
    ..quadraticBezierTo(2.8, 16, 2.8, 12.8)
    ..lineTo(2.8, 8)
    ..quadraticBezierTo(2.8, 3.8, 7, 3.8)
    ..close();
  p
    ..both(bubble)
    ..dot(8, 10.4, 2)
    ..line(_way([(12.6, 8.8), (17.2, 8.8)]), width: 1.6)
    ..line(_way([(12.6, 12.2), (15.6, 12.2)]), width: 1.6);
}

/// A padlock with a round body.
void _padlock(_Pen p, double on) {
  p
    ..both(_box(4, 10.4, 20, 21, 5))
    ..line(
      Path()
        ..moveTo(7.4, 10.4)
        ..lineTo(7.4, 7.6)
        ..arcToPoint(const Offset(16.6, 7.6), radius: const Radius.circular(4.6))
        ..lineTo(16.6, 10.4),
    )
    ..dot(12, 14.8, 1.6)
    ..line(_way([(12, 15.4), (12, 17.6)]));
}

/// A palette with its colours.
void _paint(_Pen p, double on) {
  p
    ..both(
      Path()
        ..moveTo(12, 3)
        ..cubicTo(6.6, 3, 2.8, 7, 2.8, 12)
        ..cubicTo(2.8, 17.2, 6.8, 21, 11.6, 21)
        ..cubicTo(14.2, 21, 14, 18.8, 13.4, 17.6)
        ..cubicTo(12.8, 16, 13.8, 14.8, 15.4, 14.8)
        ..lineTo(18, 14.8)
        ..cubicTo(20.4, 14.8, 21.2, 13, 21.2, 11.2)
        ..cubicTo(21, 6.4, 17, 3, 12, 3)
        ..close(),
    )
    ..dot(7.2, 12, 1.4)
    ..dot(9, 7.6, 1.4)
    ..dot(13.8, 6.8, 1.4)
    ..dot(17.4, 10, 1.4);
}

/// A bulb with a spark in it.
void _bulb(_Pen p, double on) {
  p
    ..both(
      Path()
        ..moveTo(9, 17)
        ..cubicTo(9, 14.6, 5.4, 13.4, 5.4, 9)
        ..arcToPoint(const Offset(18.6, 9), radius: const Radius.circular(6.6))
        ..cubicTo(18.6, 13.4, 15, 14.6, 15, 17)
        ..close(),
    )
    ..line(_way([(9.8, 20.6), (14.2, 20.6)]))
    ..canvas.drawPath(_spark(12, 9, 3), Paint()..color = p.color);
}

/// A house of money with its pillars.
void _bank(_Pen p, double on) {
  p.both(_way([(12, 3), (21, 8.8), (3, 8.8)], close: true));
  for (final x in const [6.2, 12.0, 17.8]) {
    p.line(_way([(x, 12), (x, 16.8)]), width: 2);
  }
  p.line(_way([(3.4, 20.4), (20.6, 20.4)]), width: 2);
}

/// A pattern: words, and a field between them.
void _field(_Pen p, double on) {
  Path brace(double x, double d) => Path()
    ..moveTo(x + 3 * d, 4)
    ..quadraticBezierTo(x + .6 * d, 4, x + .6 * d, 7)
    ..lineTo(x + .6 * d, 9.6)
    ..quadraticBezierTo(x + .6 * d, 12, x - 1.4 * d, 12)
    ..quadraticBezierTo(x + .6 * d, 12, x + .6 * d, 14.4)
    ..lineTo(x + .6 * d, 17)
    ..quadraticBezierTo(x + .6 * d, 20, x + 3 * d, 20);
  p
    ..line(brace(4.4, 1))
    ..line(brace(19.6, -1))
    ..canvas.drawPath(_spark(12, 12, 4), Paint()..color = p.color);
}

/// A bell that is about to ring.
void _bell(_Pen p, double on) {
  p.canvas
    ..save()
    ..translate(12, 3)
    ..rotate(-.16 * on)
    ..translate(-12, -3);
  p
    ..both(
      Path()
        ..moveTo(4.4, 17)
        ..quadraticBezierTo(6.4, 15, 6.4, 10.6)
        ..arcToPoint(const Offset(17.6, 10.6), radius: const Radius.circular(5.6))
        ..quadraticBezierTo(17.6, 15, 19.6, 17)
        ..close(),
    )
    ..dot(12.6, 20, 1.8);
  p.canvas.restore();
}

/// Two arrows that pass each other.
void _swap(_Pen p, double on) {
  p
    ..line(_way([(4, 8.4), (19.4, 8.4)]), width: 2)
    ..line(_way([(15.6, 4.6), (19.6, 8.4), (15.6, 12)]), width: 2)
    ..line(_way([(20, 16), (4.6, 16)]), width: 2, strength: .62)
    ..line(_way([(8.4, 12.4), (4.4, 16), (8.4, 19.8)]), width: 2, strength: .62);
}

final _glyphs = <IconData, _Draw>{
  Icons.visibility_rounded: _eye,
  Icons.visibility_off_rounded: (p, _) => _eye(p, 0),
  Icons.home_rounded: _house,
  Icons.receipt_long_rounded: _slip,
  Icons.insights_rounded: _pulse,
  Icons.tune_rounded: _beads,
  Icons.calendar_month_rounded: _month,
  Icons.percent_rounded: _slice,
  Icons.verified_rounded: _seal,
  Icons.group_rounded: _pair,
  Icons.account_balance_wallet_rounded: _purse,
  Icons.sell_rounded: _tag,
  Icons.track_changes_rounded: _jar,
  Icons.sms_rounded: _message,
  Icons.lock_rounded: _padlock,
  Icons.palette_rounded: _paint,
  Icons.lightbulb_rounded: _bulb,
  Icons.account_balance_rounded: _bank,
  Icons.data_object_rounded: _field,
  Icons.notifications_rounded: _bell,
  Icons.swap_horiz_rounded: _swap,
};
