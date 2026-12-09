import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'ui/home_screen.dart';
import 'ui/sfx.dart';
import 'ui/theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  Sfx.instance.init();
  runApp(const HexhavenApp());
}

class HexhavenApp extends StatelessWidget {
  const HexhavenApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(title: 'Hexhaven', debugShowCheckedModeBanner: false, theme: hexhavenTheme(), home: const HomeScreen());
  }
}
