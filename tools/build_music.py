"""Synthesises the synthwave soundtrack. Run: pip install numpy soundfile && python tools/build_music.py

Each tune is 32 bars that loop without a seam: every tail, echo and reverb wraps round to the start."""
import os

import numpy as np
import soundfile

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets")
SR = 44100
rng = np.random.default_rng(84)


def freq(note):
    return 440.0 * 2 ** ((np.asarray(note, float) - 69) / 12)


def saw(f, n, phase=0.0):
    """Sawtooth without harsh aliasing (polyBLEP). f may be a number or one value per sample."""
    dt = np.broadcast_to(np.asarray(f, float) / SR, n)
    p = (phase + np.cumsum(dt)) % 1.0
    y = 2 * p - 1
    a, b = p < dt, p > 1 - dt
    x = p[a] / dt[a]
    y[a] -= x + x - x * x - 1
    x = (p[b] - 1) / dt[b]
    y[b] -= x * x + x + x + 1
    return y


def pulse(f, n, width=0.5, phase=0.0):
    return (saw(f, n, phase) - saw(f, n, phase + width)) * 0.5


def filt(x, low=None, high=None, order=4):
    """Circular filter, so loops stay seamless."""
    f = np.fft.rfftfreq(len(x), 1 / SR)
    h = np.ones(len(f))
    if low:
        h /= np.sqrt(1 + (f / low) ** (2 * order))
    if high:
        h *= 1 - 1 / np.sqrt(1 + (f / high) ** (2 * order))
    return np.fft.irfft(np.fft.rfft(x) * h, len(x))


def env(n, attack, decay=None, release=0.02):
    s = np.arange(n) / SR
    e = np.minimum(1, s / attack)
    if decay:
        e = e * np.exp(-s / decay)
    return e * np.minimum(1, (n - np.arange(n)) / (release * SR))


def convolve(x, ir):
    n = len(x)
    pad = np.zeros(n)
    pad[:len(ir)] = ir
    return np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(pad), n)


def space(seconds, decay):
    s = np.arange(int(seconds * SR)) / SR
    ir = rng.normal(size=len(s)) * np.exp(-s / decay) * np.minimum(1, s / 0.01)
    return ir / np.sqrt(np.sum(ir ** 2))


HALLS = [space(2.4, 0.55), space(2.4, 0.55)]
GATES = [space(0.24, 0.6), space(0.24, 0.6)]          # cut off sharply: the big eighties snare


# ---- drums
s = np.arange(int(0.32 * SR)) / SR
KICK = np.sin(2 * np.pi * np.cumsum(48 + 170 * np.exp(-s * 42)) / SR) * np.exp(-s * 11) + 0.25 * np.exp(-s * 400)
s = np.arange(int(0.2 * SR)) / SR
SNARE = np.sin(2 * np.pi * np.cumsum(180 + 90 * np.exp(-s * 50)) / SR) * np.exp(-s * 20) + rng.normal(size=len(s)) * np.exp(-s * 17) * 0.7


def hat(sec, decay):
    x = rng.normal(size=int(sec * SR))
    x = np.diff(np.diff(x, prepend=0), prepend=0) * 0.25
    return x * env(len(x), 0.001, decay)


CLOSED, OPEN = hat(0.06, 0.016), hat(0.2, 0.08)


def tom(note):
    s = np.arange(int(0.35 * SR)) / SR
    return np.sin(2 * np.pi * np.cumsum(freq(note) * (1 + 0.6 * np.exp(-s * 25))) / SR) * np.exp(-s * 9)


