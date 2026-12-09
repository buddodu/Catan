import 'package:material_ui/material_ui.dart';

import '../engine/models.dart';
import '../net/session.dart';
import 'game_screen.dart';
import 'nearby_screens.dart';
import 'theme.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Palette.sea,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('⬢', textAlign: TextAlign.center, style: TextStyle(fontSize: 64, color: Palette.sand)),
              const Text('Hexhaven',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 44, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 1)),
              Text('Settle the island. Trade. Outbuild your rivals.',
                  textAlign: TextAlign.center, style: TextStyle(color: Colors.white.withValues(alpha: 0.8))),
              const SizedBox(height: 40),
              _bigButton(context, '📱  Pass & play on this phone', () => _startLocal(context)),
              _bigButton(context, '📡  Host a nearby game', () => Navigator.push(
                  context, MaterialPageRoute<void>(builder: (_) => const HostLobbyScreen()))),
              _bigButton(context, '🔎  Join a nearby game', () => Navigator.push(
                  context, MaterialPageRoute<void>(builder: (_) => const JoinScreen()))),
              const SizedBox(height: 12),
              Text('Nearby games work without internet. In airplane mode, turn Bluetooth and Wi-Fi back on.',
                  textAlign: TextAlign.center, style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 12)),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () => showModalBottomSheet<void>(context: context, isScrollControlled: true, builder: (_) => const _Rules()),
                child: const Text('How to play', style: TextStyle(color: Colors.white)),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _bigButton(BuildContext context, String label, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Palette.parchment,
            foregroundColor: Palette.ink,
            minimumSize: const Size.fromHeight(58),
            textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          ),
          onPressed: onTap,
          child: Text(label),
        ),
      );

  Future<void> _startLocal(BuildContext context) async {
    final names = await showDialog<List<String>>(context: context, builder: (_) => const _PlayerSetupDialog());
    if (names == null || !context.mounted) return;
    final controller = LocalGameController(names: names);
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => GameScreen(controller: controller)));
    controller.dispose();
  }
}

class _PlayerSetupDialog extends StatefulWidget {
  const _PlayerSetupDialog();

  @override
  State<_PlayerSetupDialog> createState() => _PlayerSetupDialogState();
}

class _PlayerSetupDialogState extends State<_PlayerSetupDialog> {
  final _names = [
    TextEditingController(text: 'Player 1'),
    TextEditingController(text: 'Player 2'),
    TextEditingController(text: 'Player 3'),
  ];

  @override
  void dispose() {
    for (final n in _names) {
      n.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Who is playing?'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < _names.length; i++)
          Row(children: [
            CircleAvatar(radius: 10, backgroundColor: Palette.players[i]),
            const SizedBox(width: 10),
            Expanded(child: TextField(controller: _names[i])),
            if (_names.length > 2)
              IconButton(onPressed: () => setState(() => _names.removeAt(i).dispose()), icon: const Icon(Icons.remove_circle_outline)),
          ]),
        if (_names.length < 4)
          TextButton.icon(
            onPressed: () => setState(() => _names.add(TextEditingController(text: 'Player ${_names.length + 1}'))),
            icon: const Icon(Icons.add),
            label: const Text('Add player'),
          ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () => Navigator.pop(context, [
            for (var i = 0; i < _names.length; i++) _names[i].text.trim().isEmpty ? 'Player ${i + 1}' : _names[i].text.trim(),
          ]),
          child: const Text('Start'),
        ),
      ],
    );
  }
}

class _Rules extends StatelessWidget {
  const _Rules();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Text('''How to play Hexhaven

Goal: be first to ${Rules.victoryPoints} points.
• Hamlet = ${Rules.hamletPoints} point, Keep = ${Rules.keepPoints} points.
• Longest Path (at least ${Rules.longestPathMinimum} connected paths) = ${Rules.longestPathPoints} points.

Setup: each player founds two hamlets, each with a path. The order snakes (1-2-3-3-2-1). Your second hamlet gives you one card from each tile it touches.

Your turn:
1. Roll the dice. Every tile showing that number yields its resource to each hamlet (1 card) and keep (2 cards) on its corners.
2. Build and trade as much as you like.
3. End your turn.

Costs:
• Path: 🪵 Timber + 🪨 Stone
• Hamlet: 🪵 + 🪨 + 🧶 Wool + 🌾 Grain (at least two sides from any building, and on one of your paths)
• Keep (upgrade a hamlet): 🌾🌾 + 🔥🔥🔥 Ember

A roll of 7 brings the storm ⛈️: anyone holding more than ${Rules.stormHandLimit} cards loses half (the cards they hold most of). Then you move the storm to any tile, and it stops that tile producing. You also raid one card from a player with a building there.

Trading: the harbor trades ${Rules.bankRate}:1, or ${Rules.keepBankRate}:1 once you own a keep. You can also offer a trade to other players, and anyone who has the cards may accept.
'''),
      ),
    );
  }
}
