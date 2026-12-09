import 'board.dart';
import 'models.dart';

enum Phase { setup, roll, storm, main, finished }

class Player {
  Player({required this.name, required this.color, ResourceBag? hand}) : hand = hand ?? emptyBag();

  final String name;
  final int color; // index into the UI palette
  final ResourceBag hand;

  Player copy() => Player(name: name, color: color, hand: Map.of(hand));

  Map<String, dynamic> toJson() => {'name': name, 'color': color, 'hand': bagToJson(hand)};

  factory Player.fromJson(Map<String, dynamic> j) =>
      Player(name: j['name'] as String, color: j['color'] as int, hand: bagFromJson((j['hand'] as Map).cast<String, dynamic>()));
}

class Building {
  const Building(this.owner, {this.isKeep = false});
  final int owner;
  final bool isKeep;

  Map<String, dynamic> toJson() => {'o': owner, 'k': isKeep};
  factory Building.fromJson(Map<String, dynamic> j) => Building(j['o'] as int, isKeep: j['k'] as bool);
}

/// An open proposal between two players: [from] hands over [give] and
/// receives [want]. [to] is one player, or null for anyone at the table.
class TradeOffer {
  TradeOffer({required this.id, required this.from, this.to, required this.give, required this.want});
  final int id;
  final int from;
  final int? to;
  final ResourceBag give;
  final ResourceBag want;

  /// Whether [player] is someone this offer is addressed to.
  bool isFor(int player) => player != from && (to == null || to == player);

  Map<String, dynamic> toJson() => {'id': id, 'from': from, 'to': to, 'give': bagToJson(give), 'want': bagToJson(want)};
  factory TradeOffer.fromJson(Map<String, dynamic> j) => TradeOffer(
    id: j['id'] as int,
    from: j['from'] as int,
    to: j['to'] as int?,
    give: bagFromJson((j['give'] as Map).cast<String, dynamic>()),
    want: bagFromJson((j['want'] as Map).cast<String, dynamic>()),
  );
}

/// The full, serializable state of one game.
///
/// The engine never mutates a state it was given: it copies, then mutates the
/// copy. Every device holding the same state and applying the same actions
/// ends up with the same result.
class GameState {
  GameState({
    required this.board,
    required this.players,
    required this.rngState,
    required this.stormTile,
    this.phase = Phase.setup,
    this.current = 0,
    this.setupTurn = 0,
    this.setupPendingVertex,
    Map<int, Building>? buildings,
    Map<int, int>? paths,
    this.lastRoll,
    this.longestPathHolder,
    this.winner,
    List<TradeOffer>? offers,
    this.nextOfferId = 1,
    this.turn = 1,
    this.version = 0,
    List<String>? log,
  }) : buildings = buildings ?? {},
       paths = paths ?? {},
       offers = offers ?? [],
       log = log ?? [];

  final Board board;
  final List<Player> players;
  int rngState;
  int stormTile;
  Phase phase;
  int current;

  /// Index into the snake order of setup placements (0 .. 2*players-1).
  int setupTurn;

  /// During setup, the hamlet just placed that the next path must touch.
  int? setupPendingVertex;

  /// vertex id -> building
  final Map<int, Building> buildings;

  /// edge id -> owner
  final Map<int, int> paths;

  (int, int)? lastRoll;
  int? longestPathHolder;
  int? winner;

  /// Open trade proposals. Every trade involves the player whose turn it is.
  final List<TradeOffer> offers;
  int nextOfferId;
  int turn;

  /// Incremented on every applied action. Used to order network updates.
  int version;
  final List<String> log;

  Player get currentPlayer => players[current];

  GameState copy() => GameState(
    board: board,
    players: [for (final p in players) p.copy()],
    rngState: rngState,
    stormTile: stormTile,
    phase: phase,
    current: current,
    setupTurn: setupTurn,
    setupPendingVertex: setupPendingVertex,
    buildings: Map.of(buildings),
    paths: Map.of(paths),
    lastRoll: lastRoll,
    longestPathHolder: longestPathHolder,
    winner: winner,
    offers: List.of(offers),
    nextOfferId: nextOfferId,
    turn: turn,
    version: version,
    log: List.of(log),
  );

  Map<String, dynamic> toJson() => {
    'board': board.toJson(),
    'players': [for (final p in players) p.toJson()],
    'rng': rngState,
    'storm': stormTile,
    'phase': phase.name,
    'current': current,
    'setupTurn': setupTurn,
    'setupPending': setupPendingVertex,
    'buildings': {for (final e in buildings.entries) '${e.key}': e.value.toJson()},
    'paths': {for (final e in paths.entries) '${e.key}': e.value},
    'roll': lastRoll == null ? null : [lastRoll!.$1, lastRoll!.$2],
    'longest': longestPathHolder,
    'winner': winner,
    'offers': [for (final o in offers) o.toJson()],
    'nextOffer': nextOfferId,
    'turn': turn,
    'version': version,
    'log': log,
  };

  factory GameState.fromJson(Map<String, dynamic> j) {
    final roll = j['roll'] as List?;
    return GameState(
      board: Board.fromJson((j['board'] as Map).cast<String, dynamic>()),
      players: [for (final p in j['players'] as List) Player.fromJson((p as Map).cast<String, dynamic>())],
      rngState: j['rng'] as int,
      stormTile: j['storm'] as int,
      phase: Phase.values.byName(j['phase'] as String),
      current: j['current'] as int,
      setupTurn: j['setupTurn'] as int,
      setupPendingVertex: j['setupPending'] as int?,
      buildings: {
        for (final e in (j['buildings'] as Map).entries)
          int.parse(e.key as String): Building.fromJson((e.value as Map).cast<String, dynamic>()),
      },
      paths: {for (final e in (j['paths'] as Map).entries) int.parse(e.key as String): e.value as int},
      lastRoll: roll == null ? null : (roll[0] as int, roll[1] as int),
      longestPathHolder: j['longest'] as int?,
      winner: j['winner'] as int?,
      offers: [for (final o in j['offers'] as List) TradeOffer.fromJson((o as Map).cast<String, dynamic>())],
      nextOfferId: j['nextOffer'] as int,
      turn: j['turn'] as int,
      version: j['version'] as int,
      log: (j['log'] as List).cast<String>(),
    );
  }
}