def build(name, bpm, chords, roots, melody, busy):
    step = 60 / bpm / 4
    total = int(round(32 * 16 * step * SR))
    beat = step * 4
    tracks = {k: np.zeros((2, total)) for k in ("pad", "bass", "arp", "lead", "drum", "snare")}

    def put(track, sound, at, gain=1.0, pan=0.0):
        where = (int(round(at * step * SR)) + np.arange(len(sound))) % total
        for side, g in ((0, np.cos((pan + 1) * np.pi / 4)), (1, np.sin((pan + 1) * np.pi / 4))):
            np.add.at(tracks[track][side], where, sound * gain * g)

    for bar in range(32):
        b, part = bar * 16, bar // 8                   # 0 intro, 1 theme, 2 second theme, 3 breakdown and build
        chord, root = chords[bar % len(chords)], roots[bar % len(chords)]
        full = part in (1, 2) or bar >= 28

        n = int(16.5 * step * SR)
        shape = env(n, 0.18 if part else 0.4, release=0.25)
        for note in chord:
            for i in range(6):                         # wide wall of slightly mistuned saws
                put("pad", saw(freq(note) * (1 + (i - 2.5) * 0.0032), n, rng.random()) * shape, b, 0.05, (i % 2) * 1.6 - 0.8)

        if part != 3 or bar >= 28:                     # rolling octave bass
            pattern = [0, 0, 12, 0, 0, 12, 0, 12, 0, 0, 12, 0, 0, 12, 7, 12] if busy else [0, None, 0, 0, 12, None, 0, 0, 0, None, 0, 0, 12, None, 7, 12]
            for q, up in enumerate(pattern):
                if up is None:
                    continue
                n = int(step * SR * 0.92)
                f = freq(root + up)
                dull = np.sin(2 * np.pi * f * np.arange(n) / SR) * 0.6 + pulse(f, n) * 0.35
                bright = (saw(f, n) + saw(f * 1.006, n)) * 0.5
                put("bass", (dull + bright * env(n, 0.002, 0.07)) * env(n, 0.003, 0.35, 0.012), b + q, 0.5)
        else:
            n = int(16 * step * SR)
            put("bass", (saw(freq(root), n) + saw(freq(root) * 1.004, n)) * env(n, 0.05, 1.6, 0.1), b, 0.2)

        ladder = sorted(chord) + [chord[0] + 12, chord[1] + 12]
        walk = [0, 1, 2, 3, 4, 3, 2, 1] if not busy else [0, 2, 1, 3, 2, 4, 3, 1]
        for q in range(16):
            note = ladder[walk[q % 8] % len(ladder)] + 12
            n = int(step * SR * 1.6)
            put("arp", pulse(freq(note), n, 0.27) * env(n, 0.002, 0.075), b + q, 0.17 if part in (0, 3) else 0.12, 0.35 * (-1) ** q)

        for q in range(0, 16, 4):
            if part != 3 or bar >= 30 or q == 0:
                put("drum", KICK, b + q, 0.95)
        if part != 3 or bar >= 28:
            for q in ((4, 12) if bar >= 2 else ()):
                put("snare", SNARE, b + q, 0.75)
            for q in range(0, 16, 1 if busy else 2):
                put("drum", CLOSED, b + q, 0.16 if q % 4 else 0.1, 0.3)
            for q in range(2, 16, 4):
                if full:
                    put("drum", OPEN, b + q, 0.17, -0.2)
        if bar % 8 == 7:                               # tom fill into the next part
            for q, note, pan in ((8, 50, -0.6), (10, 50, -0.5), (11, 47, -0.1), (12, 45, 0.1), (14, 41, 0.5), (15, 38, 0.6)):
                put("snare", tom(note), b + q, 0.6, pan)
        if bar == 31:
            for q in range(16):
                put("snare", SNARE, b + q, 0.1 + 0.03 * q)

    # The lead glides from note to note and swells into vibrato.
    last = None
    for bar, notes in melody.items():
        for at, note, length in notes:
            n = int((length + 0.4) * step * SR)
            s = np.arange(n) / SR
            slide = (last - note) * np.exp(-s / 0.03) if last is not None else 0
            f = freq(note + slide + 0.18 * np.sin(2 * np.pi * 5.4 * s) * np.clip((s - 0.22) * 4, 0, 1))
            tone = saw(f, n) * 0.5 + saw(f * 1.006, n, 0.3) * 0.5 + pulse(f * 0.5, n, 0.5) * 0.35
            put("lead", tone * env(n, 0.012, 2.2, 0.06), bar * 16 + at, 0.3)
            last = note

    def echo(x, steps, feedback, wet):
        """Ping-pong delay, wrapped round the loop."""
        y = x.copy()
        shift, gain = int(round(steps * step * SR)), wet
        repeat = filt(x[0] + x[1], 3200, 300) * 0.7
        for i in range(1, 6):
            y[i % 2] += np.roll(repeat, shift * i) * gain
            gain *= feedback
        return y

    def hall(x, wet):
        return np.stack([x[c] + convolve(filt(x[c], 6000, 250), HALLS[c]) * wet for c in (0, 1)])

    # Everything but the drums ducks on each kick: the pumping sound of the style.
    clock = (np.arange(total) / SR) % beat / beat
    pump = 0.3 + 0.7 * np.clip(clock / 0.55, 0, 1) ** 1.3
    soft = 0.6 + 0.4 * np.clip(clock / 0.4, 0, 1)

    sweep = 0.5 - 0.5 * np.cos(2 * np.pi * np.arange(total) / total * 4)       # the pad filter opens and closes
    pad = np.stack([filt(c, 900, 160, 2) * (1 - sweep) + filt(c, 3200, 160, 2) * sweep for c in tracks["pad"]])
    snare = np.stack([tracks["snare"][c] + convolve(filt(tracks["snare"][c], 7000, 200), GATES[c]) * 0.7 for c in (0, 1)])
    bass = np.stack([filt(c, 2400, 35, 2) for c in tracks["bass"]])
    arp = np.stack([filt(c, 6000, 300, 2) for c in tracks["arp"]])
    lead = np.stack([filt(c, 4200, 180, 2) for c in tracks["lead"]])
    parts = {
        "pad": hall(pad, 0.35) * pump, "bass": bass * pump, "arp": hall(echo(arp, 3, 0.5, 0.45), 0.2) * soft,
        "lead": hall(echo(lead, 3, 0.45, 0.35), 0.3) * soft, "drum": tracks["drum"], "snare": hall(snare, 0.08),
    }
    # Loudness of each part while it plays, set to a fixed balance.
    levels = {"pad": 0.11, "bass": 0.17, "arp": 0.055, "lead": 0.12, "drum": 0.17, "snare": 0.10}
    mix = np.zeros((2, total))
    for k, x in parts.items():
        power = np.sqrt(np.mean(x ** 2, axis=0))
        loud = np.sqrt(np.mean(power[power > power.max() * 0.03] ** 2))
        mix += x * levels[k] / loud
        print(name, k, "rms %.3f" % np.sqrt(np.mean((x * levels[k] / loud) ** 2)))
    mix = np.tanh(mix * 1.5) / np.tanh(1.5)            # glue it together like tape
    mix *= 0.89 / np.abs(mix).max()
    edge = np.abs(mix[:, 0] - mix[:, -1]).max()
    print("%s: %.1f s, rms %.3f, jump at the loop %.3f, typical step %.3f" % (name, total / SR, np.sqrt(np.mean(mix ** 2)), edge, np.abs(np.diff(mix)).mean()))
    with soundfile.SoundFile(os.path.join(OUT, name), "w", SR, 2, format="OGG", subtype="VORBIS", compression_level=0.5) as f:
        for i in range(0, total, SR):                  # in pieces: one huge write can crash the encoder
            f.write(mix.T[i:i + SR])


