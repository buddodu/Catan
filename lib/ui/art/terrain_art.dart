import 'dart:math';
import 'dart:ui';

import '../../engine/models.dart';
import 'paint_utils.dart';

/// Hand-painted look for each terrain, drawn procedurally.
///
/// Every function draws a tile centered on the origin with circumradius [h].
/// The center (where the number token sits) is kept fairly clear.
class TerrainArt {
  static const forest = Color(0xFF2F6B3A);
  static const pasture = Color(0xFF8CBF56);
  static const fields = Color(0xFFE0B442);
  static const quarry = Color(0xFF8D8A86);
  static const ember = Color(0xFF6E3530);
  static const wastes = Color(0xFFDCC48F);

  static Color base(Terrain t) => switch (t) {
    Terrain.forest => forest,
    Terrain.pasture => pasture,
    Terrain.fields => fields,
    Terrain.quarry => quarry,
    Terrain.emberPeaks => ember,
    Terrain.wastes => wastes,
  };

  static void paintTile(Canvas canvas, Terrain t, double h, int seed) {
    final shape = hexagon(Offset.zero, h);
    final b = base(t);
    canvas.save();
    canvas.clipPath(shape);
    canvas.drawRect(
      Rect.fromCircle(center: Offset.zero, radius: h),
      Paint()..shader = Gradient.radial(Offset(-h * 0.25, -h * 0.35), h * 1.3, [lighten(b, 0.18), b, darken(b, 0.22)], [0, 0.55, 1]),
    );
    final j = Jitter(seed);
    switch (t) {
      case Terrain.forest:
        _forest(canvas, h, j);
      case Terrain.pasture:
        _pasture(canvas, h, j);
      case Terrain.fields:
        _fields(canvas, h, j);
      case Terrain.quarry:
        _quarry(canvas, h, j);
      case Terrain.emberPeaks:
        _ember(canvas, h, j);
      case Terrain.wastes:
        _wastes(canvas, h, j);
    }
    canvas.restore();

    // Bevel: light on the top-left edges, shadow on the bottom-right.
    canvas.drawPath(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = h * 0.07
        ..shader = Gradient.linear(
          Offset(-h, -h),
          Offset(h, h),
          [const Color(0x55FFFFFF), const Color(0x00FFFFFF), const Color(0x66000000)],
          [0, 0.5, 1],
        ),
    );
    canvas.drawPath(shape, stroke(const Color(0x40000000), h * 0.015));
  }

  /// Positions around the tile, avoiding the token in the middle.
  static List<Offset> _ring(Jitter j, double h, int n, {double inner = 0.42, double outer = 0.78}) {
    final out = <Offset>[];
    final start = j.next() * pi * 2;
    for (var i = 0; i < n; i++) {
      final a = start + i * 2 * pi / n + j.range(-0.25, 0.25);
      final r = h * j.range(inner, outer);
      out.add(Offset(cos(a) * r, sin(a) * r));
    }
    out.sort((a, b) => a.dy.compareTo(b.dy)); // back to front
    return out;
  }

  static void _forest(Canvas c, double h, Jitter j) {
    // Undergrowth dapples.
    for (var i = 0; i < 14; i++) {
      final p = Offset(j.range(-h, h), j.range(-h, h));
      c.drawCircle(p, h * j.range(0.05, 0.12), fill(const Color(0x2A0E2A12)));
    }
    for (final p in _ring(j, h, 9, inner: 0.4, outer: 0.82)) {
      _pine(c, p, h * j.range(0.2, 0.27));
    }
  }

  static void _pine(Canvas c, Offset p, double s) {
    c.drawOval(Rect.fromCenter(center: p + Offset(s * 0.15, s * 0.05), width: s * 1.1, height: s * 0.35), fill(const Color(0x55000000)));
    c.drawRect(Rect.fromCenter(center: p + Offset(0, -s * 0.12), width: s * 0.16, height: s * 0.3), fill(const Color(0xFF5B3A22)));
    const tiers = [Color(0xFF1E4A28), Color(0xFF2B6335), Color(0xFF3C7F44)];
    for (var i = 0; i < 3; i++) {
      final w = s * (0.85 - i * 0.2);
      final base = p.dy - s * (0.2 + i * 0.32);
      final path = Path()
        ..moveTo(p.dx - w / 2, base)
        ..lineTo(p.dx, base - s * 0.55)
        ..lineTo(p.dx + w / 2, base)
        ..close();
      c.drawPath(path, fill(tiers[i]));
      // Light catches the left slope.
      c.drawPath(
        Path()
          ..moveTo(p.dx - w / 2, base)
          ..lineTo(p.dx, base - s * 0.55)
          ..lineTo(p.dx - w * 0.1, base)
          ..close(),
        fill(const Color(0x22FFFFFF)),
      );
    }
  }

