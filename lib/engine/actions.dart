import 'models.dart';

/// Everything a player can do. Actions are plain data so they can be sent
/// over any transport and replayed by the engine on any device.
sealed class GameAction {
  const GameAction(this.player);
  final int player;

  String get type;
  Map<String, dynamic> get fields => const {};

  Map<String, dynamic> toJson() => {'type': type, 'p': player, ...fields};

  static GameAction fromJson(Map<String, dynamic> j) {
    final p = j['p'] as int;
    ResourceBag b(String k) => bagFromJson((j[k] as Map).cast<String, dynamic>());
    return switch (j['type'] as String) {
      'hamlet' => PlaceHamlet(p, j['v'] as int),
      'path' => PlacePath(p, j['e'] as int),
      'keep' => UpgradeKeep(p, j['v'] as int),
      'roll' => RollDice(p),
      'storm' => MoveStorm(p, j['t'] as int, j['victim'] as int?),
      'bank' => BankTrade(p, Resource.values.byName(j['give'] as String), Resource.values.byName(j['get'] as String)),
      'offer' => OfferTrade(p, b('give'), b('want'), to: j['to'] as int?),
      'accept' => AcceptTrade(p, j['id'] as int),
      'cancel' => CancelTrade(p, j['id'] as int),
      'discard' => DiscardCards(p, b('cards')),
      'buy' => BuyCharter(p),
      'play' => PlayCharter(
        p,
        Charter.values.byName(j['c'] as String),
        first: j['r1'] == null ? null : Resource.values.byName(j['r1'] as String),
        second: j['r2'] == null ? null : Resource.values.byName(j['r2'] as String),
      ),
      'end' => EndTurn(p),
      'timers' => ProposeTimers(p, j['turn'] as int?, j['trade'] as int?),
      'vote' => VoteTimers(p, j['yes'] as bool),
      final t => throw FormatException('Unknown action $t'),
    };
  }
}

class PlaceHamlet extends GameAction {
  const PlaceHamlet(super.player, this.vertex);
  final int vertex;
  @override
  String get type => 'hamlet';
  @override
  Map<String, dynamic> get fields => {'v': vertex};
}

class PlacePath extends GameAction {
  const PlacePath(super.player, this.edge);
  final int edge;
  @override
  String get type => 'path';
  @override
  Map<String, dynamic> get fields => {'e': edge};
}

class UpgradeKeep extends GameAction {
  const UpgradeKeep(super.player, this.vertex);
  final int vertex;
  @override
  String get type => 'keep';
  @override
  Map<String, dynamic> get fields => {'v': vertex};
}

class RollDice extends GameAction {
  const RollDice(super.player);
  @override
  String get type => 'roll';
}

class MoveStorm extends GameAction {
  const MoveStorm(super.player, this.tile, this.victim);
  final int tile;
  final int? victim;
  @override
  String get type => 'storm';
  @override
  Map<String, dynamic> get fields => {'t': tile, 'victim': victim};
}

class BankTrade extends GameAction {
  const BankTrade(super.player, this.give, this.get);
  final Resource give;
  final Resource get;
  @override
  String get type => 'bank';
  @override
  Map<String, dynamic> get fields => {'give': give.name, 'get': get.name};
}

/// Propose a trade of any cards for any cards. The player whose turn it is
/// may offer to one player ([to]) or to everyone (null). Anyone else may
/// propose (or counter) only to the player whose turn it is.
class OfferTrade extends GameAction {
  const OfferTrade(super.player, this.give, this.want, {this.to});
  final ResourceBag give;
  final ResourceBag want;
  final int? to;
  @override
  String get type => 'offer';
  @override
  Map<String, dynamic> get fields => {'give': bagToJson(give), 'want': bagToJson(want), 'to': to};
}

/// Accept the open offer [offerId]. Only a player it is addressed to may.
class AcceptTrade extends GameAction {
  const AcceptTrade(super.player, this.offerId);
  final int offerId;
  @override
  String get type => 'accept';
  @override
  Map<String, dynamic> get fields => {'id': offerId};
}

/// Withdraw your own offer, or decline one addressed to you.
class CancelTrade extends GameAction {
  const CancelTrade(super.player, this.offerId);
  final int offerId;
  @override
  String get type => 'cancel';
  @override
  Map<String, dynamic> get fields => {'id': offerId};
}

/// After a 7, a player over the hand limit picks which cards to lose.
class DiscardCards extends GameAction {
  const DiscardCards(super.player, this.cards);
  final ResourceBag cards;
  @override
  String get type => 'discard';
  @override
  Map<String, dynamic> get fields => {'cards': bagToJson(cards)};
}

class BuyCharter extends GameAction {
  const BuyCharter(super.player);
  @override
  String get type => 'buy';
}

/// Play a charter. Harvest uses [first] and [second]; Market Day uses [first].
class PlayCharter extends GameAction {
  const PlayCharter(super.player, this.charter, {this.first, this.second});
  final Charter charter;
  final Resource? first;
  final Resource? second;
  @override
  String get type => 'play';
  @override
  Map<String, dynamic> get fields => {'c': charter.name, 'r1': first?.name, 'r2': second?.name};
}

class EndTurn extends GameAction {
  const EndTurn(super.player);
  @override
  String get type => 'end';
}

/// Suggest timer rules (null = no limit). They apply once everyone accepts.
class ProposeTimers extends GameAction {
  const ProposeTimers(super.player, this.turnSeconds, this.tradeSeconds);
  final int? turnSeconds;
  final int? tradeSeconds;
  @override
  String get type => 'timers';
  @override
  Map<String, dynamic> get fields => {'turn': turnSeconds, 'trade': tradeSeconds};
}

/// Accept or refuse the suggested timer rules.
class VoteTimers extends GameAction {
  const VoteTimers(super.player, this.yes);
  final bool yes;
  @override
  String get type => 'vote';
  @override
  Map<String, dynamic> get fields => {'yes': yes};
}
