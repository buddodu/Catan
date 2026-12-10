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
  static const quarry = Color(0xFFB4532F); // clay: brick
  static const ember = Color(0xFF7C828A); // mountains: ore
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

  /// Big, readable motif spots around the number token: three large ones
  /// (top, lower left, lower right) and two smaller ones at the sides.
  /// Each is the base point the motif stands on, back to front.
  static List<(Offset, double)> _slots(double h, Jitter j) {
    double w() => j.range(-0.04, 0.04) * h;
    return [
      (Offset(w(), -h * 0.36), 1.0),
      (Offset(-h * 0.6 + w(), h * 0.12), 0.72),
      (Offset(h * 0.6 + w(), h * 0.12), 0.72),
      (Offset(-h * 0.36 + w(), h * 0.66), 0.95),
      (Offset(h * 0.36 + w(), h * 0.66), 0.95),
    ];
  }

  static const _outline = Color(0xCC1A120C);

  static void _forest(Canvas c, double h, Jitter j) {
    for (var i = 0; i < 8; i++) {
      final p = Offset(j.range(-h, h), j.range(-h, h));
      c.drawCircle(p, h * j.range(0.08, 0.14), fill(const Color(0x220E2A12)));
    }
    for (final (p, k) in _slots(h, j)) {
      _pine(c, p, h * 0.46 * k);
    }
  }

  static void _pine(Canvas c, Offset p, double s) {
    c.drawOval(Rect.fromCenter(center: p + Offset(s * 0.12, 0), width: s * 0.95, height: s * 0.26), fill(const Color(0x55000000)));
    final trunk = Rect.fromCenter(center: p + Offset(0, -s * 0.1), width: s * 0.16, height: s * 0.22);
    c.drawRect(trunk, fill(const Color(0xFF5B3A22)));
    const tiers = [Color(0xFF1B4524), Color(0xFF256030), Color(0xFF34803F)];
    final outline = Path();
    final tierPaths = <Path>[];
    for (var i = 0; i < 3; i++) {
      final w = s * (0.82 - i * 0.2);
      final base = p.dy - s * (0.18 + i * 0.27);
      final path = Path()
        ..moveTo(p.dx - w / 2, base)
        ..lineTo(p.dx, base - s * 0.48)
        ..lineTo(p.dx + w / 2, base)
        ..close();
      tierPaths.add(path);
      outline.addPath(path, Offset.zero);
    }
    c.drawPath(outline, stroke(_outline, s * 0.07));
    for (var i = 0; i < 3; i++) {
      final w = s * (0.82 - i * 0.2);
      final base = p.dy - s * (0.18 + i * 0.27);
      c.drawPath(tierPaths[i], fill(tiers[i]));
      c.drawPath(
        Path()
          ..moveTo(p.dx - w / 2, base)
          ..lineTo(p.dx, base - s * 0.48)
          ..lineTo(p.dx - w * 0.08, base)
          ..close(),
        fill(const Color(0x30FFFFFF)),
      );
    }
  }

  static void _pasture(Canvas c, double h, Jitter j) {
    for (var i = 0; i < 14; i++) {
      final p = Offset(j.range(-h, h), j.range(-h, h));
      final s = h * 0.07;
      c.drawPath(
        Path()
          ..moveTo(p.dx - s, p.dy)
          ..quadraticBezierTo(p.dx - s * 0.6, p.dy - s * 1.4, p.dx - s * 0.2, p.dy - s * 1.6)
          ..moveTo(p.dx + s, p.dy)
          ..quadraticBezierTo(p.dx + s * 0.6, p.dy - s * 1.4, p.dx + s * 0.3, p.dy - s * 1.5),
        stroke(const Color(0x5530651E), h * 0.018),
      );
    }
    final slots = _slots(h, j);
    for (final (i, (p, k)) in slots.indexed) {
      if (i == 1 || i == 2) {
        // Flowers in the small side spots, sheep in the big ones.
        for (var f = 0; f < 3; f++) {
          final q = p + Offset((f - 1) * h * 0.1, -h * 0.06 * (f % 2));
          c.drawCircle(q, h * 0.045, fill(f.isEven ? const Color(0xFFFFF4C2) : const Color(0xFFF7A8B8)));
          c.drawCircle(q, h * 0.045, stroke(const Color(0x66000000), h * 0.012));
        }
      } else {
        _sheep(c, p + Offset(0, -h * 0.12), h * 0.3 * k, i.isOdd);
      }
    }
  }

  static void _sheep(Canvas c, Offset p, double s, bool faceLeft) {
    final dir = faceLeft ? -1.0 : 1.0;
    c.drawOval(Rect.fromCenter(center: p + Offset(0, s * 0.45), width: s * 1.5, height: s * 0.32), fill(const Color(0x44000000)));
    for (final dx in [-0.3, 0.3]) {
      c.drawLine(p + Offset(s * dx, s * 0.1), p + Offset(s * dx, s * 0.45), stroke(const Color(0xFF2E2424), s * 0.14));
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
      c.drawCircle(p + o * s, s * 0.32, stroke(_outline, s * 0.12));
    }
    for (final o in puffs) {
      c.drawCircle(p + o * s, s * 0.32, fill(const Color(0xFFF7F4EC)));
    }
    c.drawCircle(p + Offset(-0.2 * s, -0.25 * s), s * 0.15, fill(const Color(0xFFFFFFFF)));
    final head = Rect.fromCenter(center: p + Offset(dir * s * 0.64, -s * 0.05), width: s * 0.42, height: s * 0.34);
    c.drawOval(head, fill(const Color(0xFF2E2424)));
    c.drawCircle(head.center + Offset(dir * s * 0.06, -s * 0.04), s * 0.04, fill(const Color(0xFFFFFFFF)));
  }

  static void _fields(Canvas c, double h, Jitter j) {
    c.save();
    c.rotate(-0.5);
    for (var i = -8; i <= 8; i++) {
      final y = i * h * 0.16;
      c.drawRect(Rect.fromLTWH(-h * 1.5, y, h * 3, h * 0.08), fill(i.isEven ? const Color(0x33A86F12) : const Color(0x22FFF3C4)));
    }
    c.restore();
    for (final (p, k) in _slots(h, j)) {
      _wheat(c, p, h * 0.42 * k);
    }
  }

  static void _wheat(Canvas c, Offset p, double s) {
    c.drawOval(Rect.fromCenter(center: p + Offset(s * 0.08, 0), width: s * 0.7, height: s * 0.18), fill(const Color(0x44000000)));
    const leans = [-0.42, -0.14, 0.14, 0.42];
    for (final pass in [0, 1]) {
      for (final lean in leans) {
        final knot = p + Offset(0, -s * 0.3);
        final top = knot + Offset(lean * s, -s * 0.72);
        final stalk = Path()
          ..moveTo(p.dx + lean * s * 0.25, p.dy)
          ..lineTo(knot.dx, knot.dy)
          ..lineTo(top.dx, top.dy);
        c.drawPath(stalk, pass == 0 ? stroke(_outline, s * 0.09) : stroke(const Color(0xFFC79A3A), s * 0.045));
        // A slim ear of grain at the top of each stalk.
        final dir = top - knot;
        final ear = Offset.lerp(knot, top, 0.72)!;
        c.save();
        c.translate(ear.dx, ear.dy);
        c.rotate(atan2(dir.dy, dir.dx) + pi / 2);
        final rect = Rect.fromCenter(center: Offset.zero, width: s * 0.17, height: s * 0.42);
        if (pass == 0) {
          c.drawOval(rect, stroke(_outline, s * 0.06));
        } else {
          c.drawOval(rect, fill(const Color(0xFFFFD95E)));
          for (var k = -2; k <= 2; k++) {
            c.drawLine(
              Offset(-s * 0.06, k * s * 0.07),
              Offset(s * 0.06, k * s * 0.07 - s * 0.03),
              stroke(const Color(0x99B07A1E), s * 0.02),
            );
          }
          c.drawLine(Offset(0, -s * 0.2), Offset(0, -s * 0.32), stroke(const Color(0xFFC79A3A), s * 0.02));
        }
        c.restore();
      }
    }
    // A band tying the sheaf.
    final knot = p + Offset(0, -s * 0.3);
    c.drawLine(knot + Offset(-s * 0.11, 0), knot + Offset(s * 0.11, 0), stroke(_outline, s * 0.11));
    c.drawLine(knot + Offset(-s * 0.1, 0), knot + Offset(s * 0.1, 0), stroke(const Color(0xFFC0392B), s * 0.07));
  }

  static void _quarry(Canvas c, double h, Jitter j) {
    // Clay hills: rolling bands of darker clay.
    for (var i = -3; i <= 3; i++) {
      final y = i * h * 0.3 + j.range(-0.05, 0.05) * h;
      final path = Path()..moveTo(-h, y);
      for (var x = -h; x <= h; x += h * 0.5) {
        path.quadraticBezierTo(x + h * 0.25, y - h * 0.16, x + h * 0.5, y);
      }
      c.drawPath(path, stroke(const Color(0x40651E0A), h * 0.06));
    }
    for (final (p, k) in _slots(h, j)) {
      _bricks(c, p, h * 0.44 * k);
    }
  }

  /// A small stack of fired bricks.
  static void _bricks(Canvas c, Offset p, double s) {
    c.drawOval(Rect.fromCenter(center: p + Offset(s * 0.08, 0), width: s * 1.25, height: s * 0.26), fill(const Color(0x55000000)));
    final bw = s * 0.5, bh = s * 0.24;
    final rows = [
      [-0.52, 0.0, 0.52],
      [-0.26, 0.26],
      [0.0],
    ];
    for (final (row, xs) in rows.indexed) {
      for (final x in xs) {
        final r = Rect.fromLTWH(p.dx + x * s - bw / 2, p.dy - bh * (row + 1), bw, bh);
        c.drawRect(r, fill(const Color(0xFFC65A34)));
        c.drawRect(Rect.fromLTWH(r.left, r.top, r.width, r.height * 0.3), fill(const Color(0xFFE08A5E)));
        c.drawRect(r, stroke(_outline, s * 0.06));
      }
    }
  }

  static void _rock(Canvas c, Offset p, double s, Jitter j) {
    c.drawOval(Rect.fromCenter(center: p + Offset(s * 0.1, s * 0.45), width: s * 1.8, height: s * 0.45), fill(const Color(0x55000000)));
    final pts = <Offset>[];
    for (var i = 0; i < 7; i++) {
      final a = i * 2 * pi / 7 - pi / 2;
      final r = s * j.range(0.7, 0.9);
      pts.add(p + Offset(cos(a) * r * 1.1, sin(a) * r * 0.8));
    }
    final body = Path()..addPolygon(pts, true);
    c.drawPath(body, fill(const Color(0xFF4A4E55)));
    final mid = p + Offset(s * 0.1, -s * 0.05);
    c.drawPath(Path()..addPolygon([pts[6], pts[0], pts[1], mid], true), fill(const Color(0xFF9AA2AD)));
    c.drawPath(Path()..addPolygon([pts[1], pts[2], mid], true), fill(const Color(0xFF6C727B)));
    c.drawPath(Path()..addPolygon([pts[5], pts[6], mid], true), fill(const Color(0xFF5D636B)));
    // Silver ore glints.
    for (final o in [const Offset(-0.25, 0.15), const Offset(0.3, 0.2), const Offset(0.05, -0.35)]) {
      c.drawCircle(p + o * s, s * 0.08, fill(const Color(0xFFE6ECF2)));
      c.drawCircle(p + o * s, s * 0.08, stroke(const Color(0x99000000), s * 0.03));
    }
    c.drawPath(body, stroke(_outline, s * 0.09));
  }

  static void _ember(Canvas c, double h, Jitter j) {
    // Mountains: one big snow-capped peak behind the token, ore boulders around.
    final s = h * 0.95;
    final top = Offset(0, -h * 0.84);
    final peak = Path()
      ..moveTo(-s * 0.85, -h * 0.05)
      ..lineTo(top.dx - s * 0.12, top.dy)
      ..lineTo(top.dx + s * 0.12, top.dy)
      ..lineTo(s * 0.85, -h * 0.05)
      ..close();
    c.drawPath(peak, fill(const Color(0xFF555B63)));
    c.drawPath(
      Path()
        ..moveTo(-s * 0.85, -h * 0.05)
        ..lineTo(top.dx - s * 0.12, top.dy)
        ..lineTo(top.dx - s * 0.02, -h * 0.05)
        ..close(),
      fill(const Color(0xFF6E757E)),
    );
    final snow = Path()
      ..moveTo(top.dx - s * 0.12, top.dy)
      ..lineTo(top.dx + s * 0.12, top.dy)
      ..lineTo(top.dx + s * 0.3, top.dy + h * 0.24)
      ..lineTo(top.dx + s * 0.1, top.dy + h * 0.18)
      ..lineTo(top.dx - s * 0.04, top.dy + h * 0.27)
      ..lineTo(top.dx - s * 0.18, top.dy + h * 0.17)
      ..lineTo(top.dx - s * 0.3, top.dy + h * 0.24)
      ..close();
    c.drawPath(snow, fill(const Color(0xFFF4F6F8)));
    c.drawPath(peak, stroke(_outline, h * 0.035));
    final slots = _slots(h, j);
    for (final (p, k) in [slots[1], slots[2], slots[3], slots[4]]) {
      _rock(c, p + Offset(0, -h * 0.12 * k), h * 0.27 * k, j);
    }
  }

  static void _wastes(Canvas c, double h, Jitter j) {
    for (var i = -4; i <= 4; i++) {
      final y = i * h * 0.24 + j.range(-0.04, 0.04) * h;
      final path = Path()..moveTo(-h, y);
      for (var x = -h; x <= h; x += h * 0.25) {
        path.quadraticBezierTo(x + h * 0.06, y - h * 0.08, x + h * 0.125, y);
      }
      c.drawPath(path, stroke(const Color(0x50A07B3E), h * 0.03));
    }
    final slots = _slots(h, j);
    for (final (p, k) in [slots[0], slots[3], slots[4]]) {
      _cactus(c, p, h * 0.4 * k);
    }
    for (final (p, _) in [slots[1], slots[2]]) {
      c.drawOval(Rect.fromCenter(center: p, width: h * 0.16, height: h * 0.1), fill(const Color(0xFF9E8358)));
      c.drawOval(Rect.fromCenter(center: p, width: h * 0.16, height: h * 0.1), stroke(_outline, h * 0.015));
    }
  }

  static void _cactus(Canvas c, Offset p, double s) {
    c.drawOval(Rect.fromCenter(center: p + Offset(s * 0.2, 0), width: s * 0.9, height: s * 0.2), fill(const Color(0x44000000)));
    Path shape() => Path()
      ..moveTo(p.dx, p.dy)
      ..lineTo(p.dx, p.dy - s)
      ..moveTo(p.dx, p.dy - s * 0.45)
      ..lineTo(p.dx - s * 0.3, p.dy - s * 0.45)
      ..lineTo(p.dx - s * 0.3, p.dy - s * 0.75)
      ..moveTo(p.dx, p.dy - s * 0.6)
      ..lineTo(p.dx + s * 0.28, p.dy - s * 0.6)
      ..lineTo(p.dx + s * 0.28, p.dy - s * 0.85);
    c.drawPath(shape(), stroke(_outline, s * 0.34));
    c.drawPath(shape(), stroke(const Color(0xFF5F9A3A), s * 0.24));
    c.drawLine(p + Offset(-s * 0.05, -s * 0.05), p + Offset(-s * 0.05, -s * 0.9), stroke(const Color(0x44FFFFFF), s * 0.06));
  }
}
