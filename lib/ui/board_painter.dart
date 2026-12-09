import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../engine/board.dart';
import '../engine/state.dart';
import 'theme.dart';

/// Maps board lattice coordinates to pixels for a given canvas size.
class BoardLayout {
  BoardLayout(this.board, Size size) {
    // Lattice spans X in [-5, 5] and Y in [-8, 8]; leave a ring of sea.
    final w = 10 * sqrt(3) / 2 + 1.6;
    final h = 16 / 2 + 1.6;
    hex = min(size.width / w, size.height / h);
    origin = Offset(size.width / 2, size.height / 2);
  }

  final Board board;
  late final double hex;
  late final Offset origin;

  Offset lattice(int x, int y) => origin + Offset(x * hex * sqrt(3) / 2, y * hex / 2);
  Offset vertex(int v) => lattice(board.vertices[v].x, board.vertices[v].y);
  Offset tile(int t) => lattice(board.tiles[t].cx, board.tiles[t].cy);
  Offset edgeMid(int e) => (vertex(board.edges[e].a) + vertex(board.edges[e].b)) / 2;

  Path hexPath(int t, {double scale = 1}) {
    final c = tile(t);
    final p = Path();
    for (var i = 0; i < 6; i++) {
      final a = pi / 180 * (60 * i - 90);
      final o = c + Offset(cos(a), sin(a)) * hex * scale;
      i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
    }
    return p..close();
  }

  /// Nearest candidate to [pos] within reach, or null.
  int? nearest(Iterable<int> candidates, Offset Function(int) at, Offset pos, {double reach = 0.45}) {
    int? best;
    var bestD = hex * reach;
    for (final c in candidates) {
      final d = (at(c) - pos).distance;
      if (d < bestD) {
        bestD = d;
        best = c;
      }
    }
    return best;
  }
}

class Highlights {
  const Highlights({this.vertices = const [], this.edges = const [], this.tiles = const []});
  final List<int> vertices;
  final List<int> edges;
  final List<int> tiles;
}

class BoardPainter extends CustomPainter {
  BoardPainter(this.state, this.highlights, this.pulse);

  final GameState state;
  final Highlights highlights;
  final double pulse; // 0..1 animation for highlights

  @override
  void paint(Canvas canvas, Size size) {
    final l = BoardLayout(state.board, size);
    final b = state.board;

    // Island shadow and sand rim.
    for (final t in b.tiles) {
      canvas.drawPath(l.hexPath(t.id, scale: 1.12), Paint()..color = Palette.sand);
    }

    for (final t in b.tiles) {
      final path = l.hexPath(t.id, scale: 0.97);
      canvas.drawPath(path, Paint()..color = Palette.terrain(t.terrain));
      canvas.drawPath(
          path,
          Paint()
            ..color = Colors.black.withValues(alpha: 0.18)
            ..style = PaintingStyle.stroke
            ..strokeWidth = l.hex * 0.04);
      final c = l.tile(t.id);
      _text(canvas, Palette.terrainGlyph(t.terrain), c - Offset(0, l.hex * 0.45), l.hex * 0.34);
      if (t.token != null) _token(canvas, l, c + Offset(0, l.hex * 0.12), t.token!);
      if (t.id == state.stormTile) {
        canvas.drawCircle(c, l.hex * 0.42, Paint()..color = Colors.black.withValues(alpha: 0.45));
        _text(canvas, '⛈️', c, l.hex * 0.5);
      }
    }

    // Legal tile targets (moving the storm).
    for (final t in highlights.tiles) {
      canvas.drawPath(
          l.hexPath(t, scale: 0.9),
          Paint()
            ..color = Colors.white.withValues(alpha: 0.5 + 0.4 * pulse)
            ..style = PaintingStyle.stroke
            ..strokeWidth = l.hex * 0.08);
    }

    // Paths.
    for (final e in state.paths.entries) {
      final edge = b.edges[e.key];
      final a = l.vertex(edge.a), z = l.vertex(edge.b);
      final shrink = (z - a) * 0.14;
      final p1 = a + shrink, p2 = z - shrink;
      canvas.drawLine(p1, p2, Paint()
        ..color = Colors.black.withValues(alpha: 0.55)
        ..strokeWidth = l.hex * 0.2
        ..strokeCap = StrokeCap.round);
      canvas.drawLine(p1, p2, Paint()
        ..color = Palette.players[state.players[e.value].color]
        ..strokeWidth = l.hex * 0.13
        ..strokeCap = StrokeCap.round);
    }

    for (final e in highlights.edges) {
      canvas.drawCircle(l.edgeMid(e), l.hex * (0.1 + 0.04 * pulse), Paint()..color = Colors.white.withValues(alpha: 0.85));
    }

    // Buildings.
    for (final e in state.buildings.entries) {
      _building(canvas, l, l.vertex(e.key), Palette.players[state.players[e.value.owner].color], e.value.isKeep);
    }

    for (final v in highlights.vertices) {
      final c = l.vertex(v);
      canvas.drawCircle(c, l.hex * (0.14 + 0.05 * pulse), Paint()..color = Colors.white.withValues(alpha: 0.9));
      canvas.drawCircle(
          c,
          l.hex * (0.14 + 0.05 * pulse),
          Paint()
            ..color = Palette.ink.withValues(alpha: 0.6)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5);
    }
  }

