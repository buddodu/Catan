import 'package:hexhaven/engine/actions.dart';
import 'package:hexhaven/engine/engine.dart';
import 'package:hexhaven/engine/models.dart';
import 'package:hexhaven/engine/state.dart';

/// Plays the setup round: each player takes the best-yielding legal corner.
GameState playSetup(GameState s) {
  while (s.phase == Phase.setup) {
    final p = s.current;
    final spots = Engine.legalHamletSpots(s, p)..sort((a, b) => _yield(s, b).compareTo(_yield(s, a)));
    s = Engine.apply(s, PlaceHamlet(p, spots.first));
    s = Engine.apply(s, PlacePath(p, Engine.legalPathSpots(s, p).first));
  }
  return s;
}

int _yield(GameState s, int v) => s.board.vertices[v].tiles.fold(0, (sum, t) {
  final n = s.board.tiles[t].token;
  return n == null ? sum : sum + 6 - (7 - n).abs();
});

/// Simple deterministic bot: builds whatever it can, trades with the harbor, else ends.
GameState playBots(GameState s, {int maxSteps = 4000, bool Function(GameState)? stopWhen}) {
  for (var step = 0; step < maxSteps && s.phase != Phase.finished; step++) {
    if (stopWhen != null && stopWhen(s)) break;
    final p = s.current;
    if (s.phase == Phase.setup) {
      s = playSetup(s);
    } else if (s.phase == Phase.discard) {
      final p2 = s.pendingDiscards.keys.first;
      s = Engine.apply(s, DiscardCards(p2, autoDiscard(s.players[p2].hand, s.pendingDiscards[p2]!)));
    } else if (s.phase == Phase.roll) {
      s = Engine.apply(s, RollDice(p));
    } else if (s.phase == Phase.storm) {
      final tile = s.board.tiles.firstWhere(
        (t) => t.id != s.stormTile && Engine.stormVictims(s, t.id, p).isNotEmpty,
        orElse: () => s.board.tiles.firstWhere((t) => t.id != s.stormTile),
      );
      final v = Engine.stormVictims(s, tile.id, p);
      s = Engine.apply(s, MoveStorm(p, tile.id, v.isEmpty ? null : v.first));
    } else {
      final tries = <GameAction>[
        for (final c in Engine.playableCharters(s, p)) PlayCharter(p, c, first: Resource.ember, second: Resource.grain),
        BuyCharter(p),
        for (final v in Engine.legalKeepSpots(s, p)) UpgradeKeep(p, v),
        for (final v in Engine.legalHamletSpots(s, p)) PlaceHamlet(p, v),
        for (final e in Engine.legalPathSpots(s, p).take(3)) PlacePath(p, e),
        for (final g in Resource.values)
          for (final w in Resource.values)
            if (g != w) BankTrade(p, g, w),
      ];
      final ok = tries.where((a) => Engine.check(s, a) == null).toList();
      s = Engine.apply(s, ok.isEmpty ? EndTurn(p) : ok[s.turn % ok.length]);
    }
  }
  return s;
}

/// Discards [n] cards, taking from the largest piles first.
ResourceBag autoDiscard(ResourceBag hand, int n) {
  final left = Map.of(hand);
  final out = emptyBag();
  for (var i = 0; i < n; i++) {
    final r = Resource.values.reduce((a, b) => left[b]! > left[a]! ? b : a);
    left[r] = left[r]! - 1;
    out[r] = out[r]! + 1;
  }
  return out;
}
