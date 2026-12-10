import 'dart:async';

import 'package:hexhaven_nearby/hexhaven_nearby.dart';
import 'package:material_ui/material_ui.dart';

import '../engine/actions.dart';
import '../net/nearby_transport.dart';
import '../net/session.dart';
import 'game_screen.dart';
import 'theme.dart';
import 'timer_settings.dart';
import 'widgets.dart';

Future<String?> _askName(BuildContext context, String title) {
  final ctl = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (_) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctl,
        autofocus: true,
        decoration: const InputDecoration(hintText: 'Your name'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () => Navigator.pop(context, ctl.text.trim().isEmpty ? 'Player' : ctl.text.trim()),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}

/// The host advertises a table and waits for 1-3 players to sit down.
class HostLobbyScreen extends StatefulWidget {
  const HostLobbyScreen({super.key});

  @override
  State<HostLobbyScreen> createState() => _HostLobbyScreenState();
}

class _HostLobbyScreenState extends State<HostLobbyScreen> {
  HostGameController? _host;
  NearbyTransport? _transport;
  String? _problem;
  int? _turn;
  int? _trade;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  Future<void> _open() async {
    final name = await _askName(context, 'Host a nearby game');
    if (name == null) {
      if (mounted) Navigator.pop(context);
      return;
    }
    try {
      _transport = await NearbyTransport.host(name);
      _host = HostGameController(_transport!, name)..addListener(_changed);
      setState(() {});
    } catch (e) {
      setState(() => _problem = 'Could not start hosting: $e');
    }
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    _host?.removeListener(_changed);
    _host?.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final host = _host!;
    await _transport!.stopDiscovery();
    host.start();
    if (_turn != null || _trade != null) await host.submit(ProposeTimers(0, _turn, _trade));
    if (!mounted) return;
    await Navigator.pushReplacement(context, MaterialPageRoute<void>(builder: (_) => _OwnedGame(controller: host)));
    _host = null; // now owned by the game route
  }

  @override
  Widget build(BuildContext context) {
    final host = _host;
    return Scaffold(
      appBar: AppBar(title: const Text('Your table')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: _problem != null
            ? Text(_problem!)
            : host == null
            ? const Center(child: CircularProgressIndicator())
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _Beacon(),
                  const SizedBox(height: 12),
                  const Text(
                    'Waiting for nearby players…',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: display, fontWeight: FontWeight.w800, fontSize: 20),
                  ),
                  const Text('Ask them to tap "Join a nearby game".', textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  for (var i = 0; i < host.lobby.length; i++)
                    ListTile(
                      leading: PlayerDot(color: Palette.players[i], size: 32),
                      title: Text(host.lobby[i], style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: i == 0 ? const Text('Host (you)') : null,
                    ),
                  const Spacer(),
                  TimerPicker(
                    turn: _turn,
                    trade: _trade,
                    onChanged: (t, d) => setState(() {
                      _turn = t;
                      _trade = d;
                    }),
                  ),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: host.canStart ? _start : null,
                    child: Text(host.canStart ? 'Start with ${host.lobby.length} players' : 'Need at least one more player'),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Lists nearby tables and joins one.
class JoinScreen extends StatefulWidget {
  const JoinScreen({super.key});

  @override
  State<JoinScreen> createState() => _JoinScreenState();
}

class _JoinScreenState extends State<JoinScreen> {
  NearbyTransport? _transport;
  GuestGameController? _guest;
  StreamSubscription<NearbyEvent>? _sub;
  final Map<String, String> _tables = {};
  String? _joining;
  bool _inGame = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  Future<void> _open() async {
    final name = await _askName(context, 'Join a nearby game');
    if (name == null) {
      if (mounted) Navigator.pop(context);
      return;
    }
    _sub = HexhavenNearby.events.listen((e) {
      if (e.type == 'found') _tables[e.peer!] = e.name ?? 'Table';
      if (e.type == 'lost') _tables.remove(e.peer);
      if (mounted) setState(() {});
    });
    _transport = await NearbyTransport.browse(name);
    _guest = GuestGameController(_transport!)..addListener(_changed);
    setState(() {});
  }

  void _changed() {
    final g = _guest;
    if (g != null && g.state != null && !_inGame) {
      _inGame = true;
      _sub?.cancel();
      g.removeListener(_changed);
      _guest = null; // ownership moves to the game route
      Navigator.pushReplacement(context, MaterialPageRoute<void>(builder: (_) => _OwnedGame(controller: g)));
      return;
    }
    setState(() {});
  }

  @override
  void dispose() {
    _sub?.cancel();
    _guest?.removeListener(_changed);
    _guest?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lobby = _guest?.lobby ?? const <String>[];
    return Scaffold(
      appBar: AppBar(title: const Text('Nearby tables')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: lobby.isNotEmpty
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Seated! Waiting for the host to start…'),
                  const SizedBox(height: 12),
                  for (var i = 0; i < lobby.length; i++)
                    ListTile(
                      leading: PlayerDot(color: Palette.players[i], size: 32),
                      title: Text(lobby[i]),
                    ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _Beacon(),
                  const SizedBox(height: 12),
                  const Text(
                    'Looking for tables nearby…',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: display, fontWeight: FontWeight.w800, fontSize: 20),
                  ),
                  const SizedBox(height: 12),
                  for (final t in _tables.entries)
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.table_restaurant_rounded, color: Palette.sea),
                        title: Text("${t.value}'s table", style: const TextStyle(fontWeight: FontWeight.w800)),
                        trailing: _joining == t.key ? const CircularProgressIndicator() : const Icon(Icons.chevron_right),
                        onTap: () async {
                          setState(() => _joining = t.key);
                          await _transport?.joinGame(t.key);
                        },
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

/// Game route that disposes its controller (and so the connection) on exit.
class _OwnedGame extends StatefulWidget {
  const _OwnedGame({required this.controller});
  final GameController controller;

  @override
  State<_OwnedGame> createState() => _OwnedGameState();
}

class _OwnedGameState extends State<_OwnedGame> {
  @override
  void dispose() {
    widget.controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GameScreen(controller: widget.controller);
}

/// Pulsing rings that show the phone is broadcasting or listening.
class _Beacon extends StatefulWidget {
  const _Beacon();

  @override
  State<_Beacon> createState() => _BeaconState();
}

class _BeaconState extends State<_Beacon> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat();

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 120,
    child: AnimatedBuilder(
      animation: _a,
      builder: (_, _) => Stack(
        alignment: Alignment.center,
        children: [
          for (var i = 0; i < 3; i++)
            Builder(
              builder: (_) {
                final t = (_a.value + i / 3) % 1;
                return Container(
                  width: 40 + t * 80,
                  height: 40 + t * 80,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Palette.sea.withValues(alpha: 1 - t), width: 3),
                  ),
                );
              },
            ),
          Container(
            width: 48,
            height: 48,
            decoration: const BoxDecoration(shape: BoxShape.circle, color: Palette.sea),
            child: const Icon(Icons.cell_tower_rounded, color: Colors.white),
          ),
        ],
      ),
    ),
  );
}
