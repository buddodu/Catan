import 'package:flutter_test/flutter_test.dart';
import 'package:hexhaven/engine/engine.dart';
import 'package:hexhaven/engine/state.dart';
import 'package:hexhaven/main.dart';
import 'package:hexhaven/net/session.dart';
import 'package:hexhaven/ui/board_painter.dart';
import 'package:hexhaven/ui/game_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('home screen offers the three ways to play', (tester) async {
    await tester.pumpWidget(const HexhavenApp());
    expect(find.text('Hexhaven'), findsOneWidget);
    expect(find.textContaining('Pass & play'), findsOneWidget);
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
}
