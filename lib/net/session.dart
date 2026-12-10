import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../engine/actions.dart';
import '../engine/bot.dart';
import '../engine/engine.dart';
import '../engine/state.dart';
import 'save_store.dart';
import 'turn_clock.dart';
import 'transport.dart';

/// What the UI talks to, whatever the mode of play.
abstract class GameController extends ChangeNotifier {
  GameState? get state;

  /// Seats this device may act for. Pass-and-play: every seat.
  Set<int> get localSeats;

  /// Latest problem to show the player, cleared on the next success.
  String? get error;

  /// Names in the lobby before the game starts (networked play only).
  List<String> get lobby => const [];

  /// Seats whose device dropped off (networked play only).
  Set<int> get offlineSeats => const {};

  /// Seats the computer plays (local games only).
  Set<int> get botSeats => const {};

  Future<void> submit(GameAction action);

  /// Whether the last move on this device can be taken back.
  bool get canUndo => false;
  void undo() {}

  @override
  void dispose();
}

/// A game on one phone: pass-and-play between people, computer opponents,
/// or both. No network at all. Saves after every move and supports undo.
class LocalGameController extends GameController {
  LocalGameController({required List<String> names, int? seed, Set<int> bots = const {}, SaveStore? store})
    : this.fromState(
        Engine.newGame(names: names, seed: seed ?? Random().nextInt(1 << 31)),
        bots: bots,
        store: store,
      );

  /// Resume from a saved or prepared state.
  LocalGameController.fromState(
    GameState state, {
    Set<int> bots = const {},
    this.store,
    this.botDelay = const Duration(milliseconds: 650),
    this.offerPatience = const Duration(seconds: 30),
    TurnClock? clock,
  }) : _state = state,
       bots = Set.unmodifiable(bots),
       clock = clock ?? TurnClock() {
    _tick();
    _save();
    _scheduleBots();
  }

  /// Runs agreed turn and trade timers.
  final TurnClock clock;

  /// Sets deadlines for the agreed timers and wakes up when one passes.
  void _tick() {
    if (_disposed) return;
    _state = clock.stamp(_state);
    clock.arm(_state, (moves) {
      if (_disposed) return;
      for (final m in moves) {
        _apply(m, byBot: true);
      }
      if (moves.isEmpty) _tick();
    });
  }

  final Set<int> bots;
  final SaveStore? store;

  @override
  Set<int> get botSeats => bots;
  final Duration botDelay;

  /// How long a computer player waits for a person to answer its offer.
  final Duration offerPatience;

  GameState _state;
  String? _error;
  final List<GameState> _history = [];
  final Set<int> _answeredOffers = {};
  Timer? _botTimer;
  int _botMovesThisTurn = 0;
  final Set<int> _askedThisTurn = {};
  Timer? _patience;
  int? _patienceFor;
  bool _disposed = false;

  @override
  GameState get state => _state;

  /// The people at the table. Computer seats are played by this controller.
  @override
  Set<int> get localSeats => {
    for (var i = 0; i < _state.players.length; i++)
      if (!bots.contains(i)) i,
  };
  @override
  String? get error => _error;

  @override
  bool get canUndo => _history.isNotEmpty;

  @override
  void undo() {
    if (_history.isEmpty) return;
    _state = _history.removeLast();
    _error = null;
    _tick();
    _save();
    notifyListeners();
  }

  @override
  Future<void> submit(GameAction action) async => _apply(action, byBot: false);

  void _apply(GameAction action, {required bool byBot}) {
    final before = _state;
    try {
      _state = Engine.apply(_state, action);
      _error = null;
    } on RuleViolation catch (e) {
      if (!byBot) _error = e.message;
      if (!byBot) notifyListeners();
      return;
    }
    // Undo covers your own deliberate moves only: never dice, card draws,
    // raids, someone else's move, or anything across a turn change.
    final undoable =
        !byBot &&
        before.current == _state.current &&
        action is! RollDice &&
        action is! MoveStorm &&
        action is! BuyCharter &&
        action is! PlayCharter &&
        action is! DiscardCards &&
        action is! AcceptTrade &&
        action is! ProposeTimers &&
        action is! VoteTimers &&
        action is! EndTurn;
    if (undoable) {
      _history.add(before);
      if (_history.length > 30) _history.removeAt(0);
    } else {
      _history.clear();
    }
    if (_state.current != before.current) {
      _botMovesThisTurn = 0;
      _askedThisTurn.clear();
    }
    _tick();
    _save();
    notifyListeners();
    _scheduleBots();
  }

