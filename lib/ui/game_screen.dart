import 'package:material_ui/material_ui.dart';

import '../engine/actions.dart';
import '../engine/engine.dart';
import '../engine/models.dart';
import '../engine/state.dart';
import '../net/session.dart';
import 'board_painter.dart';
import 'theme.dart';
import 'trade_sheet.dart';

enum BuildMode { none, path, hamlet, keep }

class GameScreen extends StatefulWidget {
  const GameScreen({super.key, required this.controller});
  final GameController controller;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);
  BuildMode _mode = BuildMode.none;
  int? _handoffShownFor;
  bool _handoffPending = false;
  bool _winShown = false;

  GameController get c => widget.controller;
  bool get _passAndPlay => c.localSeats.length > 1;

  @override
  void initState() {
    super.initState();
    c.addListener(_onChange);
    _handoffShownFor = c.state?.current;
  }

  @override
  void dispose() {
    c.removeListener(_onChange);
    _pulse.dispose();
    super.dispose();
  }

  void _onChange() {
    final s = c.state;
    if (s == null) return;
    if (_passAndPlay && s.current != _handoffShownFor && s.phase != Phase.finished) {
      _handoffPending = true;
      _handoffShownFor = s.current;
      _mode = BuildMode.none;
    }
    if (s.phase == Phase.finished && !_winShown) {
      _winShown = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _showWinner(s));
    }
    setState(() {});
  }

  /// The seat whose controls are shown on this device right now.
  int get _seat {
    final s = c.state!;
    if (_passAndPlay) return s.current;
    return c.localSeats.first;
  }

  bool get _myTurn => c.state!.current == _seat && c.localSeats.contains(_seat);

  BuildMode get _effectiveMode {
    final s = c.state!;
    if (!_myTurn) return BuildMode.none;
    if (s.phase == Phase.setup) return s.setupPendingVertex == null ? BuildMode.hamlet : BuildMode.path;
    if (s.phase != Phase.main) return BuildMode.none;
    return _mode;
  }

  Highlights _highlights() {
    final s = c.state!;
    if (_myTurn && s.phase == Phase.storm) {
      return Highlights(tiles: [for (final t in s.board.tiles) if (t.id != s.stormTile) t.id]);
    }
    return switch (_effectiveMode) {
      BuildMode.hamlet => Highlights(vertices: Engine.legalHamletSpots(s, _seat)),
      BuildMode.path => Highlights(edges: Engine.legalPathSpots(s, _seat)),
      BuildMode.keep => Highlights(vertices: Engine.legalKeepSpots(s, _seat)),
      BuildMode.none => const Highlights(),
    };
  }

  Future<void> _onTap(Offset pos, Size size) async {
    final s = c.state!;
    final l = BoardLayout(s.board, size);
    final h = _highlights();
    if (h.tiles.isNotEmpty) {
      final t = l.nearest(h.tiles, l.tile, pos, reach: 0.9);
      if (t == null) return;
      final victims = Engine.stormVictims(s, t, _seat);
      int? victim;
      if (victims.length == 1) victim = victims.first;
      if (victims.length > 1) {
        victim = await showModalBottomSheet<int>(
          context: context,
          builder: (_) => SafeArea(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const ListTile(title: Text('Raid whom?', style: TextStyle(fontWeight: FontWeight.bold))),
              for (final v in victims)
                ListTile(
                  leading: CircleAvatar(backgroundColor: Palette.players[s.players[v].color]),
                  title: Text(s.players[v].name),
                  subtitle: Text('${bagTotal(s.players[v].hand)} cards'),
                  onTap: () => Navigator.pop(context, v),
                ),
            ]),
          ),
        );
        if (victim == null) return;
      }
      await c.submit(MoveStorm(_seat, t, victim));
      return;
    }
    switch (_effectiveMode) {
      case BuildMode.hamlet:
        final v = l.nearest(h.vertices, l.vertex, pos);
        if (v != null) await c.submit(PlaceHamlet(_seat, v));
      case BuildMode.path:
        final e = l.nearest(h.edges, l.edgeMid, pos);
        if (e != null) await c.submit(PlacePath(_seat, e));
      case BuildMode.keep:
        final v = l.nearest(h.vertices, l.vertex, pos);
        if (v != null) await c.submit(UpgradeKeep(_seat, v));
      case BuildMode.none:
        break;
    }
    if (c.error == null && s.phase == Phase.main) setState(() => _mode = BuildMode.none);
  }

  void _showWinner(GameState s) {
    final w = s.players[s.winner!];
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('🏆 ${w.name} wins!'),
        content: Text([
          for (var i = 0; i < s.players.length; i++) '${s.players[i].name}: ${Engine.points(s, i)} points',
        ].join('\n')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context)
              ..pop()
              ..pop(),
            child: const Text('Back to menu'),
          ),
        ],
      ),
    );
  }

  Future<bool> _confirmLeave() async {
    return await showDialog<bool>(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('Leave this game?'),
            content: Text(_passAndPlay ? 'The game will be lost.' : 'You will be disconnected from the table.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Stay')),
              FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Leave')),
            ],
          ),
        ) ??
        false;
  }

  @override
  Widget build(BuildContext context) {
    final s = c.state;
    if (s == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmLeave() && context.mounted) Navigator.pop(context);
      },
      child: Scaffold(
        backgroundColor: Palette.sea,
        body: SafeArea(
          child: Stack(children: [
            Column(children: [
              _PlayersBar(state: s, offline: c.offlineSeats, onBack: () async {
                if (await _confirmLeave() && context.mounted) Navigator.pop(context);
              }),
              Expanded(child: _board(s)),
              _ControlPanel(
                state: s,
                seat: _seat,
                myTurn: _myTurn,
                mode: _mode,
                error: c.error,
                controller: c,
                onMode: (m) => setState(() => _mode = _mode == m ? BuildMode.none : m),
              ),
            ]),
            if (_handoffPending) _handoff(s),
          ]),
        ),
      ),
    );
  }

  Widget _board(GameState s) {
    return LayoutBuilder(builder: (context, box) {
      final size = Size(box.maxWidth, box.maxHeight);
      return InteractiveViewer(
        maxScale: 3,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) => _onTap(d.localPosition, size),
          child: AnimatedBuilder(
            animation: _pulse,
            builder: (_, _) => CustomPaint(size: size, painter: BoardPainter(s, _highlights(), _pulse.value)),
          ),
        ),
      );
    });
  }

  Widget _handoff(GameState s) {
    final p = s.players[s.current];
    return Positioned.fill(
      child: Container(
        color: Palette.seaDeep,
        alignment: Alignment.center,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          CircleAvatar(radius: 36, backgroundColor: Palette.players[p.color]),
          const SizedBox(height: 16),
          Text('Pass the phone to', style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 18)),
          Text(p.name, style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.bold)),
          const SizedBox(height: 24),
          FilledButton(onPressed: () => setState(() => _handoffPending = false), child: const Text("I'm ready")),
        ]),
      ),
    );
  }
}

