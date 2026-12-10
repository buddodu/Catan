import 'dart:async';

import '../engine/actions.dart';
import '../engine/bot.dart';
import '../engine/engine.dart';
import '../engine/state.dart';

/// Runs the agreed turn and trade timers on the device that runs the game.
///
/// After every change the controller calls [stamp] to set deadlines, then
/// [arm] with a callback. When a deadline passes, the callback receives the
/// moves that finish the late player's turn, or withdraw expired offers.
class TurnClock {
  TurnClock({int Function()? now}) : _now = now ?? (() => DateTime.now().millisecondsSinceEpoch);

  final int Function() _now;
  Timer? _timer;

  int get now => _now();

  GameState stamp(GameState s) => Engine.stampDeadlines(s, _now());

  /// Schedules [onDue] for the earliest deadline in [s].
  void arm(GameState s, void Function(List<GameAction> moves) onDue) {
    _timer?.cancel();
    _timer = null;
    final times = [?s.turnDeadline, ...s.offerDeadlines.values];
    if (times.isEmpty || s.phase == Phase.finished) return;
    final next = times.reduce((a, b) => a < b ? a : b);
    final wait = Duration(milliseconds: (next - _now()).clamp(0, 1 << 31));
    _timer = Timer(wait, () {
      _timer = null;
      onDue(dueMoves(s, _now()));
    });
  }

  void cancel() {
    _timer?.cancel();
    _timer = null;
  }

  /// Moves forced by deadlines that have passed by [nowMs].
  static List<GameAction> dueMoves(GameState s, int nowMs) {
    final out = <GameAction>[];
    for (final e in s.offerDeadlines.entries) {
      if (e.value > nowMs) continue;
      final o = s.offers.where((o) => o.id == e.key).firstOrNull;
      if (o != null) out.add(CancelTrade(o.from, o.id));
    }
    final d = s.turnDeadline;
    if (d != null && d <= nowMs && s.deadlineKey == Engine.turnKey(s)) out.addAll(finishTurn(s));
    return out;
  }

  /// The moves that wrap up the current player's turn when time runs out:
  /// roll if needed, settle any discards and the storm, then end the turn.
  /// During setup the best spot is taken for them.
  static List<GameAction> finishTurn(GameState s) {
    final out = <GameAction>[];
    final key = Engine.turnKey(s);
    var sim = s;
    for (var i = 0; i < 16 && sim.phase != Phase.finished && Engine.turnKey(sim) == key; i++) {
      final who = sim.current;
      final plain = sim.timerProposal == null ? sim : (sim.copy()..timerProposal = null);
      final GameAction? a = switch (sim.phase) {
        Phase.setup => Bot.decide(plain, who),
        Phase.roll => RollDice(who),
        Phase.discard => Bot.decide(plain, sim.pendingDiscards.keys.first),
        Phase.storm => Bot.decide(plain, who),
        Phase.main => EndTurn(who),
        Phase.finished => null,
      };
      if (a == null || Engine.check(sim, a) != null) break;
      out.add(a);
      sim = Engine.apply(sim, a);
    }
    return out;
  }
}
