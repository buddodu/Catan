import 'actions.dart';
import 'board.dart';
import 'models.dart';
import 'rng.dart';
import 'state.dart';

class RuleViolation implements Exception {
  RuleViolation(this.message);
  final String message;
  @override
  String toString() => message;
}

/// The Hexhaven rules engine: pure, deterministic, no Flutter imports.
class Engine {
  /// Starts a new game. [seed] fixes the board, and all dice rolls after it.
  static GameState newGame({required List<String> names, required int seed}) {
    if (names.length < 2 || names.length > 4) {
      throw RuleViolation('Hexhaven needs 2 to 4 players');
    }
    final board = Board.generate(seed);
    final wastes = board.tiles.firstWhere((t) => t.terrain == Terrain.wastes).id;
    return GameState(
      board: board,
      players: [for (var i = 0; i < names.length; i++) Player(name: names[i], color: i)],
      rngState: Rng(seed ^ 0x5EED).state,
      stormTile: wastes,
      deck: _shuffledDeck(seed),
    )..log.add('A new island rises. ${names.first} places first.');
  }

  static List<Charter> _shuffledDeck(int seed) {
    final deck = [for (final c in Charter.values) ...List.filled(c.copies, c)];
    Rng(seed ^ 0xDEC4).shuffle(deck);
    return deck;
  }

  /// Player index whose turn it is in setup step [t] (snake order).
  static int setupPlayer(int t, int n) => t < n ? t : 2 * n - 1 - t;

  /// Applies [a] to a copy of [s] and returns it. Throws [RuleViolation].
  static GameState apply(GameState s, GameAction a) {
    if (s.phase == Phase.finished) throw RuleViolation('The game is over');
    final n = s.copy();
    switch (a) {
      case AcceptTrade():
        _accept(n, a);
      case OfferTrade():
        _offer(n, a);
      case CancelTrade():
        _cancel(n, a);
      case DiscardCards():
        _discard(n, a);
      case ProposeTimers():
        _proposeTimers(n, a);
      case VoteTimers():
        _voteTimers(n, a);
      case _:
        if (a.player != n.current) throw RuleViolation('Not your turn');
        switch (a) {
          case PlaceHamlet():
            n.phase == Phase.setup ? _setupHamlet(n, a.vertex) : _buildHamlet(n, a.vertex);
          case PlacePath():
            n.phase == Phase.setup ? _setupPath(n, a.edge) : _buildPath(n, a.edge);
          case UpgradeKeep():
            _upgrade(n, a.vertex);
          case RollDice():
            _roll(n);
          case MoveStorm():
            _storm(n, a.tile, a.victim);
          case BankTrade():
            _bank(n, a.give, a.get);
          case BuyCharter():
            _buy(n);
          case PlayCharter():
            _play(n, a);
          case EndTurn():
            _endTurn(n);
          case AcceptTrade() || OfferTrade() || CancelTrade() || DiscardCards() || ProposeTimers() || VoteTimers():
            break; // handled above: other players may act on trades
        }
    }
    _checkVictory(n);
    n.version++;
    if (n.log.length > 60) n.log.removeRange(0, n.log.length - 60);
    return n;
  }

  /// Returns null if [a] is legal in [s], otherwise the reason it is not.
  // ------------------------------------------------------------------ timers

  /// Shortest and longest limits anyone may set.
  static const minTurnSeconds = 15, maxTurnSeconds = 600, minTradeSeconds = 10, maxTradeSeconds = 300;

  static void _proposeTimers(GameState s, ProposeTimers a) {
    if (s.phase == Phase.finished) throw RuleViolation('The game is over');
    if (a.player < 0 || a.player >= s.players.length) throw RuleViolation('Unknown player');
    final t = a.turnSeconds, d = a.tradeSeconds;
    if (t != null && (t < minTurnSeconds || t > maxTurnSeconds)) throw RuleViolation('Pick a turn limit between 15 s and 10 min');
    if (d != null && (d < minTradeSeconds || d > maxTradeSeconds)) throw RuleViolation('Pick a trade limit between 10 s and 5 min');
    final rules = TimerRules(turnSeconds: t, tradeSeconds: d);
    if (rules == s.timers) {
      s.timerProposal = null;
      return;
    }
    s.timerProposal = TimerProposal(rules: rules, by: a.player);
    s.log.add('${s.players[a.player].name} suggested ${rules.summary}.');
    _adoptTimersIfAgreed(s);
  }