  static void _pasture(Canvas c, double h, Jitter j) {
    for (var i = 0; i < 26; i++) {
      final p = Offset(j.range(-h, h), j.range(-h, h));
      final s = h * 0.06;
      c.drawPath(
        Path()
          ..moveTo(p.dx - s, p.dy)
          ..quadraticBezierTo(p.dx - s * 0.6, p.dy - s * 1.4, p.dx - s * 0.2, p.dy - s * 1.6)
          ..moveTo(p.dx, p.dy)
          ..lineTo(p.dx + s * 0.1, p.dy - s * 1.8)
          ..moveTo(p.dx + s, p.dy)
          ..quadraticBezierTo(p.dx + s * 0.6, p.dy - s * 1.4, p.dx + s * 0.3, p.dy - s * 1.5),
        stroke(const Color(0x6630651E), h * 0.014),
      );
    }
    for (var i = 0; i < 8; i++) {
      final p = Offset(j.range(-h * 0.8, h * 0.8), j.range(-h * 0.8, h * 0.8));
      c.drawCircle(p, h * 0.018, fill(i.isEven ? const Color(0xFFFFF4C2) : const Color(0xFFF7A8B8)));
    }
    for (final p in _ring(j, h, 4, inner: 0.48, outer: 0.72)) {
      _sheep(c, p, h * 0.16, j.next() > 0.5);
    }
  }

  static void _sheep(Canvas c, Offset p, double s, bool faceLeft) {
    final dir = faceLeft ? -1.0 : 1.0;
    c.drawOval(Rect.fromCenter(center: p + Offset(0, s * 0.45), width: s * 1.5, height: s * 0.35), fill(const Color(0x44000000)));
    for (final dx in [-0.3, 0.3]) {
      c.drawLine(p + Offset(s * dx, s * 0.1), p + Offset(s * dx, s * 0.45), stroke(const Color(0xFF3B3030), s * 0.12));
    }
    final puffs = [
      const Offset(-0.35, 0),
      const Offset(0, -0.18),
      const Offset(0.35, 0),
      const Offset(0, 0.1),
      const Offset(-0.15, -0.1),
      const Offset(0.18, -0.1),
    ];
    for (final o in puffs) {
      c.drawCircle(p + o * s, s * 0.32, fill(const Color(0xFFF4F1E8)));
    }
    c.drawCircle(p + Offset(-0.2 * s, -0.25 * s), s * 0.15, fill(const Color(0xFFFFFFFF)));
    c.drawOval(
      Rect.fromCenter(center: p + Offset(dir * s * 0.62, -s * 0.05), width: s * 0.38, height: s * 0.3),
      fill(const Color(0xFF3B3030)),
    );
  }

  static void _fields(Canvas c, double h, Jitter j) {
    c.save();
    c.rotate(-0.5);
    for (var i = -8; i <= 8; i++) {
      final y = i * h * 0.13;
      c.drawRect(Rect.fromLTWH(-h * 1.5, y, h * 3, h * 0.065), fill(i.isEven ? const Color(0x33A86F12) : const Color(0x22FFF3C4)));
    }
    c.restore();
    for (final p in _ring(j, h, 7, inner: 0.45, outer: 0.8)) {
      _wheat(c, p, h * 0.2);
    }
  }

  static void _wheat(Canvas c, Offset p, double s) {
    for (final lean in [-0.25, 0.0, 0.25]) {
      final top = p + Offset(lean * s, -s);
      c.drawLine(p, top, stroke(const Color(0xFF9C7420), s * 0.06));
      for (var k = 0; k < 4; k++) {
        final at = Offset.lerp(p, top, 0.55 + k * 0.14)!;
        for (final side in [-1, 1]) {
          c.save();
          c.translate(at.dx, at.dy);
          c.rotate(side * 0.6 + lean);
          c.drawOval(Rect.fromCenter(center: Offset(side * s * 0.06, 0), width: s * 0.1, height: s * 0.2), fill(const Color(0xFFF5D46A)));
          c.restore();
        }
      }
    }
  }

  static void _quarry(Canvas c, double h, Jitter j) {
    for (var i = 0; i < 12; i++) {
      final p = Offset(j.range(-h, h), j.range(-h, h));
      c.drawCircle(p, h * j.range(0.02, 0.05), fill(const Color(0x33FFFFFF)));
    }
    for (final p in _ring(j, h, 6, inner: 0.45, outer: 0.78)) {
      _rock(c, p, h * j.range(0.16, 0.24), j);
    }
  }

  static void _rock(Canvas c, Offset p, double s, Jitter j) {
    c.drawOval(Rect.fromCenter(center: p + Offset(s * 0.1, s * 0.35), width: s * 1.6, height: s * 0.45), fill(const Color(0x55000000)));
    final pts = <Offset>[];
    for (var i = 0; i < 7; i++) {
      final a = i * 2 * pi / 7 - pi / 2;
      final r = s * j.range(0.6, 0.85);
      pts.add(p + Offset(cos(a) * r * 1.1, sin(a) * r * 0.8));
    }
    final body = Path()..addPolygon(pts, true);
    c.drawPath(body, fill(const Color(0xFF6E6B68)));
    // Lit top facet.
    final top = Path()..addPolygon([pts[6], pts[0], pts[1], p + Offset(s * 0.1, -s * 0.05)], true);
    c.drawPath(top, fill(const Color(0xFFB9B5AE)));
    c.drawPath(Path()..addPolygon([pts[1], pts[2], p + Offset(s * 0.1, -s * 0.05)], true), fill(const Color(0xFF8F8B86)));
    c.drawPath(body, stroke(const Color(0x66000000), s * 0.06));
  }

