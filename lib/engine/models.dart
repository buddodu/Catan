/// Core vocabulary of Hexhaven.
library;

/// Wire names are kept stable for saves and nearby play: `stone` is shown
/// as Brick and `ember` as Ore.
enum Resource { timber, stone, wool, grain, ember }

extension ResourceInfo on Resource {
  String get label => switch (this) {
    Resource.timber => 'Timber',
    Resource.stone => 'Brick',
    Resource.wool => 'Wool',
    Resource.grain => 'Grain',
    Resource.ember => 'Ore',
  };
}

enum Terrain { forest, quarry, pasture, fields, emberPeaks, wastes }

extension TerrainInfo on Terrain {
  Resource? get produces => switch (this) {
    Terrain.forest => Resource.timber,
    Terrain.quarry => Resource.stone,
    Terrain.pasture => Resource.wool,
    Terrain.fields => Resource.grain,
    Terrain.emberPeaks => Resource.ember,
    Terrain.wastes => null,
  };

  String get label => switch (this) {
    Terrain.forest => 'Forest',
    Terrain.quarry => 'Clay Hills',
    Terrain.pasture => 'Pasture',
    Terrain.fields => 'Fields',
    Terrain.emberPeaks => 'Mountains',
    Terrain.wastes => 'Wastes',
  };
}

/// Hexhaven's development cards. Bought from a shuffled deck, kept hidden,
/// and played one per turn (never on the turn they were bought).
enum Charter { warden, roadwrights, harvest, marketDay, monument }

extension CharterInfo on Charter {
  String get label => switch (this) {
    Charter.warden => 'Warden',
    Charter.roadwrights => 'Roadwrights',
    Charter.harvest => 'Bountiful Harvest',
    Charter.marketDay => 'Market Day',
    Charter.monument => 'Monument',
  };

  String get rule => switch (this) {
    Charter.warden => 'Move the storm and raid a neighbor. You may play it before rolling. Three wardens earn the Grand Watch.',
    Charter.roadwrights => 'Build two paths for free.',
    Charter.harvest => 'Take any two resources from the bank.',
    Charter.marketDay => 'Name a resource. Every other player gives you all of theirs.',
    Charter.monument => 'Worth 1 point. Stays secret until the game ends, and needs no playing.',
  };

  /// How many of each are in the deck.
  int get copies => switch (this) {
    Charter.warden => 14,
    Charter.roadwrights => 2,
    Charter.harvest => 2,
    Charter.marketDay => 2,
    Charter.monument => 5,
  };
}

/// A bag of resources. Immutable-friendly helpers live on [ResourceBag].
typedef ResourceBag = Map<Resource, int>;

ResourceBag emptyBag() => {for (final r in Resource.values) r: 0};

ResourceBag bag({int timber = 0, int stone = 0, int wool = 0, int grain = 0, int ember = 0}) => {
  Resource.timber: timber,
  Resource.stone: stone,
  Resource.wool: wool,
  Resource.grain: grain,
  Resource.ember: ember,
};

int bagTotal(ResourceBag b) => b.values.fold(0, (a, c) => a + c);

bool bagCovers(ResourceBag have, ResourceBag need) => Resource.values.every((r) => (have[r] ?? 0) >= (need[r] ?? 0));

Map<String, int> bagToJson(ResourceBag b) => {for (final e in b.entries) e.key.name: e.value};

ResourceBag bagFromJson(Map<String, dynamic> j) {
  final b = emptyBag();
  for (final e in j.entries) {
    b[Resource.values.byName(e.key)] = (e.value as num).toInt();
  }
  return b;
}

/// Building costs and scoring. These are Hexhaven's own numbers.
class Rules {
  static final ResourceBag pathCost = bag(timber: 1, stone: 1);
  static final ResourceBag hamletCost = bag(timber: 1, stone: 1, wool: 1, grain: 1);
  static final ResourceBag keepCost = bag(grain: 2, ember: 3);

  static const int victoryPoints = 10;
  static const int hamletPoints = 1;
  static const int keepPoints = 2;
  static const int longestPathPoints = 2;
  static const int longestPathMinimum = 5;

  /// Hexhaven twist: storms only bite players hoarding more than this many cards.
  static const int stormHandLimit = 9;

  /// Bank rate without a harbor. Harbors give 3:1 (any) or 2:1 (one resource).
  static const int bankRate = 4;

  /// The bank holds this many of each resource; it can run out.
  static const int bankSupply = 19;

  static final ResourceBag charterCost = bag(wool: 1, grain: 1, ember: 1);
  static const int grandWatchMinimum = 3;
  static const int grandWatchPoints = 2;
  static const int monumentPoints = 1;
  static const int freePathsPerCharter = 2;

  static const int maxPaths = 15;
  static const int maxHamlets = 5;
  static const int maxKeeps = 4;
}