  void _save() {
    final st = store;
    if (st == null) return;
    if (_state.phase == Phase.finished) {
      st.clear();
    } else {
      st.save(SavedGame(state: _state, bots: bots, savedAt: DateTime.now()));
    }
  }

  void _scheduleBots() {
    if (bots.isEmpty || _disposed || _botTimer != null) return;
    _watchBotOffer();
    if (_nextBotMove() == null) return;
    _botTimer = Timer(botDelay, () {
      _botTimer = null;
      if (_disposed) return;
      final move = _nextBotMove();
      if (move == null) return;
      final (seat, action) = move;
      if (action is AcceptTrade) _answeredOffers.add(action.offerId);
      if (action is CancelTrade && action.player != _state.offers.firstWhere((o) => o.id == action.offerId).from) {
        _answeredOffers.add(action.offerId);
      }
      if (seat == _state.current) _botMovesThisTurn++;
      if (action is OfferTrade && action.to != null) _askedThisTurn.add(action.to!);
      _apply(action, byBot: true);
      _scheduleBots();
    });
  }

  /// A computer player's offer to a person stays open for [offerPatience],
  /// then it is withdrawn so the game never stalls.
  void _watchBotOffer() {
    final s = _state;
    final open = s.offers.where((o) => o.from == s.current && bots.contains(o.from) && o.to != null && !bots.contains(o.to)).firstOrNull;
    if (open == null || _patienceFor == open.id) return;
    _patience?.cancel();
    _patienceFor = open.id;
    _patience = Timer(offerPatience, () {
      _patience = null;
      if (_disposed || !_state.offers.any((o) => o.id == open.id)) return;
      _apply(CancelTrade(open.from, open.id), byBot: true);
    });
  }

  (int, GameAction)? _nextBotMove() {
    final s = _state;
    if (s.phase == Phase.finished) return null;
    // Discards and answers to offers can come from any bot; turns only from the current one.
    final order = [s.current, ...bots.where((b) => b != s.current)];
    for (final b in order) {
      if (!bots.contains(b)) continue;
      if (b == s.current && _botMovesThisTurn > 40 && s.phase == Phase.main) return (b, EndTurn(b));
      final a = Bot.decide(s, b, answeredOffers: _answeredOffers, askedThisTurn: b == s.current ? _askedThisTurn : null);
      if (a != null && Engine.check(s, a) == null) return (b, a);
    }
    return null;
  }

  @override
  void dispose() {
    _disposed = true;
    _botTimer?.cancel();
    _patience?.cancel();
    clock.cancel();
    super.dispose();
  }
}

// Wire protocol. Every message is one JSON object with a "k" kind:
//   guest -> host: {k: act, action}
//   host -> guest: {k: lobby, names}, {k: seat, seat}, {k: state, state}, {k: reject, reason}
// The host is authoritative: it validates every action with the engine and
// broadcasts the whole new state, so guests can never drift out of sync.

/// The device that hosts a networked game (seat 0).
class HostGameController extends GameController {
  HostGameController(this.transport, this.hostName, {TurnClock? clock}) : clock = clock ?? TurnClock() {
    _sub = transport.events.listen(_onEvent);
  }

  /// The host runs the agreed timers for everyone.
  final TurnClock clock;
  bool _closed = false;

  void _tick() {
    final s = _state;
    if (s == null || _closed) return;
    _state = clock.stamp(s);
    clock.arm(_state!, (moves) {
      if (_closed) return;
      for (final m in moves) {
        _apply(m, null, quiet: true);
      }
      if (moves.isEmpty) {
        _tick();
        _broadcastState();
        notifyListeners();
      }
    });
  }

  final GameTransport transport;
  final String hostName;
  late final StreamSubscription<TransportEvent> _sub;

  /// peer id -> display name, in join order.
  final Map<String, String> _peers = {};

  /// peer id -> seat, once the game starts.
  final Map<String, int> _seats = {};
  final Set<int> _offline = {};

  GameState? _state;
  String? _error;

  @override
  GameState? get state => _state;
  @override
  Set<int> get localSeats => const {0};
  @override
  String? get error => _error;
  @override
  List<String> get lobby => [hostName, ..._peers.values];
  @override
  Set<int> get offlineSeats => _offline;

  /// Test hook: replace the authoritative state and broadcast it.
  @visibleForTesting
  void debugReplaceState(GameState s) {
    _state = s;
    _broadcastState();
    notifyListeners();
  }

  bool get canStart => _state == null && _peers.isNotEmpty && _peers.length <= 3;

