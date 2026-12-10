import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hexhaven/engine/actions.dart';
import 'package:hexhaven/engine/bot.dart';
import 'package:hexhaven/engine/engine.dart';
import 'package:hexhaven/engine/models.dart';
import 'package:hexhaven/engine/state.dart';
import 'package:hexhaven/net/save_store.dart';
import 'package:hexhaven/net/session.dart';

/// Lets computer players act until it is a human's move (or the game ends).
GameState runBots(GameState s, Set<int> bots, {int maxSteps = 20000, bool offers = false, List<OfferTrade>? made}) {
  final answered = <int>{};
  final asked = <int>{};
  var turnMoves = 0;
  var turn = s.turn;
  for (var i = 0; i < maxSteps && s.phase != Phase.finished; i++) {
    GameAction? a;
    for (final b in [s.current, ...bots.where((b) => b != s.current)]) {
      if (!bots.contains(b)) continue;
      a = Bot.decide(s, b, answeredOffers: answered, askedThisTurn: offers && b == s.current ? asked : null);
      if (a != null) break;
    }
    if (a == null) return s;
    if (a is AcceptTrade) answered.add(a.offerId);
    final act = a;
    if (act is CancelTrade && s.offers.any((o) => o.id == act.offerId && o.from != act.player)) answered.add(act.offerId);
    if (a is OfferTrade) {
      asked.add(a.to!);
      made?.add(a);
    }
    if (s.turn != turn) {
      turn = s.turn;
      turnMoves = 0;
      asked.clear();
    }
    if (++turnMoves > 60) fail('bot stuck on turn ${s.turn}: ${a.toJson()}');
    final problem = Engine.check(s, a);
    expect(problem, isNull, reason: 'bot chose an illegal move ${a.toJson()}');
    s = Engine.apply(s, a);
  }
  return s;
}

