import Flutter
import MultipeerConnectivity
import UIKit

/// Offline multiplayer over Apple's MultipeerConnectivity framework.
///
/// MultipeerConnectivity picks Bluetooth or peer-to-peer Wi-Fi by itself and
/// needs no internet or router, so it works on a plane with Bluetooth/Wi-Fi on
/// while in airplane mode.
///
/// Dart talks to this class over:
///  - MethodChannel "hexhaven_nearby": startHosting, startBrowsing, invite, send, stop
///  - EventChannel "hexhaven_nearby/events": maps with a "type" key
///    (found, lost, connecting, connected, disconnected, data, error)
public class HexhavenNearbyPlugin: NSObject, FlutterPlugin, FlutterStreamHandler {
  private static let serviceType = "hexhaven"

  private var sink: FlutterEventSink?
  private var myPeer: MCPeerID?
  private var session: MCSession?
  private var advertiser: MCNearbyServiceAdvertiser?
  private var browser: MCNearbyServiceBrowser?
  private var maxPeers = 3

  /// Stable string ids for peers so Dart never handles MCPeerID objects.
  /// Guarded by [lock]: MultipeerConnectivity calls delegates on background queues.
  private var peers: [String: MCPeerID] = [:]
  private let lock = NSLock()

  public static func register(with registrar: FlutterPluginRegistrar) {
    let instance = HexhavenNearbyPlugin()
    let methods = FlutterMethodChannel(name: "hexhaven_nearby", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(instance, channel: methods)
    let events = FlutterEventChannel(name: "hexhaven_nearby/events", binaryMessenger: registrar.messenger())
    events.setStreamHandler(instance)
  }

  // MARK: - FlutterStreamHandler

  public func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    sink = events
    return nil
  }

  public func onCancel(withArguments arguments: Any?) -> FlutterError? {
    sink = nil
    return nil
  }

  private func emit(_ event: [String: Any]) {
    DispatchQueue.main.async { [weak self] in self?.sink?(event) }
  }

  // MARK: - Methods

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "startHosting":
      stop()
      maxPeers = args["maxPeers"] as? Int ?? 3
      let peer = makeSession(name: args["name"] as? String ?? "Host")
      let ad = MCNearbyServiceAdvertiser(peer: peer, discoveryInfo: ["v": "1"], serviceType: Self.serviceType)
      ad.delegate = self
      ad.startAdvertisingPeer()
      advertiser = ad
      result(id(for: peer))
    case "startBrowsing":
      stop()
      let peer = makeSession(name: args["name"] as? String ?? "Player")
      let br = MCNearbyServiceBrowser(peer: peer, serviceType: Self.serviceType)
      br.delegate = self
      br.startBrowsingForPeers()
      browser = br
      result(id(for: peer))
    case "invite":
      guard let pid = args["peer"] as? String, let peer = peer(for: pid), let session = session, let browser = browser else {
        result(FlutterError(code: "no_peer", message: "That game is no longer nearby", details: nil))
        return
      }
      browser.invitePeer(peer, to: session, withContext: nil, timeout: 30)
      result(nil)
    case "send":
      guard let session = session, let text = args["data"] as? String, let data = text.data(using: .utf8) else {
        result(FlutterError(code: "not_connected", message: "Not connected", details: nil))
        return
      }
      var targets = session.connectedPeers
      if let pid = args["peer"] as? String {
        targets = peer(for: pid).map { [$0] } ?? []
      }
      if targets.isEmpty {
        result(nil)
        return
      }
      do {
        try session.send(data, toPeers: targets, with: .reliable)
        result(nil)
      } catch {
        result(FlutterError(code: "send_failed", message: error.localizedDescription, details: nil))
      }
    case "stopDiscovery":
      advertiser?.stopAdvertisingPeer()
      browser?.stopBrowsingForPeers()
      result(nil)
    case "stop":
      stop()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func makeSession(name: String) -> MCPeerID {
    // MCPeerID display names are limited to 63 UTF-8 bytes.
    var display = name.isEmpty ? "Player" : name
    while display.utf8.count > 63 { display.removeLast() }
    let peer = MCPeerID(displayName: display)
    let s = MCSession(peer: peer, securityIdentity: nil, encryptionPreference: .required)
    s.delegate = self
    session = s
    myPeer = peer
    return peer
  }

  private func stop() {
    advertiser?.stopAdvertisingPeer()
    advertiser = nil
    browser?.stopBrowsingForPeers()
    browser = nil
    session?.disconnect()
    session = nil
    lock.lock()
    peers.removeAll()
    lock.unlock()
  }

  private func peer(for key: String) -> MCPeerID? {
    lock.lock()
    defer { lock.unlock() }
    return peers[key]
  }

  private func id(for peer: MCPeerID) -> String {
    lock.lock()
    defer { lock.unlock() }
    if let existing = peers.first(where: { $0.value == peer }) { return existing.key }
    let key = UUID().uuidString
    peers[key] = peer
    return key
  }
}

// MARK: - Session

extension HexhavenNearbyPlugin: MCSessionDelegate {
  public func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
    let pid = id(for: peerID)
    switch state {
    case .connecting:
      emit(["type": "connecting", "peer": pid, "name": peerID.displayName])
    case .connected:
      emit(["type": "connected", "peer": pid, "name": peerID.displayName])
    case .notConnected:
      emit(["type": "disconnected", "peer": pid, "name": peerID.displayName])
    @unknown default:
      break
    }
  }

  public func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
    guard let text = String(data: data, encoding: .utf8) else { return }
    emit(["type": "data", "peer": id(for: peerID), "data": text])
  }

  public func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}

  public func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}

  public func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
}

// MARK: - Advertising (host)

extension HexhavenNearbyPlugin: MCNearbyServiceAdvertiserDelegate {
  public func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID, withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
    // The host auto-accepts players until the table is full.
    let full = (session?.connectedPeers.count ?? 0) >= maxPeers
    invitationHandler(!full, full ? nil : session)
  }

  public func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
    emit(["type": "error", "message": error.localizedDescription])
  }
}

// MARK: - Browsing (guest)

extension HexhavenNearbyPlugin: MCNearbyServiceBrowserDelegate {
  public func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
    emit(["type": "found", "peer": id(for: peerID), "name": peerID.displayName])
  }

  public func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
    emit(["type": "lost", "peer": id(for: peerID), "name": peerID.displayName])
  }

  public func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
    emit(["type": "error", "message": error.localizedDescription])
  }
}
