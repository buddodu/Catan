import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hexhaven/engine/actions.dart';
import 'package:hexhaven/engine/bot.dart';
import 'package:hexhaven/engine/engine.dart';
import 'package:hexhaven/engine/models.dart';
import 'package:hexhaven/engine/state.dart';
import 'package:hexhaven/net/session.dart';
import 'package:hexhaven/net/turn_clock.dart';
import 'package:hexhaven/ui/game_screen.dart';
import 'package:material_ui/material_ui.dart';

GameState toMain(GameState s, int who) {
  while (!(s.phase == Phase.roll && s.current == who)) {
    final p = s.phase == Phase.discard ? s.pendingDiscards.keys.first : s.current;
    s = Engine.apply(s, Bot.decide(s, p)!);
  }
  return s;
}

void main() {
  test('timers apply only once everyone accepts', () {
    var s = Engine.newGame(names: ['Ada', 'Bo', 'Cy'], seed: 2);
    s = Engine.apply(s, const ProposeTimers(0, 90, 30));
    expect(s.timers.isOff, isTrue);
    expect(s.timerProposal!.accepted, {0});
    s = Engine.apply(s, const VoteTimers(1, true));
    expect(s.timers.isOff, isTrue, reason: 'Cy has not answered');
    final declined = Engine.apply(s, const VoteTimers(2, false));
    expect(declined.timerProposal, isNull);
    expect(declined.timers.isOff, isTrue);
    s = Engine.apply(s, const VoteTimers(2, true));
    expect(s.timers, const TimerRules(turnSeconds: 90, tradeSeconds: 30));
    expect(s.timerProposal, isNull);
    // Survives a save and a trip over the network.
    final back = GameState.fromJson(jsonDecode(jsonEncode(s.toJson())) as Map<String, dynamic>);
    expect(back.timers, s.timers);
    expect(Engine.check(s, const ProposeTimers(1, 5, null)), isNotNull, reason: 'too short');
  });

  test('deadlines restart each turn and cover open offers', () {
    var s = toMain(Engine.newGame(names: ['Ada', 'Bo'], seed: 3), 0);
    s = s.copy()..timers = const TimerRules(turnSeconds: 60, tradeSeconds: 20);
    s = Engine.stampDeadlines(s, 1000);
    expect(s.turnDeadline, 61000);
    expect(identical(Engine.stampDeadlines(s, 5000), s), isTrue, reason: 'same turn, same deadline');
    s = Engine.apply(s, const RollDice(0));
    if (s.phase == Phase.main) {
      s.players[0].hand[Resource.timber] = 1;
      s = Engine.apply(s, OfferTrade(0, bag(timber: 1), bag(), to: 1));
      s = Engine.stampDeadlines(s, 2000);
      expect(s.turnDeadline, 61000);
      expect(s.offerDeadlines.values.single, 22000);
      expect(TurnClock.dueMoves(s, 30000).whereType<CancelTrade>(), hasLength(1));
      s = Engine.apply(s, const EndTurn(0));
      s = Engine.stampDeadlines(s, 70000);
      expect(s.turnDeadline, 130000);
      expect(s.offerDeadlines, isEmpty);
    }
  });

  test('when time runs out the turn is finished for the player', () {
    final s = toMain(Engine.newGame(names: ['Ada', 'Bo'], seed: 3), 0);
    final moves = TurnClock.finishTurn(s);
    expect(moves.first, isA<RollDice>());
    expect(moves.last, isA<EndTurn>());
    var after = s;
    for (final m in moves) {
      after = Engine.apply(after, m);
    }
    expect(after.current, 1);

    final setup = Engine.newGame(names: ['Ada', 'Bo'], seed: 3);
    final placed = TurnClock.finishTurn(setup);
    expect(placed.map((m) => m.runtimeType), [PlaceHamlet, PlacePath]);
  });

  test('computer players accept timers and the clock ends a late turn', () async {
    var t = 0;
    final clock = TurnClock(now: () => t += 31000); // every look at the clock is 31 s later
    final s = toMain(Engine.newGame(names: ['Ada', 'CPU'], seed: 3), 0);
    final c = LocalGameController.fromState(s, bots: {1}, botDelay: const Duration(hours: 1), clock: clock);
    await c.submit(const ProposeTimers(0, 30, null));
    for (var i = 0; i < 50 && c.state.timers.isOff; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    // The bot's vote is scheduled with its (long) move delay; vote for it directly.
    if (c.state.timers.isOff) await c.submit(const VoteTimers(1, true));
    expect(c.state.timers.turnSeconds, 30);
    for (var i = 0; i < 50 && c.state.current == 0; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    expect(c.state.current, 1, reason: "Ada's time ran out");
    c.dispose();
  });

  testWidgets('people on this phone are asked to accept timers', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final c = LocalGameController(names: ['Ada', 'Bo'], seed: 21);
    await c.submit(const ProposeTimers(0, 90, null));
    await tester.pumpWidget(MaterialApp(home: GameScreen(controller: c)));
    await tester.pump();
    expect(find.text('Bo, play with timers?'), findsOneWidget);
    await tester.tap(find.text('Accept'));
    await tester.pump();
    expect(c.state.timers.turnSeconds, 90);
    expect(find.byIcon(Icons.timer_rounded), findsOneWidget);
    c.dispose();
  });
}
