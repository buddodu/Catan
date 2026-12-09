import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../engine/board.dart';
import '../engine/state.dart';
import 'art/paint_utils.dart';
import 'art/pieces.dart';
import 'art/terrain_art.dart';
import 'theme.dart';

/// Maps board lattice coordinates to pixels for a given canvas size.
class BoardLayout {
  BoardLayout(this.board, Size size) {
    // Lattice spans X in [-5, 5] and Y in [-8, 8]; leave a ring of sea.
    final w = 10 * sqrt(3) / 2 + 2.2;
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
  const Highlights({this.vertices = const [], this.edges = const [], this.tiles = const [], this.color});
  final List<int> vertices;
  final List<int> edges;
  final List<int> tiles;
  final Color? color;
}

/// Short-lived effects: pieces popping in and tiles that just produced.
class BoardEffects {
  const BoardEffects({this.freshVertices = const {}, this.freshEdges = const {}, this.producing = const {}, this.progress = 1});
  final Set<int> freshVertices;
  final Set<int> freshEdges;
  final Set<int> producing;
  final double progress; // 0 → 1
}

ui.Paragraph _label(String text, double size, Color color) {
  final b = ui.ParagraphBuilder(ui.ParagraphStyle(fontFamily: 'Fraunces', fontSize: size, fontWeight: FontWeight.w800, height: 1))
    ..pushStyle(ui.TextStyle(color: color, fontFamily: 'Fraunces', fontSize: size, fontWeight: FontWeight.w800))
    ..addText(text);
  return b.build()..layout(const ui.ParagraphConstraints(width: double.infinity));
}

/// The sea, beaches, terrain and number tokens never change during a game,
/// so they are painted once into a picture and reused every frame.
class _IslandCache {
  static Board? _board;
  static Size? _size;
  static ui.Picture? _picture;

  static ui.Picture get(Board board, Size size) {
    if (_picture != null && identical(_board, board) && _size == size) return _picture!;
    final rec = ui.PictureRecorder();
    paintIsland(Canvas(rec), board, size);
    _picture?.dispose();
    _picture = rec.endRecording();
    _board = board;
    _size = size;
    return _picture!;
  }
}

void paintIsland(Canvas canvas, Board b, Size size, {bool tokens = true, bool seaOnly = false, bool transparentSea = false}) {
  final l = BoardLayout(b, size);
  final rect = Offset.zero & size;
  if (!transparentSea) {
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.radial(
          l.origin,
          size.longestSide * 0.7,
          [const Color(0xFF2A8A9C), Palette.sea, Palette.seaDeep],
          [0, 0.45, 1],
        ),
    );
    // Scattered wave glints.
    final j = Jitter(b.tiles.length * 31 + b.tiles.first.token.hashCode);
    for (var i = 0; i < 70; i++) {
      final p = Offset(j.next() * size.width, j.next() * size.height);
      if ((p - l.origin).distance < l.hex * 4.6) continue;
      final w = l.hex * j.range(0.12, 0.3);
      canvas.drawPath(
        Path()
          ..moveTo(p.dx - w, p.dy)
          ..quadraticBezierTo(p.dx - w / 2, p.dy - w * 0.35, p.dx, p.dy)
          ..quadraticBezierTo(p.dx + w / 2, p.dy - w * 0.35, p.dx + w, p.dy),
        stroke(Color.fromRGBO(255, 255, 255, j.range(0.08, 0.22)), l.hex * 0.025),
      );
    }
  }
  if (seaOnly) return;
  // Shallows, surf, beach.
  for (final t in b.tiles) {
    canvas.drawPath(hexagon(l.tile(t.id), l.hex * 1.55), fill(const Color(0x1F9FE6E0)));
  }
  for (final t in b.tiles) {
    canvas.drawPath(hexagon(l.tile(t.id), l.hex * 1.3), fill(const Color(0x2ABFF2EA)));
  }
  for (final t in b.tiles) {
    canvas.drawPath(hexagon(l.tile(t.id), l.hex * 1.18), fill(const Color(0x88FFFFFF)));
  }
  for (final t in b.tiles) {
    canvas.drawPath(hexagon(l.tile(t.id), l.hex * 1.13), fill(const Color(0xFFD9C28C)));
  }
  for (final t in b.tiles) {
    canvas.drawPath(hexagon(l.tile(t.id), l.hex * 1.09), fill(const Color(0xFFEEDDAA)));
  }
  _paintHarbors(canvas, b, l);
  // Drop shadow under the tiles to lift them off the sand.
  for (final t in b.tiles) {
    canvas.drawPath(hexagon(l.tile(t.id) + Offset(0, l.hex * 0.05), l.hex * 0.95), softShadow(l.hex * 0.04, alpha: 0.3));
  }
  for (final t in b.tiles) {
    canvas.save();
    canvas.translate(l.tile(t.id).dx, l.tile(t.id).dy);
    TerrainArt.paintTile(canvas, t.terrain, l.hex * 0.95, t.id + t.q * 13 + t.r * 101);
    canvas.restore();
  }
  if (tokens) {
    for (final t in b.tiles) {
      if (t.token != null) Pieces.token(canvas, l.tile(t.id), l.hex, t.token!, label: _label);
    }
  }
}

