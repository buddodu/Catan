import 'dart:math';
import 'dart:ui';

Color darken(Color c, double t) => Color.lerp(c, const Color(0xFF000000), t)!;
Color lighten(Color c, double t) => Color.lerp(c, const Color(0xFFFFFFFF), t)!;

/// Tiny deterministic random source for decorations, so the same tile
/// always looks the same.
class Jitter {
  Jitter(int seed) : _r = Random(seed * 7919 + 17);
  final Random _r;
  double next() => _r.nextDouble();
  double range(double a, double b) => a + (b - a) * _r.nextDouble();
}

/// Pointy-top hexagon path centered at [c] with circumradius [r].
Path hexagon(Offset c, double r) {
  final p = Path();
  for (var i = 0; i < 6; i++) {
    final a = pi / 180 * (60 * i - 90);
    final o = c + Offset(cos(a), sin(a)) * r;
    i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
  }
  return p..close();
}

Paint fill(Color c) => Paint()
  ..color = c
  ..isAntiAlias = true;

Paint stroke(Color c, double w, {StrokeCap cap = StrokeCap.round}) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = cap
  ..strokeJoin = StrokeJoin.round;

Paint softShadow(double blur, {double alpha = 0.35}) => Paint()
  ..color = Color.fromRGBO(0, 0, 0, alpha)
  ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur);