  static void _voteTimers(GameState s, VoteTimers a) {
    final p = s.timerProposal;
    if (p == null) throw RuleViolation('There is nothing to vote on');
    if (a.player < 0 || a.player >= s.players.length) throw RuleViolation('Unknown player');
    if (!a.yes) {
      s.timerProposal = null;
      s.log.add('${s.players[a.player].name} turned down ${p.rules.summary}.');
      return;
    }
    p.accepted.add(a.player);
    _adoptTimersIfAgreed(s);
  }

  static void _adoptTimersIfAgreed(GameState s) {
    final p = s.timerProposal!;
    if (p.accepted.length < s.players.length) return;
    s.timers = p.rules;
    s.timerProposal = null;
    s.turnDeadline = null;
    s.deadlineKey = null;
    s.offerDeadlines.clear();
    s.log.add('Everyone agreed: ${p.rules.summary}.');
  }

  /// Key of the turn a deadline belongs to: a new key restarts the clock.
  static String turnKey(GameState s) => '${s.turn}:${s.current}:${s.setupTurn}';

  /// Sets or clears wall-clock deadlines for the agreed timers. Run by the
  /// device that runs the game after every change; returns [s] if unchanged.
  static GameState stampDeadlines(GameState s, int nowMs) {
    final t = s.timers;
    final live = s.phase != Phase.finished;
    final key = turnKey(s);
    final wantTurn = live && t.turnSeconds != null;
    final turnOk = wantTurn ? s.deadlineKey == key && s.turnDeadline != null : s.turnDeadline == null;
    final open = {for (final o in s.offers) o.id};
    final offersOk = (live && t.tradeSeconds != null)
        ? open.length == s.offerDeadlines.length && open.every(s.offerDeadlines.containsKey)
        : s.offerDeadlines.isEmpty;
    if (turnOk && offersOk) return s;
    final n = s.copy();
    if (!turnOk) {
      n.turnDeadline = wantTurn ? nowMs + t.turnSeconds! * 1000 : null;
      n.deadlineKey = wantTurn ? key : null;
    }
    if (!offersOk) {
      n.offerDeadlines.removeWhere((id, _) => !open.contains(id));
      if (live && t.tradeSeconds != null) {
        for (final id in open) {
          n.offerDeadlines.putIfAbsent(id, () => nowMs + t.tradeSeconds! * 1000);
        }
      } else {
        n.offerDeadlines.clear();
      }
    }
    n.version++;
    return n;
  }

  static String? check(GameState s, GameAction a) {
    try {
      apply(s, a);
      return null;
    } on RuleViolation catch (e) {
      return e.message;
    }
  }

  // ---------------------------------------------------------------- queries

  static int points(GameState s, int player) {
    var p = 0;
    for (final b in s.buildings.values) {
      if (b.owner == player) p += b.isKeep ? Rules.keepPoints : Rules.hamletPoints;
    }
    if (s.longestPathHolder == player) p += Rules.longestPathPoints;
    if (s.grandWatchHolder == player) p += Rules.grandWatchPoints;
    return p + s.players[player].monuments * Rules.monumentPoints;
  }

  /// Points everyone can see: secret Monuments are left out.
  static int publicPoints(GameState s, int player) => points(s, player) - s.players[player].monuments * Rules.monumentPoints;

  /// Charters [player] may play right now.
  static List<Charter> playableCharters(GameState s, int player) => [
    for (final c in Charter.values)
      if (check(s, PlayCharter(player, c, first: Resource.timber, second: Resource.timber)) == null) c,
  ];

  /// How many [give] cards [player] pays the bank for one card.
  static int bankRate(GameState s, int player, Resource give) {
    var rate = Rules.bankRate;
    for (final h in s.board.harbors) {
      final e = s.board.edges[h.edge];
      final owns = s.buildings[e.a]?.owner == player || s.buildings[e.b]?.owner == player;
      if (!owns || (h.resource != null && h.resource != give)) continue;
      if (h.rate < rate) rate = h.rate;
    }
    return rate;
  }

