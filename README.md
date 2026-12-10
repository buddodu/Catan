# Hexhaven

An original hex-island settlement and trading board game for iPhone, built with Flutter.
2 to 4 players found hamlets, lay paths, raise keeps and trade their way to 10 points.

<p align="center">
  <img src="docs/screenshots/icon.png" width="120">
</p>

<p align="center">
  <img src="docs/screenshots/home.png" width="200">
  <img src="docs/screenshots/game.png" width="200">
  <img src="docs/screenshots/trade.png" width="200">
  <img src="docs/screenshots/offers.png" width="200">
  <img src="docs/screenshots/charters.png" width="200">
  <img src="docs/screenshots/handoff.png" width="200">
  <img src="docs/screenshots/table_setup.png" width="200">
  <img src="docs/screenshots/vs_computer.png" width="200">
</p>

**Made for offline play, like on a plane:**

- **Play on one phone:** pass & play between people, against computer opponents, or a mix. No network at all.
  The game saves after every move, so you can close the app mid-flight and pick it up with **Continue game**.
  Changed your mind? **Undo** takes back your own moves until you roll, draw or trade with someone.
- **Nearby play** between iPhones over Apple MultipeerConnectivity, which uses Bluetooth and peer-to-peer Wi-Fi.
  It needs no internet or router. In airplane mode, switch Bluetooth and Wi-Fi back on (iOS allows this in flight).

Online play over the internet is planned behind the same transport interface (see Architecture).

## Run it

Requirements: macOS with Xcode, Flutter 3.50 or newer (stable), and an iPhone or the iOS Simulator.

```sh
flutter pub get
flutter run            # pick your iPhone or a simulator
flutter test           # engine, networking and UI tests
```

Nearby play needs two real iPhones (the simulator has no Bluetooth). The first time, iOS asks for
"Local Network" and Bluetooth permission. Allow both on every phone.

To install on your own iPhone, open `ios/Runner.xcworkspace` in Xcode. Set **Signing & Capabilities → Team** to your
Apple ID, and change the bundle id if `com.hexhaven.hexhaven` is taken. Then run.

### Screenshots

All art is painted in code (`lib/ui/art/`): terrain illustrations, pieces, tokens, dice and resource icons. There are
no image assets to manage. To re-render the screens above after a visual change:

```sh
flutter test screenshots/render_test.dart --update-goldens --run-skipped   # writes screenshots/out/*.png
```

Fonts: Fraunces (headings) and Nunito (text), both under the SIL Open Font License (`assets/fonts/`).

## How to play

Resources: **Timber** from forests, **Brick** from clay hills, **Wool** from pastures, **Grain** from fields, **Ore** from mountains.

| Piece | Cost | Points |
|---|---|---|
| Path | Timber + Brick | — |
| Hamlet | Timber + Brick + Wool + Grain | 1 |
| Keep (upgrade a hamlet) | 2 Grain + 3 Ore | 2 |
| Longest Path (5+) | — | 2 |

- **Setup:** each player founds two hamlets, each with a path, in snake order. Your second hamlet yields one card per touching tile.
- **Turn:** roll, collect (hamlets 1, keeps 2), then build and trade freely, then end your turn.
- **Storm (roll of 7):** anyone holding more than 9 cards chooses half of them (rounded down) to give up. The roller then moves the storm, which blocks that tile, and raids a card from someone with a building there.
- **Bank:** 19 cards of each resource. When the bank can't pay everyone owed a resource, nobody gets it (a single claimant takes what's left).
- **Harbors:** nine on the coast. The bank trades 4:1; a hamlet or keep on a 3:1 harbor trades any resource at 3:1, and on a 2:1 harbor trades that harbor's resource at 2:1.
- **Trading with players:** With players, trade any cards for any cards. Offer a deal to one player or to everyone, and anyone can counter. While someone else is taking their turn, you can offer them a deal. Several offers can be open at once, and they close when the turn ends. One side may be empty, which makes the offer a gift or a request.
- **Timers (optional):** set a turn timer and a trade timer when you set up the table, or later from the settings button in game. New timers apply only once every player accepts (computer players always do). When a turn runs out, the game rolls if needed, settles the storm and ends the turn; trade offers close when their time is up.
- **Charters (development cards):** buy one for Wool + Grain + Ore from a shuffled deck of 25. They stay hidden, and you can play one per turn but not on the turn you bought it.
  - Warden ×14: move the storm and raid. It can be played before rolling. The first player to play 3 takes the Grand Watch, worth +2 points, and keeps it until someone plays more.
  - Roadwrights ×2: build 2 free paths.
  - Bountiful Harvest ×2: take any 2 resources.
  - Market Day ×2: name a resource, and every other player gives you all of theirs.
  - Monument ×5: a secret +1 point.
- Hamlets need two sides of space from any building. 6s and 8s are never placed next to each other.

## Architecture

```
lib/
  engine/          Pure Dart rules engine. No Flutter imports, fully deterministic.
    rng.dart       Own PRNG (mulberry32) so every device rolls the same dice.
    board.dart     Hex geometry (axial coords → shared vertex/edge graph) and seeded board generation.
    models.dart    Resources, terrain, costs and rule constants.
    state.dart     Serializable GameState (JSON).
    actions.dart   Serializable player actions.
    engine.dart    Engine.apply(state, action) → new state, or a RuleViolation.
    bot.dart       Computer opponent: picks a legal action from the state alone.
  net/
    transport.dart GameTransport interface, plus an in-memory LoopbackHub for tests.
    nearby_transport.dart  GameTransport over MultipeerConnectivity.
    session.dart   GameControllers: Local (pass & play, bots, undo), Host, Guest.
    save_store.dart  Saves the local game after every move (atomic write).
  ui/              Board painter, game screen, trade sheet, lobby screens.
    sfx.dart       Sound effects and haptics (sounds respect the silent switch).
assets/sounds/     Sound effects, synthesized by tool/make_sounds.py.
packages/
  hexhaven_nearby/ Local Flutter plugin: Swift MultipeerConnectivity bridge.
```

**Networking model.** The host's phone is the authority. Guests send actions. The host validates each one with the
engine and broadcasts the full new state, so devices cannot drift apart. A guest who drops and rejoins with the same
name gets their seat back. Each state carries a version number, and guests ignore stale ones.

**Adding online play** means writing one more `GameTransport`, for example Firebase/Firestore or a small WebSocket
relay. The engine, the controllers and the UI stay unchanged.

## Status

- [x] Rules engine with tests (setup, production, storm, building, trading, longest path, victory)
- [x] Pass & play with a hand-off screen between turns
- [x] Nearby host/join over MultipeerConnectivity
- [x] Charters (development cards)
- [x] Harbors, a limited bank, and choosing your own discards
- [x] Computer opponents, save & resume, undo
- [x] Painted art style, animated dice, piece pop-in, glowing tiles when they produce
- [x] App icon (painted in code, see the `app icon` scene in screenshots/render_test.dart), sounds and haptics
- [ ] First build on a real iPhone (needs a Mac with Xcode)
- [ ] Online play
