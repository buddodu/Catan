import 'actions.dart';
import 'engine.dart';
import 'models.dart';
import 'state.dart';

/// A computer opponent. Pure and deterministic: given a state and a seat it
/// returns the next action that seat should take, or null when it has
/// nothing to do. It only ever returns actions the engine accepts.
class Bot {
  /// Likelihood weight of a dice number (out of 36).
  static int pips(int? n) => n == null ? 0 : 6 - (7 - n).abs();

  /// [askedThisTurn] lists the players this bot already offered a trade to
  /// this turn. Pass it to let the bot propose trades; leave it null and the
  /// bot only trades with the bank.
  static GameAction? decide(GameState s, int me, {Set<int> answeredOffers = const {}, Set<int>? askedThisTurn}) {
    if (s.phase == Phase.finished) return null;
    // Computer players happily play by whatever clock the people choose.
    final vote = s.timerProposal;
    if (vote != null && !vote.accepted.contains(me)) return VoteTimers(me, true);
    if (s.phase == Phase.discard) {
      final owe = s.pendingDiscards[me];
      return owe == null ? null : DiscardCards(me, _discardChoice(s, me, owe));
    }
    if (s.current != me) return _answerOffer(s, me, answeredOffers);
    // Our offer is out: give the other player time to answer.
    if (askedThisTurn != null && s.phase == Phase.main && s.offers.any((o) => o.from == me && o.to != null)) return null;
    final a = switch (s.phase) {
      Phase.setup => _setup(s, me),
      Phase.roll => _beforeRoll(s, me),
      Phase.storm => _storm(s, me),
      Phase.main => _main(s, me, askedThisTurn),
      _ => null,
    };
    if (a != null && Engine.check(s, a) == null) return a;
    // Never get stuck: fall back to the simplest legal move.
    return switch (s.phase) {
      Phase.roll => RollDice(me),
      Phase.main => EndTurn(me),
      _ => a,
    };
  }

  // ----------------------------------------------------------------- scoring

  static double spotValue(GameState s, int me, int v) {
    final seen = <Resource>{};
    var value = 0.0;
    for (final t in s.board.vertices[v].tiles) {
      final tile = s.board.tiles[t];
      final r = tile.terrain.produces;
      if (r == null) continue;
      var p = pips(tile.token).toDouble();
      if (t == s.stormTile) p *= 0.4;
      value += p;
      seen.add(r);
    }
    value += seen.length * 1.2; // variety
    final mine = _production(s, me);
    for (final r in seen) {
      if ((mine[r] ?? 0) == 0) value += 1.5; // a resource we lack
    }
    for (final h in s.board.harborsAt(v)) {
      value += h.resource == null ? 1.0 : ((mine[h.resource!] ?? 0) >= 3 ? 2.5 : 0.8);
    }
    return value;
  }

  static Map<Resource, double> _production(GameState s, int me) {
    final out = <Resource, double>{};
    for (final e in s.buildings.entries) {
      if (e.value.owner != me) continue;
      for (final t in s.board.vertices[e.key].tiles) {
        final tile = s.board.tiles[t];
        final r = tile.terrain.produces;
        if (r == null) continue;
        out[r] = (out[r] ?? 0) + pips(tile.token) * (e.value.isKeep ? 2 : 1);
      }
    }
    return out;
  }

  // -------------------------------------------------------------------- setup

  static GameAction? _setup(GameState s, int me) {
    if (s.setupPendingVertex == null) {
      final spots = Engine.legalHamletSpots(s, me);
      if (spots.isEmpty) return null;
      spots.sort((a, b) => spotValue(s, me, b).compareTo(spotValue(s, me, a)));
      return PlaceHamlet(me, spots.first);
    }
    final edges = Engine.legalPathSpots(s, me);
    if (edges.isEmpty) return null;
    edges.sort((a, b) => _pathValue(s, me, b).compareTo(_pathValue(s, me, a)));
    return PlacePath(me, edges.first);
  }

  /// How promising the far end of a path is: best free spot within two steps.
  static double _pathValue(GameState s, int me, int e) {
    final edge = s.board.edges[e];
    final ends = [edge.a, edge.b].where((v) => s.buildings[v]?.owner != me);
    var best = 0.0;
    for (final v in ends) {
      if (Engine.hamletSpotFree(s, v)) best = best > spotValue(s, me, v) ? best : spotValue(s, me, v);
      for (final u in s.board.vertices[v].neighbors) {
        if (Engine.hamletSpotFree(s, u)) {
          final val = spotValue(s, me, u) * 0.8;
          if (val > best) best = val;
        }
      }
    }
    return best;
  }

  // ------------------------------------------------------------- roll, storm

  static GameAction _beforeRoll(GameState s, int me) {
    final blocked = s.board.tileCorners[s.stormTile].any((v) => s.buildings[v]?.owner == me);
    if (blocked && !s.charterPlayed && s.players[me].charters[Charter.warden]! > 0) return PlayCharter(me, Charter.warden);
    return RollDice(me);
  }