  /// Cards left in the bank: the supply minus everything in players' hands.
  static ResourceBag bank(GameState s) => {
    for (final r in Resource.values) r: Rules.bankSupply - s.players.fold<int>(0, (sum, p) => sum + p.hand[r]!),
  };

  static bool hamletSpotFree(GameState s, int v) =>
      !s.buildings.containsKey(v) && s.board.vertices[v].neighbors.every((u) => !s.buildings.containsKey(u));

  static List<int> legalHamletSpots(GameState s, int player) => [
    for (final v in s.board.vertices)
      if (s.phase == Phase.setup
          ? _setupNeedsHamlet(s) && hamletSpotFree(s, v.id)
          : hamletSpotFree(s, v.id) && v.edges.any((e) => s.paths[e] == player))
        v.id,
  ];

  static List<int> legalPathSpots(GameState s, int player) {
    if (s.phase == Phase.setup) {
      final v = s.setupPendingVertex;
      if (v == null) return const [];
      return [
        for (final e in s.board.vertices[v].edges)
          if (!s.paths.containsKey(e)) e,
      ];
    }
    return [
      for (final e in s.board.edges)
        if (_pathConnects(s, player, e.id)) e.id,
    ];
  }

  static List<int> legalKeepSpots(GameState s, int player) => [
    for (final e in s.buildings.entries)
      if (e.value.owner == player && !e.value.isKeep) e.key,
  ];

  static List<int> stormVictims(GameState s, int tile, int thief) {
    final out = <int>{};
    for (final v in s.board.tileCorners[tile]) {
      final b = s.buildings[v];
      if (b != null && b.owner != thief && bagTotal(s.players[b.owner].hand) > 0) out.add(b.owner);
    }
    return out.toList()..sort();
  }

  static int longestPathLength(GameState s, int player) {
    final mine = [
      for (final e in s.paths.entries)
        if (e.value == player) e.key,
    ];
    var best = 0;
    final used = <int>{};
    int walk(int v) {
      var longest = 0;
      final b = s.buildings[v];
      final blocked = b != null && b.owner != player;
      for (final e in s.board.vertices[v].edges) {
        if (s.paths[e] != player || used.contains(e)) continue;
        if (blocked && used.isNotEmpty) continue;
        used.add(e);
        final len = 1 + walk(s.board.edges[e].other(v));
        used.remove(e);
        if (len > longest) longest = len;
      }
      return longest;
    }

    for (final e in mine) {
      for (final v in [s.board.edges[e].a, s.board.edges[e].b]) {
        final len = walk(v);
        if (len > best) best = len;
      }
    }
    return best;
  }

  // ------------------------------------------------------------------ setup

  static bool _setupNeedsHamlet(GameState s) => s.setupPendingVertex == null;

  static void _setupHamlet(GameState s, int v) {
    if (!_setupNeedsHamlet(s)) throw RuleViolation('Place a path next to your new hamlet');
    _checkVertex(s, v);
    if (!hamletSpotFree(s, v)) throw RuleViolation('Too close to another building');
    s.buildings[v] = Building(s.current);
    s.setupPendingVertex = v;
    // Second-round hamlets start the player off with one of each neighboring yield.
    if (s.setupTurn >= s.players.length) {
      for (final t in s.board.vertices[v].tiles) {
        final r = s.board.tiles[t].terrain.produces;
        if (r != null) s.currentPlayer.hand[r] = s.currentPlayer.hand[r]! + 1;
      }
    }
    s.log.add('${s.currentPlayer.name} founded a hamlet.');
  }

  static void _setupPath(GameState s, int e) {
    final v = s.setupPendingVertex;
    if (v == null) throw RuleViolation('Place a hamlet first');
    _checkEdge(s, e);
    final edge = s.board.edges[e];
    if (edge.a != v && edge.b != v) throw RuleViolation('The path must touch your new hamlet');
    if (s.paths.containsKey(e)) throw RuleViolation('There is already a path here');
    s.paths[e] = s.current;
    s.setupPendingVertex = null;
    s.setupTurn++;
    final total = 2 * s.players.length;
    if (s.setupTurn >= total) {
      s.phase = Phase.roll;
      s.current = 0;
      s.log.add('The island is settled. ${s.currentPlayer.name} rolls first.');
    } else {
      s.current = setupPlayer(s.setupTurn, s.players.length);
    }
  }

