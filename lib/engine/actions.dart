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
      'offer' => OfferTrade(p, b('give'), b('want')),
      'accept' => AcceptTrade(p),
      'cancel' => CancelTrade(p),
      'end' => EndTurn(p),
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

class OfferTrade extends GameAction {
  const OfferTrade(super.player, this.give, this.want);
  final ResourceBag give;
  final ResourceBag want;
  @override
  String get type => 'offer';
  @override
  Map<String, dynamic> get fields => {'give': bagToJson(give), 'want': bagToJson(want)};
}

class AcceptTrade extends GameAction {
  const AcceptTrade(super.player);
  @override
  String get type => 'accept';
}

class CancelTrade extends GameAction {
  const CancelTrade(super.player);
  @override
  String get type => 'cancel';
}

class EndTurn extends GameAction {
  const EndTurn(super.player);
  @override
  String get type => 'end';
}