class _PlayersBar extends StatelessWidget {
  const _PlayersBar({required this.state, required this.offline, required this.onBack});
  final GameState state;
  final Set<int> offline;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 8, 4),
      child: Row(children: [
        IconButton(onPressed: onBack, icon: const Icon(Icons.close, color: Colors.white)),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (var i = 0; i < state.players.length; i++)
                Container(
                  margin: const EdgeInsets.only(right: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: i == state.current ? Colors.white : Colors.white.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Palette.players[state.players[i].color], width: 3),
                  ),
                  child: Text(
                    '${state.players[i].name}  ★${Engine.points(state, i)}  🂠${bagTotal(state.players[i].hand)}'
                    '${state.longestPathHolder == i ? '  🛤️' : ''}${offline.contains(i) ? '  ⚠️' : ''}',
                    style: TextStyle(
                      fontWeight: i == state.current ? FontWeight.bold : FontWeight.normal,
                      color: i == state.current ? Palette.ink : Colors.white,
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _ControlPanel extends StatelessWidget {
  const _ControlPanel({
    required this.state,
    required this.seat,
    required this.myTurn,
    required this.mode,
    required this.error,
    required this.controller,
    required this.onMode,
  });

  final GameState state;
  final int seat;
  final bool myTurn;
  final BuildMode mode;
  final String? error;
  final GameController controller;
  final ValueChanged<BuildMode> onMode;

  String get _status {
    final s = state;
    final name = s.currentPlayer.name;
    if (s.phase == Phase.finished) return '${s.players[s.winner!].name} won!';
    if (!myTurn) {
      return switch (s.phase) {
        Phase.setup => 'Waiting for $name to settle…',
        Phase.roll => 'Waiting for $name to roll…',
        Phase.storm => '$name is steering the storm…',
        _ => "$name's turn",
      };
    }
    return switch (s.phase) {
      Phase.setup => s.setupPendingVertex == null ? '$name: found a hamlet (tap a glowing corner)' : '$name: lay a path from it',
      Phase.roll => '$name: roll the dice',
      Phase.storm => 'A storm! Tap a tile to send it there',
      Phase.main => switch (mode) {
          BuildMode.path => 'Tap a glowing side to build a path',
          BuildMode.hamlet => 'Tap a glowing corner to found a hamlet',
          BuildMode.keep => 'Tap one of your hamlets to raise a keep',
          BuildMode.none => '$name: build, trade, or end your turn',
        },
      Phase.finished => '',
    };
  }

  @override
  Widget build(BuildContext context) {
    final s = state;
    final hand = s.players[seat].hand;
    final roll = s.lastRoll;
    final offer = s.offer;
    return Container(
      decoration: const BoxDecoration(
        color: Palette.parchment,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          if (roll != null) Text('🎲 ${roll.$1}+${roll.$2}=${roll.$1 + roll.$2}  ', style: const TextStyle(fontWeight: FontWeight.bold)),
          Expanded(child: Text(_status, maxLines: 2, overflow: TextOverflow.ellipsis)),
        ]),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(error!, style: const TextStyle(color: Color(0xFFC0392B), fontWeight: FontWeight.w600)),
          ),
        if (s.log.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(s.log.last, style: TextStyle(color: Palette.ink.withValues(alpha: 0.6), fontSize: 12)),
          ),
        if (offer != null) _OfferBanner(state: s, seat: seat, controller: controller),
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          for (final r in Resource.values)
            Expanded(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 2),
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(
                  color: Palette.resource(r).withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(children: [
                  Text(Palette.resourceGlyph(r), style: const TextStyle(fontSize: 18)),
                  Text('${hand[r]}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  Text(r.label, style: const TextStyle(fontSize: 10)),
                ]),
              ),
            ),
        ]),
        const SizedBox(height: 8),
        if (myTurn && s.phase == Phase.roll)
          FilledButton.icon(
            onPressed: () => controller.submit(RollDice(seat)),
            icon: const Text('🎲'),
            label: const Text('Roll dice'),
          ),
        if (myTurn && s.phase == Phase.main)
          Row(children: [
            _modeButton('Path', '🪵🪨', BuildMode.path, Rules.pathCost),
            _modeButton('Hamlet', '🪵🪨🧶🌾', BuildMode.hamlet, Rules.hamletCost),
            _modeButton('Keep', '🌾×2 🔥×3', BuildMode.keep, Rules.keepCost),
            const SizedBox(width: 4),
            IconButton.filledTonal(
              tooltip: 'Trade',
              onPressed: () => showTradeSheet(context, controller, s, seat),
              icon: const Icon(Icons.swap_horiz),
            ),
            const SizedBox(width: 4),
            FilledButton(onPressed: () => controller.submit(EndTurn(seat)), child: const Text('End')),
          ]),
      ]),
    );
  }

  Widget _modeButton(String label, String cost, BuildMode m, ResourceBag price) {
    final affordable = bagCovers(state.players[seat].hand, price);
    final selected = mode == m;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
            backgroundColor: selected ? Palette.sea.withValues(alpha: 0.18) : null,
            side: BorderSide(color: selected ? Palette.sea : Colors.black26, width: selected ? 2 : 1),
          ),
          onPressed: affordable ? () => onMode(m) : null,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
            Text(cost, style: const TextStyle(fontSize: 9)),
          ]),
        ),
      ),
    );
  }
}