  // --------------------------------------------------------------- building

  static void _requireMain(GameState s) {
    if (s.phase == Phase.roll) throw RuleViolation('Roll the dice first');
    if (s.phase == Phase.storm) throw RuleViolation('Move the storm first');
    if (s.phase != Phase.main) throw RuleViolation('You cannot do that now');
  }

  static void _pay(GameState s, ResourceBag cost) {
    final hand = s.currentPlayer.hand;
    if (!bagCovers(hand, cost)) throw RuleViolation('Not enough resources');
    for (final e in cost.entries) {
      hand[e.key] = hand[e.key]! - e.value;
    }
  }

  static void _buildHamlet(GameState s, int v) {
    _requireMain(s);
    _checkVertex(s, v);
    if (!hamletSpotFree(s, v)) throw RuleViolation('Too close to another building');
    if (!s.board.vertices[v].edges.any((e) => s.paths[e] == s.current)) {
      throw RuleViolation('A hamlet must sit on one of your paths');
    }
    final count = s.buildings.values.where((b) => b.owner == s.current && !b.isKeep).length;
    if (count >= Rules.maxHamlets) throw RuleViolation('No hamlets left');
    _pay(s, Rules.hamletCost);
    s.buildings[v] = Building(s.current);
    s.log.add('${s.currentPlayer.name} founded a hamlet.');
    _updateLongestPath(s);
  }

  static bool _pathConnects(GameState s, int player, int e) {
    if (s.paths.containsKey(e)) return false;
    final edge = s.board.edges[e];
    for (final v in [edge.a, edge.b]) {
      final b = s.buildings[v];
      if (b != null) {
        if (b.owner == player) return true;
        continue; // an opponent's building cuts the path
      }
      if (s.board.vertices[v].edges.any((o) => o != e && s.paths[o] == player)) return true;
    }
    return false;
  }

  static void _buildPath(GameState s, int e) {
    _requireMain(s);
    _checkEdge(s, e);
    if (s.paths.containsKey(e)) throw RuleViolation('There is already a path here');
    if (!_pathConnects(s, s.current, e)) throw RuleViolation('A path must connect to your network');
    if (s.paths.values.where((o) => o == s.current).length >= Rules.maxPaths) {
      throw RuleViolation('No paths left');
    }
    if (s.freePaths > 0) {
      s.freePaths--;
    } else {
      _pay(s, Rules.pathCost);
    }
    s.paths[e] = s.current;
    s.log.add('${s.currentPlayer.name} built a path.');
    _updateLongestPath(s);
  }

  static void _upgrade(GameState s, int v) {
    _requireMain(s);
    final b = s.buildings[v];
    if (b == null || b.owner != s.current || b.isKeep) throw RuleViolation('Pick one of your hamlets');
    if (s.buildings.values.where((x) => x.owner == s.current && x.isKeep).length >= Rules.maxKeeps) {
      throw RuleViolation('No keeps left');
    }
    _pay(s, Rules.keepCost);
    s.buildings[v] = Building(s.current, isKeep: true);
    s.log.add('${s.currentPlayer.name} raised a keep.');
  }

  static void _updateLongestPath(GameState s) {
    final lengths = [for (var p = 0; p < s.players.length; p++) longestPathLength(s, p)];
    final holder = s.longestPathHolder;
    final best = lengths.reduce((a, b) => a > b ? a : b);
    if (holder != null && lengths[holder] == best && best >= Rules.longestPathMinimum) return;
    final leaders = [
      for (var p = 0; p < lengths.length; p++)
        if (lengths[p] == best) p,
    ];
    final next = best >= Rules.longestPathMinimum && leaders.length == 1 ? leaders.first : null;
    if (next != holder) {
      s.longestPathHolder = next;
      if (next != null) s.log.add('${s.players[next].name} now has the Longest Path ($best).');
    }
  }

  // ------------------------------------------------------------ dice, storm

