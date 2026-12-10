import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../engine/actions.dart';
import '../engine/board.dart';
import '../engine/models.dart';
import '../net/save_store.dart';
import '../net/session.dart';
import 'art/paint_utils.dart';
import 'board_painter.dart';
import 'charters_sheet.dart';
import 'game_screen.dart';
import 'nearby_screens.dart';
import 'sfx.dart';
import 'timer_settings.dart';
import 'theme.dart';
import 'widgets.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.animate = true, this.store});
  final bool animate;

  /// Where local games are saved. Defaults to the app's own storage.
  final SaveStore? store;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _drift = AnimationController(vsync: this, duration: const Duration(seconds: 30));
  final Board _island = Board.generate(20261209);
  SavedGame? _saved;

  SaveStore get _store => widget.store ?? SaveStore.instance;

  @override
  void initState() {
    super.initState();
    if (widget.animate) _drift.repeat(reverse: true);
    _refreshSave();
  }

  Future<void> _refreshSave() async {
    final saved = await _store.load();
    if (mounted) setState(() => _saved = saved?.state.winner == null ? saved : null);
  }

  @override
  void dispose() {
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Palette.seaDeep,
      body: Stack(
        children: [
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _drift,
              builder: (_, child) {
                final t = Curves.easeInOut.transform(_drift.value);
                return Transform.translate(
                  offset: Offset(0, -6 + t * 12),
                  child: Transform.rotate(angle: -0.05 + t * 0.06, child: child),
                );
              },
              child: RepaintBoundary(child: CustomPaint(painter: _IslandPainter(_island))),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Palette.night.withValues(alpha: 0.85),
                    Palette.night.withValues(alpha: 0.0),
                    Palette.night.withValues(alpha: 0.0),
                    Palette.night.withValues(alpha: 0.95),
                  ],
                  stops: const [0.04, 0.2, 0.55, 0.66],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Hexhaven',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: display,
                      fontWeight: FontWeight.w800,
                      fontSize: 58,
                      color: Palette.parchment,
                      letterSpacing: 0.5,
                      shadows: [Shadow(color: Color(0xAA000000), blurRadius: 18, offset: Offset(0, 4))],
                    ),
                  ),
                  Text(
                    'Settle the island. Trade with rivals.\nRaise the greatest keep.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Palette.sand.withValues(alpha: 0.95),
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                      shadows: const [Shadow(color: Color(0xAA000000), blurRadius: 8)],
                    ),
                  ),
                  const Spacer(),
                  if (_saved != null)
                    _MenuCard(
                      icon: Icons.play_arrow_rounded,
                      title: 'Continue game',
                      subtitle: _savedSummary(_saved!),
                      accent: Palette.players[2],
                      onTap: () => _resume(context),
                    ),
                  _MenuCard(
                    icon: Icons.groups_rounded,
                    title: 'Play on this phone',
                    subtitle: 'Pass & play, or take on the computer',
                    accent: Palette.players[0],
                    onTap: () => _startLocal(context),
                  ),
                  _MenuCard(
                    icon: Icons.cell_tower_rounded,
                    title: 'Host a nearby game',
                    subtitle: 'Friends join from their iPhones',
                    accent: Palette.players[1],
                    onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const HostLobbyScreen())),
                  ),
                  _MenuCard(
                    icon: Icons.radar_rounded,
                    title: 'Join a nearby game',
                    subtitle: 'Find a table close by',
                    accent: Palette.players[3],
                    onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const JoinScreen())),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.airplanemode_active_rounded, size: 15, color: Palette.sand.withValues(alpha: 0.8)),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'No internet needed, works in airplane mode',
                          style: TextStyle(color: Palette.sand.withValues(alpha: 0.8), fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                  TextButton.icon(
                    onPressed: () =>
                        showModalBottomSheet<void>(context: context, isScrollControlled: true, builder: (_) => const RulesSheet()),
                    icon: const Icon(Icons.menu_book_rounded, color: Palette.sand, size: 18),
                    label: const Text(
                      'How to play',
                      style: TextStyle(color: Palette.sand, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              child: ValueListenableBuilder<bool>(
                valueListenable: Sfx.instance.enabled,
                builder: (_, on, _) => IconButton(
                  tooltip: on ? 'Sound on' : 'Sound off',
                  onPressed: () => Sfx.instance.setEnabled(!on),
                  icon: Icon(on ? Icons.volume_up_rounded : Icons.volume_off_rounded, color: Palette.sand.withValues(alpha: 0.85)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _savedSummary(SavedGame g) {
    final names = [
      for (var i = 0; i < g.state.players.length; i++) g.bots.contains(i) ? '${g.state.players[i].name} (CPU)' : g.state.players[i].name,
    ];
    return '${names.join(', ')} · turn ${g.state.turn + 1}';
  }

  Future<void> _play(BuildContext context, LocalGameController controller) async {
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => GameScreen(controller: controller)));
    controller.dispose();
    await _refreshSave();
  }

  Future<void> _startLocal(BuildContext context) async {
    final setup = await showDialog<TableSetup>(context: context, builder: (_) => const _PlayerSetupDialog());
    if (setup == null || !context.mounted) return;
    if (_saved != null) {
      final replace = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Start a new game?'),
          content: const Text('Your saved game will be replaced.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep it')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Start new')),
          ],
        ),
      );
      if (replace != true || !context.mounted) return;
    }
    final controller = LocalGameController(names: setup.names, bots: setup.bots, store: _store);
    if (setup.turnSeconds != null || setup.tradeSeconds != null) {
      // Whoever set up the table suggests the timers; everyone else accepts in game.
      final by = List.generate(setup.names.length, (i) => i).firstWhere((i) => !setup.bots.contains(i));
      await controller.submit(ProposeTimers(by, setup.turnSeconds, setup.tradeSeconds));
    }
    if (!context.mounted) return;
    await _play(context, controller);
  }

  Future<void> _resume(BuildContext context) async {
    final saved = _saved;
    if (saved == null) return;
    await _play(context, LocalGameController.fromState(saved.state, bots: saved.bots, store: _store));
  }
}

class _IslandPainter extends CustomPainter {
  _IslandPainter(this.board);
  final Board board;
  @override
  void paint(Canvas canvas, Size size) {
    // Sea everywhere, with the island sitting between the title and the menu.
    paintIsland(canvas, board, Size(size.width, size.height), tokens: false, seaOnly: true);
    canvas.save();
    final island = Size(size.width * 0.96, size.height * 0.34);
    canvas.translate(size.width * 0.02, size.height * 0.25);
    paintIsland(canvas, board, island, tokens: true, transparentSea: true);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_IslandPainter old) => old.board != board;
}

class _MenuCard extends StatelessWidget {
  const _MenuCard({required this.icon, required this.title, required this.subtitle, required this.accent, required this.onTap});
  final IconData icon;
  final String title;
  final String subtitle;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 16, offset: Offset(0, 6))],
      ),
      child: Material(
        color: Palette.parchment,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [lighten(accent, 0.15), darken(accent, 0.15)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, color: Colors.white),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(fontFamily: display, fontWeight: FontWeight.w800, fontSize: 19, color: Palette.ink),
                      ),
                      Text(
                        subtitle,
                        style: TextStyle(color: Palette.ink.withValues(alpha: 0.6), fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: Palette.ink.withValues(alpha: 0.4)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Who sits at a local table: names, and which seats the computer plays.
class TableSetup {
  const TableSetup(this.names, this.bots, {this.turnSeconds, this.tradeSeconds});
  final List<String> names;
  final Set<int> bots;
  final int? turnSeconds;
  final int? tradeSeconds;
}

class _PlayerSetupDialog extends StatefulWidget {
  const _PlayerSetupDialog();

  @override
  State<_PlayerSetupDialog> createState() => _PlayerSetupDialogState();
}

class _PlayerSetupDialogState extends State<_PlayerSetupDialog> {
  final _names = [for (var i = 0; i < 3; i++) TextEditingController(text: Palette.playerNames[i])];
  final _cpu = <bool>[false, true, true];
  int? _turn;
  int? _trade;

  bool get _anyHuman => _cpu.contains(false);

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
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < _names.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  PlayerDot(color: Palette.players[i], size: 28),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(controller: _names[i], textCapitalization: TextCapitalization.words),
                  ),
                  const SizedBox(width: 6),
                  Tooltip(
                    message: _cpu[i] ? 'Computer plays this seat' : 'A person plays this seat',
                    child: ChoiceChip(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      labelPadding: const EdgeInsets.only(left: 2, right: 4),
                      label: Text(_cpu[i] ? 'CPU' : 'You'),
                      avatar: Icon(_cpu[i] ? Icons.smart_toy_rounded : Icons.person_rounded, size: 16),
                      showCheckmark: false,
                      selected: _cpu[i],
                      onSelected: (v) => setState(() => _cpu[i] = v),
                    ),
                  ),
                  if (_names.length > 2)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() {
                        _names.removeAt(i).dispose();
                        _cpu.removeAt(i);
                      }),
                      icon: Icon(Icons.remove_circle_outline_rounded, color: Palette.ink.withValues(alpha: 0.4)),
                    ),
                ],
              ),
            ),
          if (!_anyHuman)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text('At least one seat needs a person.', style: TextStyle(color: Palette.ink.withValues(alpha: 0.6))),
            ),
          if (_names.length < 4)
            TextButton.icon(
              onPressed: () => setState(() {
                _names.add(TextEditingController(text: Palette.playerNames[_names.length]));
                _cpu.add(true);
              }),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add player'),
            ),
          const Divider(height: 20),
          TimerPicker(
            turn: _turn,
            trade: _trade,
            onChanged: (t, d) => setState(() {
              _turn = t;
              _trade = d;
            }),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: _anyHuman
              ? () => Navigator.pop(
                  context,
                  TableSetup(
                    [
                      for (var i = 0; i < _names.length; i++)
                        _names[i].text.trim().isEmpty ? Palette.playerNames[i] : _names[i].text.trim(),
                    ],
                    {
                      for (var i = 0; i < _cpu.length; i++)
                        if (_cpu[i]) i,
                    },
                    turnSeconds: _turn,
                    tradeSeconds: _trade,
                  ),
                )
              : null,
          child: const Text('Set sail'),
        ),
      ],
    );
  }
}

