import 'package:material_ui/material_ui.dart';

import '../engine/actions.dart';
import '../engine/engine.dart';
import '../engine/models.dart';
import '../engine/state.dart';
import '../net/session.dart';
import 'theme.dart';
import 'widgets.dart';

/// Opens the trade sheet for [seat]. Pass [counter] to answer an offer: the
/// sheet starts from that offer flipped around, addressed back to its maker.
Future<void> showTradeSheet(BuildContext context, GameController c, GameState s, int seat, {TradeOffer? counter}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _TradeSheet(controller: c, state: s, seat: seat, counter: counter),
  );
}

class _TradeSheet extends StatefulWidget {
  const _TradeSheet({required this.controller, required this.state, required this.seat, this.counter});
  final GameController controller;
  final GameState state;
  final int seat;
  final TradeOffer? counter;

  @override
  State<_TradeSheet> createState() => _TradeSheetState();
}

class _TradeSheetState extends State<_TradeSheet> {
  Resource? _bankGive;
  Resource? _bankGet;
  late final ResourceBag _give;
  late final ResourceBag _want;

  /// Who the offer goes to; null means everyone.
  int? _to;

  GameState get s => widget.state;
  int get seat => widget.seat;
  bool get isActive => seat == s.current;
  ResourceBag get hand => s.players[seat].hand;

  @override
  void initState() {
    super.initState();
    final c = widget.counter;
    _give = c == null ? emptyBag() : {for (final r in Resource.values) r: c.want[r]!.clamp(0, hand[r]!)};
    _want = c == null ? emptyBag() : Map.of(c.give);
    _to = isActive ? c?.from : s.current;
  }

  void _bump(ResourceBag side, ResourceBag other, Resource r, int delta, int max) {
    setState(() {
      side[r] = (side[r]! + delta).clamp(0, max);
      if (side[r]! > 0) other[r] = 0; // a resource sits on one side only
    });
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ..._players(context),
            if (isActive && widget.counter == null) ...[
              const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Divider(height: 1)),
              ..._harbor(context),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _players(BuildContext context) {
    final others = [
      for (var i = 0; i < s.players.length; i++)
        if (i != seat) i,
    ];
    final total = bagTotal(_give) + bagTotal(_want);
    final title = widget.counter != null ? 'Counter-offer' : (isActive ? 'Trade with players' : 'Offer ${s.currentPlayer.name} a trade');
    return [
      Row(
        children: [
          const Icon(Icons.handshake_rounded, color: Palette.sea),
          const SizedBox(width: 8),
          Expanded(child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
        ],
      ),
      Text(
        'Any cards for any cards. Leave a side empty to make a gift or a request.',
        style: TextStyle(color: Palette.ink.withValues(alpha: 0.6), fontSize: 13),
      ),
      const SizedBox(height: 12),
      _label('Trade with'),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          if (isActive) _partner(null, 'Everyone', null),
          for (final p in others)
            if (isActive || p == s.current) _partner(p, s.players[p].name, Palette.players[s.players[p].color]),
        ],
      ),
      const SizedBox(height: 14),
      Row(
        children: [
          const SizedBox(width: 92),
          Expanded(child: Center(child: _label('You give'))),
          Expanded(child: Center(child: _label('You get'))),
        ],
      ),
      for (final r in Resource.values)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            children: [
              SizedBox(
                width: 92,
                child: Row(
                  children: [
                    ResourceIcon(r, size: 28),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(r.label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                          Text('have ${hand[r]}', style: TextStyle(fontSize: 11, color: Palette.ink.withValues(alpha: 0.55))),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _Stepper(value: _give[r]!, max: hand[r]!, onChanged: (d) => _bump(_give, _want, r, d, hand[r]!)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _Stepper(value: _want[r]!, max: 19, onChanged: (d) => _bump(_want, _give, r, d, 19)),
              ),
            ],
          ),
        ),
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: Text(
              total == 0 ? 'Add cards on either side' : '${bagTotal(_give)} for ${bagTotal(_want)}',
              style: const TextStyle(fontFamily: display, fontWeight: FontWeight.w800, fontSize: 17),
            ),
          ),
          if (total > 0)
            TextButton(
              onPressed: () => setState(() {
                _give.updateAll((_, _) => 0);
                _want.updateAll((_, _) => 0);
              }),
              child: const Text('Clear'),
            ),
        ],
      ),
      const SizedBox(height: 6),
      FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: Palette.sea),
        onPressed: total > 0
            ? () {
                widget.controller.submit(OfferTrade(seat, Map.of(_give), Map.of(_want), to: _to));
                Navigator.pop(context);
              }
            : null,
        icon: const Icon(Icons.send_rounded, size: 20),
        label: Text(_to == null ? 'Offer to everyone' : 'Offer to ${s.players[_to!].name}'),
      ),
    ];
  }

  Widget _partner(int? p, String name, Color? color) {
    final selected = _to == p;
    return ChoiceChip(
      avatar: color == null ? const Icon(Icons.groups_rounded, size: 18) : PlayerDot(color: color, size: 18),
      label: Text(name, style: const TextStyle(fontWeight: FontWeight.w800)),
      selected: selected,
      showCheckmark: false,
      selectedColor: Palette.gold.withValues(alpha: 0.35),
      side: BorderSide(color: selected ? Palette.gold : Palette.ink.withValues(alpha: 0.15), width: selected ? 2 : 1),
      onSelected: isActive ? (_) => setState(() => _to = p) : null,
    );
  }

  List<Widget> _harbor(BuildContext context) {
    int rate(Resource r) => Engine.bankRate(s, seat, r);
    final supply = Engine.bank(s);
    final give = _bankGive;
    final canBank = give != null && _bankGet != null && give != _bankGet && hand[give]! >= rate(give) && supply[_bankGet]! > 0;
    final owned = {
      for (final h in s.board.harbors)
        if ([s.board.edges[h.edge].a, s.board.edges[h.edge].b].any((v) => s.buildings[v]?.owner == seat)) h.resource?.label ?? '3:1 any',
    };
    return [
      Row(
        children: [
          const Icon(Icons.sailing_rounded, color: Palette.sea),
          const SizedBox(width: 8),
          Text('Trade with the bank', style: Theme.of(context).textTheme.titleLarge),
        ],
      ),
      Text(
        owned.isEmpty
            ? 'Build next to a harbor on the coast for better rates (3:1, or 2:1 for its resource).'
            : 'Your harbors: ${owned.join(', ')}.',
        style: TextStyle(color: Palette.ink.withValues(alpha: 0.6), fontSize: 13),
      ),
      const SizedBox(height: 12),
      _label(give == null ? 'Give' : 'Give ${rate(give)}'),
      _picker(_bankGive, (r) => setState(() => _bankGive = r), enabled: (r) => hand[r]! >= rate(r), caption: (r) => '${rate(r)} : 1'),
      const SizedBox(height: 8),
      _label('Receive 1'),
      _picker(
        _bankGet,
        (r) => setState(() => _bankGet = r),
        enabled: (r) => r != _bankGive && supply[r]! > 0,
        caption: (r) => supply[r]! > 0 ? '${supply[r]} left' : 'sold out',
      ),
      const SizedBox(height: 12),
      FilledButton(
        onPressed: canBank
            ? () {
                widget.controller.submit(BankTrade(seat, _bankGive!, _bankGet!));
                Navigator.pop(context);
              }
            : null,
        child: Text(give == null ? 'Trade with the bank' : 'Trade ${rate(give)} ${give.label} for 1'),
      ),
    ];
  }

  Widget _label(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      t.toUpperCase(),
      style: TextStyle(fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.w800, color: Palette.ink.withValues(alpha: 0.55)),
    ),
  );

  Widget _picker(
    Resource? selected,
    ValueChanged<Resource> onPick, {
    required bool Function(Resource) enabled,
    String Function(Resource)? caption,
  }) {
    return Row(
      children: [
        for (final r in Resource.values)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: _Tile(
                resource: r,
                selected: selected == r,
                enabled: enabled(r),
                onTap: () => onPick(r),
                caption: caption?.call(r) ?? r.label,
              ),
            ),
          ),
      ],
    );
  }
}

