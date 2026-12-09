import 'package:material_ui/material_ui.dart';

import '../engine/models.dart';

class Palette {
  static const sea = Color(0xFF1E5F7A);
  static const seaDeep = Color(0xFF123F55);
  static const sand = Color(0xFFE9D8A6);
  static const ink = Color(0xFF1B1B1F);
  static const parchment = Color(0xFFFBF5E6);

  static const players = [
    Color(0xFFD64545), // ember red
    Color(0xFF3D7DD8), // tide blue
    Color(0xFFF2A93B), // amber
    Color(0xFF8E5BD6), // dusk violet
  ];

  static Color terrain(Terrain t) => switch (t) {
        Terrain.forest => const Color(0xFF3F7D3A),
        Terrain.quarry => const Color(0xFF9A8F86),
        Terrain.pasture => const Color(0xFF9BCB5E),
        Terrain.fields => const Color(0xFFE3B945),
        Terrain.emberPeaks => const Color(0xFFB4533A),
        Terrain.wastes => const Color(0xFFD8C79B),
      };

  static String terrainGlyph(Terrain t) => switch (t) {
        Terrain.forest => '🌲',
        Terrain.quarry => '🪨',
        Terrain.pasture => '🐑',
        Terrain.fields => '🌾',
        Terrain.emberPeaks => '🔥',
        Terrain.wastes => '🏜️',
      };

  static String resourceGlyph(Resource r) => switch (r) {
        Resource.timber => '🪵',
        Resource.stone => '🪨',
        Resource.wool => '🧶',
        Resource.grain => '🌾',
        Resource.ember => '🔥',
      };

  static Color resource(Resource r) => switch (r) {
        Resource.timber => terrain(Terrain.forest),
        Resource.stone => terrain(Terrain.quarry),
        Resource.wool => terrain(Terrain.pasture),
        Resource.grain => terrain(Terrain.fields),
        Resource.ember => terrain(Terrain.emberPeaks),
      };
}

ThemeData hexhavenTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: Palette.sea, brightness: Brightness.light).copyWith(
    surface: Palette.parchment,
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: Palette.parchment,
    useMaterial3: true,
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(48, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
    ),
  );
}
