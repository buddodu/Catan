import 'dart:math';
import 'dart:ui';

import '../../engine/models.dart';
import 'paint_utils.dart';

const _ink = Color(0xFF2A211B);

/// Board pieces and small icons, painted so they share one style.
class Pieces {
  static void path(Canvas c, Offset a, Offset b, double h, Color color) {
    final d = b - a;
    if (d.distance < 1) return; // collapsed while animating in
    final p1 = a + d * 0.16, p2 = b - d * 0.16;
    c.drawLine(p1 + Offset(h * 0.03, h * 0.05), p2 + Offset(h * 0.03, h * 0.05), stroke(const Color(0x66000000), h * 0.17));
    c.drawLine(p1, p2, stroke(darken(color, 0.45), h * 0.16));
    c.drawLine(p1, p2, stroke(color, h * 0.11));
    final n = Offset(-d.dy, d.dx) / d.distance * h * 0.025;
    c.drawLine(p1 - n, p2 - n, stroke(lighten(color, 0.45), h * 0.03));
  }

  static void hamlet(Canvas c, Offset p, double h, Color color, {double scale = 1}) {
    final s = h * 0.24 * scale;
    c.drawOval(Rect.fromCenter(center: p + Offset(s * 0.2, s * 0.85), width: s * 2.4, height: s * 0.7), softShadow(s * 0.15, alpha: 0.45));
    // Front wall.
    final wall = Rect.fromLTRB(p.dx - s * 0.85, p.dy - s * 0.15, p.dx + s * 0.35, p.dy + s * 0.8);
    // Side wall, in shade.
    final side = Path()
      ..moveTo(wall.right, wall.top)
      ..lineTo(wall.right + s * 0.5, wall.top - s * 0.25)
      ..lineTo(wall.right + s * 0.5, wall.bottom - s * 0.25)
      ..lineTo(wall.right, wall.bottom)
      ..close();
    c.drawPath(side, fill(darken(color, 0.35)));
    c.drawRect(wall, fill(color));
    // Gable roof.
    final roof = Path()
      ..moveTo(wall.left - s * 0.12, wall.top)
      ..lineTo(wall.center.dx, wall.top - s * 0.75)
      ..lineTo(wall.right + s * 0.12, wall.top)
      ..close();
    final roofSide = Path()
      ..moveTo(wall.center.dx, wall.top - s * 0.75)
      ..lineTo(wall.center.dx + s * 0.5, wall.top - s * 1.0)
      ..lineTo(wall.right + s * 0.62, wall.top - s * 0.25)
      ..lineTo(wall.right + s * 0.12, wall.top)
      ..close();
    c.drawPath(roofSide, fill(darken(color, 0.55)));
    c.drawPath(roof, fill(darken(color, 0.3)));
    c.drawRect(Rect.fromLTWH(wall.center.dx - s * 0.14, wall.bottom - s * 0.45, s * 0.28, s * 0.45), fill(darken(color, 0.6)));
    c.drawLine(Offset(wall.left, wall.top + s * 0.06), Offset(wall.right, wall.top + s * 0.06), stroke(lighten(color, 0.4), s * 0.07));
    final outline = Path()
      ..addRect(wall)
      ..addPath(roof, Offset.zero)
      ..addPath(side, Offset.zero)
      ..addPath(roofSide, Offset.zero);
    c.drawPath(outline, stroke(const Color(0xAA1A120C), s * 0.09));
  }

