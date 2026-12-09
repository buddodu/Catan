import 'dart:async';

/// Something that happened on the wire.
sealed class TransportEvent {
  const TransportEvent(this.peer);
  final String peer;
}

class PeerJoined extends TransportEvent {
  const PeerJoined(super.peer, this.name);
  final String name;
}

class PeerLeft extends TransportEvent {
  const PeerLeft(super.peer);
}

class PeerMessage extends TransportEvent {
  const PeerMessage(super.peer, this.text);
  final String text;
}

/// A connection to the other devices in one game.
///
/// Implementations: [LoopbackHub] (tests), NearbyTransport
/// (MultipeerConnectivity: Bluetooth + peer Wi-Fi). An online transport
/// (Firebase or a relay server) can be added later behind the same interface.
abstract class GameTransport {
  Stream<TransportEvent> get events;

  /// Sends to one peer, or to everybody when [peer] is null.
  Future<void> send(String text, {String? peer});

  Future<void> close();
}

/// In-memory star network: one host endpoint and any number of guests.
/// Used by tests, and handy for trying the host/guest flow on one device.
class LoopbackHub {
  final host = _LoopbackEndpoint('host');
  final Map<String, _LoopbackEndpoint> _guests = {};

  GameTransport get hostTransport => host..hub = this;

  GameTransport join(String peerId, String name) {
    final g = _LoopbackEndpoint(peerId)..hub = this;
    _guests[peerId] = g;
    scheduleMicrotask(() {
      host._controller.add(PeerJoined(peerId, name));
      g._controller.add(PeerJoined('host', 'Host'));
    });
    return g;
  }

  void _deliver(_LoopbackEndpoint from, String text, String? to) {
    scheduleMicrotask(() {
      if (from == host) {
        for (final g in _guests.values) {
          if (to == null || to == g.id) g._controller.add(PeerMessage('host', text));
        }
      } else {
        host._controller.add(PeerMessage(from.id, text));
      }
    });
  }
}

class _LoopbackEndpoint implements GameTransport {
  _LoopbackEndpoint(this.id);
  final String id;
  late LoopbackHub hub;
  final _controller = StreamController<TransportEvent>.broadcast();

  @override
  Stream<TransportEvent> get events => _controller.stream;

  @override
  Future<void> send(String text, {String? peer}) async => hub._deliver(this, text, peer);

  @override
  Future<void> close() async {
    if (this != hub.host) {
      hub._guests.remove(id);
      scheduleMicrotask(() => hub.host._controller.add(PeerLeft(id)));
    }
    await _controller.close();
  }
}
