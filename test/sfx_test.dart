import 'package:flutter_test/flutter_test.dart';
import 'package:hexhaven/engine/actions.dart';
import 'package:hexhaven/engine/engine.dart';
import 'package:hexhaven/ui/sfx.dart';

void main() {
  test('each kind of move picks a fitting sound', () {
    bool mine(int p) => p == 0;
    var s = Engine.newGame(names: ['Ada', 'Bo'], seed: 4);
    final v = Engine.legalHamletSpots(s, 0).first;
    var next = Engine.apply(s, PlaceHamlet(0, v));
    expect(Sfx.soundFor(s, next, mine: mine), Sound.build);
    // Undo goes back in time: stay quiet.
    expect(Sfx.soundFor(next, s, mine: mine), isNull);
    s = next;
    next = Engine.apply(s, PlacePath(0, Engine.legalPathSpots(s, 0).first));
    expect(Sfx.soundFor(s, next, mine: mine), Sound.build);
    while (next.phase.name == 'setup') {
      final p = next.current;
      next = Engine.apply(next, PlaceHamlet(p, Engine.legalHamletSpots(next, p).first));
      next = Engine.apply(next, PlacePath(p, Engine.legalPathSpots(next, p).first));
    }
    final rolled = Engine.apply(next, RollDice(next.current));
    expect(Sfx.soundFor(next, rolled, mine: mine), Sound.dice);
  });
}
