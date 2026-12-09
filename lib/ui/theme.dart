import 'package:material_ui/material_ui.dart';

class Palette {
  static const sea = Color(0xFF1C6B7E);
  static const seaDeep = Color(0xFF0B3443);
  static const night = Color(0xFF0A2733);
  static const sand = Color(0xFFEEDDAA);
  static const ink = Color(0xFF2A211B);
  static const parchment = Color(0xFFFAF3E3);
  static const parchmentDark = Color(0xFFEFE2C4);
  static const gold = Color(0xFFE7B04A);
  static const danger = Color(0xFFB8322A);

  static const players = [
    Color(0xFFD9483B), // ember red
    Color(0xFF3B7DD8), // tide blue
    Color(0xFFF2F0E6), // pearl
    Color(0xFFE88B2E), // amber
  ];

  static const playerNames = ['Ember', 'Tide', 'Pearl', 'Amber'];
}

const display = 'Fraunces';

ThemeData hexhavenTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: Palette.sea,
    brightness: Brightness.light,
  ).copyWith(primary: Palette.seaDeep, surface: Palette.parchment);
  final base = ThemeData(colorScheme: scheme, useMaterial3: true, fontFamily: 'Nunito');
  return base.copyWith(
    scaffoldBackgroundColor: Palette.parchment,
    textTheme: base.textTheme.copyWith(
      headlineLarge: const TextStyle(fontFamily: display, fontWeight: FontWeight.w800, color: Palette.ink),
      headlineMedium: const TextStyle(fontFamily: display, fontWeight: FontWeight.w800, color: Palette.ink),
      titleLarge: const TextStyle(fontFamily: display, fontWeight: FontWeight.w800, color: Palette.ink),
      titleMedium: const TextStyle(fontFamily: display, fontWeight: FontWeight.w600, fontSize: 18, color: Palette.ink),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Palette.seaDeep,
      foregroundColor: Colors.white,
      titleTextStyle: TextStyle(fontFamily: display, fontWeight: FontWeight.w800, fontSize: 22, color: Colors.white),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Palette.seaDeep,
        minimumSize: const Size(48, 50),
        textStyle: const TextStyle(fontFamily: 'Nunito', fontWeight: FontWeight.w800, fontSize: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Palette.parchment,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titleTextStyle: const TextStyle(fontFamily: display, fontWeight: FontWeight.w800, fontSize: 24, color: Palette.ink),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Palette.parchment,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      showDragHandle: true,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
    ),
  );
}