  static void _ember(Canvas c, double h, Jitter j) {
    // Dark basalt ridges.
    for (final p in _ring(j, h, 3, inner: 0.5, outer: 0.65)) {
      final s = h * j.range(0.45, 0.55);
      final peak = Path()
        ..moveTo(p.dx - s * 0.7, p.dy + s * 0.25)
        ..lineTo(p.dx - s * 0.1, p.dy - s * 0.6)
        ..lineTo(p.dx + s * 0.15, p.dy - s * 0.35)
        ..lineTo(p.dx + s * 0.7, p.dy + s * 0.25)
        ..close();
      c.drawPath(peak, fill(const Color(0xFF45211F)));
      c.drawPath(
        Path()
          ..moveTo(p.dx - s * 0.7, p.dy + s * 0.25)
          ..lineTo(p.dx - s * 0.1, p.dy - s * 0.6)
          ..lineTo(p.dx - s * 0.2, p.dy + s * 0.25)
          ..close(),
        fill(const Color(0xFF5E302B)),
      );
      // Lava seam.
      c.drawPath(
        Path()
          ..moveTo(p.dx - s * 0.1, p.dy - s * 0.55)
          ..lineTo(p.dx - s * 0.02, p.dy - s * 0.2)
          ..lineTo(p.dx - s * 0.12, p.dy + s * 0.2),
        stroke(const Color(0xFFFF8A3D), s * 0.05)..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.03),
      );
    }
    for (final p in _ring(j, h, 4, inner: 0.5, outer: 0.82)) {
      _crystal(c, p, h * j.range(0.13, 0.18));
    }
  }

  static void _crystal(Canvas c, Offset p, double s) {
    c.drawCircle(
      p + Offset(0, -s * 0.4),
      s * 0.9,
      Paint()
        ..color = const Color(0x88FF7A2E)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.5),
    );
    for (final (dx, tall, tilt) in [(-0.35, 0.8, -0.3), (0.0, 1.2, 0.0), (0.35, 0.9, 0.3)]) {
      c.save();
      c.translate(p.dx + dx * s, p.dy);
      c.rotate(tilt);
      final w = s * 0.28, t = s * tall;
      final shard = Path()
        ..moveTo(-w, 0)
        ..lineTo(-w, -t * 0.7)
        ..lineTo(0, -t)
        ..lineTo(w, -t * 0.7)
        ..lineTo(w, 0)
        ..close();
      c.drawPath(shard, fill(const Color(0xFFE2562B)));
      c.drawPath(
        Path()
          ..moveTo(-w, 0)
          ..lineTo(-w, -t * 0.7)
          ..lineTo(0, -t)
          ..lineTo(0, 0)
          ..close(),
        fill(const Color(0xFFFFB25C)),
      );
      c.restore();
    }
  }

  static void _wastes(Canvas c, double h, Jitter j) {
    for (var i = -4; i <= 4; i++) {
      final y = i * h * 0.24 + j.range(-0.04, 0.04) * h;
      final path = Path()..moveTo(-h, y);
      for (var x = -h; x <= h; x += h * 0.25) {
        path.quadraticBezierTo(x + h * 0.06, y - h * 0.08, x + h * 0.125, y);
      }
      c.drawPath(path, stroke(const Color(0x40A07B3E), h * 0.025));
    }
    for (final p in _ring(j, h, 3, inner: 0.55, outer: 0.75)) {
      _cactus(c, p, h * 0.2);
    }
    for (var i = 0; i < 5; i++) {
      final p = Offset(j.range(-h * 0.8, h * 0.8), j.range(-h * 0.8, h * 0.8));
      c.drawOval(Rect.fromCenter(center: p, width: h * 0.07, height: h * 0.045), fill(const Color(0xFF9E8358)));
    }
  }

  static void _cactus(Canvas c, Offset p, double s) {
    c.drawOval(Rect.fromCenter(center: p + Offset(s * 0.2, 0), width: s * 0.9, height: s * 0.2), fill(const Color(0x44000000)));
    final body = stroke(const Color(0xFF5F8A3A), s * 0.24);
    c.drawLine(p, p + Offset(0, -s), body);
    c.drawPath(
      Path()
        ..moveTo(p.dx, p.dy - s * 0.45)
        ..lineTo(p.dx - s * 0.3, p.dy - s * 0.45)
        ..lineTo(p.dx - s * 0.3, p.dy - s * 0.75),
      body,
    );
    c.drawPath(
      Path()
        ..moveTo(p.dx, p.dy - s * 0.6)
        ..lineTo(p.dx + s * 0.28, p.dy - s * 0.6)
        ..lineTo(p.dx + s * 0.28, p.dy - s * 0.85),
      body,
    );
    c.drawLine(p + Offset(-s * 0.05, -s * 0.05), p + Offset(-s * 0.05, -s * 0.9), stroke(const Color(0x33FFFFFF), s * 0.06));
  }
}