# A minor, 100 bpm: a night drive.
AM, F, C, G, DM, E = (57, 60, 64, 67), (53, 57, 60, 64), (55, 60, 64, 67), (55, 59, 62, 67), (57, 62, 65, 69), (56, 59, 64, 68)
build("music.ogg", 100, [AM, AM, F, F, C, C, G, G] + [AM, F, C, G] * 2 + [DM, F, AM, E] * 2 + [F, G, AM, AM, F, G, E, E],
      [33, 33, 29, 29, 36, 36, 31, 31] + [33, 29, 36, 31] * 2 + [38, 29, 33, 28] * 2 + [29, 31, 33, 33, 29, 31, 28, 28], {
          8: [(0, 76, 6), (6, 74, 2), (8, 72, 8)], 9: [(0, 69, 4), (4, 72, 4), (8, 77, 8)],
          10: [(0, 76, 6), (6, 74, 2), (8, 72, 4), (12, 67, 4)], 11: [(0, 74, 12), (12, 71, 4)],
          12: [(0, 72, 6), (6, 74, 2), (8, 76, 8)], 13: [(0, 81, 6), (6, 79, 2), (8, 77, 8)], 14: [(0, 79, 8), (8, 76, 8)], 15: [(0, 74, 14)],
          16: [(0, 77, 6), (6, 76, 2), (8, 74, 8)], 17: [(0, 72, 4), (4, 74, 4), (8, 77, 8)], 18: [(0, 76, 8), (8, 81, 8)], 19: [(0, 80, 12), (12, 76, 4)],
          20: [(0, 77, 4), (4, 81, 4), (8, 86, 8)], 21: [(0, 84, 6), (6, 81, 2), (8, 77, 8)], 22: [(0, 76, 14)], 23: [(0, 71, 4), (4, 76, 4), (8, 80, 8)],
      }, False)

# E minor, 122 bpm: the chase.
EM, C2, G2, D, AM2, B = (55, 59, 64, 67), (55, 60, 64, 67), (55, 59, 62, 67), (57, 62, 66, 69), (57, 60, 64, 69), (54, 59, 63, 66)
build("music_fast.ogg", 122, [EM, EM, C2, D] * 2 + [EM, C2, G2, D] * 2 + [AM2, C2, EM, B] * 2 + [C2, D, EM, EM, C2, D, B, B],
      [28, 28, 36, 38] * 2 + [28, 36, 31, 38] * 2 + [33, 36, 28, 35] * 2 + [36, 38, 28, 28, 36, 38, 35, 35], {
          8: [(0, 71, 3), (3, 76, 3), (6, 79, 6), (12, 78, 4)], 9: [(0, 76, 6), (6, 74, 2), (8, 72, 8)],
          10: [(0, 74, 3), (3, 79, 3), (6, 83, 6), (12, 81, 4)], 11: [(0, 78, 12), (12, 74, 4)],
          12: [(0, 71, 3), (3, 76, 3), (6, 79, 6), (12, 83, 4)], 13: [(0, 84, 6), (6, 83, 2), (8, 79, 8)], 14: [(0, 83, 6), (6, 81, 2), (8, 79, 8)], 15: [(0, 81, 14)],
          16: [(0, 84, 3), (3, 83, 3), (6, 81, 6), (12, 76, 4)], 17: [(0, 79, 6), (6, 76, 2), (8, 72, 8)], 18: [(0, 71, 4), (4, 76, 4), (8, 79, 8)], 19: [(0, 78, 12), (12, 75, 4)],
          20: [(0, 76, 3), (3, 81, 3), (6, 84, 6), (12, 88, 4)], 21: [(0, 86, 6), (6, 84, 2), (8, 79, 8)], 22: [(0, 83, 14)], 23: [(0, 78, 4), (4, 83, 4), (8, 87, 8)],
      }, True)
