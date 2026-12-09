import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hexhaven/engine/actions.dart';
import 'package:hexhaven/engine/board.dart';
import 'package:hexhaven/engine/engine.dart';
import 'package:hexhaven/engine/models.dart';
import 'package:hexhaven/engine/state.dart';

import 'support/bots.dart';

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
      final orphan = s.board.edges.firstWhere((e) => !Engine.legalPathSpots(s, 0).contains(e.id) && !s.paths.containsKey(e.id));
      expect(Engine.check(s, PlacePath(0, orphan.id)), 'A path must connect to your network');
    });

    GameState mainPhase(int seed, List<String> names) {
      var s = playSetup(Engine.newGame(names: names, seed: seed));
      s = Engine.apply(s, RollDice(0));
      if (s.phase == Phase.storm) {
        final tile = s.board.tiles.firstWhere((t) => t.id != s.stormTile).id;
        final victims = Engine.stormVictims(s, tile, 0);
        s = Engine.apply(s, MoveStorm(0, tile, victims.isEmpty ? null : victims.first));
      }
      return s;
    }

    test('player trades swap any number of cards for any number', () {
      var s = mainPhase(11, ['A', 'B', 'C']);
      s.players[0].hand.addAll(bag(timber: 3, stone: 2, wool: 0, grain: 0, ember: 0));
      s.players[1].hand.addAll(bag(timber: 0, stone: 0, wool: 1, grain: 0, ember: 4));
      s = Engine.apply(s, OfferTrade(0, bag(timber: 3, stone: 2), bag(ember: 4, wool: 1)));
      final id = s.offers.single.id;
      expect(s.offers.single.to, isNull);
      expect(Engine.check(s, AcceptTrade(0, id)), 'You cannot accept your own offer');
      expect(Engine.check(s, AcceptTrade(2, id)), 'You do not have what they want');
      s = Engine.apply(s, AcceptTrade(1, id));
      expect(s.players[0].hand, bag(wool: 1, ember: 4));
      expect(s.players[1].hand, bag(timber: 3, stone: 2));
      expect(s.offers, isEmpty);
    });

    test('offers can target one player, and one side may be empty', () {
      var s = mainPhase(11, ['A', 'B', 'C']);
      s.players[0].hand.addAll(bag(grain: 2));
      s = Engine.apply(s, OfferTrade(0, bag(grain: 2), bag(), to: 2));
      final id = s.offers.single.id;
      expect(Engine.check(s, AcceptTrade(1, id)), 'That offer is not for you');
      s = Engine.apply(s, AcceptTrade(2, id));
      expect(s.players[0].hand[Resource.grain], 0);
      expect(s.players[2].hand[Resource.grain]! >= 2, isTrue);
    });

    test('other players can counter-offer the active player', () {
      var s = mainPhase(11, ['A', 'B', 'C']);
      s.players[0].hand.addAll(bag(timber: 1, stone: 0, wool: 0, grain: 0, ember: 0));
      s.players[2].hand.addAll(bag(timber: 0, stone: 3, wool: 0, grain: 0, ember: 0));
      s = Engine.apply(s, OfferTrade(0, bag(timber: 1), bag(stone: 1)));
      // C counters directly to A, asking for more; the target is forced to A.
      s = Engine.apply(s, OfferTrade(2, bag(stone: 3), bag(timber: 1), to: 1));
      final counter = s.offers.last;
      expect((counter.from, counter.to), (2, 0));
      expect(Engine.check(s, AcceptTrade(1, counter.id)), 'That offer is not for you');
      s = Engine.apply(s, AcceptTrade(0, counter.id));
      expect(s.players[0].hand[Resource.stone], 3);
      // A's own offer is still open but no longer coverable.
      expect(Engine.canAccept(s, s.offers.single, 1), isFalse);
    });

    test('offers are validated, can be declined, and close at end of turn', () {
      var s = mainPhase(11, ['A', 'B']);
      s.players[0].hand.addAll(bag(timber: 1, stone: 0, wool: 0, grain: 0, ember: 0));
      expect(Engine.check(s, OfferTrade(0, bag(), bag())), 'Add some cards to the trade');
      expect(Engine.check(s, OfferTrade(0, bag(timber: 2), bag(ember: 1))), 'You do not have those cards');
      expect(Engine.check(s, OfferTrade(0, bag(timber: 1), bag(timber: 1))), 'Do not give and ask for the same resource');
      expect(Engine.check(s, OfferTrade(0, bag(timber: 1), bag(ember: 1), to: 0)), 'Pick another player to trade with');
      s = Engine.apply(s, OfferTrade(0, bag(timber: 1), bag(ember: 1), to: 1));
      s = Engine.apply(s, CancelTrade(1, s.offers.single.id));
      expect(s.offers, isEmpty);
      s = Engine.apply(s, OfferTrade(0, bag(timber: 1), bag(ember: 1)));
      s = Engine.apply(s, EndTurn(0));
      expect(s.offers, isEmpty);
      expect(Engine.check(s, OfferTrade(1, bag(), bag(ember: 1))), 'Trades happen after the roll');
    });

    group('charters', () {
      GameState withCards(Map<Charter, int> cards, {int seed = 11}) {
        final s = mainPhase(seed, ['A', 'B', 'C']).copy();
        s.players[0].charters.addAll(cards);
        return s;
      }

      test('the deck has 25 shuffled cards', () {
        final s = Engine.newGame(names: ['A', 'B'], seed: 1);
        expect(s.deck, hasLength(25));
        expect(s.deck.where((c) => c == Charter.warden), hasLength(14));
        expect(jsonEncode(Engine.newGame(names: ['A', 'B'], seed: 1).toJson()), jsonEncode(s.toJson()));
      });

      test('buying costs wool, grain and ember and waits a turn', () {
        var s = mainPhase(11, ['A', 'B']);
        s.players[0].hand.addAll(bag(wool: 1, grain: 1, ember: 1));
        final top = s.deck.last;
        s = Engine.apply(s, BuyCharter(0));
        expect(s.deck, hasLength(24));
        expect(bagTotal(s.players[0].hand), 0);
        expect(s.players[0].freshCharters[top], 1);
        if (top != Charter.monument) {
          expect(
            Engine.check(s, PlayCharter(0, top, first: Resource.wool, second: Resource.wool)),
            'Charters bought this turn wait until next turn',
          );
        }
        s = Engine.apply(s, EndTurn(0));
        expect(s.players[0].charters[top], 1);
        expect(s.players[0].freshCharters[top], 0);
        expect(Engine.check(s, BuyCharter(1)), 'Roll the dice first');
      });

      test('warden can be played before rolling and returns to the roll', () {
        var s = playSetup(Engine.newGame(names: ['A', 'B'], seed: 5));
        s.players[0].charters[Charter.warden] = 1;
        s = Engine.apply(s, PlayCharter(0, Charter.warden));
        expect(s.phase, Phase.storm);
        final t = s.board.tiles.firstWhere((t) => t.id != s.stormTile).id;
        final v = Engine.stormVictims(s, t, 0);
        s = Engine.apply(s, MoveStorm(0, t, v.isEmpty ? null : v.first));
        expect(s.phase, Phase.roll);
        expect(s.players[0].wardensPlayed, 1);
      });

      test('three wardens earn the Grand Watch, and more wardens take it', () {
        var s = withCards({Charter.warden: 3});
        void warden(int p) {
          s = Engine.apply(s, PlayCharter(p, Charter.warden));
          final t = s.board.tiles.firstWhere((t) => t.id != s.stormTile).id;
          final v = Engine.stormVictims(s, t, p);
          s = Engine.apply(s, MoveStorm(p, t, v.isEmpty ? null : v.first));
          s.charterPlayed = false; // test shortcut: allow several in one turn
        }

        warden(0);
        warden(0);
        expect(s.grandWatchHolder, isNull);
        final before = Engine.points(s, 0);
        warden(0);
        expect(s.grandWatchHolder, 0);
        expect(Engine.points(s, 0), before + Rules.grandWatchPoints);
      });

      test('one charter per turn', () {
        var s = withCards({Charter.harvest: 2});
        s = Engine.apply(s, PlayCharter(0, Charter.harvest, first: Resource.ember, second: Resource.ember));
        expect(Engine.check(s, PlayCharter(0, Charter.harvest, first: Resource.ember, second: Resource.ember)), 'One charter per turn');
      });

      test('bountiful harvest gives two chosen resources', () {
        var s = withCards({Charter.harvest: 1});
        final before = s.players[0].hand[Resource.ember]!;
        expect(Engine.check(s, PlayCharter(0, Charter.harvest, first: Resource.ember)), 'Choose two resources');
        s = Engine.apply(s, PlayCharter(0, Charter.harvest, first: Resource.ember, second: Resource.ember));
        expect(s.players[0].hand[Resource.ember], before + 2);
        expect(s.players[0].charters[Charter.harvest], 0);
      });

      test('market day takes every card of a resource from the other players', () {
        var s = withCards({Charter.marketDay: 1});
        s.players[0].hand.addAll(bag(grain: 1));
        s.players[1].hand.addAll(bag(grain: 3, wool: 2));
        s.players[2].hand.addAll(bag(grain: 2));
        s = Engine.apply(s, PlayCharter(0, Charter.marketDay, first: Resource.grain));
        expect(s.players[0].hand[Resource.grain], 6);
        expect(s.players[1].hand[Resource.grain], 0);
        expect(s.players[1].hand[Resource.wool], 2);
        expect(s.players[2].hand[Resource.grain], 0);
      });

      test('roadwrights build two paths for free', () {
        var s = withCards({Charter.roadwrights: 1});
        s.players[0].hand.addAll(bag());
        s = Engine.apply(s, PlayCharter(0, Charter.roadwrights));
        expect(s.freePaths, 2);
        s = Engine.apply(s, PlacePath(0, Engine.legalPathSpots(s, 0).first));
        s = Engine.apply(s, PlacePath(0, Engine.legalPathSpots(s, 0).first));
        expect(s.freePaths, 0);
        expect(Engine.check(s, PlacePath(0, Engine.legalPathSpots(s, 0).first)), 'Not enough resources');
      });

      test('monuments are secret points that cannot be played', () {
        final s = withCards({Charter.monument: 2});
        expect(Engine.check(s, PlayCharter(0, Charter.monument)), 'Monuments count by themselves');
        expect(Engine.points(s, 0) - Engine.publicPoints(s, 0), 2);
      });
    });

    GameState rollSeven(GameState s) {
      for (var i = 0; i < 500; i++) {
        final r = Engine.apply(s.copy()..rngState = i, RollDice(s.current));
        final roll = r.lastRoll!;
        if (roll.$1 + roll.$2 == 7) return r;
      }
      throw StateError('no 7 found');
    }

    test('players over the limit choose which half to discard', () {
      var s = playSetup(Engine.newGame(names: ['A', 'B'], seed: 2));
      s.players[1].hand.addAll(bag(timber: 8, stone: 4));
      s = rollSeven(s);
      expect(s.phase, Phase.discard);
      expect(s.pendingDiscards, {1: 6});
      expect(Engine.check(s, DiscardCards(1, bag(timber: 5))), 'Discard exactly 6 cards');
      expect(Engine.check(s, DiscardCards(0, bag(timber: 1))), 'You do not need to discard');
      expect(Engine.check(s, MoveStorm(0, 0, null)), isNotNull);
      s = Engine.apply(s, DiscardCards(1, bag(stone: 4, timber: 2)));
      expect(s.players[1].hand[Resource.timber], 6);
      expect(s.players[1].hand[Resource.stone], 0);
      expect(s.phase, Phase.storm);
    });

    test('no discards needed goes straight to the storm', () {
      final s = rollSeven(playSetup(Engine.newGame(names: ['A', 'B'], seed: 2)));
      expect(s.phase, Phase.storm);
    });

    test('nine harbors sit on the coast, spaced apart', () {
      for (var seed = 0; seed < 50; seed++) {
        final b = Board.generate(seed);
        expect(b.harbors, hasLength(9));
        expect(b.harbors.where((h) => h.resource == null), hasLength(4));
        final coast = b.coastalEdges().toSet();
        expect(coast, hasLength(30));
        final used = <int>{};
        for (final h in b.harbors) {
          expect(coast.contains(h.edge), isTrue);
          final e = b.edges[h.edge];
          expect(used.add(e.a) && used.add(e.b), isTrue, reason: 'harbors share a corner (seed $seed)');
        }
        final back = Board.fromJson(jsonDecode(jsonEncode(b.toJson())) as Map<String, dynamic>);
        expect(back.harbors.map((h) => h.toJson()), b.harbors.map((h) => h.toJson()));
      }
    });

    test('harbors improve bank rates for their owners', () {
      var s = mainPhase(11, ['A', 'B']);
      final generic = s.board.harbors.firstWhere((h) => h.resource == null);
      final special = s.board.harbors.firstWhere((h) => h.resource == Resource.grain);
      s.buildings[s.board.edges[generic.edge].a] = const Building(0);
      expect(Engine.bankRate(s, 0, Resource.timber), 3);
      expect(Engine.bankRate(s, 1, Resource.timber), 4);
      s.buildings[s.board.edges[special.edge].b] = const Building(0);
      expect(Engine.bankRate(s, 0, Resource.grain), 2);
      expect(Engine.bankRate(s, 0, Resource.wool), 3);
      s.players[0].hand.addAll(bag(grain: 2, ember: 0));
      s = Engine.apply(s, BankTrade(0, Resource.grain, Resource.ember));
      expect(s.players[0].hand[Resource.grain], 0);
      expect(s.players[0].hand[Resource.ember], 1);
    });

    test('the bank has 19 of each and can run short', () {
      var s = playSetup(Engine.newGame(names: ['A', 'B'], seed: 2));
      // Hand out nearly all the bank's cards of one resource.
      final r = Resource.grain;
      s.players[1].hand[r] = Rules.bankSupply - 1 - s.players[0].hand[r]!;
      expect(Engine.bank(s)[r], 1);
      s.players[0].hand.addAll(bag(timber: 4));
      final s2 = Engine.apply(s.copy()..phase = Phase.main, BankTrade(0, Resource.timber, r));
      expect(Engine.bank(s2)[r], 0);
      expect(Engine.check(s2.copy()..players[0].hand[Resource.timber] = 4, BankTrade(0, Resource.timber, r)), 'The bank is out of Grain');
    });

    test('production is withheld when the bank cannot pay everyone', () {
      final s = playSetup(Engine.newGame(names: ['A', 'B', 'C'], seed: 2));
      // Find a roll whose producing tiles pay out to two or more players.
      for (var i = 0; i < 400; i++) {
        final t = s.copy()..rngState = i;
        final r = Engine.apply(t, RollDice(0));
        final sum = r.lastRoll!.$1 + r.lastRoll!.$2;
        if (sum == 7) continue;
        final owners = <Resource, Set<int>>{};
        for (final tile in t.board.tiles) {
          if (tile.token != sum || tile.id == t.stormTile) continue;
          for (final v in t.board.tileCorners[tile.id]) {
            final b = t.buildings[v];
            if (b != null) (owners[tile.terrain.produces!] ??= {}).add(b.owner);
          }
        }
        final contested = owners.entries.where((e) => e.value.length >= 2).map((e) => e.key).firstOrNull;
        if (contested == null) continue;
        // Drain the bank of that resource down to 1 card, then roll.
        final drained = t.copy();
        final outside = [
          for (var p = 0; p < 3; p++)
            if (!owners[contested]!.contains(p)) p,
        ];
        final holder = outside.isEmpty ? owners[contested]!.first : outside.first;
        drained.players[holder].hand[contested] = drained.players[holder].hand[contested]! + Engine.bank(drained)[contested]! - 1;
        final before = [for (final p in drained.players) p.hand[contested]!];
        final after = Engine.apply(drained, RollDice(0));
        for (final p in owners[contested]!) {
          expect(after.players[p].hand[contested], before[p], reason: 'nobody should be paid $contested');
        }
        return;
      }
      fail('no contested roll found');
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
        OfferTrade(2, bag(timber: 3, wool: 1), bag(), to: 1),
        AcceptTrade(1, 7),
        BuyCharter(2),
        PlayCharter(0, Charter.harvest, first: Resource.grain, second: Resource.ember),
        PlayCharter(1, Charter.warden),
        CancelTrade(0, 3),
        EndTurn(3),
      ];
      for (final a in actions) {
        expect(
          jsonEncode(GameAction.fromJson(jsonDecode(jsonEncode(a.toJson())) as Map<String, dynamic>).toJson()),
          jsonEncode(a.toJson()),
        );
      }
    });

    test('random bots can finish a game deterministically', () {
      String play(int seed) {
        final s = playBots(Engine.newGame(names: ['A', 'B', 'C'], seed: seed), maxSteps: 6000);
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
