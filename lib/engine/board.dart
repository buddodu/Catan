import 'models.dart';
import 'rng.dart';

/// A pointy-top hex tile in axial coordinates.
class Tile {
  Tile({required this.id, required this.q, required this.r, required this.terrain, this.token});

  final int id;
  final int q;
  final int r;
  final Terrain terrain;

  /// Dice number that makes this tile produce, or null for the Wastes.
  final int? token;

  /// Center in "lattice" units: x = X * sqrt(3)/2, y = Y / 2 (times hex size).
  int get cx => 2 * q + r;
  int get cy => 3 * r;

  Map<String, dynamic> toJson() => {'q': q, 'r': r, 't': terrain.name, 'n': token};
}

/// A corner where hamlets and keeps are built.
class Vertex {
  Vertex(this.id, this.x, this.y);
  final int id;
  final int x; // lattice units, see [Tile.cx]
  final int y;
  final List<int> tiles = [];
  final List<int> edges = [];
  final List<int> neighbors = [];
}

/// A side between two vertices where paths are built.
class Edge {
  Edge(this.id, this.a, this.b);
  final int id;
  final int a;
  final int b;
  int other(int v) => v == a ? b : a;
}

/// Static board geometry plus the shuffled terrain and tokens.
///
/// Everything is derived deterministically from the tile list, so two devices
/// that agree on the tiles agree on every vertex and edge id.
class Board {
  Board._(this.tiles) {
    _buildGraph();
  }

  final List<Tile> tiles;
  final List<Vertex> vertices = [];
  final List<Edge> edges = [];

  // Corner offsets of a pointy-top hex in lattice units, clockwise from the top.
  static const _corners = [(0, -2), (1, -1), (1, 1), (0, 2), (-1, 1), (-1, -1)];

  /// For each tile, its six corner vertex ids clockwise from the top.
  late final List<List<int>> tileCorners;

  void _buildGraph() {
    final vIndex = <(int, int), int>{};
    final eIndex = <(int, int), int>{};
    // Collect all corners first and sort them so ids are layout-independent of
    // insertion order (top-to-bottom, left-to-right).
    final points = <(int, int)>{};
    for (final t in tiles) {
      for (final (dx, dy) in _corners) {
        points.add((t.cx + dx, t.cy + dy));
      }
    }
    final sorted = points.toList()..sort((a, b) => a.$2 != b.$2 ? a.$2.compareTo(b.$2) : a.$1.compareTo(b.$1));
    for (final p in sorted) {
      vIndex[p] = vertices.length;
      vertices.add(Vertex(vertices.length, p.$1, p.$2));
    }
    tileCorners = [];
    final pendingEdges = <(int, int)>[];
    for (final t in tiles) {
      final corners = [for (final (dx, dy) in _corners) vIndex[(t.cx + dx, t.cy + dy)]!];
      tileCorners.add(corners);
      for (final v in corners) {
        vertices[v].tiles.add(t.id);
      }
      for (var i = 0; i < 6; i++) {
        final a = corners[i], b = corners[(i + 1) % 6];
        final key = a < b ? (a, b) : (b, a);
        if (!eIndex.containsKey(key)) {
          eIndex[key] = -1;
          pendingEdges.add(key);
        }
      }
    }
    pendingEdges.sort((x, y) => x.$1 != y.$1 ? x.$1.compareTo(y.$1) : x.$2.compareTo(y.$2));
    for (final (a, b) in pendingEdges) {
      final e = Edge(edges.length, a, b);
      edges.add(e);
      vertices[a].edges.add(e.id);
      vertices[b].edges.add(e.id);
      vertices[a].neighbors.add(b);
      vertices[b].neighbors.add(a);
    }
  }

  int? edgeBetween(int a, int b) {
    for (final e in vertices[a].edges) {
      if (edges[e].other(a) == b) return e;
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
    'tiles': [for (final t in tiles) t.toJson()],
  };

  factory Board.fromJson(Map<String, dynamic> j) {
    final list = (j['tiles'] as List).cast<Map<String, dynamic>>();
    return Board._([
      for (var i = 0; i < list.length; i++)
        Tile(
          id: i,
          q: list[i]['q'] as int,
          r: list[i]['r'] as int,
          terrain: Terrain.values.byName(list[i]['t'] as String),
          token: list[i]['n'] as int?,
        ),
    ]);
  }

  /// Generates the standard 19-tile Hexhaven island from a seed.
  ///
  /// Hexhaven twist: the two hottest numbers (6 and 8) are never placed on
  /// neighboring tiles, and the Wastes always sit in the island's center ring
  /// or inner ring so no coast is dead.
  factory Board.generate(int seed) {
    final rng = Rng(seed);
    final coords = <(int, int)>[];
    const radius = 2;
    for (var r = -radius; r <= radius; r++) {
      for (var q = -radius; q <= radius; q++) {
        if ((q + r).abs() <= radius) coords.add((q, r));
      }
    }
    final terrains = <Terrain>[
      ...List.filled(4, Terrain.forest),
      ...List.filled(4, Terrain.pasture),
      ...List.filled(4, Terrain.fields),
      ...List.filled(3, Terrain.quarry),
      ...List.filled(3, Terrain.emberPeaks),
    ];
    const tokens = [2, 3, 3, 4, 4, 5, 5, 6, 6, 8, 8, 9, 9, 10, 10, 11, 11, 12];

    for (var attempt = 0; attempt < 1000; attempt++) {
      // Wastes go on one of the inner 7 tiles.
      final inner = [
        for (var i = 0; i < coords.length; i++)
          if (_dist(coords[i]) <= 1) i,
      ];
      final wastesAt = inner[rng.nextInt(inner.length)];
      final t = List<Terrain>.of(terrains);
      rng.shuffle(t);
      final n = List<int>.of(tokens);
      rng.shuffle(n);
      final tiles = <Tile>[];
      var ti = 0, ni = 0;
      for (var i = 0; i < coords.length; i++) {
        final (q, r) = coords[i];
        if (i == wastesAt) {
          tiles.add(Tile(id: i, q: q, r: r, terrain: Terrain.wastes));
        } else {
          tiles.add(Tile(id: i, q: q, r: r, terrain: t[ti++], token: n[ni++]));
        }
      }
      if (_hotNumbersApart(tiles)) return Board._(tiles);
    }
    throw StateError('Could not generate a board');
  }

  static int _dist((int, int) c) => [c.$1.abs(), c.$2.abs(), (c.$1 + c.$2).abs()].reduce((a, b) => a > b ? a : b);

  static bool _hotNumbersApart(List<Tile> tiles) {
    final hot = tiles.where((t) => t.token == 6 || t.token == 8).toList();
    for (var i = 0; i < hot.length; i++) {
      for (var j = i + 1; j < hot.length; j++) {
        final dq = hot[i].q - hot[j].q, dr = hot[i].r - hot[j].r;
        if (_dist((dq, dr)) == 1) return false;
      }
    }
    return true;
  }
}
