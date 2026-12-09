import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hexhaven/engine/engine.dart';
import 'package:hexhaven/engine/state.dart';
import 'package:hexhaven/main.dart';
import 'package:hexhaven/net/save_store.dart';
import 'package:hexhaven/ui/home_screen.dart';
import 'package:hexhaven/net/session.dart';
import 'package:hexhaven/ui/board_painter.dart';
import 'package:hexhaven/ui/game_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('home screen offers the three ways to play', (tester) async {
    await tester.pumpWidget(const HexhavenApp());
    expect(find.text('Hexhaven'), findsOneWidget);
    expect(find.textContaining('Play on this phone'), findsOneWidget);
    expect(find.textContaining('Host a nearby game'), findsOneWidget);
    expect(find.textContaining('Join a nearby game'), findsOneWidget);
  });

  testWidgets('pass-and-play: tapping the board places pieces and hands off', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final c = LocalGameController(names: ['Ada', 'Bo'], seed: 21);
    await tester.pumpWidget(MaterialApp(home: GameScreen(controller: c)));
    await tester.pump();

    final paint = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is BoardPainter);
    // The board's size changes as the panel below it grows, so measure per tap.
    Offset at(Offset Function(BoardLayout) pick) {
      final rect = tester.getRect(paint);
      return rect.topLeft + pick(BoardLayout(c.state.board, rect.size));
    }

    final v = Engine.legalHamletSpots(c.state, 0).first;
    await tester.tapAt(at((l) => l.vertex(v)));
    await tester.pump();
    expect(c.state.buildings[v]?.owner, 0);

    final e = Engine.legalPathSpots(c.state, 0).first;
    await tester.tapAt(at((l) => l.edgeMid(e)));
    await tester.pump();
    expect(c.error, isNull);
    expect(c.state.paths[e], 0);
    expect(c.state.current, 1);
    expect(find.text("I'm ready"), findsOneWidget);
    await tester.tap(find.text("I'm ready"));
    await tester.pump();
    expect(find.text("I'm ready"), findsNothing);
    expect(c.state.phase, Phase.setup);
    c.dispose();
  });

  testWidgets('setup dialog lets seats be played by the computer', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: HomeScreen(animate: false)));
    await tester.tap(find.text('Play on this phone'));
    await tester.pumpAndSettle();
    expect(find.text('Who is playing?'), findsOneWidget);
    // Seat 1 is a person, seats 2 and 3 start as computer players.
    expect(find.widgetWithText(ChoiceChip, 'You'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'CPU'), findsNWidgets(2));
    await tester.tap(find.widgetWithText(ChoiceChip, 'You'));
    await tester.pump();
    expect(find.text('At least one seat needs a person.'), findsOneWidget);
  });

  testWidgets('a saved game shows a Continue card', (tester) async {
    final dir = Directory.systemTemp.createTempSync('hexhaven_home');
    addTearDown(() => dir.deleteSync(recursive: true));
    final store = SaveStore(directory: () async => dir);
    await tester.runAsync(() async {
      await store.save(
        SavedGame(
          state: Engine.newGame(names: ['Ada', 'Bo'], seed: 3),
          bots: {1},
          savedAt: DateTime(2026),
        ),
      );
    });
    await tester.runAsync(() async {
      await tester.pumpWidget(MaterialApp(home: HomeScreen(animate: false, store: store)));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    expect(find.text('Continue game'), findsOneWidget);
    expect(find.textContaining('Bo (CPU)'), findsOneWidget);
  });

  testWidgets('against the computer: no handoff, and undo takes back my move', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final c = LocalGameController(names: ['Ada', 'Cy'], seed: 21, bots: {1});
    await tester.pumpWidget(MaterialApp(home: GameScreen(controller: c)));
    await tester.pump();
    final paint = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is BoardPainter);
    Offset at(Offset Function(BoardLayout) pick) {
      final rect = tester.getRect(paint);
      return rect.topLeft + pick(BoardLayout(c.state.board, rect.size));
    }

    final v = Engine.legalHamletSpots(c.state, 0).first;
    await tester.tapAt(at((l) => l.vertex(v)));
    await tester.pump();
    expect(c.state.buildings[v]?.owner, 0);
    expect(find.byIcon(Icons.undo_rounded), findsOneWidget);
    await tester.tap(find.byIcon(Icons.undo_rounded));
    await tester.pump();
    expect(c.state.buildings.containsKey(v), isFalse);

    await tester.tapAt(at((l) => l.vertex(v)));
    await tester.pump();
    await tester.tapAt(at((l) => l.edgeMid(Engine.legalPathSpots(c.state, 0).first)));
    await tester.pump();
    expect(c.state.current, 1);
    // The computer places both of its openings, then it is Ada's turn again.
    for (var i = 0; i < 10 && c.state.current == 1; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(c.state.current, 0);
    expect(find.text("I'm ready"), findsNothing);
    expect(find.byIcon(Icons.smart_toy_rounded), findsOneWidget);
    c.dispose();
  });
}
