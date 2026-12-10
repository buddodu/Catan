import 'board.dart';
import 'models.dart';

enum Phase { setup, roll, discard, storm, main, finished }

/// Optional clocks the table agreed to. Null means no limit.
class TimerRules {
  const TimerRules({this.turnSeconds, this.tradeSeconds});
  final int? turnSeconds;
  final int? tradeSeconds;

  bool get isOff => turnSeconds == null && tradeSeconds == null;

  static String describe(int? seconds) {
    if (seconds == null) return 'off';
    if (seconds < 60) return '$seconds s';
    final m = seconds ~/ 60, r = seconds % 60;
    return r == 0 ? '$m min' : '$m min $r s';
  }

  String get summary => isOff ? 'no timers' : 'turns ${describe(turnSeconds)}, trades ${describe(tradeSeconds)}';

  @override
  bool operator ==(Object other) => other is TimerRules && other.turnSeconds == turnSeconds && other.tradeSeconds == tradeSeconds;
  @override
  int get hashCode => Object.hash(turnSeconds, tradeSeconds);

  Map<String, dynamic> toJson() => {'turn': turnSeconds, 'trade': tradeSeconds};
  factory TimerRules.fromJson(Map<String, dynamic> j) => TimerRules(turnSeconds: j['turn'] as int?, tradeSeconds: j['trade'] as int?);
}

/// New timer rules someone suggested. They apply once every player accepts.
class TimerProposal {
  TimerProposal({required this.rules, required this.by, Set<int>? accepted}) : accepted = accepted ?? {by};
  final TimerRules rules;
  final int by;
  final Set<int> accepted;

  TimerProposal copy() => TimerProposal(rules: rules, by: by, accepted: Set.of(accepted));
  Map<String, dynamic> toJson() => {'rules': rules.toJson(), 'by': by, 'accepted': accepted.toList()..sort()};
  factory TimerProposal.fromJson(Map<String, dynamic> j) => TimerProposal(
    rules: TimerRules.fromJson((j['rules'] as Map).cast<String, dynamic>()),
    by: j['by'] as int,
    accepted: {for (final p in j['accepted'] as List) p as int},
  );
}

class Player {
  Player({
    required this.name,
    required this.color,
    ResourceBag? hand,
    Map<Charter, int>? charters,
    Map<Charter, int>? freshCharters,
    this.wardensPlayed = 0,
  }) : hand = hand ?? emptyBag(),
       charters = charters ?? {for (final c in Charter.values) c: 0},
       freshCharters = freshCharters ?? {for (final c in Charter.values) c: 0};

  final String name;
  final int color; // index into the UI palette
  final ResourceBag hand;

  /// Charters ready to play.
  final Map<Charter, int> charters;

  /// Charters bought this turn: they cannot be played until next turn.
  final Map<Charter, int> freshCharters;
  int wardensPlayed;

  int get charterCount => charters.values.fold(0, (a, b) => a + b) + freshCharters.values.fold(0, (a, b) => a + b);
  int get monuments => charters[Charter.monument]! + freshCharters[Charter.monument]!;

  Player copy() => Player(
    name: name,
    color: color,
    hand: Map.of(hand),
    charters: Map.of(charters),
    freshCharters: Map.of(freshCharters),
    wardensPlayed: wardensPlayed,
  );

  static Map<String, int> _cj(Map<Charter, int> m) => {for (final e in m.entries) e.key.name: e.value};
  static Map<Charter, int> _cf(Object? j) => {for (final c in Charter.values) c: ((j as Map?)?[c.name] as num?)?.toInt() ?? 0};

  Map<String, dynamic> toJson() => {
    'name': name,
    'color': color,
    'hand': bagToJson(hand),
    'charters': _cj(charters),
    'fresh': _cj(freshCharters),
    'wardens': wardensPlayed,
  };

