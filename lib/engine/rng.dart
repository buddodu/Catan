/// Small deterministic PRNG (mulberry32).
///
/// Dart's [Random] is not guaranteed to produce the same sequence on every
/// platform, and every device in a game must agree on dice rolls and board
/// layout, so the engine uses its own generator whose state lives in the
/// serialized game state.
class Rng {
  Rng(int seed) : state = seed & 0xFFFFFFFF;

  int state;

  int nextUint32() {
    state = (state + 0x6D2B79F5) & 0xFFFFFFFF;
    var t = state;
    t = _imul(t ^ (t >>> 15), t | 1);
    t ^= (t + _imul(t ^ (t >>> 7), t | 61)) & 0xFFFFFFFF;
    return (t ^ (t >>> 14)) & 0xFFFFFFFF;
  }

  /// Uniform integer in [0, max).
  int nextInt(int max) => nextUint32() % max;

  void shuffle<T>(List<T> list) {
    for (var i = list.length - 1; i > 0; i--) {
      final j = nextInt(i + 1);
      final tmp = list[i];
      list[i] = list[j];
      list[j] = tmp;
    }
  }

  static int _imul(int a, int b) => (a * b) & 0xFFFFFFFF;
}