  void start({int? seed}) {
    if (!canStart) return;
    final ids = _peers.keys.toList();
    _state = Engine.newGame(names: lobby, seed: seed ?? Random().nextInt(1 << 31));
    _tick();
    for (var i = 0; i < ids.length; i++) {
      _seats[ids[i]] = i + 1;
      transport.send(jsonEncode({'k': 'seat', 'seat': i + 1}), peer: ids[i]);
    }
    _broadcastState();
    notifyListeners();
  }

  @override
  Future<void> submit(GameAction action) async => _apply(action, null);

  void _apply(GameAction action, String? fromPeer, {bool quiet = false}) {
    final s = _state;
    if (s == null) return;
    try {
      _state = Engine.apply(s, action);
      _tick();
      if (fromPeer == null && !quiet) _error = null;
      _broadcastState();
    } on RuleViolation catch (e) {
      if (quiet) {
        // A timed-out move that no longer applies: nothing to report.
      } else if (fromPeer == null) {
        _error = e.message;
      } else {
        transport.send(jsonEncode({'k': 'reject', 'reason': e.message}), peer: fromPeer);
      }
    }
    notifyListeners();
  }

  void _broadcastState() {
    if (_state != null) transport.send(jsonEncode({'k': 'state', 'state': _state!.toJson()}));
  }

  void _onEvent(TransportEvent e) {
    switch (e) {
      case PeerJoined(:final peer, :final name):
        if (_state == null) {
          _peers[peer] = name;
          transport.send(jsonEncode({'k': 'lobby', 'names': lobby}));
        } else {
          // A dropped player coming back (new peer id, same name) gets their seat back.
          final seat = [
            for (final i in _offline)
              if (_state!.players[i].name == name) i,
          ].firstOrNull;
          if (seat != null) {
            _offline.remove(seat);
            _seats[peer] = seat;
            transport.send(jsonEncode({'k': 'seat', 'seat': seat}), peer: peer);
            transport.send(jsonEncode({'k': 'state', 'state': _state!.toJson()}), peer: peer);
          }
        }
      case PeerLeft(:final peer):
        if (_state == null) {
          _peers.remove(peer);
          transport.send(jsonEncode({'k': 'lobby', 'names': lobby}));
        } else {
          final seat = _seats.remove(peer);
          if (seat != null) _offline.add(seat);
        }
      case PeerMessage(:final peer, :final text):
        final msg = jsonDecode(text) as Map<String, dynamic>;
        if (msg['k'] != 'act') return;
        final action = GameAction.fromJson((msg['action'] as Map).cast<String, dynamic>());
        if (_seats[peer] != action.player) {
          transport.send(jsonEncode({'k': 'reject', 'reason': 'That is not your seat'}), peer: peer);
          return;
        }
        _apply(action, peer);
        return;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _closed = true;
    clock.cancel();
    _sub.cancel();
    transport.close();
    super.dispose();
  }
}

/// A device that joined someone else's game.
class GuestGameController extends GameController {
  GuestGameController(this.transport) {
    _sub = transport.events.listen(_onEvent);
  }

  final GameTransport transport;
  late final StreamSubscription<TransportEvent> _sub;

  GameState? _state;
  int? _seat;
  String? _error;
  List<String> _lobby = const [];
  bool hostLost = false;

  @override
  GameState? get state => _state;
  @override
  Set<int> get localSeats => {?_seat};
  @override
  String? get error => _error;
  @override
  List<String> get lobby => _lobby;

  @override
  Future<void> submit(GameAction action) async {
    final s = _state;
    if (s == null) return;
    // Check locally first for instant feedback; the host has the final say.
    final problem = Engine.check(s, action);
    if (problem != null) {
      _error = problem;
      notifyListeners();
      return;
    }
    _error = null;
    await transport.send(jsonEncode({'k': 'act', 'action': action.toJson()}));
  }

  void _onEvent(TransportEvent e) {
    switch (e) {
      case PeerJoined():
        hostLost = false;
      case PeerLeft():
        hostLost = true;
      case PeerMessage(:final text):
        final msg = jsonDecode(text) as Map<String, dynamic>;
        switch (msg['k']) {
          case 'lobby':
            _lobby = (msg['names'] as List).cast<String>();
          case 'seat':
            _seat = msg['seat'] as int;
          case 'state':
            final next = GameState.fromJson((msg['state'] as Map).cast<String, dynamic>());
            if (_state == null || next.version >= _state!.version) _state = next;
          case 'reject':
            _error = msg['reason'] as String;
        }
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _sub.cancel();
    transport.close();
    super.dispose();
  }
}