class _OfferBanner extends StatelessWidget {
  const _OfferBanner({required this.state, required this.seat, required this.controller});
  final GameState state;
  final int seat;
  final GameController controller;

  String _describe(ResourceBag b) =>
      [for (final r in Resource.values) if (b[r]! > 0) '${b[r]} ${Palette.resourceGlyph(r)}'].join(' ');

  @override
  Widget build(BuildContext context) {
    final o = state.offer!;
    final from = state.players[o.from];
    // Who on this device could accept: in pass-and-play, anyone but the offerer.
    final takers = [
      for (var i = 0; i < state.players.length; i++)
        if (i != o.from && controller.localSeats.contains(i) && bagCovers(state.players[i].hand, o.want)) i,
    ];
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(color: Palette.sand, borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${from.name} offers ${_describe(o.give)}  for  ${_describe(o.want)}',
            style: const TextStyle(fontWeight: FontWeight.w600)),
        Wrap(spacing: 6, children: [
          for (final t in takers)
            FilledButton.tonal(
              onPressed: () => controller.submit(AcceptTrade(t)),
              child: Text(controller.localSeats.length > 1 ? '${state.players[t].name} accepts' : 'Accept'),
            ),
          if (controller.localSeats.contains(o.from))
            TextButton(onPressed: () => controller.submit(CancelTrade(o.from)), child: const Text('Withdraw')),
        ]),
      ]),
    );
  }
}