  static void keep(Canvas c, Offset p, double h, Color color, {double scale = 1}) {
    final s = h * 0.3 * scale;
    c.drawOval(Rect.fromCenter(center: p + Offset(s * 0.2, s * 0.75), width: s * 2.2, height: s * 0.6), softShadow(s * 0.15, alpha: 0.45));
    final body = Rect.fromLTRB(p.dx - s * 0.6, p.dy - s * 0.55, p.dx + s * 0.3, p.dy + s * 0.7);
    final side = Path()
      ..moveTo(body.right, body.top)
      ..lineTo(body.right + s * 0.35, body.top - s * 0.18)
      ..lineTo(body.right + s * 0.35, body.bottom - s * 0.18)
      ..lineTo(body.right, body.bottom)
      ..close();
    c.drawPath(side, fill(darken(color, 0.35)));
    c.drawRect(body, fill(color));
    // Crenellations.
    final merlon = s * 0.22;
    for (var i = 0; i < 3; i++) {
      final x = body.left + i * (body.width - merlon) / 2;
      c.drawRect(Rect.fromLTWH(x, body.top - merlon * 0.9, merlon, merlon * 0.9), fill(lighten(color, 0.1)));
      c.drawRect(Rect.fromLTWH(x, body.top - merlon * 0.9, merlon, merlon * 0.9), stroke(const Color(0xAA1A120C), s * 0.06));
    }
    // Door and window.
    c.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTWH(body.center.dx - s * 0.15, body.bottom - s * 0.45, s * 0.3, s * 0.45),
        topLeft: Radius.circular(s * 0.15),
        topRight: Radius.circular(s * 0.15),
      ),
      fill(darken(color, 0.65)),
    );
    c.drawRect(Rect.fromLTWH(body.center.dx - s * 0.05, body.top + s * 0.18, s * 0.1, s * 0.28), fill(darken(color, 0.65)));
    c.drawPath(
      Path()
        ..addRect(body)
        ..addPath(side, Offset.zero),
      stroke(const Color(0xAA1A120C), s * 0.07),
    );
    // Banner.
    final pole = Offset(body.center.dx, body.top - merlon * 0.9);
    c.drawLine(pole, pole - Offset(0, s * 0.75), stroke(_ink, s * 0.06));
    c.drawPath(
      Path()
        ..moveTo(pole.dx, pole.dy - s * 0.75)
        ..lineTo(pole.dx + s * 0.5, pole.dy - s * 0.62)
        ..lineTo(pole.dx, pole.dy - s * 0.45)
        ..close(),
      fill(lighten(color, 0.25)),
    );
  }

  /// Number disc with probability pips.
  static void token(Canvas c, Offset p, double h, int n, {required Paragraph Function(String, double, Color) label}) {
    final r = h * 0.27;
    c.drawCircle(p + Offset(r * 0.06, r * 0.14), r, softShadow(r * 0.12, alpha: 0.5));
    c.drawCircle(
      p,
      r,
      Paint()..shader = Gradient.radial(p - Offset(r * 0.3, r * 0.4), r * 1.4, [const Color(0xFFFFF8E6), const Color(0xFFEBD9B0)]),
    );
    c.drawCircle(p, r, stroke(const Color(0xFF9C8452), r * 0.08));
    c.drawCircle(p, r * 0.82, stroke(const Color(0x339C8452), r * 0.04));
    final hot = n == 6 || n == 8;
    final color = hot ? const Color(0xFFB8322A) : _ink;
    final para = label('$n', r * (hot ? 1.0 : 0.88), color);
    c.drawParagraph(para, p - Offset(para.maxIntrinsicWidth / 2, para.height / 2 + r * 0.16));
    final pips = 6 - (7 - n).abs();
    for (var i = 0; i < pips; i++) {
      c.drawCircle(Offset(p.dx + (i - (pips - 1) / 2) * r * 0.19, p.dy + r * 0.56), r * 0.065, fill(color));
    }
  }

  /// A brooding storm cloud with a bolt, over the blocked tile.
  static void storm(Canvas c, Offset p, double h, double t) {
    c.drawPath(hexagon(p, h * 0.96), fill(const Color(0x66141A2A)));
    final bob = sin(t * 2 * pi) * h * 0.02;
    final o = p + Offset(0, -h * 0.12 + bob);
    final puffs = [(-0.28, 0.02, 0.2), (0.0, -0.1, 0.26), (0.28, 0.0, 0.21), (0.12, 0.1, 0.18), (-0.12, 0.1, 0.18)];
    for (final (x, y, r) in puffs) {
      c.drawCircle(o + Offset(x, y + 0.04) * h, r * h, fill(const Color(0x55000000)));
    }
    for (final (x, y, r) in puffs) {
      c.drawCircle(o + Offset(x, y) * h, r * h, fill(const Color(0xFF4A5064)));
    }
    for (final (x, y, r) in puffs.take(3)) {
      c.drawCircle(o + Offset(x - 0.04, y - 0.05) * h, r * h * 0.6, fill(const Color(0xFF6A7088)));
    }
    final bolt = Path()
      ..moveTo(o.dx + h * 0.02, o.dy + h * 0.18)
      ..lineTo(o.dx - h * 0.1, o.dy + h * 0.42)
      ..lineTo(o.dx + h * 0.0, o.dy + h * 0.42)
      ..lineTo(o.dx - h * 0.08, o.dy + h * 0.66)
      ..lineTo(o.dx + h * 0.12, o.dy + h * 0.34)
      ..lineTo(o.dx + h * 0.02, o.dy + h * 0.34)
      ..lineTo(o.dx + h * 0.1, o.dy + h * 0.18)
      ..close();
    c.drawPath(
      bolt,
      Paint()
        ..color = Color.fromRGBO(255, 230, 120, 0.6 + 0.4 * (0.5 + 0.5 * sin(t * 4 * pi)))
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, h * 0.04),
    );
    c.drawPath(bolt, fill(const Color(0xFFFFE27A)));
  }

  /// Icon for a resource, drawn inside a square of side [s] centered on [p].
  static void resourceIcon(Canvas c, Offset p, double s, Resource r) {
    switch (r) {
      case Resource.timber:
        for (final (dy, dx) in [(0.18, -0.18), (0.18, 0.18), (-0.12, 0.0)]) {
          final center = p + Offset(dx, dy) * s;
          final log = RRect.fromRectAndRadius(Rect.fromCenter(center: center, width: s * 0.62, height: s * 0.3), Radius.circular(s * 0.15));
          c.drawRRect(log, fill(const Color(0xFF8A5A33)));
          c.drawRRect(log, stroke(const Color(0xFF4E301A), s * 0.04));
          final end = center + Offset(s * 0.22, 0);
          c.drawOval(Rect.fromCenter(center: end, width: s * 0.18, height: s * 0.3), fill(const Color(0xFFE0B37A)));
          c.drawOval(Rect.fromCenter(center: end, width: s * 0.08, height: s * 0.14), stroke(const Color(0xFF9C6B3A), s * 0.025));
        }
      case Resource.stone:
        for (final (dx, dy, w) in [(-0.17, 0.2, 0.36), (0.2, 0.2, 0.36), (0.02, -0.1, 0.42)]) {
          final rect = Rect.fromCenter(center: p + Offset(dx, dy) * s, width: s * w, height: s * 0.28);
          c.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(s * 0.05)), fill(const Color(0xFF9A968F)));
          c.drawRect(Rect.fromLTWH(rect.left, rect.top, rect.width, rect.height * 0.35), fill(const Color(0xFFC9C5BD)));
          c.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(s * 0.05)), stroke(const Color(0xFF4F4C48), s * 0.04));
        }
      case Resource.wool:
        // A ball of yarn with a loose tail.
        final r = s * 0.34;
        final ball = p + Offset(-s * 0.04, -s * 0.02);
        c.drawPath(
          Path()
            ..moveTo(ball.dx + r * 0.7, ball.dy + r * 0.7)
            ..quadraticBezierTo(ball.dx + r * 1.3, ball.dy + r * 1.35, ball.dx + r * 1.25, ball.dy + r * 0.6),
          stroke(const Color(0xFFC9A98A), s * 0.05),
        );
        c.drawCircle(
          ball,
          r,
          Paint()..shader = Gradient.radial(ball - Offset(r * 0.35, r * 0.4), r * 1.3, [const Color(0xFFFFFBF2), const Color(0xFFE6D4BC)]),
        );
        c.save();
        c.clipPath(Path()..addOval(Rect.fromCircle(center: ball, radius: r)));
        for (var i = -3; i <= 3; i++) {
          c.drawArc(
            Rect.fromCircle(center: ball + Offset(r * 1.4, i * r * 0.3), radius: r * 1.5),
            pi * 0.75,
            pi * 0.5,
            false,
            stroke(const Color(0x88B58F6A), s * 0.03),
          );
        }
        for (var i = -2; i <= 2; i++) {
          c.drawArc(
            Rect.fromCircle(center: ball + Offset(-r * 1.2, i * r * 0.4 - r * 0.6), radius: r * 1.3),
            -pi * 0.2,
            pi * 0.45,
            false,
            stroke(const Color(0x66B58F6A), s * 0.028),
          );
        }
        c.restore();
        c.drawCircle(ball, r, stroke(const Color(0xFF9C7B5C), s * 0.035));
      case Resource.grain:
        for (final lean in [-0.35, 0.0, 0.35]) {
          final base = p + Offset(0, s * 0.38);
          final top = p + Offset(lean * s * 0.5, -s * 0.38);
          c.drawLine(base, top, stroke(const Color(0xFF9C7420), s * 0.05));
          for (var k = 0; k < 4; k++) {
            final at = Offset.lerp(base, top, 0.45 + k * 0.15)!;
            for (final side in [-1, 1]) {
              c.save();
              c.translate(at.dx, at.dy);
              c.rotate(side * 0.55 + lean * 0.5);
              c.drawOval(
                Rect.fromCenter(center: Offset(side * s * 0.05, 0), width: s * 0.09, height: s * 0.18),
                fill(const Color(0xFFE9B93C)),
              );
              c.restore();
            }
          }
        }
        c.drawLine(p + Offset(-0.18, 0.18) * s, p + Offset(0.18, 0.18) * s, stroke(const Color(0xFFB2462E), s * 0.07));
      case Resource.ember:
        c.drawCircle(
          p,
          s * 0.38,
          Paint()
            ..color = const Color(0x99FF7A2E)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.12),
        );
        for (final (dx, tall, tilt) in [(-0.17, 0.55, -0.35), (0.17, 0.6, 0.35), (0.0, 0.8, 0.0)]) {
          c.save();
          c.translate(p.dx + dx * s, p.dy + s * 0.35);
          c.rotate(tilt);
          final w = s * 0.13, t = s * tall;
          c.drawPath(
            Path()
              ..moveTo(-w, 0)
              ..lineTo(-w, -t * 0.72)
              ..lineTo(0, -t)
              ..lineTo(w, -t * 0.72)
              ..lineTo(w, 0)
              ..close(),
            fill(const Color(0xFFD9482A)),
          );
          c.drawPath(
            Path()
              ..moveTo(-w, 0)
              ..lineTo(-w, -t * 0.72)
              ..lineTo(0, -t)
              ..lineTo(0, 0)
              ..close(),
            fill(const Color(0xFFFFB35E)),
          );
          c.restore();
        }
    }
  }
}