  static void _roll(GameState s) {
    if (s.phase != Phase.roll) throw RuleViolation('You already rolled');
    final rng = Rng(0)..state = s.rngState;
    final d1 = rng.nextInt(6) + 1, d2 = rng.nextInt(6) + 1;
    s.rngState = rng.state;
    s.lastRoll = (d1, d2);
    final sum = d1 + d2;
    s.log.add('${s.currentPlayer.name} rolled $sum.');
    if (sum == 7) {
      for (var i = 0; i < s.players.length; i++) {
        final total = bagTotal(s.players[i].hand);
        if (total > Rules.stormHandLimit) s.pendingDiscards[i] = total ~/ 2;
      }
      s.phase = s.pendingDiscards.isEmpty ? Phase.storm : Phase.discard;
      return;
    }
    // Work out what everyone is owed, then pay from the bank.
    final owed = {for (final r in Resource.values) r: <int, int>{}};
    for (final t in s.board.tiles) {
      if (t.token != sum || t.id == s.stormTile) continue;
      final r = t.terrain.produces!;
      for (final v in s.board.tileCorners[t.id]) {
        final b = s.buildings[v];
        if (b == null) continue;
        owed[r]![b.owner] = (owed[r]![b.owner] ?? 0) + (b.isKeep ? 2 : 1);
      }
    }
    final supply = bank(s);
    for (final r in Resource.values) {
      final claims = owed[r]!;
      if (claims.isEmpty) continue;
      final total = claims.values.fold(0, (a, b) => a + b);
      if (total > supply[r]!) {
        // The bank ran short: a single claimant takes what is left, otherwise nobody is paid.
        if (claims.length == 1 && supply[r]! > 0) {
          final p = claims.keys.first;
          s.players[p].hand[r] = s.players[p].hand[r]! + supply[r]!;
        }
        s.log.add('The bank ran short of ${r.label}.');
        continue;
      }
      for (final e in claims.entries) {
        s.players[e.key].hand[r] = s.players[e.key].hand[r]! + e.value;
      }
    }
    s.phase = Phase.main;
  }

  static void _discard(GameState s, DiscardCards a) {
    if (s.phase != Phase.discard) throw RuleViolation('Nothing to discard now');
    final owe = s.pendingDiscards[a.player];
    if (owe == null) throw RuleViolation('You do not need to discard');
    final hand = s.players[a.player].hand;
    if (Resource.values.any((r) => (a.cards[r] ?? 0) < 0)) throw RuleViolation('Card counts cannot be negative');
    if (bagTotal(a.cards) != owe) throw RuleViolation('Discard exactly $owe cards');
    if (!bagCovers(hand, a.cards)) throw RuleViolation('You do not have those cards');
    for (final r in Resource.values) {
      hand[r] = hand[r]! - (a.cards[r] ?? 0);
    }
    s.pendingDiscards.remove(a.player);
    s.log.add('${s.players[a.player].name} lost $owe cards to the storm.');
    if (s.pendingDiscards.isEmpty) s.phase = Phase.storm;
  }

  static void _storm(GameState s, int tile, int? victim) {
    if (s.phase != Phase.storm) throw RuleViolation('There is no storm to move');
    if (tile < 0 || tile >= s.board.tiles.length) throw RuleViolation('No such tile');
    if (tile == s.stormTile) throw RuleViolation('The storm must move to a new tile');
    final victims = stormVictims(s, tile, s.current);
    if (victim == null && victims.isNotEmpty) throw RuleViolation('Choose who to raid');
    if (victim != null && !victims.contains(victim)) throw RuleViolation('That player cannot be raided');
    s.stormTile = tile;
    if (victim != null) {
      final rng = Rng(0)..state = s.rngState;
      final hand = s.players[victim].hand;
      var pick = rng.nextInt(bagTotal(hand));
      s.rngState = rng.state;
      for (final r in Resource.values) {
        if (pick < hand[r]!) {
          hand[r] = hand[r]! - 1;
          s.currentPlayer.hand[r] = s.currentPlayer.hand[r]! + 1;
          break;
        }
        pick -= hand[r]!;
      }
      s.log.add('${s.currentPlayer.name} raided ${s.players[victim].name}.');
    }
    s.phase = s.stormReturn ?? Phase.main;
    s.stormReturn = null;
  }