/// − count + control.
class _Stepper extends StatelessWidget {
  const _Stepper({required this.value, required this.max, required this.onChanged});
  final int value;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final active = value > 0;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      height: 40,
      decoration: BoxDecoration(
        color: active ? Palette.gold.withValues(alpha: 0.28) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: active ? Palette.gold : Palette.ink.withValues(alpha: 0.12), width: active ? 2 : 1),
      ),
      child: Row(
        children: [
          _btn(Icons.remove_rounded, value > 0 ? () => onChanged(-1) : null),
          Expanded(
            child: Center(
              child: Text(
                '$value',
                style: TextStyle(
                  fontFamily: display,
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                  color: active ? Palette.ink : Palette.ink.withValues(alpha: 0.35),
                ),
              ),
            ),
          ),
          _btn(Icons.add_rounded, value < max ? () => onChanged(1) : null),
        ],
      ),
    );
  }

  Widget _btn(IconData icon, VoidCallback? onTap) => InkResponse(
    onTap: onTap,
    radius: 20,
    child: SizedBox(
      width: 36,
      height: 40,
      child: Icon(icon, size: 20, color: onTap == null ? Palette.ink.withValues(alpha: 0.2) : Palette.seaDeep),
    ),
  );
}

class _Tile extends StatelessWidget {
  const _Tile({required this.resource, required this.selected, required this.enabled, required this.onTap, required this.caption});
  final Resource resource;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;
  final String caption;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: enabled ? 1 : 0.35,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          color: selected ? Palette.gold.withValues(alpha: 0.3) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? Palette.gold : Palette.ink.withValues(alpha: 0.1), width: selected ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              children: [
                ResourceIcon(resource, size: 30),
                const SizedBox(height: 2),
                FittedBox(
                  child: Text(caption, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
