import 'package:material_ui/material_ui.dart';

import '../engine/actions.dart';
import '../engine/engine.dart';
import '../engine/models.dart';
import '../engine/state.dart';
import '../net/session.dart';
import 'art/paint_utils.dart';
import 'theme.dart';
import 'widgets.dart';

extension CharterLook on Charter {
  Color get color => switch (this) {
    Charter.warden => const Color(0xFF3E5C76),
    Charter.roadwrights => const Color(0xFF8A5A33),
    Charter.harvest => const Color(0xFFC98E25),
    Charter.marketDay => const Color(0xFF2F8F83),
    Charter.monument => const Color(0xFF6B4E8C),
  };

  IconData get icon => switch (this) {
    Charter.warden => Icons.shield_rounded,
    Charter.roadwrights => Icons.route_rounded,
    Charter.harvest => Icons.agriculture_rounded,
    Charter.marketDay => Icons.storefront_rounded,
    Charter.monument => Icons.account_balance_rounded,
  };
}

/// A painted charter card face.
class CharterCard extends StatelessWidget {
  const CharterCard({
    super.key,
    required this.charter,
    this.count = 1,
    this.fresh = 0,
    this.width = 104,
    this.onTap,
    this.selected = false,
  });
  final Charter charter;
  final int count;
  final int fresh;
  final double width;
  final VoidCallback? onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final c = charter.color;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: width,
        height: width * 1.45,
        transform: Matrix4.translationValues(0, selected ? -8 : 0, 0),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(width * 0.1),
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [lighten(c, 0.2), darken(c, 0.25)]),
          border: Border.all(color: selected ? Palette.gold : darken(c, 0.5), width: selected ? 3 : 1.5),
          boxShadow: [BoxShadow(color: darken(c, 0.6).withValues(alpha: 0.45), blurRadius: 8, offset: const Offset(0, 4))],
        ),
        child: Stack(
          children: [
            // Inner parchment frame.
            Positioned.fill(
              child: Container(
                margin: EdgeInsets.all(width * 0.06),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(width * 0.07),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.35), width: 1.2),
                ),
              ),
            ),
            Positioned.fill(
              child: Padding(
                padding: EdgeInsets.all(width * 0.1),
                child: Column(
                  children: [
                    Container(
                      width: width * 0.5,
                      height: width * 0.5,
                      margin: EdgeInsets.only(top: width * 0.06),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.18),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.5), width: 1.5),
                      ),
                      child: Icon(charter.icon, color: Colors.white, size: width * 0.3),
                    ),
                    const Spacer(),
                    Text(
                      charter.label,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      style: TextStyle(
                        fontFamily: display,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        fontSize: width * (charter.label.split(' ').any((w) => w.length > 9) ? 0.108 : 0.13),
                        height: 1.05,
                        shadows: const [Shadow(color: Color(0x66000000), blurRadius: 4)],
                      ),
                    ),
                    SizedBox(height: width * 0.04),
                  ],
                ),
              ),
            ),
            if (count > 1) Positioned(top: width * 0.05, right: width * 0.05, child: _badge('×$count', Palette.parchment, Palette.ink)),
            if (fresh > 0) Positioned(top: width * 0.05, left: width * 0.05, child: _badge('NEW', Palette.gold, Palette.ink)),
          ],
        ),
      ),
    );
  }

  Widget _badge(String t, Color bg, Color fg) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
    child: Text(
      t,
      style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 11),
    ),
  );
}

Future<void> showChartersSheet(BuildContext context, GameController c, GameState s, int seat) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _ChartersSheet(controller: c, state: s, seat: seat),
  );
}

class _ChartersSheet extends StatefulWidget {
  const _ChartersSheet({required this.controller, required this.state, required this.seat});
  final GameController controller;
  final GameState state;
  final int seat;

  @override
  State<_ChartersSheet> createState() => _ChartersSheetState();
}

class _ChartersSheetState extends State<_ChartersSheet> {
  Charter? _selected;
  Resource? _r1;
  Resource? _r2;

  GameState get s => widget.state;
  Player get me => s.players[widget.seat];

