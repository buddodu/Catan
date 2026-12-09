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
}
