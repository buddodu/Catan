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

/// A little port on the coast: gangways from the two harbor corners down to a
/// wooden dock on pilings, a boat moored alongside, and a sign with the rate.
void _paintHarbors(Canvas canvas, Board b, BoardLayout l) {
  const wood = Color(0xFF8A5E36), woodDark = Color(0xFF4E321C), woodLight = Color(0xFFB07C4C);
  for (final (i, h) in b.harbors.indexed) {
    final e = b.edges[h.edge];
    final tile = b.tiles.firstWhere((t) => b.tileCorners[t.id].contains(e.a) && b.tileCorners[t.id].contains(e.b));
    final va = l.vertex(e.a), vb = l.vertex(e.b);
    final mid = (va + vb) / 2;
    var out = mid - l.tile(tile.id);
    out = out / out.distance;
    final hx = l.hex;
    final dockAt = mid + out * hx * 0.36;

    // Gangways: the two corners that trade here.
    for (final v in [va, vb]) {
      final end = Offset.lerp(v, dockAt - out * hx * 0.12, 0.85)!;
      canvas.drawLine(v + Offset(1, 2), end + Offset(1, 2), stroke(const Color(0x55000000), hx * 0.08));
      canvas.drawLine(v, end, stroke(wood, hx * 0.07, cap: StrokeCap.butt));
      for (var k = 1; k < 4; k++) {
        final at = Offset.lerp(v, end, k / 4)!;
        final n = Offset(-(end - v).dy, (end - v).dx) / (end - v).distance * hx * 0.035;
        canvas.drawLine(at - n, at + n, stroke(woodDark, hx * 0.012));
      }
    }

    // Moor the boat on the higher side of the dock, so its sail rises into
    // open water instead of behind the sign.
    final ang = atan2(out.dy, out.dx);
    final up = _rot(Offset(hx * 0.3, hx * 0.3), ang).dy, down = _rot(Offset(hx * 0.3, -hx * 0.3), ang).dy;
    final side = (up - down).abs() < hx * 0.05 ? (i.isEven ? 1.0 : -1.0) : (up < down ? 1.0 : -1.0);
    canvas.save();
    canvas.translate(dockAt.dx, dockAt.dy);
    canvas.rotate(atan2(out.dy, out.dx));
    // Local frame: +x points out to sea, y runs along the coast.

    // Boat moored alongside the dock.
    final boat = Offset(hx * 0.3, side * hx * 0.3);
    canvas.drawOval(
      Rect.fromCenter(center: boat + Offset(hx * 0.02, hx * 0.04), width: hx * 0.5, height: hx * 0.2),
      softShadow(hx * 0.03, alpha: 0.4),
    );
    final hull = Path()
      ..moveTo(boat.dx - hx * 0.24, boat.dy - hx * 0.08)
      ..quadraticBezierTo(boat.dx + hx * 0.05, boat.dy - hx * 0.11, boat.dx + hx * 0.27, boat.dy)
      ..quadraticBezierTo(boat.dx + hx * 0.05, boat.dy + hx * 0.11, boat.dx - hx * 0.24, boat.dy + hx * 0.08)
      ..close();
    canvas.drawPath(hull, fill(const Color(0xFF6B3F22)));
    canvas.drawPath(hull, stroke(const Color(0xCC1A120C), hx * 0.02));
    canvas.drawOval(Rect.fromCenter(center: boat, width: hx * 0.34, height: hx * 0.1), fill(woodLight));
    canvas.restore();

    // The sail is drawn upright (not rotated) so it always reads as a sail.
    final boatWorld = dockAt + _rot(Offset(hx * 0.3, side * hx * 0.3), atan2(out.dy, out.dx));
    final mast = boatWorld + Offset(0, -hx * 0.02);
    canvas.drawLine(mast, mast + Offset(0, -hx * 0.42), stroke(woodDark, hx * 0.025));
    final sail = Path()
      ..moveTo(mast.dx + hx * 0.02, mast.dy - hx * 0.4)
      ..quadraticBezierTo(mast.dx + hx * 0.2, mast.dy - hx * 0.22, mast.dx + hx * 0.2, mast.dy - hx * 0.08)
      ..lineTo(mast.dx + hx * 0.02, mast.dy - hx * 0.06)
      ..close();
    canvas.drawPath(sail, fill(const Color(0xFFFFF8E6)));
    canvas.drawPath(sail, stroke(const Color(0xCC1A120C), hx * 0.018));
    canvas.drawLine(mast + Offset(0, -hx * 0.42), mast + Offset(hx * 0.1, -hx * 0.39), stroke(const Color(0xFFC0392B), hx * 0.035));

    canvas.save();
    canvas.translate(dockAt.dx, dockAt.dy);
    canvas.rotate(atan2(out.dy, out.dx));
    // The dock: a planked deck on pilings.
    final deck = Rect.fromCenter(center: Offset.zero, width: hx * 0.3, height: hx * 0.3);
    canvas.drawRect(deck.shift(Offset(hx * 0.03, hx * 0.04)), softShadow(hx * 0.03, alpha: 0.45));
    for (final c in [deck.topLeft, deck.topRight, deck.bottomLeft, deck.bottomRight]) {
      canvas.drawCircle(c + Offset(hx * 0.01, hx * 0.02), hx * 0.05, fill(woodDark));
    }
    canvas.drawRect(deck, fill(wood));
    for (var k = 1; k < 5; k++) {
      final x = deck.left + deck.width * k / 5;
      canvas.drawLine(Offset(x, deck.top), Offset(x, deck.bottom), stroke(woodDark, hx * 0.012));
    }
    canvas.drawRect(deck, stroke(const Color(0xCC1A120C), hx * 0.02));
    for (final c in [deck.topLeft, deck.topRight, deck.bottomLeft, deck.bottomRight]) {
      canvas.drawCircle(c, hx * 0.045, fill(woodLight));
      canvas.drawCircle(c, hx * 0.045, stroke(const Color(0xCC1A120C), hx * 0.015));
    }
    canvas.restore();

    // The sign: what this port trades, and at what rate.
    final badge = dockAt + out * hx * 0.36;
    final r = hx * 0.23;
    canvas.drawCircle(badge + Offset(0, r * 0.12), r, softShadow(r * 0.15, alpha: 0.45));
    canvas.drawCircle(badge, r, fill(const Color(0xFFFFF4DC)));
    canvas.drawCircle(badge, r, stroke(woodDark, r * 0.14));
    final label = _label('${h.rate}:1', r * 0.52, const Color(0xFF2A211B));
    if (h.resource != null) {
      Pieces.resourceIcon(canvas, badge - Offset(0, r * 0.24), r * 0.95, h.resource!);
      canvas.drawParagraph(label, badge + Offset(-label.maxIntrinsicWidth / 2, r * 0.2));
    } else {
      final q = _label('?', r * 0.72, const Color(0xFF1C6B7E));
      canvas.drawParagraph(q, badge - Offset(q.maxIntrinsicWidth / 2, r * 0.7));
      canvas.drawParagraph(label, badge + Offset(-label.maxIntrinsicWidth / 2, r * 0.06));
    }
  }
}

Offset _rot(Offset p, double a) => Offset(p.dx * cos(a) - p.dy * sin(a), p.dx * sin(a) + p.dy * cos(a));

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
