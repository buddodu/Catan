import 'package:material_ui/material_ui.dart';

import '../engine/actions.dart';
import '../engine/state.dart';
import '../net/session.dart';
import 'theme.dart';
import 'widgets.dart';

const turnChoices = <int?>[null, 30, 60, 90, 120, 180, 300];
const tradeChoices = <int?>[null, 15, 30, 60, 120];

String clockText(int ms) {
  final s = (ms / 1000).ceil().clamp(0, 99 * 60);
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// Two dropdowns: time per turn, and how long a trade offer stays open.
class TimerPicker extends StatelessWidget {
  const TimerPicker({super.key, required this.turn, required this.trade, required this.onChanged});
  final int? turn;
  final int? trade;
  final void Function(int? turn, int? trade) onChanged;

  @override
  Widget build(BuildContext context) {
    Widget row(IconData icon, String label, int? value, List<int?> choices, void Function(int?) set) => Row(
      children: [
        Icon(icon, size: 20, color: Palette.seaDeep),
        const SizedBox(width: 8),
        Expanded(
          child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
        DropdownButton<int?>(
          value: value,
          underline: const SizedBox(),
          borderRadius: BorderRadius.circular(12),
          items: [
            for (final c in choices)
              DropdownMenuItem(
                value: c,
                child: Text(c == null ? 'No limit' : TimerRules.describe(c), style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
          ],
          onChanged: set,
        ),
      ],
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        row(Icons.timer_outlined, 'Turn timer', turn, turnChoices, (v) => onChanged(v, trade)),
        row(Icons.handshake_outlined, 'Trade timer', trade, tradeChoices, (v) => onChanged(turn, v)),
      ],
    );
  }
}

/// In-game settings: suggest new timers to the table.
Future<void> showTimerSheet(BuildContext context, GameController controller, int seat) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _TimerSheet(controller: controller, seat: seat),
);

class _TimerSheet extends StatefulWidget {
  const _TimerSheet({required this.controller, required this.seat});
  final GameController controller;
  final int seat;

  @override
  State<_TimerSheet> createState() => _TimerSheetState();
}

class _TimerSheetState extends State<_TimerSheet> {
  late int? _turn = widget.controller.state!.timers.turnSeconds;
  late int? _trade = widget.controller.state!.timers.tradeSeconds;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final s = widget.controller.state!;
        final pending = s.timerProposal;
        final same = TimerRules(turnSeconds: _turn, tradeSeconds: _trade) == s.timers;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Game settings', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(
                  'Now playing with ${s.timers.summary}. A change applies once every player accepts it. '
                  'When a turn runs out, the game rolls if needed and ends the turn; expired offers are withdrawn.',
                  style: TextStyle(color: Palette.ink.withValues(alpha: 0.7)),
                ),
                const SizedBox(height: 10),
                TimerPicker(
                  turn: _turn,
                  trade: _trade,
                  onChanged: (t, d) => setState(() {
                    _turn = t;
                    _trade = d;
                  }),
                ),
                if (pending != null) ...[
                  const SizedBox(height: 10),
                  Text('Waiting on a vote: ${pending.rules.summary}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (var i = 0; i < s.players.length; i++)
                        Chip(
                          avatar: PlayerDot(color: Palette.players[s.players[i].color], size: 16),
                          label: Text('${s.players[i].name} ${pending.accepted.contains(i) ? '✓' : '…'}'),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: same
                      ? null
                      : () {
                          widget.controller.submit(ProposeTimers(widget.seat, _turn, _trade));
                          Navigator.pop(context);
                        },
                  child: Text(same ? 'No changes' : 'Ask everyone to agree'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Asks a person on this phone to accept or refuse suggested timers.
class TimerVoteOverlay extends StatelessWidget {
  const TimerVoteOverlay({super.key, required this.state, required this.seat, required this.controller, required this.named});
  final GameState state;
  final int seat;
  final GameController controller;
  final bool named;

  @override
  Widget build(BuildContext context) {
    final p = state.timerProposal!;
    final by = state.players[p.by];
    Widget line(IconData icon, String label, int? v) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 20, color: Palette.seaDeep),
          const SizedBox(width: 8),
          Flexible(
            child: Text.rich(
              TextSpan(
                text: '$label: ',
                style: const TextStyle(fontWeight: FontWeight.w600),
                children: [
                  TextSpan(
                    text: v == null ? 'no limit' : TimerRules.describe(v),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    return Positioned.fill(
      child: ColoredBox(
        color: Palette.night.withValues(alpha: 0.5),
        child: Center(
          child: Container(
            margin: const EdgeInsets.all(24),
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            decoration: parchmentPanel(),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.timer_rounded, size: 40, color: Palette.seaDeep),
                const SizedBox(height: 6),
                Text(
                  named ? '${state.players[seat].name}, play with timers?' : 'Play with timers?',
                  style: Theme.of(context).textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                Text('${by.name} suggests:', style: TextStyle(color: Palette.ink.withValues(alpha: 0.7))),
                const SizedBox(height: 8),
                line(Icons.timer_outlined, 'Each turn', p.rules.turnSeconds),
                line(Icons.handshake_outlined, 'Each trade offer', p.rules.tradeSeconds),
                const SizedBox(height: 6),
                Text('They start once everyone accepts.', style: TextStyle(color: Palette.ink.withValues(alpha: 0.6), fontSize: 13)),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(onPressed: () => controller.submit(VoteTimers(seat, false)), child: const Text('Decline')),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(onPressed: () => controller.submit(VoteTimers(seat, true)), child: const Text('Accept')),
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