  static GameAction? _storm(GameState s, int me) {
    int? bestTile;
    var bestScore = -1e9;
    for (final t in s.board.tiles) {
      if (t.id == s.stormTile) continue;
      var score = 0.0;
      for (final v in s.board.tileCorners[t.id]) {
        final b = s.buildings[v];
        if (b == null) continue;
        final weight = (b.isKeep ? 2 : 1) * pips(t.token).toDouble();
        score += b.owner == me ? -3 * weight : weight * (1 + Engine.publicPoints(s, b.owner) / 5);
      }
      if (score > bestScore) {
        bestScore = score;
        bestTile = t.id;
      }
    }
    if (bestTile == null) return null;
    final victims = Engine.stormVictims(s, bestTile, me)
      ..sort((a, b) => bagTotal(s.players[b].hand).compareTo(bagTotal(s.players[a].hand)));
    return MoveStorm(me, bestTile, victims.isEmpty ? null : victims.first);
  }

  // --------------------------------------------------------------------- main

  static GameAction? _main(GameState s, int me, Set<int>? askedThisTurn) {
    final p = s.players[me];
    // Withdraw our own stale offers (bots never leave offers hanging).
    for (final o in s.offers) {
      if (o.from == me) return CancelTrade(me, o.id);
    }
    // Charters first: they are free value.
    if (!s.charterPlayed) {
      final play = _charterToPlay(s, me);
      if (play != null) return play;
    }
    if (s.freePaths > 0) {
      final path = _bestPath(s, me);
      if (path != null) return path;
    }
    // Keep > hamlet > path toward a spot > charter.
    final keeps = Engine.legalKeepSpots(s, me);
    if (keeps.isNotEmpty && bagCovers(p.hand, Rules.keepCost)) {
      keeps.sort((a, b) => spotValue(s, me, b).compareTo(spotValue(s, me, a)));
      return UpgradeKeep(me, keeps.first);
    }
    final spots = Engine.legalHamletSpots(s, me);
    if (spots.isNotEmpty && bagCovers(p.hand, Rules.hamletCost)) {
      spots.sort((a, b) => spotValue(s, me, b).compareTo(spotValue(s, me, a)));
      return PlaceHamlet(me, spots.first);
    }
    if (spots.isEmpty && bagCovers(p.hand, Rules.pathCost)) {
      final path = _bestPath(s, me);
      if (path != null) return path;
    }
    if (bagCovers(p.hand, Rules.charterCost) && s.deck.isNotEmpty && (spots.isNotEmpty || keeps.isEmpty)) {
      final keepReady = keeps.isNotEmpty && p.hand[Resource.grain]! >= 2 && p.hand[Resource.ember]! >= 3;
      if (!keepReady) return BuyCharter(me);
    }
    final goals = [
      if (keeps.isNotEmpty) Rules.keepCost,
      if (spots.isNotEmpty) Rules.hamletCost,
      if (spots.isEmpty) Rules.pathCost,
      Rules.charterCost,
    ];
    // Ask another player first: a fair swap beats the bank's 4:1.
    if (askedThisTurn != null) {
      final offer = _offerTowards(s, me, goals, askedThisTurn);
      if (offer != null) return offer;
    }
    // Trade with the bank toward the most useful goal.
    final trade = _bankTowards(s, me, goals);
    if (trade != null) return trade;
    return EndTurn(me);
  }

  static GameAction? _bestPath(GameState s, int me) {
    final edges = Engine.legalPathSpots(s, me);
    if (edges.isEmpty) return null;
    edges.sort((a, b) => _pathValue(s, me, b).compareTo(_pathValue(s, me, a)));
    return PlacePath(me, edges.first);
  }

  static GameAction? _charterToPlay(GameState s, int me) {
    final c = s.players[me].charters;
    if (c[Charter.roadwrights]! > 0 && Engine.legalPathSpots(s, me).isNotEmpty && Engine.legalHamletSpots(s, me).isEmpty) {
      return PlayCharter(me, Charter.roadwrights);
    }
    if (c[Charter.harvest]! > 0) {
      final need = _shortfall(s.players[me].hand, Engine.legalKeepSpots(s, me).isNotEmpty ? Rules.keepCost : Rules.hamletCost);
      final wants = [
        for (final e in need.entries)
          for (var i = 0; i < e.value; i++) e.key,
      ];
      if (wants.isNotEmpty) {
        final a = PlayCharter(me, Charter.harvest, first: wants.first, second: wants.length > 1 ? wants[1] : wants.first);
        if (Engine.check(s, a) == null) return a;
      }
    }
    if (c[Charter.marketDay]! > 0) {
      Resource? best;
      var most = 3; // only worth it for a good haul
      for (final r in Resource.values) {
        final total = [
          for (var i = 0; i < s.players.length; i++)
            if (i != me) s.players[i].hand[r]!,
        ].fold(0, (a, b) => a + b);
        if (total > most) {
          most = total;
          best = r;
        }
      }
      if (best != null) return PlayCharter(me, Charter.marketDay, first: best);
    }
    final blocked = s.board.tileCorners[s.stormTile].any((v) => s.buildings[v]?.owner == me);
    if (c[Charter.warden]! > 0 && (blocked || s.players[me].wardensPlayed >= 2)) return PlayCharter(me, Charter.warden);
    return null;
  }