void main() {
  test('four computer players finish games', () {
    for (final seed in [1, 2, 3, 4, 5]) {
      final s = runBots(Engine.newGame(names: ['A', 'B', 'C', 'D'], seed: seed), {0, 1, 2, 3});
      expect(s.phase, Phase.finished, reason: 'seed $seed stalled at turn ${s.turn}');
      expect(Engine.points(s, s.winner!), greaterThanOrEqualTo(Rules.victoryPoints));
      expect(s.turn, lessThan(250), reason: 'seed $seed took ${s.turn} turns');
    }
  });

  test('computer players trade with each other and still finish', () {
    final made = <OfferTrade>[];
    for (final seed in [1, 2, 3]) {
      final s = runBots(
        Engine.newGame(names: ['A', 'B', 'C', 'D'], seed: seed),
        {0, 1, 2, 3},
        offers: true,
        made: made,
      );
      expect(s.phase, Phase.finished, reason: 'seed $seed stalled at turn ${s.turn}');
    }
    expect(made, isNotEmpty);
    expect(made.every((o) => o.to != null && o.to != o.player), isTrue);
  });

  test('a bot one card short asks the player who holds it', () {
    var s = Engine.newGame(names: ['A', 'B', 'C'], seed: 4);
    while (!(s.phase == Phase.main && s.current == 0)) {
      s = Engine.apply(s, Bot.decide(s, s.phase == Phase.discard ? s.pendingDiscards.keys.first : s.current)!);
    }
    s = s.copy();
    // No room for a hamlet: the bot's goal is a path, and it lacks the brick.
    s.players[0].hand
      ..clear()
      ..addAll(bag(timber: 4));
    s.players[1].hand
      ..clear()
      ..addAll(bag());
    s.players[2].hand
      ..clear()
      ..addAll(bag(stone: 2, grain: 1));
    final a = Bot.decide(s, 0, askedThisTurn: {});
    expect(a, isA<OfferTrade>());
    final o = a! as OfferTrade;
    expect(o.to, 2);
    expect(o.want[Resource.stone], 1);
    expect(o.give[Resource.timber], greaterThan(0));
    // Asked twice already this turn: no more offers.
    expect(Bot.decide(s, 0, askedThisTurn: {1, 2}), isNot(isA<OfferTrade>()));
  });

  test('bots pick strong opening spots', () {
    var s = Engine.newGame(names: ['A', 'B'], seed: 9);
    s = Engine.apply(s, Bot.decide(s, 0)!);
    final v = s.buildings.keys.single;
    final all = Engine.legalHamletSpots(Engine.newGame(names: ['A', 'B'], seed: 9), 0);
    final best = all.map((x) => Bot.spotValue(s, 0, x)).reduce((a, b) => a > b ? a : b);
    expect(Bot.spotValue(s, 0, v), closeTo(best, 3));
  });

  test('bots answer offers addressed to them', () {
    var s = runBots(Engine.newGame(names: ['A', 'B'], seed: 4), {0, 1}, maxSteps: 1);
    s = Engine.newGame(names: ['A', 'B'], seed: 4);
    // Human (seat 0) gets to a main phase via bots playing for both, then offers.
    while (!(s.phase == Phase.main && s.current == 0)) {
      s = Engine.apply(s, Bot.decide(s, s.phase == Phase.discard ? s.pendingDiscards.keys.first : s.current)!);
    }
    s.players[0].hand.addAll(bag(timber: 0, stone: 0, wool: 0, grain: 0, ember: 1));
    s = Engine.apply(s, OfferTrade(0, bag(ember: 1), bag(), to: 1)); // a gift
    final a = Bot.decide(s, 1)!;
    expect(a, isA<AcceptTrade>());
  });

  group('local controller', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('hexhaven'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('saves every move and resumes', () async {
      final store = SaveStore(directory: () async => dir);
      final c = LocalGameController(names: ['Ada', 'Bo'], seed: 5, store: store);
      final v = Engine.legalHamletSpots(c.state, 0).first;
      await c.submit(PlaceHamlet(0, v));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final saved = await store.load();
      expect(saved, isNotNull);
      expect(jsonEncode(saved!.state.toJson()), jsonEncode(c.state.toJson()));
      expect(saved.bots, isEmpty);
      c.dispose();
    });

    test('undo takes back your own building but not dice', () async {
      final c = LocalGameController(names: ['Ada', 'Bo'], seed: 5);
      final v = Engine.legalHamletSpots(c.state, 0).first;
      await c.submit(PlaceHamlet(0, v));
      expect(c.canUndo, isTrue);
      c.undo();
      expect(c.state.buildings, isEmpty);
      expect(c.canUndo, isFalse);
      await c.submit(PlaceHamlet(0, v));
      await c.submit(PlacePath(0, Engine.legalPathSpots(c.state, 0).first));
      expect(c.canUndo, isFalse, reason: 'the turn passed to Bo');
      c.dispose();
    });

    test('a computer offer waits for the person, then is withdrawn', () async {
      var s = Engine.newGame(names: ['Ada', 'CPU'], seed: 4);
      while (!(s.phase == Phase.main && s.current == 1)) {
        final p = s.phase == Phase.discard ? s.pendingDiscards.keys.first : s.current;
        s = Engine.apply(s, Bot.decide(s, p)!);
      }
      s = s.copy();
      s.players[1].hand
        ..clear()
        ..addAll(bag(timber: 4));
      s.players[0].hand
        ..clear()
        ..addAll(bag(stone: 1));
      final c = LocalGameController.fromState(s, bots: {1}, botDelay: Duration.zero, offerPatience: const Duration(milliseconds: 60));
      for (var i = 0; i < 20 && c.state.offers.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
      expect(c.state.offers.single.to, 0);
      final id = c.state.offers.single.id;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(c.state.offers.single.id, id, reason: 'still waiting for Ada');
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(c.state.offers.where((o) => o.id == id), isEmpty, reason: 'withdrawn after its patience ran out');
      c.dispose();
    });

    test('accepting a computer offer swaps the cards', () async {
      var s = Engine.newGame(names: ['Ada', 'CPU'], seed: 4);
      while (!(s.phase == Phase.main && s.current == 1)) {
        final p = s.phase == Phase.discard ? s.pendingDiscards.keys.first : s.current;
        s = Engine.apply(s, Bot.decide(s, p)!);
      }
      s = s.copy();
      s.players[1].hand
        ..clear()
        ..addAll(bag(timber: 4));
      s.players[0].hand
        ..clear()
        ..addAll(bag(stone: 1));
      final c = LocalGameController.fromState(s, bots: {1}, botDelay: const Duration(milliseconds: 1));
      for (var i = 0; i < 20 && c.state.offers.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
      final o = c.state.offers.single;
      await c.submit(AcceptTrade(0, o.id));
      expect(c.state.players[0].hand[Resource.timber], o.give[Resource.timber]);
      expect(c.state.players[0].hand[Resource.stone], 0);
      c.dispose();
    });

    test('computer seats play themselves', () async {
      final c = LocalGameController.fromState(
        Engine.newGame(names: ['Ada', 'CPU'], seed: 3),
        bots: {1},
        botDelay: Duration.zero,
      );
      expect(c.localSeats, {0});
      await c.submit(PlaceHamlet(0, Engine.legalHamletSpots(c.state, 0).first));
      await c.submit(PlacePath(0, Engine.legalPathSpots(c.state, 0).first));
      for (var i = 0; i < 20 && c.state.current == 1; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      // The bot placed both of its hamlets (snake order) and handed back to Ada.
      expect(c.state.buildings.values.where((b) => b.owner == 1), hasLength(2));
      expect(c.state.current, 0);
      c.dispose();
    });
  });
}
