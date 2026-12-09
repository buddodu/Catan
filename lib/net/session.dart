import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../engine/actions.dart';
import '../engine/engine.dart';
import '../engine/state.dart';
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

  Future<void> submit(GameAction action);

  @override
  void dispose();
}

/// Pass-and-play: everybody shares one phone. No network at all.
class LocalGameController extends GameController {
  LocalGameController({required List<String> names, int? seed})
    : _state = Engine.newGame(names: names, seed: seed ?? Random().nextInt(1 << 31));

  /// Resume from a saved or prepared state.
  LocalGameController.fromState(GameState state) : _state = state;

  GameState _state;
  String? _error;

  @override
  GameState get state => _state;
  @override
  Set<int> get localSeats => {for (var i = 0; i < _state.players.length; i++) i};
  @override
  String? get error => _error;

  @override
  Future<void> submit(GameAction action) async {
    try {
      _state = Engine.apply(_state, action);
      _error = null;
    } on RuleViolation catch (e) {
      _error = e.message;
    }
    notifyListeners();
  }
}

// Wire protocol. Every message is one JSON object with a "k" kind:
//   guest -> host: {k: act, action}
//   host -> guest: {k: lobby, names}, {k: seat, seat}, {k: state, state}, {k: reject, reason}
// The host is authoritative: it validates every action with the engine and
// broadcasts the whole new state, so guests can never drift out of sync.

/// The device that hosts a networked game (seat 0).
class HostGameController extends GameController {
  HostGameController(this.transport, this.hostName) {
    _sub = transport.events.listen(_onEvent);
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
    for (var i = 0; i < ids.length; i++) {
      _seats[ids[i]] = i + 1;
      transport.send(jsonEncode({'k': 'seat', 'seat': i + 1}), peer: ids[i]);
    }
    _broadcastState();
    notifyListeners();
  }

  @override
  Future<void> submit(GameAction action) async => _apply(action, null);

  void _apply(GameAction action, String? fromPeer) {
    final s = _state;
    if (s == null) return;
    try {
      _state = Engine.apply(s, action);
      if (fromPeer == null) _error = null;
      _broadcastState();
    } on RuleViolation catch (e) {
      if (fromPeer == null) {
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