  static ResourceBag _shortfall(ResourceBag hand, ResourceBag cost) => {
    for (final r in Resource.values)
      if ((cost[r] ?? 0) > hand[r]!) r: (cost[r] ?? 0) - hand[r]!,
  };

  /// Most offers a bot makes in one turn.
  static const maxOffersPerTurn = 2;

  /// Offers one spare card (two if it has plenty) for one card it is missing,
  /// to a player who holds that card and is not about to win.
  static GameAction? _offerTowards(GameState s, int me, List<ResourceBag> goals, Set<int> asked) {
    if (asked.length >= maxOffersPerTurn) return null;
    final hand = s.players[me].hand;
    for (final goal in goals) {
      final short = _shortfall(hand, goal);
      final missing = short.values.fold(0, (a, b) => a + b);
      if (missing == 0 || missing > 2) continue;
      Resource? spare;
      var most = 0;
      for (final r in Resource.values) {
        final extra = hand[r]! - (goal[r] ?? 0);
        if (!short.containsKey(r) && extra > most) {
          most = extra;
          spare = r;
        }
      }
      if (spare == null) continue;
      for (final want in short.keys) {
        final targets = [
          for (var i = 0; i < s.players.length; i++)
            if (i != me && !asked.contains(i) && s.players[i].hand[want]! > 0 && Engine.publicPoints(s, i) < Rules.victoryPoints - 2) i,
        ]..sort((a, b) => s.players[b].hand[want]!.compareTo(s.players[a].hand[want]!));
        if (targets.isEmpty) continue;
        return OfferTrade(me, bag()..[spare] = most >= 3 ? 2 : 1, bag()..[want] = 1, to: targets.first);
      }
    }
    return null;
  }

  static GameAction? _bankTowards(GameState s, int me, List<ResourceBag> goals) {
    final hand = s.players[me].hand;
    final supply = Engine.bank(s);
    for (final goal in goals) {
      final short = _shortfall(hand, goal);
      final missing = short.values.fold(0, (a, b) => a + b);
      if (missing == 0 || missing > 2) continue;
      final want = short.keys.firstWhere((r) => supply[r]! > 0, orElse: () => Resource.timber);
      if (supply[want]! == 0) continue;
      for (final give in Resource.values) {
        if (give == want) continue;
        final rate = Engine.bankRate(s, me, give);
        if (hand[give]! - rate >= (goal[give] ?? 0)) return BankTrade(me, give, want);
      }
    }
    return null;
  }

  // ------------------------------------------------------------------ offers

  static GameAction? _answerOffer(GameState s, int me, Set<int> answered) {
    if (s.phase != Phase.main) return null;
    for (final o in s.offers) {
      if (!o.isFor(me) || answered.contains(o.id)) continue;
      if (_likes(s, me, o) && Engine.canAccept(s, o, me)) return AcceptTrade(me, o.id);
      if (o.to == me) return CancelTrade(me, o.id);
    }
    return null;
  }

  /// Accept trades that move us closer to building, and never feed a near-winner.
  static bool _likes(GameState s, int me, TradeOffer o) {
    if (Engine.publicPoints(s, o.from) >= Rules.victoryPoints - 2) return false;
    final hand = s.players[me].hand;
    double value(Resource r, int have) {
      final need = [Rules.hamletCost, Rules.keepCost, Rules.pathCost].map((c) => c[r] ?? 0).reduce((a, b) => a > b ? a : b);
      return have < need ? 1.5 : (have < need + 2 ? 1.0 : 0.5);
    }

    var gain = 0.0, loss = 0.0;
    for (final r in Resource.values) {
      for (var i = 0; i < o.give[r]!; i++) {
        gain += value(r, hand[r]! + i);
      }
      for (var i = 0; i < o.want[r]!; i++) {
        loss += value(r, hand[r]! - 1 - i);
      }
    }
    return gain > loss + 0.25;
  }

  static ResourceBag _discardChoice(GameState s, int me, int n) {
    final left = Map.of(s.players[me].hand);
    final out = emptyBag();
    for (var i = 0; i < n; i++) {
      final r = Resource.values.reduce((a, b) => left[b]! > left[a]! ? b : a);
      left[r] = left[r]! - 1;
      out[r] = out[r]! + 1;
    }
    return out;
  }
}
