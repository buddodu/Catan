import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../engine/actions.dart';
import '../engine/engine.dart';
import '../engine/models.dart';
import '../engine/state.dart';
import '../net/session.dart';
import 'board_painter.dart';
import 'charters_sheet.dart';
import 'sfx.dart';
import 'theme.dart';
import 'timer_settings.dart';
import 'trade_sheet.dart';
import 'widgets.dart';

enum BuildMode { none, path, hamlet, keep }

class GameScreen extends StatefulWidget {
  const GameScreen({super.key, required this.controller});
  final GameController controller;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with TickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))
    ..repeat(reverse: true);
  late final AnimationController _fx = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100), value: 1);
  BoardEffects _effects = const BoardEffects();
  GameState? _prev;
  BuildMode _mode = BuildMode.none;

  /// The person whose hand is showing. In pass-and-play this follows the
  /// current player, and stays on the last person while the computer moves.
  late int _viewer;
  bool _handoffPending = false;
  bool _winShown = false;
  Timer? _second;

  GameController get c => widget.controller;
  bool get _passAndPlay => c.localSeats.length > 1;

  @override
  void initState() {
    super.initState();
    c.addListener(_onChange);
    // Redraw countdowns once a second while timers run.
    _second = Timer.periodic(const Duration(seconds: 1), (_) {
      final s = c.state;
      if (mounted && s != null && (s.turnDeadline != null || s.offerDeadlines.isNotEmpty)) setState(() {});
    });
    final s = c.state;
    _viewer = s != null && c.localSeats.contains(s.current) ? s.current : (c.localSeats.isEmpty ? 0 : c.localSeats.first);
    _prev = c.state;
  }

  @override
  void dispose() {
    c.removeListener(_onChange);
    _second?.cancel();
    _pulse.dispose();
    _fx.dispose();
    super.dispose();
  }

  void _onChange() {
    final s = c.state;
    if (s == null) return;
    _diffEffects(_prev, s);
    _sound(_prev, s);
    _prev = s;
    if (c.localSeats.contains(s.current) && s.current != _viewer) {
      if (_passAndPlay && s.phase != Phase.finished) _handoffPending = true;
      _viewer = s.current;
      _mode = BuildMode.none;
    }
    if (s.phase == Phase.finished && !_winShown) {
      _winShown = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _showWinner(s));
    }
    setState(() {});
  }

  void _sound(GameState? before, GameState after) {
    if (before == null || identical(before, after)) return;
    final sound = Sfx.soundFor(before, after, mine: (p) => c.localSeats.contains(p) && !_passAndPlay);
    if (sound == null) return;
    Sfx.instance.play(sound);
    final roll = after.lastRoll;
    if (sound == Sound.dice && roll != null && roll.$1 + roll.$2 == 7) {
      Sfx.instance.play(Sound.storm, delay: const Duration(milliseconds: 450));
    }
  }

  void _diffEffects(GameState? before, GameState after) {
    if (before == null || identical(before, after)) return;
    final freshV = {
      for (final e in after.buildings.entries)
        if (before.buildings[e.key]?.isKeep != e.value.isKeep) e.key,
    };
    final freshE = {
      for (final e in after.paths.keys)
        if (!before.paths.containsKey(e)) e,
    };
    final rolled = after.lastRoll != null && after.turn == before.turn && before.phase == Phase.roll && after.phase != Phase.roll;
    final sum = rolled ? after.lastRoll!.$1 + after.lastRoll!.$2 : 0;
    final producing = {
      if (rolled && sum != 7)
        for (final t in after.board.tiles)
          if (t.token == sum && t.id != after.stormTile) t.id,
    };
    if (freshV.isEmpty && freshE.isEmpty && producing.isEmpty) return;
    _effects = BoardEffects(freshVertices: freshV, freshEdges: freshE, producing: producing);
    _fx.forward(from: 0);
  }

  /// The seat whose controls are shown on this device right now.
  int get _seat => _passAndPlay ? _viewer : c.localSeats.first;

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
      return Highlights(
        tiles: [
          for (final t in s.board.tiles)
            if (t.id != s.stormTile) t.id,
        ],
      );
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
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Who will the storm raid?', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                for (final v in victims)
                  ListTile(
                    leading: PlayerDot(color: Palette.players[s.players[v].color], size: 32),
                    title: Text(s.players[v].name, style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text('${bagTotal(s.players[v].hand)} cards in hand'),
                    onTap: () => Navigator.pop(context, v),
                  ),
                const SizedBox(height: 12),
              ],
            ),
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
    final ranking = [for (var i = 0; i < s.players.length; i++) i]..sort((a, b) => Engine.points(s, b).compareTo(Engine.points(s, a)));
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        icon: const Icon(Icons.emoji_events_rounded, color: Palette.gold, size: 56),
        title: Text('${s.players[s.winner!].name} rules the island!', textAlign: TextAlign.center),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final i in ranking)
              ListTile(
                dense: true,
                leading: PlayerDot(color: Palette.players[s.players[i].color]),
                title: Text(s.players[i].name, style: const TextStyle(fontWeight: FontWeight.w700)),
                trailing: Text(
                  '${Engine.points(s, i)}',
                  style: const TextStyle(fontFamily: display, fontWeight: FontWeight.w800, fontSize: 20),
                ),
              ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context)
              ..pop()
              ..pop(),
            child: const Text('Back to harbor'),
          ),
        ],
      ),
    );
  }

  void _undo() {
    HapticFeedback.selectionClick();
    setState(() => _mode = BuildMode.none);
    c.undo();
  }

  Future<bool> _confirmLeave() async {
    // Local games are saved after every move: leaving is always safe.
    if (c is LocalGameController) return true;
    return await showDialog<bool>(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('Leave this game?'),
            content: const Text('You will be disconnected from the table.'),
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
      return const Scaffold(
        backgroundColor: Palette.seaDeep,
        body: Center(child: CircularProgressIndicator(color: Palette.sand)),
      );
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmLeave() && context.mounted) Navigator.pop(context);
      },
      child: Scaffold(
        backgroundColor: Palette.seaDeep,
        body: Stack(
          children: [
            // Sea behind the player bar, continuous with the board's sea.
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Palette.seaDeep, Palette.sea]),
                ),
              ),
            ),
            Column(
              children: [
                SafeArea(
                  bottom: false,
                  child: _PlayersBar(
                    state: s,
                    viewer: _seat,
                    offline: c.offlineSeats,
                    bots: c.botSeats,
                    onUndo: c.canUndo && _myTurn ? _undo : null,
                    onBack: () async {
                      if (await _confirmLeave() && context.mounted) Navigator.pop(context);
                    },
                  ),
                ),
                _ClockRow(state: s, onSettings: () => showTimerSheet(context, c, _seat)),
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
              ],
            ),
            if (_handoffPending) _handoff(s),
            if (!_handoffPending && s.timerProposal != null)
              for (final p in [
                for (final p in c.localSeats)
                  if (!c.botSeats.contains(p) && !s.timerProposal!.accepted.contains(p)) p,
              ].take(1))
                TimerVoteOverlay(key: ValueKey('vote-$p-${s.version}'), state: s, seat: p, controller: c, named: _passAndPlay),
            if (!_handoffPending && s.phase == Phase.main && s.timerProposal == null)
              for (final o in s.offers)
                if (c.botSeats.contains(o.from) && o.to != null && c.localSeats.contains(o.to)) ...[
                  _BotOfferPopup(key: ValueKey('bot-offer-${o.id}'), offer: o, state: s, controller: c, named: _passAndPlay),
                ],
            if (!_handoffPending && s.phase == Phase.discard)
              for (final p in s.pendingDiscards.keys)
                if (c.localSeats.contains(p)) ...[
                  _DiscardOverlay(key: ValueKey('discard-$p-${s.version}'), state: s, seat: p, controller: c),
                ],
          ],
        ),
      ),
    );
  }

  Widget _board(GameState s) {
    return LayoutBuilder(
      builder: (context, box) {
        final size = Size(box.maxWidth, box.maxHeight);
        return InteractiveViewer(
          maxScale: 3,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => _onTap(d.localPosition, size),
            child: AnimatedBuilder(
              animation: Listenable.merge([_pulse, _fx]),
              builder: (_, _) {
                final fx = BoardEffects(
                  freshVertices: _effects.freshVertices,
                  freshEdges: _effects.freshEdges,
                  producing: _effects.producing,
                  progress: _fx.value,
                );
                return CustomPaint(
                  size: size,
                  painter: BoardPainter(s, _highlights(), Curves.easeInOut.transform(_pulse.value), effects: fx),
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _handoff(GameState s) {
    final p = s.players[s.current];
    return Positioned.fill(
      child: ClipRect(
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Container(
            color: Palette.night.withValues(alpha: 0.55),
            alignment: Alignment.center,
            child: Container(
              margin: const EdgeInsets.all(32),
              padding: const EdgeInsets.fromLTRB(28, 32, 28, 24),
              decoration: parchmentPanel(),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PlayerDot(color: Palette.players[p.color], size: 72),
                  const SizedBox(height: 18),
                  Text('Pass the phone to', style: TextStyle(color: Palette.ink.withValues(alpha: 0.7), fontSize: 16)),
                  const SizedBox(height: 4),
                  Text(p.name, style: Theme.of(context).textTheme.headlineLarge),
                  const SizedBox(height: 6),
                  Text(
                    s.phase == Phase.setup ? 'Time to settle the island' : 'Turn ${s.turn}',
                    style: TextStyle(color: Palette.ink.withValues(alpha: 0.6)),
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size(200, 54)),
                    onPressed: () => setState(() => _handoffPending = false),
                    child: const Text("I'm ready"),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A computer player asks a person here for a trade: accept or decline.
class _BotOfferPopup extends StatelessWidget {
  const _BotOfferPopup({super.key, required this.offer, required this.state, required this.controller, required this.named});
  final TradeOffer offer;
  final GameState state;
  final GameController controller;

  /// Whether to name the person asked (several people share this phone).
  final bool named;

  @override
  Widget build(BuildContext context) {
    final o = offer;
    final from = state.players[o.from];
    final me = o.to!;
    final can = Engine.canAccept(state, o, me);
    Widget side(String title, ResourceBag b) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(14)),
        child: Column(
          children: [
            Text(
              title,
              style: TextStyle(fontSize: 11, letterSpacing: 1, fontWeight: FontWeight.w800, color: Palette.ink.withValues(alpha: 0.55)),
            ),
            const SizedBox(height: 6),
            OfferCard.bagChips(b, size: 30),
          ],
        ),
      ),
    );
    return Positioned.fill(
      child: ColoredBox(
        color: Palette.night.withValues(alpha: 0.45),
        child: Center(
          child: Container(
            margin: const EdgeInsets.all(24),
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            decoration: parchmentPanel(),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PlayerDot(color: Palette.players[from.color], size: 26),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        named ? '${from.name} offers ${state.players[me].name} a trade' : '${from.name} offers you a trade',
                        style: Theme.of(context).textTheme.titleLarge,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    side('YOU GET', o.give),
                    const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Icon(Icons.swap_horiz_rounded, size: 26)),
                    side('YOU GIVE', o.want),
                  ],
                ),
                if (state.offerDeadlines[o.id] != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Closes in ${clockText(state.offerDeadlines[o.id]! - DateTime.now().millisecondsSinceEpoch)}',
                    style: TextStyle(color: Palette.ink.withValues(alpha: 0.6), fontWeight: FontWeight.w700),
                  ),
                ],
                if (!can) ...[
                  const SizedBox(height: 10),
                  Text(
                    "You don't have those cards.",
                    style: TextStyle(color: Palette.danger, fontWeight: FontWeight.w700),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(onPressed: () => controller.submit(CancelTrade(me, o.id)), child: const Text('Decline')),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: can ? () => controller.submit(AcceptTrade(me, o.id)) : null,
                        child: const Text('Accept'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Full-screen prompt for a player who must discard after a 7.
class _DiscardOverlay extends StatefulWidget {
  const _DiscardOverlay({super.key, required this.state, required this.seat, required this.controller});
  final GameState state;
  final int seat;
  final GameController controller;

  @override
  State<_DiscardOverlay> createState() => _DiscardOverlayState();
}

class _DiscardOverlayState extends State<_DiscardOverlay> {
  final ResourceBag _pick = emptyBag();

  @override
  Widget build(BuildContext context) {
    final p = widget.state.players[widget.seat];
    final owe = widget.state.pendingDiscards[widget.seat]!;
    final chosen = bagTotal(_pick);
    return Positioned.fill(
      child: ClipRect(
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: Container(
            color: Palette.night.withValues(alpha: 0.6),
            alignment: Alignment.center,
            child: Container(
              margin: const EdgeInsets.all(20),
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
              decoration: parchmentPanel(),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.thunderstorm_rounded, size: 44, color: Palette.seaDeep),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      PlayerDot(color: Palette.players[p.color], size: 22),
                      const SizedBox(width: 8),
                      Text(p.name, style: Theme.of(context).textTheme.titleLarge),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'The storm hits! Choose $owe cards to lose.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      for (final r in Resource.values)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            child: Column(
                              children: [
                                LayoutBuilder(
                                  builder: (_, box) => ResourceCard(resource: r, count: p.hand[r]! - _pick[r]!, width: box.maxWidth),
                                ),
                                const SizedBox(height: 6),
                                _mini(Icons.remove_rounded, _pick[r]! > 0 ? () => setState(() => _pick[r] = _pick[r]! - 1) : null),
                                Text(
                                  '-${_pick[r]}',
                                  style: const TextStyle(fontFamily: display, fontWeight: FontWeight.w800, fontSize: 16),
                                ),
                                _mini(
                                  Icons.add_rounded,
                                  _pick[r]! < p.hand[r]! && chosen < owe ? () => setState(() => _pick[r] = _pick[r]! + 1) : null,
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                    onPressed: chosen == owe ? () => widget.controller.submit(DiscardCards(widget.seat, Map.of(_pick))) : null,
                    child: Text(chosen == owe ? 'Discard $owe cards' : 'Pick ${owe - chosen} more'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _mini(IconData icon, VoidCallback? onTap) =>
      IconButton.filledTonal(visualDensity: VisualDensity.compact, iconSize: 18, onPressed: onTap, icon: Icon(icon));
}

/// The turn countdown (when timers are on) and the settings button.
class _ClockRow extends StatelessWidget {
  const _ClockRow({required this.state, required this.onSettings});
  final GameState state;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final d = state.turnDeadline;
    final left = d == null ? null : d - DateTime.now().millisecondsSinceEpoch;
    final urgent = left != null && left <= 10000;
    final p = state.currentPlayer;
    return SizedBox(
      height: 34,
      child: Row(
        children: [
          const SizedBox(width: 12),
          if (left != null)
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: urgent ? Palette.danger : Palette.night.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PlayerDot(color: Palette.players[p.color], size: 14),
                  const SizedBox(width: 6),
                  const Icon(Icons.timer_rounded, size: 15, color: Colors.white),
                  const SizedBox(width: 3),
                  Text(
                    clockText(left),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()]),
                  ),
                ],
              ),
            ),
          if (state.timerProposal != null) ...[
            const SizedBox(width: 6),
            Text(
              'Timer vote…',
              style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontWeight: FontWeight.w700, fontSize: 12),
            ),
          ],
          const Spacer(),
          IconButton(
            tooltip: 'Game settings',
            visualDensity: VisualDensity.compact,
            onPressed: onSettings,
            icon: Icon(Icons.tune_rounded, color: Colors.white.withValues(alpha: 0.85), size: 20),
          ),
          const SizedBox(width: 4),
        ],
      ),
    );
  }
}

class _PlayersBar extends StatelessWidget {
  const _PlayersBar({
    required this.state,
    required this.viewer,
    required this.offline,
    required this.onBack,
    this.bots = const {},
    this.onUndo,
  });
  final GameState state;
  final int viewer;
  final Set<int> offline;
  final Set<int> bots;
  final VoidCallback onBack;
  final VoidCallback? onUndo;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      child: Row(
        children: [
          _GlassButton(icon: Icons.close_rounded, onTap: onBack),
          const SizedBox(width: 3),
          for (var i = 0; i < state.players.length; i++)
            Expanded(
              child: Padding(padding: const EdgeInsets.only(left: 5), child: _chip(i)),
            ),
          if (onUndo != null) ...[const SizedBox(width: 5), _GlassButton(icon: Icons.undo_rounded, onTap: onUndo!)],
        ],
      ),
    );
  }

  Widget _chip(int i) {
    final p = state.players[i];
    final active = i == state.current;
    final fg = active ? Palette.ink : Colors.white;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.fromLTRB(6, 5, 4, 5),
      decoration: BoxDecoration(
        color: active ? Palette.parchment : Palette.night.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: active ? Palette.gold : Colors.white.withValues(alpha: 0.15), width: active ? 2 : 1),
        boxShadow: active ? const [BoxShadow(color: Color(0x66000000), blurRadius: 10, offset: Offset(0, 3))] : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              PlayerDot(color: Palette.players[p.color], size: 22),
              if (bots.contains(i))
                Positioned(
                  right: -4,
                  bottom: -4,
                  child: Container(
                    padding: const EdgeInsets.all(1.5),
                    decoration: const BoxDecoration(color: Palette.night, shape: BoxShape.circle),
                    child: const Icon(Icons.smart_toy_rounded, size: 11, color: Palette.sand),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 5),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  p.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 13, height: 1.1),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.star_rounded, size: 13, color: Palette.gold),
                      Text(
                        '${i == viewer || state.phase == Phase.finished ? Engine.points(state, i) : Engine.publicPoints(state, i)}',
                        style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 12),
                      ),
                      const SizedBox(width: 6),
                      Icon(Icons.style_rounded, size: 12, color: fg.withValues(alpha: 0.7)),
                      Text(
                        ' ${bagTotal(p.hand)}',
                        style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                      if (p.charterCount > 0) ...[
                        const SizedBox(width: 6),
                        Icon(Icons.collections_bookmark_rounded, size: 12, color: fg.withValues(alpha: 0.7)),
                        Text(
                          ' ${p.charterCount}',
                          style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ],
                      if (state.longestPathHolder == i) ...[
                        const SizedBox(width: 6),
                        Icon(Icons.route_rounded, size: 13, color: active ? Palette.danger : Palette.gold),
                      ],
                      if (state.grandWatchHolder == i) ...[
                        const SizedBox(width: 4),
                        Icon(Icons.shield_rounded, size: 13, color: active ? Palette.sea : Palette.gold),
                      ],
                      if (offline.contains(i)) ...[
                        const SizedBox(width: 6),
                        const Icon(Icons.wifi_off_rounded, size: 13, color: Palette.danger),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GlassButton extends StatelessWidget {
  const _GlassButton({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Palette.night.withValues(alpha: 0.55),
    shape: const CircleBorder(),
    child: InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(9),
        child: Icon(icon, color: Colors.white, size: 22),
      ),
    ),
  );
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
    if (s.phase == Phase.discard) {
      final who = [for (final p in s.pendingDiscards.keys) s.players[p].name];
      return 'Storm! Waiting for ${who.join(', ')} to discard';
    }
    if (!myTurn) {
      return switch (s.phase) {
        Phase.setup => '$name is settling…',
        Phase.roll => '$name is about to roll…',
        Phase.storm => '$name is steering the storm…',
        _ => '$name is building…',
      };
    }
    return switch (s.phase) {
      Phase.setup => s.setupPendingVertex == null ? 'Found a hamlet on a glowing corner' : 'Lay a path from your new hamlet',
      Phase.roll => 'Your turn, $name',
      Phase.discard => '',
      Phase.storm when s.stormReturn != null => 'Warden! Tap a tile to send the storm',
      Phase.storm => 'Storm! Tap a tile to send it there',
      Phase.main => switch (mode) {
        BuildMode.path => 'Tap a glowing side to build a path',
        BuildMode.hamlet => 'Tap a glowing corner to found a hamlet',
        BuildMode.keep => 'Tap a hamlet to raise a keep',
        BuildMode.none =>
          s.freePaths > 0 ? 'Roadwrights: build ${s.freePaths} free path${s.freePaths == 1 ? '' : 's'}' : 'Build, trade, or end your turn',
      },
      Phase.finished => '',
    };
  }

  @override
  Widget build(BuildContext context) {
    final s = state;
    final hand = s.players[seat].hand;
    final color = Palette.players[s.players[seat].color];
    return Container(
      decoration: parchmentPanel(radius: const BorderRadius.vertical(top: Radius.circular(26))),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (s.lastRoll != null) ...[DicePair(roll: s.lastRoll, size: 30), const SizedBox(width: 10)],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _status,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontFamily: display, fontWeight: FontWeight.w800, fontSize: 17, height: 1.15),
                        ),
                        const SizedBox(height: 2),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 250),
                          child: Text(
                            error ?? (s.log.isEmpty ? '' : s.log.last),
                            key: ValueKey(error ?? s.log.length),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: error != null ? Palette.danger : Palette.ink.withValues(alpha: 0.6),
                              fontWeight: error != null ? FontWeight.w800 : FontWeight.w600,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (s.offers.isNotEmpty) _OffersPanel(state: s, controller: controller),
              const SizedBox(height: 10),
              Row(
                children: [
                  for (final r in Resource.values)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: LayoutBuilder(
                          builder: (_, box) => ResourceCard(resource: r, count: hand[r]!, width: box.maxWidth),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(height: 62, child: _actions(context, s, color)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _actions(BuildContext context, GameState s, Color color) {
    // Players waiting on someone else's turn can still propose trades to them.
    if (!myTurn && s.phase == Phase.main && controller.localSeats.contains(seat)) {
      return FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: Palette.sea),
        onPressed: () => showTradeSheet(context, controller, s, seat),
        icon: const Icon(Icons.handshake_rounded),
        label: Text('Offer ${s.currentPlayer.name} a trade'),
      );
    }
    if (!myTurn || s.phase == Phase.finished || s.phase == Phase.setup || s.phase == Phase.storm) {
      return Center(
        child: Text(
          myTurn ? '' : 'Waiting for ${s.currentPlayer.name}',
          style: TextStyle(color: Palette.ink.withValues(alpha: 0.5), fontWeight: FontWeight.w700),
        ),
      );
    }
    if (s.phase == Phase.roll) {
      return Row(
        children: [
          Expanded(
            child: SizedBox(
              height: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Palette.danger,
                  textStyle: const TextStyle(fontFamily: display, fontWeight: FontWeight.w800, fontSize: 20),
                ),
                onPressed: () => controller.submit(RollDice(seat)),
                icon: const Icon(Icons.casino_rounded, size: 26),
                label: const Text('Roll the dice'),
              ),
            ),
          ),
          const SizedBox(width: 6),
          _chartersButton(context, s),
        ],
      );
    }
    return Row(
      children: [
        _build(PieceIcon.path(color: color), 'Path', BuildMode.path, Rules.pathCost),
        _build(PieceIcon.hamlet(color: color), 'Hamlet', BuildMode.hamlet, Rules.hamletCost),
        _build(PieceIcon.keep(color: color), 'Keep', BuildMode.keep, Rules.keepCost),
        const SizedBox(width: 3),
        _chartersButton(context, s),
        const SizedBox(width: 3),
        _square(Icons.swap_horiz_rounded, 'Trade', Palette.sea, () => showTradeSheet(context, controller, s, seat)),
        const SizedBox(width: 3),
        _square(Icons.check_rounded, 'End', Palette.seaDeep, () => controller.submit(EndTurn(seat))),
      ],
    );
  }

  Widget _chartersButton(BuildContext context, GameState s) {
    final n = s.players[seat].charterCount;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        _square(
          Icons.collections_bookmark_rounded,
          'Cards',
          const Color(0xFF6B4E8C),
          () => showChartersSheet(context, controller, s, seat),
        ),
        if (n > 0)
          Positioned(
            top: -5,
            right: -4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(color: Palette.gold, borderRadius: BorderRadius.circular(10)),
              child: Text('$n', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
            ),
          ),
      ],
    );
  }

  Widget _build(Widget icon, String label, BuildMode m, ResourceBag price) {
    final free = m == BuildMode.path && state.freePaths > 0;
    final affordable = free || bagCovers(state.players[seat].hand, price);
    final selected = mode == m;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: affordable ? 1 : 0.4,
          child: Material(
            color: selected ? Palette.gold.withValues(alpha: 0.35) : Colors.white.withValues(alpha: 0.7),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: selected ? Palette.gold : Palette.ink.withValues(alpha: 0.12), width: selected ? 2 : 1),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: affordable ? () => onMode(m) : null,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(height: 22, child: FittedBox(child: icon)),
                  Text(label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12, height: 1.2)),
                  FittedBox(child: CostRow(price, size: 11)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _square(IconData icon, String label, Color bg, VoidCallback onTap) => SizedBox(
    width: 52,
    child: Material(
      color: bg,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: Colors.white, size: 24),
            Text(
              label,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
            ),
          ],
        ),
      ),
    ),
  );
}

class _OffersPanel extends StatelessWidget {
  const _OffersPanel({required this.state, required this.controller});
  final GameState state;
  final GameController controller;

  @override
  Widget build(BuildContext context) {
    final offers = state.offers.reversed.toList();
    return Container(
      margin: const EdgeInsets.only(top: 8),
      constraints: const BoxConstraints(maxHeight: 168),
      child: ListView.separated(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        itemCount: offers.length,
        separatorBuilder: (_, _) => const SizedBox(height: 6),
        itemBuilder: (_, i) => OfferCard(offer: offers[i], state: state, controller: controller),
      ),
    );
  }
}

/// One open trade, with the buttons that the players on this device may use.
class OfferCard extends StatelessWidget {
  const OfferCard({super.key, required this.offer, required this.state, required this.controller});
  final TradeOffer offer;
  final GameState state;
  final GameController controller;

  static Widget bagChips(ResourceBag b, {double size = 18}) {
    final parts = [
      for (final r in Resource.values)
        if (b[r]! > 0) r,
    ];
    if (parts.isEmpty) {
      return Text(
        'nothing',
        style: TextStyle(fontStyle: FontStyle.italic, color: Palette.ink.withValues(alpha: 0.55)),
      );
    }
    return Wrap(
      spacing: 4,
      runSpacing: 2,
      children: [
        for (final r in parts)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${b[r]}', style: const TextStyle(fontWeight: FontWeight.w800)),
              ResourceIcon(r, size: size),
            ],
          ),
      ],
    );
  }

  Widget _pill(String label, {bool primary = false, VoidCallback? onTap}) {
    final enabled = onTap != null;
    final bg = primary ? (enabled ? Palette.sea : Palette.ink.withValues(alpha: 0.12)) : Colors.white;
    final fg = primary ? (enabled ? Colors.white : Palette.ink.withValues(alpha: 0.45)) : Palette.seaDeep;
    return Material(
      color: bg,
      shape: StadiumBorder(side: primary ? BorderSide.none : BorderSide(color: Palette.seaDeep.withValues(alpha: 0.35))),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: Text(
            label,
            style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 13),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final o = offer;
    final from = state.players[o.from];
    final local = controller.localSeats;
    final many = local.length > 1;
    final recipients = [
      for (final t in local)
        if (o.isFor(t)) t,
    ];
    final target = o.to == null ? 'everyone' : state.players[o.to!].name;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Palette.gold, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PlayerDot(color: Palette.players[from.color], size: 18),
              const SizedBox(width: 6),
              Expanded(
                child: Text('${from.name} to $target', style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
              if (state.offerDeadlines[o.id] != null)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Text(
                    clockText(state.offerDeadlines[o.id]! - DateTime.now().millisecondsSinceEpoch),
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: Palette.ink.withValues(alpha: 0.6)),
                  ),
                ),
              if (local.contains(o.from))
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => controller.submit(CancelTrade(o.from, o.id)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.close_rounded, size: 16, color: Palette.ink.withValues(alpha: 0.6)),
                        Text(
                          ' Withdraw',
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: Palette.ink.withValues(alpha: 0.6)),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'GIVES',
                      style: TextStyle(
                        fontSize: 10,
                        letterSpacing: 1,
                        fontWeight: FontWeight.w800,
                        color: Palette.ink.withValues(alpha: 0.5),
                      ),
                    ),
                    bagChips(o.give),
                  ],
                ),
              ),
              const Padding(padding: EdgeInsets.fromLTRB(4, 10, 8, 0), child: Icon(Icons.swap_horiz_rounded, size: 18)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'WANTS',
                      style: TextStyle(
                        fontSize: 10,
                        letterSpacing: 1,
                        fontWeight: FontWeight.w800,
                        color: Palette.ink.withValues(alpha: 0.5),
                      ),
                    ),
                    bagChips(o.want),
                  ],
                ),
              ),
            ],
          ),
          for (final t in recipients)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  if (many) ...[
                    PlayerDot(color: Palette.players[state.players[t].color], size: 16),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        state.players[t].name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  _pill(
                    bagCovers(state.players[t].hand, o.want) ? 'Accept' : 'Not enough',
                    primary: true,
                    onTap: Engine.canAccept(state, o, t) ? () => controller.submit(AcceptTrade(t, o.id)) : null,
                  ),
                  const SizedBox(width: 6),
                  _pill('Counter', onTap: () => showTradeSheet(context, controller, state, t, counter: o)),
                  if (o.to == t) ...[const SizedBox(width: 6), _pill('Decline', onTap: () => controller.submit(CancelTrade(t, o.id)))],
                ],
              ),
            ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}
