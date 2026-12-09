import 'dart:async';

import 'package:hexhaven_nearby/hexhaven_nearby.dart';
import 'package:material_ui/material_ui.dart';

import '../net/nearby_transport.dart';
import '../net/session.dart';
import 'game_screen.dart';
import 'theme.dart';

Future<String?> _askName(BuildContext context, String title) {
  final ctl = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (_) => AlertDialog(
      title: Text(title),
      content: TextField(controller: ctl, autofocus: true, decoration: const InputDecoration(hintText: 'Your name')),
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
                : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const Text('Waiting for nearby players. Ask them to tap "Join a nearby game".'),
                    const SizedBox(height: 16),
                    for (var i = 0; i < host.lobby.length; i++)
                      ListTile(
                        leading: CircleAvatar(backgroundColor: Palette.players[i]),
                        title: Text(host.lobby[i]),
                        subtitle: i == 0 ? const Text('Host (you)') : null,
                      ),
                    const Spacer(),
                    FilledButton(
                      onPressed: host.canStart ? _start : null,
                      child: Text(host.canStart ? 'Start with ${host.lobby.length} players' : 'Need at least one more player'),
                    ),
                  ]),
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
            ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('Seated! Waiting for the host to start…'),
                const SizedBox(height: 12),
                for (var i = 0; i < lobby.length; i++)
                  ListTile(leading: CircleAvatar(backgroundColor: Palette.players[i]), title: Text(lobby[i])),
              ])
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('Looking for tables nearby…'),
                const SizedBox(height: 8),
                const LinearProgressIndicator(),
                const SizedBox(height: 12),
                for (final t in _tables.entries)
                  Card(
                    child: ListTile(
                      title: Text("${t.value}'s table"),
                      trailing: _joining == t.key ? const CircularProgressIndicator() : const Icon(Icons.chevron_right),
                      onTap: () async {
                        setState(() => _joining = t.key);
                        await _transport?.joinGame(t.key);
                      },
                    ),
                  ),
              ]),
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