  factory Player.fromJson(Map<String, dynamic> j) => Player(
    name: j['name'] as String,
    color: j['color'] as int,
    hand: bagFromJson((j['hand'] as Map).cast<String, dynamic>()),
    charters: _cf(j['charters']),
    freshCharters: _cf(j['fresh']),
    wardensPlayed: j['wardens'] as int? ?? 0,
  );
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
    List<Charter>? deck,
    this.charterPlayed = false,
    this.freePaths = 0,
    this.stormReturn,
    this.grandWatchHolder,
    Map<int, int>? pendingDiscards,
    this.turn = 1,
    this.version = 0,
    List<String>? log,
    this.timers = const TimerRules(),
    this.timerProposal,
    this.turnDeadline,
    this.deadlineKey,
    Map<int, int>? offerDeadlines,
  }) : offerDeadlines = offerDeadlines ?? {},
       buildings = buildings ?? {},
       paths = paths ?? {},
       offers = offers ?? [],
       deck = deck ?? [],
       pendingDiscards = pendingDiscards ?? {},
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

  /// Undrawn charters, top of the deck last.
  final List<Charter> deck;

  /// Whether the current player already played a charter this turn.
  bool charterPlayed;

  /// Free paths left from Roadwrights this turn.
  int freePaths;

  /// Phase to return to after a Warden's storm (it may be played before rolling).
  Phase? stormReturn;
  int? grandWatchHolder;

  /// After a 7: player -> how many cards they still have to discard.
  final Map<int, int> pendingDiscards;
  int turn;

  /// Incremented on every applied action. Used to order network updates.
  int version;
  final List<String> log;

  /// Timers the whole table agreed to, and a pending change to them.
  TimerRules timers;
  TimerProposal? timerProposal;

  /// Wall-clock deadlines (ms since epoch), set by the device that runs the
  /// game (the host, or this phone), never by the rules engine.
  int? turnDeadline;

  /// Which turn [turnDeadline] belongs to.
  String? deadlineKey;

  /// offer id -> when it expires.
  final Map<int, int> offerDeadlines;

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
    deck: List.of(deck),
    charterPlayed: charterPlayed,
    freePaths: freePaths,
    stormReturn: stormReturn,
    grandWatchHolder: grandWatchHolder,
    pendingDiscards: Map.of(pendingDiscards),
    turn: turn,
    version: version,
    log: List.of(log),
    timers: timers,
    timerProposal: timerProposal?.copy(),
    turnDeadline: turnDeadline,
    deadlineKey: deadlineKey,
    offerDeadlines: Map.of(offerDeadlines),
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
    'deck': [for (final c in deck) c.name],
    'charterPlayed': charterPlayed,
    'freePaths': freePaths,
    'stormReturn': stormReturn?.name,
    'grandWatch': grandWatchHolder,
    'discards': {for (final e in pendingDiscards.entries) '${e.key}': e.value},
    'turn': turn,
    'version': version,
    'log': log,
    'timers': timers.toJson(),
    'timerProposal': timerProposal?.toJson(),
    'turnDeadline': turnDeadline,
    'deadlineKey': deadlineKey,
    'offerDeadlines': {for (final e in offerDeadlines.entries) '${e.key}': e.value},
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
      deck: [for (final c in j['deck'] as List) Charter.values.byName(c as String)],
      charterPlayed: j['charterPlayed'] as bool,
      freePaths: j['freePaths'] as int,
      stormReturn: j['stormReturn'] == null ? null : Phase.values.byName(j['stormReturn'] as String),
      grandWatchHolder: j['grandWatch'] as int?,
      pendingDiscards: {for (final e in ((j['discards'] as Map?) ?? const {}).entries) int.parse(e.key as String): e.value as int},
      turn: j['turn'] as int,
      version: j['version'] as int,
      log: (j['log'] as List).cast<String>(),
      timers: j['timers'] == null ? const TimerRules() : TimerRules.fromJson((j['timers'] as Map).cast<String, dynamic>()),
      timerProposal: j['timerProposal'] == null ? null : TimerProposal.fromJson((j['timerProposal'] as Map).cast<String, dynamic>()),
      turnDeadline: j['turnDeadline'] as int?,
      deadlineKey: j['deadlineKey'] as String?,
      offerDeadlines: {for (final e in ((j['offerDeadlines'] as Map?) ?? const {}).entries) int.parse(e.key as String): e.value as int},
    );
  }
}