/// Wooden piers from the two harbor corners out to a badge in the sea.
void _paintHarbors(Canvas canvas, Board b, BoardLayout l) {
  for (final h in b.harbors) {
    final e = b.edges[h.edge];
    final tile = b.tiles.firstWhere((t) => b.tileCorners[t.id].contains(e.a) && b.tileCorners[t.id].contains(e.b));
    final va = l.vertex(e.a), vb = l.vertex(e.b);
    final mid = (va + vb) / 2;
    var out = mid - l.tile(tile.id);
    out = out / out.distance;
    final badge = mid + out * l.hex * 0.66;
    for (final v in [va, vb]) {
      final end = Offset.lerp(v, badge, 0.62)!;
      canvas.drawLine(v + Offset(1, 2), end + Offset(1, 2), stroke(const Color(0x55000000), l.hex * 0.09));
      canvas.drawLine(v, end, stroke(const Color(0xFF7A5230), l.hex * 0.085, cap: StrokeCap.butt));
      // Plank lines.
      for (var k = 1; k < 5; k++) {
        final at = Offset.lerp(v, end, k / 5)!;
        final n = Offset(-(end - v).dy, (end - v).dx) / (end - v).distance * l.hex * 0.045;
        canvas.drawLine(at - n, at + n, stroke(const Color(0xFF4E321C), l.hex * 0.012));
      }
    }
    final r = l.hex * 0.3;
    canvas.drawCircle(badge + Offset(0, r * 0.12), r, softShadow(r * 0.15, alpha: 0.45));
    canvas.drawCircle(badge, r, fill(h.resource == null ? const Color(0xFFFFF8E6) : const Color(0xFFFFF1D0)));
    canvas.drawCircle(badge, r, stroke(const Color(0xFF7A5230), r * 0.12));
    final label = _label('${h.rate}:1', r * 0.5, const Color(0xFF2A211B));
    if (h.resource != null) {
      Pieces.resourceIcon(canvas, badge - Offset(0, r * 0.22), r * 0.95, h.resource!);
      canvas.drawParagraph(label, badge + Offset(-label.maxIntrinsicWidth / 2, r * 0.22));
    } else {
      final q = _label('?', r * 0.7, const Color(0xFF1C6B7E));
      canvas.drawParagraph(q, badge - Offset(q.maxIntrinsicWidth / 2, r * 0.68));
      canvas.drawParagraph(label, badge + Offset(-label.maxIntrinsicWidth / 2, r * 0.08));
    }
  }
}

class BoardPainter extends CustomPainter {
  BoardPainter(this.state, this.highlights, this.pulse, {this.effects = const BoardEffects()});

  final GameState state;
  final Highlights highlights;
  final double pulse; // 0..1, repeating
  final BoardEffects effects;

  @override
  void paint(Canvas canvas, Size size) {
    final l = BoardLayout(state.board, size);
    final b = state.board;
    canvas.drawPicture(_IslandCache.get(b, size));

    // Tiles that just produced glow warmly.
    if (effects.producing.isNotEmpty && effects.progress < 1) {
      final a = sin(effects.progress * pi);
      for (final t in effects.producing) {
        canvas.drawPath(
          hexagon(l.tile(t), l.hex * 0.92),
          stroke(Color.fromRGBO(255, 236, 160, 0.9 * a), l.hex * 0.1)..maskFilter = MaskFilter.blur(BlurStyle.normal, l.hex * 0.05),
        );
      }
    }

    Pieces.storm(canvas, l.tile(state.stormTile), l.hex, pulse);

    final hl = highlights.color ?? Colors.white;
    for (final t in highlights.tiles) {
      canvas.drawPath(hexagon(l.tile(t), l.hex * 0.88), stroke(hl.withValues(alpha: 0.45 + 0.45 * pulse), l.hex * 0.07));
    }

    for (final e in state.paths.entries) {
      final edge = b.edges[e.key];
      var a = l.vertex(edge.a), z = l.vertex(edge.b);
      if (effects.freshEdges.contains(e.key) && effects.progress < 1) {
        final m = (a + z) / 2;
        final k = Curves.easeOutBack.transform(effects.progress);
        a = m + (a - m) * k;
        z = m + (z - m) * k;
      }
      Pieces.path(canvas, a, z, l.hex, Palette.players[state.players[e.value].color]);
    }

    for (final e in highlights.edges) {
      final m = l.edgeMid(e);
      canvas.drawCircle(m, l.hex * (0.16 + 0.04 * pulse), fill(const Color(0x33000000)));
      canvas.drawCircle(m, l.hex * (0.13 + 0.04 * pulse), fill(hl.withValues(alpha: 0.35)));
      canvas.drawCircle(m, l.hex * 0.08, fill(hl));
      canvas.drawCircle(m, l.hex * 0.08, stroke(const Color(0xAA000000), 1.4));
    }

    // Buildings, back to front so lower ones overlap higher ones.
    final order = state.buildings.keys.toList()..sort((x, y) => b.vertices[x].y.compareTo(b.vertices[y].y));
    for (final v in order) {
      final bld = state.buildings[v]!;
      final color = Palette.players[state.players[bld.owner].color];
      final scale = effects.freshVertices.contains(v) && effects.progress < 1 ? Curves.elasticOut.transform(effects.progress) : 1.0;
      bld.isKeep
          ? Pieces.keep(canvas, l.vertex(v), l.hex, color, scale: scale)
          : Pieces.hamlet(canvas, l.vertex(v), l.hex, color, scale: scale);
    }

    for (final v in highlights.vertices) {
      final c = l.vertex(v);
      canvas.drawCircle(c, l.hex * (0.23 + 0.05 * pulse), fill(const Color(0x33000000)));
      canvas.drawCircle(c, l.hex * (0.2 + 0.05 * pulse), fill(hl.withValues(alpha: 0.35)));
      canvas.drawCircle(c, l.hex * 0.1, fill(hl.withValues(alpha: 0.95)));
      canvas.drawCircle(c, l.hex * 0.1, stroke(const Color(0x99000000), 1.4));
    }
  }

  @override
  bool shouldRepaint(BoardPainter old) => true;
}
