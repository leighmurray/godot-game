"""Synthesises all of the game's sound and music. Run: pip install numpy && python tools/build_sounds.py"""
import os
import wave

import numpy as np

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets")
SR = 32000
rng = np.random.default_rng(3)


def t(sec):
    return np.arange(int(sec * SR)) / SR


def save(x, name, peak=0.85):
    x = np.tanh(x / np.max(np.abs(x)) * 1.1)
    x = (x / np.max(np.abs(x)) * peak * 32767).astype("<i2")
    with wave.open(os.path.join(OUT, name), "wb") as f:
        f.setnchannels(1), f.setsampwidth(2), f.setframerate(SR)
        f.writeframes(x.tobytes())


def lowpass(x, hz, wrap=False):
    """Smooth spectral low-pass; it is circular, so loops stay seamless."""
    pad = 0 if wrap else 2048
    y = np.concatenate([x, np.zeros(pad)])
    f = np.fft.rfftfreq(len(y), 1 / SR)
    return np.fft.irfft(np.fft.rfft(y) / (1 + (f / hz) ** 4), len(y))[:len(x)]


def freq(note):
    return 440.0 * 2 ** ((note - 69) / 12)


def saw(f, s, detune=0.0):
    return 2 * (((f * (1 + detune)) * s) % 1.0) - 1


def fade(x, sec=0.004):
    n = int(sec * SR)
    x[:n] *= np.linspace(0, 1, n)
    x[-n:] *= np.linspace(1, 0, n)
    return x


# ---- effects
s = t(0.45)
x = sum(np.where(s >= d, np.sin(2 * np.pi * freq(n) * s) * np.exp(-np.maximum(s - d, 0) * 13), 0)
        for n, d in ((84, 0), (91, 0.06), (96, 0.12)))
save(fade(x), "pickup.wav", 0.5)

s = t(1.0)
save(fade(np.sin(2 * np.pi * np.cumsum(700 * np.exp(-s * 2.6)) / SR) * np.exp(-s * 1.6)
          + 0.25 * lowpass(rng.normal(size=len(s)), 900) * np.exp(-s * 3)), "fall.wav", 0.6)

s = t(0.3)
save(fade(np.sin(2 * np.pi * np.cumsum(170 + 700 * np.exp(-s * 35)) / SR) * np.exp(-s * 14)
          + 0.3 * np.sign(np.sin(2 * np.pi * 880 * s)) * np.exp(-s * 40)), "bumper.wav", 0.7)

s = t(0.5)
save(fade(saw(1, np.cumsum(120 + 900 * s) / SR) * np.exp(-s * 5)
          + 0.5 * rng.normal(size=len(s)) * np.exp(-s * 7)), "boost.wav", 0.5)

s = t(0.4)
save(fade(np.sin(2 * np.pi * np.cumsum(240 + 1500 * s) / SR) * np.exp(-s * 7)), "jump.wav", 0.6)

s = t(0.45)
x = lowpass(rng.normal(size=len(s)), 1500) * np.exp(-s * 9)
save(fade(x * (1 + np.sign(np.sin(2 * np.pi * 23 * s)))), "crumble.wav", 0.5)

s = t(0.08)
save(fade(np.sin(2 * np.pi * 1100 * s) * np.exp(-s * 45)), "click.wav", 0.4)

s = t(1.9)
x = np.zeros(len(s))
for k, n in enumerate((69, 73, 76, 81, 85, 88)):
    a = np.maximum(s - k * 0.09, 0)
    x += np.where(s >= k * 0.09, (saw(freq(n), a) + saw(freq(n), a, 0.006)) * np.exp(-a * 2.4), 0)
save(fade(lowpass(x, 3800)), "goal.wav", 0.6)

s = t(0.9)
x = np.where(s < 0.35, saw(freq(57), s), saw(freq(52), s)) * np.exp(-np.where(s < 0.35, s, s - 0.35) * 4)
save(fade(lowpass(x, 1400)), "timeout.wav", 0.6)

n = SR * 2                                            # rolling rumble, circular so that it loops
x = rng.normal(size=n)
x = lowpass(x, 420, True) - lowpass(x, 60, True)
save(x * (1 + 0.25 * np.sin(2 * np.pi * 7 * np.arange(n) / SR)), "roll.wav", 0.6)

s = t(0.3)
kick = np.sin(2 * np.pi * np.cumsum(45 + 130 * np.exp(-s * 38)) / SR) * np.exp(-s * 11)
s = t(0.25)
noise = rng.normal(size=len(s))
snare = fade((noise - lowpass(noise, 1200)) * np.exp(-s * 19) * 0.6 + np.sin(2 * np.pi * 185 * s) * np.exp(-s * 24), 0.001)
s = t(0.05)
noise = rng.normal(size=len(s))
hat = (noise - lowpass(noise, 7000)) * np.exp(-s * 90)



