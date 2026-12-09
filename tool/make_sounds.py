"""Synthesizes Hexhaven's sound effects. Run: python3 tool/make_sounds.py"""
import wave, numpy as np, os

SR = 22050
OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'sounds')
rng = np.random.default_rng(7)

def t(d): return np.arange(int(SR * d)) / SR

def env(n, a=0.005, decay=8.0):
    x = np.arange(n) / SR
    e = np.exp(-x * decay)
    att = int(SR * a)
    if att: e[:att] *= np.linspace(0, 1, att)
    return e

def tone(f, d, decay=6, harm=(1, .5, .25), a=0.005):
    x = t(d); s = sum(h * np.sin(2 * np.pi * f * (i + 1) * x) for i, h in enumerate(harm))
    return s * env(len(x), a, decay)

def knock(f, d=0.12, decay=40):
    x = t(d)
    s = np.sin(2 * np.pi * f * x * (1 - 0.3 * x / d)) + 0.4 * rng.standard_normal(len(x)) * np.exp(-x * 120)
    return s * env(len(x), 0.001, decay)

def mix(length, parts):
    out = np.zeros(int(SR * length))
    for start, sig in parts:
        i = int(SR * start); j = min(len(out), i + len(sig)); out[i:j] += sig[:j - i]
    return out

def lowpass(x, k):
    return np.convolve(x, np.ones(k) / k, mode='same')

def save(name, x, gain=0.8):
    x = x / (np.max(np.abs(x)) + 1e-9) * gain
    fade = min(len(x), int(SR * 0.01)); x[-fade:] *= np.linspace(1, 0, fade)
    with wave.open(os.path.join(OUT, name + '.wav'), 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype('<i2').tobytes())

# Dice: two bone dice clattering on wood.
save('dice', mix(0.6, [(s, knock(f, 0.09, 55) * g) for s, f, g in
    [(0, 900, 1), (0.05, 1250, .8), (0.11, 820, .9), (0.16, 1400, .6), (0.24, 980, .7), (0.31, 1180, .5), (0.38, 900, .35), (0.43, 1300, .25)]]), 0.7)
# Build: a mallet on timber, twice.
save('build', mix(0.35, [(0, knock(180, 0.2, 22)), (0.13, knock(210, 0.2, 26) * .8)]), 0.85)
# Coins: a bright trade chime.
save('trade', mix(0.6, [(0, tone(1568, .5, 9, (1, .3, .15))), (0.07, tone(2093, .5, 9, (1, .3, .1)) * .8)]), 0.55)
# Turn: a soft two-note bell for "your move".
save('turn', mix(0.9, [(0, tone(659, .8, 5, (1, .35, .1), .01)), (0.12, tone(988, .8, 5, (1, .3, .1), .01) * .8)]), 0.5)
# Storm: low wind swell with a rumble.
x = t(1.1); n = lowpass(rng.standard_normal(len(x)), 40) * np.sin(np.pi * x / 1.1) ** 2
save('storm', n + 0.6 * np.sin(2 * np.pi * 55 * x) * np.sin(np.pi * x / 1.1), 0.7)
# Card: a quick paper flick.
x = t(0.14); save('card', lowpass(rng.standard_normal(len(x)), 3) * env(len(x), 0.004, 35), 0.45)
# Win: a rising fanfare.
notes = [523, 659, 784, 1047]
save('win', mix(1.8, [(i * 0.14, tone(f, 1.2, 3, (1, .5, .3, .15), .01)) for i, f in enumerate(notes)] + [(0.56, tone(1319, 1.2, 2.5, (1, .4, .2), .01) * .7)]), 0.6)
print('ok')