  // --------------------------------------------------------------- charters

  static void _buy(GameState s) {
    _requireMain(s);
    if (s.deck.isEmpty) throw RuleViolation('The charter deck is empty');
    _pay(s, Rules.charterCost);
    final c = s.deck.removeLast();
    s.currentPlayer.freshCharters[c] = s.currentPlayer.freshCharters[c]! + 1;
    s.log.add('${s.currentPlayer.name} bought a charter.');
  }

  static void _play(GameState s, PlayCharter a) {
    final c = a.charter;
    if (c == Charter.monument) throw RuleViolation('Monuments count by themselves');
    if (s.phase == Phase.roll ? c != Charter.warden : s.phase != Phase.main) {
      throw RuleViolation(s.phase == Phase.roll ? 'Roll the dice first' : 'You cannot play that now');
    }
    if (s.charterPlayed) throw RuleViolation('One charter per turn');
    final p = s.currentPlayer;
    if (p.charters[c]! == 0) {
      throw RuleViolation(p.freshCharters[c]! > 0 ? 'Charters bought this turn wait until next turn' : 'You do not have that charter');
    }
    switch (c) {
      case Charter.warden:
        p.wardensPlayed++;
        s.stormReturn = s.phase;
        s.phase = Phase.storm;
        _updateGrandWatch(s);
      case Charter.roadwrights:
        final left = Rules.maxPaths - s.paths.values.where((o) => o == s.current).length;
        if (left <= 0 || legalPathSpots(s, s.current).isEmpty) throw RuleViolation('There is nowhere to build a path');
        s.freePaths = left < Rules.freePathsPerCharter ? left : Rules.freePathsPerCharter;
      case Charter.harvest:
        final r1 = a.first, r2 = a.second;
        if (r1 == null || r2 == null) throw RuleViolation('Choose two resources');
        final supply = bank(s);
        if (supply[r1]! < (r1 == r2 ? 2 : 1) || supply[r2]! < 1) throw RuleViolation('The bank is out of that');
        p.hand[r1] = p.hand[r1]! + 1;
        p.hand[r2] = p.hand[r2]! + 1;
      case Charter.marketDay:
        final r = a.first;
        if (r == null) throw RuleViolation('Choose a resource');
        var got = 0;
        for (var i = 0; i < s.players.length; i++) {
          final other = s.players[i];
          if (i == s.current) continue;
          got += other.hand[r]!;
          other.hand[r] = 0;
        }
        p.hand[r] = p.hand[r]! + got;
      case Charter.monument:
        break;
    }
    p.charters[c] = p.charters[c]! - 1;
    s.charterPlayed = true;
    s.log.add('${p.name} played ${c.label}.');
  }

  static void _updateGrandWatch(GameState s) {
    final holder = s.grandWatchHolder;
    final me = s.current;
    final mine = s.players[me].wardensPlayed;
    if (mine < Rules.grandWatchMinimum || holder == me) return;
    if (holder == null || mine > s.players[holder].wardensPlayed) {
      s.grandWatchHolder = me;
      s.log.add('${s.players[me].name} now holds the Grand Watch.');
    }
  }

  // ---------------------------------------------------------------- trading

  static void _bank(GameState s, Resource give, Resource get) {
    _requireMain(s);
    if (give == get) throw RuleViolation('Pick two different resources');
    if (bank(s)[get]! < 1) throw RuleViolation('The bank is out of ${get.label}');
    final rate = bankRate(s, s.current, give);
    _pay(s, {give: rate});
    s.currentPlayer.hand[get] = s.currentPlayer.hand[get]! + 1;
    s.log.add('${s.currentPlayer.name} traded $rate ${give.label} for 1 ${get.label}.');
  }

  /// Most open offers kept at once; the oldest drops off past this.
  static const maxOpenOffers = 12;