def track(name, bpm, chords, tune, busy):
    """16 bars that loop. Tails wrap round to the start, so the loop has no seam."""
    step = 60 / bpm / 4
    total = int(round(16 * 16 * step * SR))
    mix = np.zeros(total)

    def put(sound, at, gain):
        np.add.at(mix, (int(at * step * SR) + np.arange(len(sound))) % total, sound * gain)

    for bar in range(16):
        root, notes = chords[bar % 8]
        b = bar * 16
        for q in range(0, 16, 4):
            put(kick, b + q, 0.9)
            put(hat, b + q + 2, 0.22)
        if bar >= 2:
            put(snare, b + 4, 0.42), put(snare, b + 12, 0.42)
        if busy:
            put(kick, b + 14, 0.6), put(snare, b + 15, 0.15)
            for q in range(16):
                put(hat, b + q, 0.1)
        for e in range(8):                                # octave-jumping bass
            d = t(step * 1.8)
            n = root - 12 + (12 if e % 2 else 0)
            put(fade(lowpass(saw(freq(n), d) + saw(freq(n), d, 0.005), 650) * np.exp(-d * 5)), b + e * 2, 0.42)
        d = t(step * 16)                                  # pad
        pad = sum(saw(freq(n), d, k) for n in notes for k in (-0.004, 0.004))
        put(fade(lowpass(pad, 1100), 0.12), b, 0.045)
        if bar >= 4:                                      # arpeggio
            for q in range(16):
                d = t(step * 1.5)
                n = notes[(q * 3) % 4] + 12
                put(fade(np.sign(np.sin(2 * np.pi * freq(n) * d)) * np.exp(-d * 16)), b + q, 0.07)
        for at, n, long in tune.get(bar, []):             # lead
            d = t(step * long)
            vib = 1 + 0.004 * np.sin(2 * np.pi * 5.5 * d) * np.minimum(d * 3, 1)
            lead = 2 * ((np.cumsum(freq(n) * vib) / SR) % 1) - 1
            lead = fade(lowpass(lead, 2600) * np.exp(-d * 1.4), 0.012)
            put(lead, b + at, 0.2), put(lead, b + at + 3, 0.07)
    save(mix, name, 0.8)


CHORDS_A = [(45, (57, 60, 64, 71)), (41, (57, 60, 65, 67)), (48, (55, 60, 64, 67)), (43, (55, 59, 62, 69)),
          (45, (57, 60, 64, 71)), (50, (57, 62, 65, 69)), (41, (57, 60, 65, 72)), (40, (56, 59, 64, 71))]
TUNE_A = {8: [(0, 76, 6), (6, 74, 2), (8, 72, 4), (12, 71, 4)], 9: [(0, 72, 8), (8, 69, 8)],
        10: [(0, 67, 4), (4, 72, 4), (8, 76, 8)], 11: [(0, 74, 12), (12, 71, 4)],
        12: [(0, 76, 6), (6, 79, 2), (8, 81, 8)], 13: [(0, 77, 6), (6, 76, 2), (8, 74, 8)],
        14: [(0, 72, 4), (4, 74, 4), (8, 76, 4), (12, 77, 4)], 15: [(0, 80, 10), (10, 76, 6)]}
track("music.wav", 112, CHORDS_A, TUNE_A, False)

CHORDS_B = [(40, (55, 59, 64, 66)), (40, (55, 59, 64, 67)), (36, (55, 60, 64, 67)), (38, (54, 57, 62, 66)),
            (40, (55, 59, 64, 66)), (43, (55, 59, 62, 67)), (45, (57, 60, 64, 67)), (47, (57, 59, 63, 66))]
TUNE_B = {4: [(0, 71, 3), (3, 74, 3), (6, 76, 6)], 5: [(0, 79, 3), (3, 78, 3), (6, 74, 8)],
          6: [(0, 72, 3), (3, 76, 3), (6, 79, 6)], 7: [(0, 78, 6), (6, 75, 8)],
          12: [(0, 83, 3), (3, 81, 3), (6, 79, 6)], 13: [(0, 78, 3), (3, 79, 3), (6, 74, 8)],
          14: [(0, 76, 3), (3, 79, 3), (6, 84, 6)], 15: [(0, 83, 6), (6, 87, 8)]}
track("music_fast.wav", 134, CHORDS_B, TUNE_B, True)
