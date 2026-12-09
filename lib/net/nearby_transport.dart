import 'dart:async';

import 'package:hexhaven_nearby/hexhaven_nearby.dart';

import 'transport.dart';

/// [GameTransport] over Apple MultipeerConnectivity.
///
/// Works with no internet: devices find each other over Bluetooth and talk
/// over Bluetooth or peer-to-peer Wi-Fi.
class NearbyTransport implements GameTransport {
  NearbyTransport._() {
    _sub = HexhavenNearby.events.listen((e) {
      switch (e.type) {
        case 'connected':
          _controller.add(PeerJoined(e.peer!, e.name ?? 'Player'));
        case 'disconnected':
          _controller.add(PeerLeft(e.peer!));
        case 'data':
          _controller.add(PeerMessage(e.peer!, e.data!));
      }
    });
  }

  final _controller = StreamController<TransportEvent>.broadcast();
  late final StreamSubscription<NearbyEvent> _sub;

  static Future<NearbyTransport> host(String name) async {
    final t = NearbyTransport._();
    await HexhavenNearby.startHosting(name);
    return t;
  }

  /// Starts browsing. Use [HexhavenNearby.events] "found"/"lost" to list
  /// games, then [joinGame] to connect.
  static Future<NearbyTransport> browse(String name) async {
    final t = NearbyTransport._();
    await HexhavenNearby.startBrowsing(name);
    return t;
  }

  Future<void> joinGame(String peer) => HexhavenNearby.invite(peer);

  Future<void> stopDiscovery() => HexhavenNearby.stopDiscovery();

  @override
  Stream<TransportEvent> get events => _controller.stream;

  @override
  Future<void> send(String text, {String? peer}) => HexhavenNearby.send(text, peer: peer);

  @override
  Future<void> close() async {
    await _sub.cancel();
    await HexhavenNearby.stop();
    await _controller.close();
  }
}
