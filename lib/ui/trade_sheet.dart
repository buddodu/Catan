import 'package:material_ui/material_ui.dart';

import '../engine/actions.dart';
import '../engine/engine.dart';
import '../engine/models.dart';
import '../engine/state.dart';
import '../net/session.dart';
import 'theme.dart';

Future<void> showTradeSheet(BuildContext context, GameController c, GameState s, int seat) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Palette.parchment,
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
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Trade with the harbor ($rate : 1)', style: Theme.of(context).textTheme.titleMedium),
          if (rate == Rules.keepBankRate)
            const Text('Your keep earns you the better rate.', style: TextStyle(fontSize: 12)),
          const SizedBox(height: 6),
          const Text('Give'),
          _picker(_bankGive, (r) => setState(() => _bankGive = r), enabled: (r) => hand[r]! >= rate),
          const Text('Get'),
          _picker(_bankGet, (r) => setState(() => _bankGet = r), enabled: (r) => r != _bankGive),
          const SizedBox(height: 6),
          FilledButton(
            onPressed: _bankGive != null && _bankGet != null && _bankGive != _bankGet && hand[_bankGive]! >= rate
                ? () {
                    widget.controller.submit(BankTrade(widget.seat, _bankGive!, _bankGet!));
                    Navigator.pop(context);
                  }
                : null,
            child: const Text('Trade with harbor'),
          ),
          const Divider(height: 28),
          Text('Offer to other players', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          _stepperRow('You give', _give, max: (r) => hand[r]!),
          _stepperRow('You want', _want, max: (_) => 9),
          const SizedBox(height: 6),
          FilledButton.tonal(
            onPressed: bagTotal(_give) > 0 && bagTotal(_want) > 0
                ? () {
                    widget.controller.submit(OfferTrade(widget.seat, Map.of(_give), Map.of(_want)));
                    Navigator.pop(context);
                  }
                : null,
            child: const Text('Make offer'),
          ),
        ]),
      ),
    );
  }

  Widget _picker(Resource? selected, ValueChanged<Resource> onPick, {required bool Function(Resource) enabled}) {
    return Wrap(spacing: 6, children: [
      for (final r in Resource.values)
        ChoiceChip(
          label: Text('${Palette.resourceGlyph(r)} ${r.label}'),
          selected: selected == r,
          onSelected: enabled(r) ? (_) => onPick(r) : null,
        ),
    ]);
  }

  Widget _stepperRow(String label, ResourceBag b, {required int Function(Resource) max}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        SizedBox(width: 70, child: Text(label)),
        for (final r in Resource.values)
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => b[r] = b[r]! < max(r) ? b[r]! + 1 : 0),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 2),
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(
                  color: b[r]! > 0 ? Palette.resource(r).withValues(alpha: 0.45) : Colors.black12,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(children: [
                  Text(Palette.resourceGlyph(r)),
                  Text('${b[r]}', style: const TextStyle(fontWeight: FontWeight.bold)),
                ]),
              ),
            ),
          ),
      ]),
    );
  }
}
