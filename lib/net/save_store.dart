import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../engine/state.dart';

/// A game on this phone that can be resumed later.
class SavedGame {
  SavedGame({required this.state, required this.bots, required this.savedAt});
  final GameState state;
  final Set<int> bots;
  final DateTime savedAt;

  Map<String, dynamic> toJson() => {'v': 1, 'state': state.toJson(), 'bots': bots.toList()..sort(), 'savedAt': savedAt.toIso8601String()};

  factory SavedGame.fromJson(Map<String, dynamic> j) => SavedGame(
    state: GameState.fromJson((j['state'] as Map).cast<String, dynamic>()),
    bots: {for (final b in j['bots'] as List) b as int},
    savedAt: DateTime.parse(j['savedAt'] as String),
  );
}

/// Keeps the current local game on disk so it survives the app closing.
class SaveStore {
  SaveStore({Future<Directory> Function()? directory}) : _directory = directory ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _directory;

  static final SaveStore instance = SaveStore();

  Future<File> _file() async {
    final dir = await _directory();
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return File('${dir.path}/current_game.json');
  }

  /// Saves and clears run one at a time, in order.
  Future<void> _queue = Future.value();

  Future<void> _enqueue(Future<void> Function() job) => _queue = _queue.then((_) => job()).catchError((Object _) {});

  /// Writes atomically: a crash mid-write never leaves a broken save.
  Future<void> save(SavedGame game) {
    final text = jsonEncode(game.toJson());
    return _enqueue(() async {
      final f = await _file();
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(text, flush: true);
      await tmp.rename(f.path);
    });
  }

  Future<SavedGame?> load() async {
    await _queue;
    try {
      final f = await _file();
      if (!f.existsSync()) return null;
      return SavedGame.fromJson(jsonDecode(await f.readAsString()) as Map<String, dynamic>);
    } catch (_) {
      return null; // unreadable or from an incompatible version
    }
  }

  Future<void> clear() => _enqueue(() async {
    final f = await _file();
    if (f.existsSync()) await f.delete();
  });
}
