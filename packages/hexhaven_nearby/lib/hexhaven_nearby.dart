import 'dart:async';

import 'package:flutter/services.dart';

/// One event from the native nearby layer.
class NearbyEvent {
  NearbyEvent(this.type, {this.peer, this.name, this.data, this.message});

  factory NearbyEvent.fromMap(Map<Object?, Object?> m) => NearbyEvent(
        m['type'] as String,
        peer: m['peer'] as String?,
        name: m['name'] as String?,
        data: m['data'] as String?,
        message: m['message'] as String?,
      );

  /// found, lost, connecting, connected, disconnected, data, error
  final String type;
  final String? peer;
  final String? name;
  final String? data;
  final String? message;
}

/// Dart side of the MultipeerConnectivity bridge (iOS only).
class HexhavenNearby {
  static const _methods = MethodChannel('hexhaven_nearby');
  static const _events = EventChannel('hexhaven_nearby/events');

  static Stream<NearbyEvent>? _stream;

  static Stream<NearbyEvent> get events => _stream ??= _events
      .receiveBroadcastStream()
      .map((e) => NearbyEvent.fromMap(e as Map<Object?, Object?>))
      .asBroadcastStream();

  /// Advertise a game. Returns this device's peer id.
  static Future<String?> startHosting(String name, {int maxPeers = 3}) =>
      _methods.invokeMethod<String>('startHosting', {'name': name, 'maxPeers': maxPeers});

  /// Look for nearby games. Returns this device's peer id.
  static Future<String?> startBrowsing(String name) => _methods.invokeMethod<String>('startBrowsing', {'name': name});

  /// Ask to join the game advertised by [peer].
  static Future<void> invite(String peer) => _methods.invokeMethod('invite', {'peer': peer});

  /// Send text to one peer, or to every connected peer when [peer] is null.
  static Future<void> send(String data, {String? peer}) => _methods.invokeMethod('send', {'data': data, 'peer': peer});

  /// Stop advertising/browsing but keep the connected session.
  static Future<void> stopDiscovery() => _methods.invokeMethod('stopDiscovery');

  /// Leave the session entirely.
  static Future<void> stop() => _methods.invokeMethod('stop');
}
