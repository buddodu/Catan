import 'package:flutter_test/flutter_test.dart';
import 'package:hexhaven/engine/actions.dart';
import 'package:hexhaven/engine/engine.dart';
import 'package:hexhaven/engine/state.dart';
import 'package:hexhaven/net/session.dart';
import 'package:hexhaven/net/transport.dart';

Future<void> settle() => Future<void>.delayed(Duration.zero);

void main() {
  test('host and guests stay in sync through setup', () async {
    final hub = LoopbackHub();
    final host = HostGameController(hub.hostTransport, 'Ada');
    final g1 = GuestGameController(hub.join('p1', 'Bo'));
    final g2 = GuestGameController(hub.join('p2', 'Cy'));
    await settle();
    expect(host.lobby, ['Ada', 'Bo', 'Cy']);
    await settle();
    expect(g2.lobby, ['Ada', 'Bo', 'Cy']);

    host.start(seed: 77);
    await settle();
    expect(g1.localSeats, {1});
    expect(g2.localSeats, {2});
    expect(g1.state!.version, host.state!.version);

    final controllers = <int, GameController>{0: host, 1: g1, 2: g2};
    while (host.state!.phase == Phase.setup) {
      final s = host.state!;
      final c = controllers[s.current]!;
      await c.submit(PlaceHamlet(s.current, Engine.legalHamletSpots(c.state!, s.current).first));
      await settle();
      await settle();
      final s2 = c.state!;
      await c.submit(PlacePath(s.current, Engine.legalPathSpots(s2, s.current).first));
      await settle();
      await settle();
    }
    expect(host.state!.phase, Phase.roll);
    expect(g1.state!.toJson(), host.state!.toJson());
    expect(g2.state!.toJson(), host.state!.toJson());
  });

  test('host rejects actions for someone else\'s seat', () async {
    final hub = LoopbackHub();
    final host = HostGameController(hub.hostTransport, 'Ada');
    final guestTransport = hub.join('p1', 'Bo');
    final g1 = GuestGameController(guestTransport);
    await settle();
    host.start(seed: 1);
    await settle();
    // Bypass the guest's local check and impersonate seat 0.
    await guestTransport.send('{"k":"act","action":{"type":"hamlet","p":0,"v":0}}');
    await settle();
    await settle();
    expect(g1.error, 'That is not your seat');
    expect(host.state!.buildings, isEmpty);
  });

  test('a dropped guest gets their seat back', () async {
    final hub = LoopbackHub();
    final host = HostGameController(hub.hostTransport, 'Ada');
    final t1 = hub.join('p1', 'Bo');
    GuestGameController(t1);
    await settle();
    host.start(seed: 1);
    await settle();
    await t1.close();
    await settle();
    expect(host.offlineSeats, {1});
    final back = GuestGameController(hub.join('p1b', 'Bo'));
    await settle();
    await settle();
    expect(host.offlineSeats, isEmpty);
    expect(back.localSeats, {1});
    expect(back.state, isNotNull);
  });
}
