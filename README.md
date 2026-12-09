# Hexhaven

An original hex-island settlement and trading board game for iPhone, built with Flutter.
2 to 4 players found hamlets, lay paths, raise keeps and trade their way to 10 points.

<p align="center">
  <img src="docs/screenshots/home.png" width="200">
  <img src="docs/screenshots/game.png" width="200">
  <img src="docs/screenshots/trade.png" width="200">
  <img src="docs/screenshots/offers.png" width="200">
  <img src="docs/screenshots/charters.png" width="200">
  <img src="docs/screenshots/handoff.png" width="200">
</p>

**Made for offline play, like on a plane:**

- **Pass & play** on one phone: no network at all.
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

| Piece | Cost | Points |
|---|---|---|
| Path | Timber + Stone | — |
| Hamlet | Timber + Stone + Wool + Grain | 1 |
| Keep (upgrade a hamlet) | 2 Grain + 3 Ember | 2 |
| Longest Path (5+) | — | 2 |

- **Setup:** each player founds two hamlets, each with a path, in snake order. Your second hamlet yields one card per touching tile.
- **Turn:** roll, collect (hamlets 1, keeps 2), then build and trade freely, then end your turn.
- **Storm (roll of 7):** anyone holding more than 9 cards loses half of them, taken from what they hold most. The roller then moves the storm, which blocks that tile, and raids a card from someone with a building there.
- **Trading:** the harbor trades 4:1, or 3:1 once you own a keep. With players, trade any cards for any cards. Offer a deal to one player or to everyone, and anyone can counter. While someone else is taking their turn, you can offer them a deal. Several offers can be open at once, and they close when the turn ends. One side may be empty, which makes the offer a gift or a request.
- **Charters (development cards):** buy one for Wool + Grain + Ember from a shuffled deck of 25. They stay hidden, and you can play one per turn but not on the turn you bought it.
  - Warden ×14: move the storm and raid. It can be played before rolling. The first player to play 3 takes the Grand Watch, worth +2 points, and keeps it until someone plays more.
  - Roadwrights ×2: build 2 free paths.
  - Bountiful Harvest ×2: take any 2 resources.
  - Market Day ×2: name a resource, and every other player who has one gives you one.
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
  net/
    transport.dart GameTransport interface, plus an in-memory LoopbackHub for tests.
    nearby_transport.dart  GameTransport over MultipeerConnectivity.
    session.dart   GameControllers: Local (pass & play), Host, Guest.
  ui/              Board painter, game screen, trade sheet, lobby screens.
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
- [ ] Harbors on the coast
- [x] Painted art style, animated dice, piece pop-in, glowing tiles when they produce
- [ ] App icon and sounds
- [ ] Online play
