import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hexhaven/engine/actions.dart';
import 'package:hexhaven/engine/board.dart';
import 'package:hexhaven/engine/engine.dart';
import 'package:hexhaven/engine/models.dart';
import 'package:hexhaven/engine/state.dart';

/// Plays the setup round greedily: each player takes the first legal spot.
GameState playSetup(GameState s) {
  while (s.phase == Phase.setup) {
    final p = s.current;
    final v = Engine.legalHamletSpots(s, p).first;
    s = Engine.apply(s, PlaceHamlet(p, v));
    s = Engine.apply(s, PlacePath(p, Engine.legalPathSpots(s, p).first));
  }
  return s;
}

void main() {
  group('board', () {
    test('has standard geometry', () {
      final b = Board.generate(42);
      expect(b.tiles, hasLength(19));
      expect(b.vertices, hasLength(54));
      expect(b.edges, hasLength(72));
      expect(b.tiles.where((t) => t.terrain == Terrain.wastes), hasLength(1));
    });

    test('is deterministic per seed', () {
      expect(jsonEncode(Board.generate(7).toJson()), jsonEncode(Board.generate(7).toJson()));
      expect(jsonEncode(Board.generate(7).toJson()), isNot(jsonEncode(Board.generate(8).toJson())));
    });

    test('never puts 6 and 8 side by side', () {
      for (var seed = 0; seed < 200; seed++) {
        final b = Board.generate(seed);
        final hot = b.tiles.where((t) => t.token == 6 || t.token == 8).toList();
        for (final a in hot) {
          for (final c in hot) {
            if (identical(a, c)) continue;
            final dq = a.q - c.q, dr = a.r - c.r;
            final d = [dq.abs(), dr.abs(), (dq + dr).abs()].reduce((x, y) => x > y ? x : y);
            expect(d, greaterThan(1), reason: 'seed $seed');
          }
        }
      }
    });

    test('round-trips through JSON with identical ids', () {
      final b = Board.generate(3);
      final c = Board.fromJson(jsonDecode(jsonEncode(b.toJson())) as Map<String, dynamic>);
      for (var i = 0; i < b.edges.length; i++) {
        expect((c.edges[i].a, c.edges[i].b), (b.edges[i].a, b.edges[i].b));
      }
    });
  });

  group('setup', () {
    test('follows snake order and grants second-round yields', () {
      var s = Engine.newGame(names: ['A', 'B', 'C'], seed: 1);
      final order = <int>[];
      while (s.phase == Phase.setup) {
        order.add(s.current);
        final p = s.current;
        s = Engine.apply(s, PlaceHamlet(p, Engine.legalHamletSpots(s, p).first));
        s = Engine.apply(s, PlacePath(p, Engine.legalPathSpots(s, p).first));
      }
      expect(order, [0, 1, 2, 2, 1, 0]);
      expect(s.phase, Phase.roll);
      expect(s.current, 0);
      expect(s.players.map((p) => bagTotal(p.hand)).reduce((a, b) => a + b), greaterThan(0));
    });

    test('enforces the distance rule and turn order', () {
      final s = Engine.newGame(names: ['A', 'B'], seed: 1);
      final v = 10;
      final s2 = Engine.apply(s, PlaceHamlet(0, v));
      expect(Engine.check(s2, PlacePath(1, s2.board.vertices[v].edges.first)), 'Not your turn');
      final s3 = Engine.apply(s2, PlacePath(0, s2.board.vertices[v].edges.first));
      final neighbor = s3.board.vertices[v].neighbors.first;
      expect(Engine.check(s3, PlaceHamlet(1, neighbor)), 'Too close to another building');
    });
  });

  group('play', () {
    test('rolling produces resources or triggers the storm', () {
      var s = playSetup(Engine.newGame(names: ['A', 'B'], seed: 5));
      expect(Engine.check(s, EndTurn(0)), 'Roll the dice first');
      s = Engine.apply(s, RollDice(0));
      expect(s.lastRoll, isNotNull);
      expect(s.phase, anyOf(Phase.main, Phase.storm));
    });

    test('building costs resources and needs a connection', () {
      var s = playSetup(Engine.newGame(names: ['A', 'B'], seed: 9));
      s = Engine.apply(s, RollDice(0));
      if (s.phase == Phase.storm) {
        final tile = s.board.tiles.firstWhere((t) => t.id != s.stormTile).id;
        final victims = Engine.stormVictims(s, tile, 0);
        s = Engine.apply(s, MoveStorm(0, tile, victims.isEmpty ? null : victims.first));
      }
      s.players[0].hand.addAll(bag(timber: 5, stone: 5, wool: 2, grain: 4, ember: 3));
      final edge = Engine.legalPathSpots(s, 0).first;
      final before = s.players[0].hand[Resource.timber]!;
      s = Engine.apply(s, PlacePath(0, edge));
      expect(s.paths[edge], 0);
      expect(s.players[0].hand[Resource.timber], before - 1);
      final keepAt = Engine.legalKeepSpots(s, 0).first;
      s = Engine.apply(s, UpgradeKeep(0, keepAt));
      expect(s.buildings[keepAt]!.isKeep, isTrue);
      expect(Engine.bankRate(s, 0), Rules.keepBankRate);
      final orphan = s.board.edges.firstWhere((e) => !Engine.legalPathSpots(s, 0).contains(e.id) && !s.paths.containsKey(e.id));
      expect(Engine.check(s, PlacePath(0, orphan.id)), 'A path must connect to your network');
    });

    test('player trades swap cards', () {
      var s = playSetup(Engine.newGame(names: ['A', 'B'], seed: 11));
      s = Engine.apply(s, RollDice(0));
      if (s.phase == Phase.storm) {
        final tile = s.board.tiles.firstWhere((t) => t.id != s.stormTile).id;
        final victims = Engine.stormVictims(s, tile, 0);
        s = Engine.apply(s, MoveStorm(0, tile, victims.isEmpty ? null : victims.first));
      }
      s.players[0].hand.addAll(bag(timber: 2));
      s.players[1].hand.addAll(bag(ember: 1));
      s = Engine.apply(s, OfferTrade(0, bag(timber: 2), bag(ember: 1)));
      expect(Engine.check(s, AcceptTrade(0)), 'You cannot accept your own offer');
      s = Engine.apply(s, AcceptTrade(1));
      expect(s.players[0].hand[Resource.ember], 1);
      expect(s.players[1].hand[Resource.timber], 2);
      expect(s.offer, isNull);
    });

    test('storm discards hoards above the limit', () {
      var s = playSetup(Engine.newGame(names: ['A', 'B'], seed: 2));
      // Find a seed state whose next roll is 7 by trying successive rng states.
      for (var i = 0; i < 500; i++) {
        final t = s.copy()..rngState = i;
        t.players[1].hand.addAll(bag(timber: 8, stone: 4));
        final r = Engine.apply(t, RollDice(0));
        if (r.phase == Phase.storm) {
          expect(bagTotal(r.players[1].hand), 6);
          expect(r.players[1].hand[Resource.timber], 3);
          expect(r.players[1].hand[Resource.stone], 3);
          return;
        }
      }
      fail('no 7 found');
    });

    test('longest path is awarded at five and counts toward victory', () {
      var s = playSetup(Engine.newGame(names: ['A', 'B'], seed: 4));
      s = Engine.apply(s, RollDice(0));
      if (s.phase == Phase.storm) {
        final tile = s.board.tiles.firstWhere((t) => t.id != s.stormTile).id;
        final victims = Engine.stormVictims(s, tile, 0);
        s = Engine.apply(s, MoveStorm(0, tile, victims.isEmpty ? null : victims.first));
      }
      s.players[0].hand.addAll(bag(timber: 20, stone: 20));
      for (var i = 0; i < 6 && s.longestPathHolder == null; i++) {
        // Extend greedily from whichever legal edge grows the longest path most.
        final options = Engine.legalPathSpots(s, 0);
        GameState? best;
        for (final e in options) {
          final t = Engine.apply(s, PlacePath(0, e));
          if (best == null || Engine.longestPathLength(t, 0) > Engine.longestPathLength(best, 0)) best = t;
        }
        s = best!;
      }
      expect(s.longestPathHolder, 0);
      expect(Engine.longestPathLength(s, 0), greaterThanOrEqualTo(5));
    });

    test('full state round-trips through JSON', () {
      var s = playSetup(Engine.newGame(names: ['A', 'B', 'C', 'D'], seed: 99));
      s = Engine.apply(s, RollDice(0));
      final json = jsonEncode(s.toJson());
      final back = GameState.fromJson(jsonDecode(json) as Map<String, dynamic>);
      expect(jsonEncode(back.toJson()), json);
    });

    test('actions round-trip through JSON', () {
      final actions = <GameAction>[
        PlaceHamlet(1, 3),
        PlacePath(0, 9),
        UpgradeKeep(2, 4),
        RollDice(0),
        MoveStorm(1, 5, null),
        BankTrade(0, Resource.wool, Resource.ember),
        OfferTrade(0, bag(timber: 1), bag(grain: 2)),
        AcceptTrade(1),
        CancelTrade(0),
        EndTurn(3),
      ];
      for (final a in actions) {
        expect(jsonEncode(GameAction.fromJson(jsonDecode(jsonEncode(a.toJson())) as Map<String, dynamic>).toJson()),
            jsonEncode(a.toJson()));
      }
    });

    test('random bots can finish a game deterministically', () {
      String play(int seed) {
        var s = Engine.newGame(names: ['A', 'B', 'C'], seed: seed);
        s = playSetup(s);
        for (var step = 0; step < 4000 && s.phase != Phase.finished; step++) {
          final p = s.current;
          if (s.phase == Phase.roll) {
            s = Engine.apply(s, RollDice(p));
          } else if (s.phase == Phase.storm) {
            final tile = s.board.tiles.firstWhere((t) => t.id != s.stormTile && Engine.stormVictims(s, t.id, p).isNotEmpty,
                orElse: () => s.board.tiles.firstWhere((t) => t.id != s.stormTile));
            final v = Engine.stormVictims(s, tile.id, p);
            s = Engine.apply(s, MoveStorm(p, tile.id, v.isEmpty ? null : v.first));
          } else {
            final tries = <GameAction>[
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
        return jsonEncode(s.toJson());
      }

      final a = play(123);
      expect(a, play(123));
      final s = GameState.fromJson(jsonDecode(a) as Map<String, dynamic>);
      expect(s.phase, Phase.finished);
      expect(Engine.points(s, s.winner!), greaterThanOrEqualTo(Rules.victoryPoints));
    });
  });
}