  @override
  Widget build(BuildContext context) {
    final owned = [
      for (final c in Charter.values)
        if (me.charters[c]! + me.freshCharters[c]! > 0) c,
    ];
    final canBuy = Engine.check(s, BuyCharter(widget.seat)) == null;
    final playable = Engine.playableCharters(s, widget.seat);
    final sel = _selected;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Icon(Icons.style_rounded, color: Palette.sea),
                const SizedBox(width: 8),
                Text('Charters', style: Theme.of(context).textTheme.titleLarge),
                const Spacer(),
                Text(
                  '${s.deck.length} left in the deck',
                  style: TextStyle(color: Palette.ink.withValues(alpha: 0.6), fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(16)),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Draw a charter', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        const SizedBox(height: 4),
                        CostRow(Rules.charterCost, size: 22),
                      ],
                    ),
                  ),
                  FilledButton(
                    onPressed: canBuy ? () => widget.controller.submit(BuyCharter(widget.seat)).then((_) => _close()) : null,
                    child: const Text('Buy'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'YOUR CHARTERS',
              style: TextStyle(fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.w800, color: Palette.ink.withValues(alpha: 0.55)),
            ),
            const SizedBox(height: 10),
            if (owned.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: Text(
                  'No charters yet.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Palette.ink.withValues(alpha: 0.5)),
                ),
              )
            else
              SizedBox(
                height: 104 * 1.45 + 12,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.only(top: 10),
                  itemCount: owned.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (_, i) {
                    final c = owned[i];
                    return CharterCard(
                      charter: c,
                      count: me.charters[c]! + me.freshCharters[c]!,
                      fresh: me.freshCharters[c]!,
                      selected: sel == c,
                      onTap: () => setState(() {
                        _selected = c;
                        _r1 = _r2 = null;
                      }),
                    );
                  },
                ),
              ),
            if (sel != null) ...[
              const SizedBox(height: 12),
              Text(sel.label, style: Theme.of(context).textTheme.titleMedium),
              Text(sel.rule, style: const TextStyle(fontSize: 14, height: 1.35)),
              if (sel == Charter.harvest || sel == Charter.marketDay) ...[
                const SizedBox(height: 10),
                _resourcePicker(sel == Charter.harvest ? 'First' : 'Resource', _r1, (r) => setState(() => _r1 = r)),
                if (sel == Charter.harvest) _resourcePicker('Second', _r2, (r) => setState(() => _r2 = r)),
              ],
              const SizedBox(height: 10),
              if (sel != Charter.monument)
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: sel.color),
                  onPressed: playable.contains(sel) && _ready(sel)
                      ? () => widget.controller.submit(PlayCharter(widget.seat, sel, first: _r1, second: _r2)).then((_) => _close())
                      : null,
                  icon: Icon(sel.icon),
                  label: Text(_playLabel(sel, playable)),
                ),
            ],
            const SizedBox(height: 14),
            Text(
              'One charter per turn, never on the turn you bought it. Wardens may be played before you roll. '
              'The first to play ${Rules.grandWatchMinimum} wardens holds the Grand Watch (+${Rules.grandWatchPoints} points) until someone plays more.',
              style: TextStyle(fontSize: 12.5, color: Palette.ink.withValues(alpha: 0.6), height: 1.35),
            ),
          ],
        ),
      ),
    );
  }

  bool _ready(Charter c) => switch (c) {
    Charter.harvest => _r1 != null && _r2 != null,
    Charter.marketDay => _r1 != null,
    _ => true,
  };

  String _playLabel(Charter c, List<Charter> playable) {
    if (playable.contains(c)) return 'Play ${c.label}';
    if (me.charters[c]! == 0) return 'Playable next turn';
    if (s.charterPlayed) return 'Already played one this turn';
    return 'Cannot play right now';
  }

  void _close() {
    if (mounted) Navigator.pop(context);
  }

  Widget _resourcePicker(String label, Resource? value, ValueChanged<Resource> onPick) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      children: [
        SizedBox(
          width: 74,
          child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
        for (final r in Resource.values)
          Expanded(
            child: GestureDetector(
              onTap: () => onPick(r),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                margin: const EdgeInsets.symmetric(horizontal: 2),
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(
                  color: value == r ? Palette.gold.withValues(alpha: 0.3) : Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: value == r ? Palette.gold : Palette.ink.withValues(alpha: 0.1), width: value == r ? 2 : 1),
                ),
                child: ResourceIcon(r, size: 26),
              ),
            ),
          ),
      ],
    ),
  );
}
