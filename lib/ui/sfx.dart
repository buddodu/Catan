import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../engine/models.dart';
import '../engine/state.dart';

enum Sound { dice, build, trade, turn, storm, card, win }

/// Sound effects and haptics. Sounds follow the phone's silent switch, so
/// a muted phone on a plane stays quiet; haptics always play.
class Sfx {
  Sfx._();
  static final Sfx instance = Sfx._();

  /// Whether sound effects play. Saved between launches.
  final ValueNotifier<bool> enabled = ValueNotifier(true);

  final Map<Sound, AudioPlayer> _players = {};
  bool _ready = false;

  static bool get _inTest => !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  Future<File> _settings() async => File('${(await getApplicationSupportDirectory()).path}/settings.json');

  Future<void> init() async {
    if (_inTest || _ready) return;
    _ready = true;
    try {
      final f = await _settings();
      if (f.existsSync()) enabled.value = (jsonDecode(await f.readAsString()) as Map)['sound'] as bool? ?? true;
      await AudioPlayer.global.setAudioContext(AudioContextConfig(respectSilence: true).build());
      for (final s in Sound.values) {
        final p = AudioPlayer();
        await p.setPlayerMode(PlayerMode.lowLatency);
        await p.setReleaseMode(ReleaseMode.stop);
        await p.setSource(AssetSource('sounds/${s.name}.wav'));
        _players[s] = p;
      }
    } catch (_) {
      // Sound is a nicety: the game plays fine without it.
    }
  }

  Future<void> setEnabled(bool on) async {
    enabled.value = on;
    if (_inTest) return;
    try {
      final f = await _settings();
      await f.parent.create(recursive: true);
      await f.writeAsString(jsonEncode({'sound': on}));
    } catch (_) {}
  }

  void play(Sound s, {Duration delay = Duration.zero}) {
    _haptic(s);
    if (!enabled.value) return;
    final p = _players[s];
    if (p == null) return;
    Future<void>.delayed(delay, () async {
      try {
        await p.stop();
        await p.resume();
      } catch (_) {}
    });
  }

  void _haptic(Sound s) {
    if (_inTest) return;
    switch (s) {
      case Sound.dice || Sound.storm:
        HapticFeedback.mediumImpact();
      case Sound.build:
        HapticFeedback.lightImpact();
      case Sound.win:
        HapticFeedback.heavyImpact();
      case Sound.turn || Sound.trade || Sound.card:
        HapticFeedback.selectionClick();
    }
  }

  /// Picks the one sound that best describes a change of state.
  /// [mine] tells whether a seat belongs to a person on this phone.
  static Sound? soundFor(GameState before, GameState after, {required bool Function(int) mine}) {
    if (after.version <= before.version) return null; // undo or a stale update
    if (after.winner != null && before.winner == null) return Sound.win;
    final rolled = after.lastRoll != null && before.phase == Phase.roll && after.phase != Phase.roll && after.turn == before.turn;
    if (rolled) return Sound.dice;
    if (after.stormTile != before.stormTile) return Sound.storm;
    if (after.buildings.length != before.buildings.length ||
        after.paths.length != before.paths.length ||
        after.buildings.values.where((b) => b.isKeep).length != before.buildings.values.where((b) => b.isKeep).length) {
      return Sound.build;
    }
    if (after.deck.length != before.deck.length || (after.charterPlayed && !before.charterPlayed)) return Sound.card;
    for (var i = 0; i < after.players.length; i++) {
      if (Resource.values.any((r) => (after.players[i].hand[r] ?? 0) != (before.players[i].hand[r] ?? 0))) {
        return before.phase == Phase.discard ? Sound.card : Sound.trade;
      }
    }
    if (after.current != before.current && mine(after.current)) return Sound.turn;
    return null;
  }
}
