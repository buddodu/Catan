import 'package:material_ui/material_ui.dart';

import '../engine/actions.dart';
import '../engine/engine.dart';
import '../engine/models.dart';
import '../engine/state.dart';
import '../net/session.dart';
import 'theme.dart';
import 'widgets.dart';

Future<void> showTradeSheet(BuildContext context, GameController c, GameState s, int seat) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _TradeSheet(controller: c, state: s, seat: seat),
  );
}

class _TradeSheet extends StatefulWidget {
  const _TradeSheet({required this.controller, required this.state, required this.seat});
  final GameController controller;
  final GameState state;
  final int seat;

  @override
  State<_TradeSheet> createState() => _TradeSheetState();
}

class _TradeSheetState extends State<_TradeSheet> {
  Resource? _bankGive;
  Resource? _bankGet;
  final ResourceBag _give = emptyBag();
  final ResourceBag _want = emptyBag();

  ResourceBag get hand => widget.state.players[widget.seat].hand;

  @override
  Widget build(BuildContext context) {
    final rate = Engine.bankRate(widget.state, widget.seat);
    final canBank = _bankGive != null && _bankGet != null && _bankGive != _bankGet && hand[_bankGive]! >= rate;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.sailing_rounded, color: Palette.sea),
                const SizedBox(width: 8),
                Text('The harbor', style: Theme.of(context).textTheme.titleLarge),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: Palette.sea, borderRadius: BorderRadius.circular(12)),
                  child: Text(
                    '$rate : 1',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            Text(
              rate == Rules.keepBankRate ? 'Your keep earns you the merchant rate.' : 'Own a keep to trade at ${Rules.keepBankRate} : 1.',
              style: TextStyle(color: Palette.ink.withValues(alpha: 0.6), fontSize: 13),
            ),
            const SizedBox(height: 12),
            _label('Give $rate'),
            _picker(_bankGive, (r) => setState(() => _bankGive = r), enabled: (r) => hand[r]! >= rate),
            const SizedBox(height: 8),
            _label('Receive 1'),
            _picker(_bankGet, (r) => setState(() => _bankGet = r), enabled: (r) => r != _bankGive),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: canBank
                  ? () {
                      widget.controller.submit(BankTrade(widget.seat, _bankGive!, _bankGet!));
                      Navigator.pop(context);
                    }
                  : null,
              child: const Text('Trade with the harbor'),
            ),
            const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Divider(height: 1)),
            Row(
              children: [
                const Icon(Icons.handshake_rounded, color: Palette.sea),
                const SizedBox(width: 8),
                Text('Offer to players', style: Theme.of(context).textTheme.titleLarge),
              ],
            ),
            Text(
              'Tap a card to add one. Tap again past the limit to reset.',
              style: TextStyle(color: Palette.ink.withValues(alpha: 0.6), fontSize: 13),
            ),
            const SizedBox(height: 10),
            _label('You give'),
            _stepperRow(_give, max: (r) => hand[r]!),
            const SizedBox(height: 8),
            _label('You want'),
            _stepperRow(_want, max: (_) => 9),
            const SizedBox(height: 12),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Palette.sea),
              onPressed: bagTotal(_give) > 0 && bagTotal(_want) > 0
                  ? () {
                      widget.controller.submit(OfferTrade(widget.seat, Map.of(_give), Map.of(_want)));
                      Navigator.pop(context);
                    }
                  : null,
              child: const Text('Make offer'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _label(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      t.toUpperCase(),
      style: TextStyle(fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.w800, color: Palette.ink.withValues(alpha: 0.55)),
    ),
  );

  Widget _picker(Resource? selected, ValueChanged<Resource> onPick, {required bool Function(Resource) enabled}) {
    return Row(
      children: [
        for (final r in Resource.values)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: _Tile(resource: r, selected: selected == r, enabled: enabled(r), onTap: () => onPick(r), caption: r.label),
            ),
          ),
      ],
    );
  }

  Widget _stepperRow(ResourceBag b, {required int Function(Resource) max}) {
    return Row(
      children: [
        for (final r in Resource.values)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: _Tile(
                resource: r,
                selected: b[r]! > 0,
                enabled: max(r) > 0,
                onTap: () => setState(() => b[r] = b[r]! < max(r) ? b[r]! + 1 : 0),
                caption: '× ${b[r]}',
              ),
            ),
          ),
      ],
    );
  }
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
