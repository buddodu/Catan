// Renders the main screens to PNG files for visual review.
//
//   flutter test screenshots/render_test.dart --update-goldens
//
// Output lands in screenshots/out/. These are not regression tests: fonts
// and anti-aliasing differ between machines, so the normal test run skips them.
@Tags(['screenshots'])
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hexhaven/engine/actions.dart';
import 'package:hexhaven/engine/engine.dart';
import 'package:hexhaven/engine/models.dart';
import 'package:hexhaven/engine/state.dart';
import 'package:hexhaven/net/session.dart';

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:hexhaven/ui/art/pieces.dart';
import 'package:hexhaven/ui/art/terrain_art.dart';
import 'package:hexhaven/ui/game_screen.dart';
import 'package:hexhaven/ui/home_screen.dart';
import 'package:hexhaven/ui/theme.dart';
import 'package:material_ui/material_ui.dart';

import '../test/support/bots.dart';

Future<void> _loadFonts() async {
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      loader.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
    }
    await loader.load();
  }

  await load('Nunito', ['assets/fonts/Nunito-400.ttf', 'assets/fonts/Nunito-600.ttf', 'assets/fonts/Nunito-800.ttf']);
  await load('Fraunces', ['assets/fonts/Fraunces-600.ttf', 'assets/fonts/Fraunces-800.ttf']);
  final root = Platform.environment['FLUTTER_ROOT'];
  await load('MaterialIcons', ['$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
}

Widget _app(Widget home) => MaterialApp(debugShowCheckedModeBanner: false, theme: hexhavenTheme(), home: home);

void main() {
  setUpAll(_loadFonts);

  Future<void> shoot(WidgetTester tester, String name) async {
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/$name.png'));
  }

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(393 * 2, 852 * 2);
    tester.view.devicePixelRatio = 2;
    tester.view.padding = const FakeViewPadding(top: 59 * 2, bottom: 34 * 2);
    addTearDown(tester.view.reset);
  }

  testWidgets('home', (tester) async {
    phone(tester);
    await tester.pumpWidget(_app(const HomeScreen(animate: false)));
    await tester.pump(const Duration(milliseconds: 100));
    await shoot(tester, '1_home');
  });

  testWidgets('setup', (tester) async {
    phone(tester);
    var s = Engine.newGame(names: ['Ada', 'Bo', 'Cy'], seed: 31);
    s = Engine.apply(s, PlaceHamlet(0, Engine.legalHamletSpots(s, 0)[20]));
    s = Engine.apply(s, PlacePath(0, Engine.legalPathSpots(s, 0).first));
    final c = LocalGameController.fromState(s);
    await tester.pumpWidget(_app(GameScreen(controller: c)));
    await tester.pump(const Duration(milliseconds: 500));
    await shoot(tester, '2_setup');
  });

  testWidgets('midgame', (tester) async {
    phone(tester);
    var s = playBots(Engine.newGame(names: ['Ada', 'Bo', 'Cy', 'Dee'], seed: 8), stopWhen: (s) => s.turn >= 42 && s.phase == Phase.main);
    s = s.copy()..players[s.current].hand.addAll(bag(timber: 3, stone: 2, wool: 1, grain: 2, ember: 3));
    final c = LocalGameController.fromState(s);
    await tester.pumpWidget(_app(GameScreen(controller: c)));
    await tester.pump(const Duration(milliseconds: 500));
    await shoot(tester, '3_midgame');
    await tester.tap(find.text('Path'));
    await tester.pump(const Duration(milliseconds: 300));
    await shoot(tester, '4_build_path');
  });

  testWidgets('small phone', (tester) async {
    // iPhone SE / mini class screen.
    tester.view.physicalSize = const Size(375 * 2, 667 * 2);
    tester.view.devicePixelRatio = 2;
    tester.view.padding = const FakeViewPadding(top: 20 * 2);
    addTearDown(tester.view.reset);
    var s = playBots(Engine.newGame(names: ['Ada', 'Bo', 'Cy', 'Dee'], seed: 8), stopWhen: (s) => s.turn >= 42 && s.phase == Phase.main);
    s = s.copy()..players[s.current].hand.addAll(bag(timber: 3, stone: 2, wool: 1, grain: 2, ember: 3));
    final c = LocalGameController.fromState(s);
    await tester.pumpWidget(_app(GameScreen(controller: c)));
    await tester.pump(const Duration(milliseconds: 500));
    await shoot(tester, '13_small_phone');
  });

  testWidgets('table setup', (tester) async {
    phone(tester);
    await tester.pumpWidget(_app(const HomeScreen(animate: false)));
    await tester.pump();
    await tester.tap(find.text('Play on this phone'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await shoot(tester, '11_table_setup');
  });

  testWidgets('versus computer', (tester) async {
    phone(tester);
    var s = playBots(Engine.newGame(names: ['Ada', 'Bo', 'Cy', 'Dee'], seed: 8), stopWhen: (s) => s.turn >= 42 && s.phase == Phase.main);
    final me = s.current;
    s = s.copy()..players[me].hand.addAll(bag(timber: 4, stone: 2, wool: 1, grain: 2, ember: 3));
    final c = LocalGameController.fromState(
      s,
      bots: {
        for (var i = 0; i < 4; i++)
          if (i != me) i,
      },
    );
    await tester.pumpWidget(_app(GameScreen(controller: c)));
    await c.submit(BankTrade(me, Resource.timber, Resource.wool));
    await tester.pump(const Duration(milliseconds: 500));
    await shoot(tester, '12_vs_computer');
    c.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('computer offers a trade', (tester) async {
    phone(tester);
    var s = playBots(Engine.newGame(names: ['Ada', 'Bo', 'Cy', 'Dee'], seed: 8), stopWhen: (s) => s.turn >= 42 && s.phase == Phase.main);
    final cpu = s.current, me = (cpu + 1) % 4;
    s = s.copy();
    s.players[cpu].hand.addAll(bag(timber: 3));
    s.players[me].hand.addAll(bag(stone: 2));
    s = Engine.apply(s, OfferTrade(cpu, bag(timber: 2), bag(stone: 1), to: me));
    final c = LocalGameController.fromState(
      s,
      bots: {
        for (var i = 0; i < 4; i++)
          if (i != me) i,
      },
    );
    await tester.pumpWidget(_app(GameScreen(controller: c)));
    await tester.pump(const Duration(milliseconds: 300));
    await shoot(tester, '14_cpu_offer');
    c.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('timers', (tester) async {
    phone(tester);
    var s = playBots(Engine.newGame(names: ['Ada', 'Bo', 'Cy'], seed: 8), stopWhen: (s) => s.turn >= 30 && s.phase == Phase.main);
    s = Engine.apply(s, ProposeTimers(s.current, 90, 30));
    final c = LocalGameController.fromState(s);
    await tester.pumpWidget(_app(GameScreen(controller: c)));
    await tester.pump(const Duration(milliseconds: 300));
    await shoot(tester, '15_timer_vote');
    for (var i = 0; i < 3 && c.state.timerProposal != null; i++) {
      await tester.tap(find.text('Accept'));
      await tester.pump(const Duration(milliseconds: 300));
    }
    await tester.pump(const Duration(seconds: 1));
    await shoot(tester, '16_timer_running');
    c.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('trade', (tester) async {
    phone(tester);
    var s = playBots(Engine.newGame(names: ['Ada', 'Bo', 'Cy'], seed: 8), stopWhen: (s) => s.turn >= 20 && s.phase == Phase.main);
    s = s.copy()..players[s.current].hand.addAll(bag(timber: 5, stone: 1, wool: 4, grain: 0, ember: 2));
    final c = LocalGameController.fromState(s);
    await tester.pumpWidget(_app(GameScreen(controller: c)));
    await tester.pump();
    await tester.tap(find.text('Trade'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    // Give 3 timber + 1 wool, ask for 2 ember, to Cy.
    final plus = find.byIcon(Icons.add_rounded);
    for (final (i, n) in [(0, 3), (4, 1), (9, 2)]) {
      for (var k = 0; k < n; k++) {
        await tester.tap(plus.at(i));
        await tester.pump();
      }
    }
    await tester.tap(find.widgetWithText(ChoiceChip, 'Cy'));
    await tester.pump(const Duration(milliseconds: 300));
    await shoot(tester, '5_trade');
    await tester.tap(find.text('Offer to Cy'));
    await tester.pump(const Duration(seconds: 1));
    final st = c.state;
    await c.submit(OfferTrade((st.current + 1) % 3, bag(), bag(grain: 1)));
    await c.submit(OfferTrade(st.current, bag(stone: 1), bag(), to: (st.current + 2) % 3));
    await tester.pump(const Duration(milliseconds: 500));
    await shoot(tester, '5b_offers');
  });

  testWidgets('charters', (tester) async {
    phone(tester);
    var s = playBots(Engine.newGame(names: ['Ada', 'Bo', 'Cy'], seed: 8), stopWhen: (s) => s.turn >= 20 && s.phase == Phase.main);
    s = s.copy();
    final me = s.players[s.current];
    me.charters.addAll({Charter.warden: 2, Charter.harvest: 1, Charter.marketDay: 1, Charter.monument: 1});
    me.freshCharters[Charter.roadwrights] = 1;
    me.hand.addAll(bag(wool: 1, grain: 2, ember: 1));
    final c = LocalGameController.fromState(s);
    await tester.pumpWidget(_app(GameScreen(controller: c)));
    await tester.pump(const Duration(milliseconds: 300));
    await shoot(tester, '9_cards_button');
    await tester.tap(find.text('Cards'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Bountiful Harvest'));
    await tester.pump(const Duration(milliseconds: 400));
    await shoot(tester, '10_charters');
  });

  testWidgets('handoff', (tester) async {
    phone(tester);
    final s = playSetup(Engine.newGame(names: ['Ada', 'Bo'], seed: 3));
    final c = LocalGameController.fromState(s);
    await tester.pumpWidget(_app(GameScreen(controller: c)));
    await tester.pump();
    await c.submit(RollDice(0));
    await tester.pump(const Duration(milliseconds: 400));
    await shoot(tester, '6_rolling');
    if (c.state.phase == Phase.storm) {
      final t = c.state.board.tiles.firstWhere((t) => t.id != c.state.stormTile).id;
      final v = Engine.stormVictims(c.state, t, 0);
      await c.submit(MoveStorm(0, t, v.isEmpty ? null : v.first));
    }
    await c.submit(EndTurn(0));
    await tester.pump(const Duration(milliseconds: 500));
    await shoot(tester, '7_handoff');
  });

  testWidgets('rules', (tester) async {
    phone(tester);
    await tester.pumpWidget(_app(const Scaffold(body: SizedBox())));
    showModalBottomSheet<void>(
      context: tester.element(find.byType(Scaffold)),
      isScrollControlled: true,
      builder: (_) => const RulesSheet(),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await shoot(tester, '8_rules');
  });

  testWidgets('app icon', (tester) async {
    tester.view.physicalSize = const Size(1024, 1024);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const RepaintBoundary(
        child: CustomPaint(size: Size(1024, 1024), painter: _IconPainter()),
      ),
    );
    await expectLater(find.byType(RepaintBoundary).first, matchesGoldenFile('out/icon.png'));
  });
}

/// The app icon: three tiles meeting at a corner, crowned by a keep.
class _IconPainter extends CustomPainter {
  const _IconPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(w * 0.5, w * 0.42),
          w * 0.75,
          [Palette.sea, Palette.seaDeep, const Color(0xFF06212C)],
          [0, 0.6, 1],
        ),
    );
    // Gentle swell lines in the sea.
    final swell = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.006
      ..color = const Color(0x22FFFFFF);
    for (var i = 0; i < 6; i++) {
      final y = w * (0.08 + i * 0.17);
      final path = Path()..moveTo(0, y);
      for (var x = 0.0; x <= w; x += w / 24) {
        path.lineTo(x, y + math.sin(x / w * math.pi * 6 + i) * w * 0.01);
      }
      canvas.drawPath(path, swell);
    }
    final h = w * 0.245;
    final v = Offset(w * 0.5, w * 0.5 + h * 0.25);
    final tiles = [
      (Terrain.fields, v + Offset(0, -h)),
      (Terrain.forest, v + Offset(h * math.cos(math.pi / 6), h * 0.5)),
      (Terrain.pasture, v + Offset(-h * math.cos(math.pi / 6), h * 0.5)),
    ];
    // A sandy shore under the cluster.
    for (final (_, c) in tiles) {
      canvas.drawCircle(
        c + Offset(0, h * 0.06),
        h * 0.98,
        Paint()
          ..color = const Color(0x40000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 24),
      );
    }
    for (final (i, (t, c)) in tiles.indexed) {
      canvas.save();
      canvas.translate(c.dx, c.dy);
      TerrainArt.paintTile(canvas, t, h * 0.96, 11 + i);
      canvas.restore();
    }
    Pieces.keep(canvas, v + Offset(0, -h * 0.05), h, Palette.players[0], scale: 1.5);
  }

  @override
  bool shouldRepaint(_IconPainter old) => false;
}