class RulesSheet extends StatelessWidget {
  const RulesSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    Widget h(String s) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 6),
      child: Text(s, style: t.titleMedium),
    );
    Widget p(String s) => Text(s, style: const TextStyle(fontSize: 15, height: 1.4));
    Widget cost(Widget icon, String name, ResourceBag c, String note) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(width: 36, child: icon),
          const SizedBox(width: 8),
          SizedBox(
            width: 66,
            child: Text(name, style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
          CostRow(c, size: 20),
          const Spacer(),
          Text(
            note,
            style: TextStyle(color: Palette.ink.withValues(alpha: 0.6), fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
    const c = Color(0xFFD9483B);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      builder: (_, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 32),
        children: [
          Text('How to play', style: t.headlineMedium),
          p('Be the first to reach ${Rules.victoryPoints} points.'),
          h('Build'),
          cost(const PieceIcon.path(color: c, size: 32), 'Path', Rules.pathCost, ''),
          cost(const PieceIcon.hamlet(color: c, size: 32), 'Hamlet', Rules.hamletCost, '1 point'),
          cost(const PieceIcon.keep(color: c, size: 32), 'Keep', Rules.keepCost, '2 points'),
          p(
            'Hamlets need two sides of space from any building, and must sit on one of your paths. '
            'A keep upgrades a hamlet and collects double. The longest unbroken road of ${Rules.longestPathMinimum}+ paths earns ${Rules.longestPathPoints} points.',
          ),
          h('Charters'),
          p(
            'Buy a charter for 1 wool, 1 grain and 1 ore. Charters stay hidden. You can play one per turn, but not on the turn you bought it.',
          ),
          for (final c in Charter.values)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CharterCard(charter: c, width: 44),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '${c.label} (${c.copies})\n',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          TextSpan(text: c.rule),
                        ],
                      ),
                      style: const TextStyle(fontSize: 14, height: 1.3),
                    ),
                  ),
                ],
              ),
            ),
          h('Setup'),
          p(
            'Each player founds two hamlets, each with a path. The order snakes: 1, 2, 3, 3, 2, 1. Your second hamlet gives you one card from every tile it touches.',
          ),
          h('Your turn'),
          p(
            'Roll the dice. Every tile showing that number pays its resource to the buildings on its corners. Then build and trade as much as you like, and end your turn.',
          ),
          h('The storm'),
          p(
            'A roll of 7 brings the storm. Anyone holding more than ${Rules.stormHandLimit} cards chooses half of them to discard. '
            'The roller moves the storm onto any tile, which stops that tile from producing, and raids a card from a player with a building there.',
          ),
          h('Trading'),
          p(
            'The bank trades ${Rules.bankRate} of one resource for 1 of another. Build on a harbor along the coast to trade at 3:1, or 2:1 for the harbor\'s resource. '
            'The bank holds ${Rules.bankSupply} of each resource. If it cannot pay everyone owed a resource on a roll, nobody gets that resource. '
            'With other players you can trade any cards for any cards. On your turn, offer a deal to one player or to everyone. While someone else is taking their turn, you can offer them a deal or counter theirs.',
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              for (final r in Resource.values)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ResourceIcon(r, size: 26),
                    const SizedBox(width: 4),
                    Text(r.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                  ],
                ),
            ],
          ),
          SizedBox(height: max(0, MediaQuery.of(context).padding.bottom)),
        ],
      ),
    );
  }
}
