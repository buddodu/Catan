/// Core vocabulary of Hexhaven.
library;

enum Resource { timber, stone, wool, grain, ember }

extension ResourceInfo on Resource {
  String get label => switch (this) {
        Resource.timber => 'Timber',
        Resource.stone => 'Stone',
        Resource.wool => 'Wool',
        Resource.grain => 'Grain',
        Resource.ember => 'Ember',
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
        Terrain.quarry => 'Quarry',
        Terrain.pasture => 'Pasture',
        Terrain.fields => 'Fields',
        Terrain.emberPeaks => 'Ember Peaks',
        Terrain.wastes => 'Wastes',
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

bool bagCovers(ResourceBag have, ResourceBag need) =>
    Resource.values.every((r) => (have[r] ?? 0) >= (need[r] ?? 0));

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

  /// Default bank rate, and the better rate a player gets once they own a Keep.
  static const int bankRate = 4;
  static const int keepBankRate = 3;

  static const int maxPaths = 15;
  static const int maxHamlets = 5;
  static const int maxKeeps = 4;
}