  void _token(Canvas canvas, BoardLayout l, Offset c, int n) {
    final r = l.hex * 0.27;
    canvas.drawCircle(c, r, Paint()..color = Palette.parchment);
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.3)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1);
    final hot = n == 6 || n == 8;
    _text(canvas, '$n', c - Offset(0, r * 0.18), r * 0.95,
        color: hot ? const Color(0xFFC0392B) : Palette.ink, weight: FontWeight.w800);
    // Pips: how many ways two dice make this number.
    final pips = 6 - (7 - n).abs();
    for (var i = 0; i < pips; i++) {
      final x = c.dx + (i - (pips - 1) / 2) * r * 0.2;
      canvas.drawCircle(Offset(x, c.dy + r * 0.55), r * 0.07, Paint()..color = hot ? const Color(0xFFC0392B) : Palette.ink);
    }
  }

  void _building(Canvas canvas, BoardLayout l, Offset c, Color color, bool keep) {
    final s = l.hex * (keep ? 0.24 : 0.18);
    final p = Path();
    if (keep) {
      // A crenellated tower.
      p
        ..moveTo(c.dx - s, c.dy + s)
        ..lineTo(c.dx - s, c.dy - s)
        ..lineTo(c.dx - s * 0.5, c.dy - s)
        ..lineTo(c.dx - s * 0.5, c.dy - s * 0.6)
        ..lineTo(c.dx, c.dy - s * 0.6)
        ..lineTo(c.dx, c.dy - s)
        ..lineTo(c.dx + s * 0.5, c.dy - s)
        ..lineTo(c.dx + s * 0.5, c.dy - s * 0.6)
        ..lineTo(c.dx + s, c.dy - s * 0.6)
        ..lineTo(c.dx + s, c.dy + s)
        ..close();
    } else {
      // A small cottage.
      p
        ..moveTo(c.dx - s, c.dy + s * 0.8)
        ..lineTo(c.dx - s, c.dy - s * 0.1)
        ..lineTo(c.dx, c.dy - s)
        ..lineTo(c.dx + s, c.dy - s * 0.1)
        ..lineTo(c.dx + s, c.dy + s * 0.8)
        ..close();
    }
    canvas.drawPath(p.shift(const Offset(1.5, 2)), Paint()..color = Colors.black.withValues(alpha: 0.4));
    canvas.drawPath(p, Paint()..color = color);
    canvas.drawPath(
        p,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5);
  }

  void _text(Canvas canvas, String text, Offset center, double size, {Color color = Palette.ink, FontWeight? weight}) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: TextStyle(fontSize: size, color: color, fontWeight: weight, height: 1)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(BoardPainter old) =>
      old.state != state || old.highlights != highlights || old.pulse != pulse;
}