  static void _offer(GameState s, OfferTrade a) {
    if (s.phase != Phase.main) throw RuleViolation('Trades happen after the roll');
    final maker = a.player;
    if (maker < 0 || maker >= s.players.length) throw RuleViolation('Unknown player');
    int? to = a.to;
    if (maker != s.current) {
      // Everyone else trades with the player whose turn it is.
      to = s.current;
    } else if (to != null && (to < 0 || to >= s.players.length || to == maker)) {
      throw RuleViolation('Pick another player to trade with');
    }
    for (final r in Resource.values) {
      if ((a.give[r] ?? 0) < 0 || (a.want[r] ?? 0) < 0) throw RuleViolation('Card counts cannot be negative');
      if ((a.give[r] ?? 0) > 0 && (a.want[r] ?? 0) > 0) throw RuleViolation('Do not give and ask for the same resource');
    }
    if (bagTotal(a.give) + bagTotal(a.want) == 0) throw RuleViolation('Add some cards to the trade');
    if (!bagCovers(s.players[maker].hand, a.give)) throw RuleViolation('You do not have those cards');
    s.offers.add(
      TradeOffer(
        id: s.nextOfferId++,
        from: maker,
        to: to,
        give: {for (final r in Resource.values) r: a.give[r] ?? 0},
        want: {for (final r in Resource.values) r: a.want[r] ?? 0},
      ),
    );
    if (s.offers.length > maxOpenOffers) s.offers.removeAt(0);
    final target = to == null ? 'everyone' : s.players[to].name;
    s.log.add('${s.players[maker].name} offered a trade to $target.');
  }

  static TradeOffer _find(GameState s, int id) =>
      s.offers.firstWhere((o) => o.id == id, orElse: () => throw RuleViolation('That offer is no longer open'));

  /// Whether [player] could accept [o] right now.
  static bool canAccept(GameState s, TradeOffer o, int player) =>
      o.isFor(player) && bagCovers(s.players[player].hand, o.want) && bagCovers(s.players[o.from].hand, o.give);

  static void _accept(GameState s, AcceptTrade a) {
    if (s.phase != Phase.main) throw RuleViolation('Trades happen after the roll');
    final o = _find(s, a.offerId);
    if (a.player == o.from) throw RuleViolation('You cannot accept your own offer');
    if (!o.isFor(a.player)) throw RuleViolation('That offer is not for you');
    final taker = s.players[a.player].hand, maker = s.players[o.from].hand;
    if (!bagCovers(taker, o.want)) throw RuleViolation('You do not have what they want');
    if (!bagCovers(maker, o.give)) throw RuleViolation('They no longer have those cards');
    for (final r in Resource.values) {
      maker[r] = maker[r]! - o.give[r]! + o.want[r]!;
      taker[r] = taker[r]! + o.give[r]! - o.want[r]!;
    }
    s.offers.remove(o);
    s.log.add('${s.players[a.player].name} traded with ${s.players[o.from].name}.');
  }

  static void _cancel(GameState s, CancelTrade a) {
    final o = _find(s, a.offerId);
    if (a.player == o.from) {
      s.offers.remove(o);
    } else if (o.to == a.player) {
      s.offers.remove(o);
      s.log.add('${s.players[a.player].name} declined ${s.players[o.from].name}\'s offer.');
    } else {
      throw RuleViolation('Only its maker can withdraw that offer');
    }
  }

  // ------------------------------------------------------------------- turn

  static void _endTurn(GameState s) {
    _requireMain(s);
    s.offers.clear();
    final p = s.currentPlayer;
    for (final c in Charter.values) {
      p.charters[c] = p.charters[c]! + p.freshCharters[c]!;
      p.freshCharters[c] = 0;
    }
    s.charterPlayed = false;
    s.freePaths = 0;
    s.current = (s.current + 1) % s.players.length;
    s.phase = Phase.roll;
    s.turn++;
  }

  static void _checkVictory(GameState s) {
    if (s.phase == Phase.setup || s.phase == Phase.finished) return;
    if (points(s, s.current) >= Rules.victoryPoints) {
      s.winner = s.current;
      s.phase = Phase.finished;
      s.log.add('${s.currentPlayer.name} wins Hexhaven!');
    }
  }

  static void _checkVertex(GameState s, int v) {
    if (v < 0 || v >= s.board.vertices.length) throw RuleViolation('No such corner');
  }

  static void _checkEdge(GameState s, int e) {
    if (e < 0 || e >= s.board.edges.length) throw RuleViolation('No such side');
  }
}
