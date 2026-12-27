"""Synthesises the synthwave soundtrack. Run: pip install numpy soundfile && python tools/build_music.py
Give names to build only some, e.g.: python tools/build_music.py 03 11

Each tune is 32 bars that loop without a seam: every tail, echo and reverb wraps round to the start."""
import multiprocessing
import os
import sys

import numpy as np
import soundfile

OUT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SR = 44100
rng = np.random.default_rng(84)


def freq(note):
    return 440.0 * 2 ** ((np.asarray(note, float) - 69) / 12)


def saw(f, n, phase=0.0):
    """Sawtooth without harsh aliasing (polyBLEP). f may be a number or one value per sample."""
    dt = np.broadcast_to(np.asarray(f, float) / SR, n)
    p = (phase + np.cumsum(dt)) % 1.0               # the phase may also change from sample to sample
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


def quick_length(n):
    """The next length made only of small factors, which Fourier transforms are fast at."""
    while True:
        m = n
        for f in (2, 3, 5):
            while m % f == 0:
                m //= f
        if m == 1:
            return n
        n += 1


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


def pluck(kind, f, n):
    if kind == "bell":                                 # glassy: one sine bending another
        s = np.arange(n) / SR
        return np.sin(2 * np.pi * f * s + 2.2 * np.exp(-s / 0.05) * np.sin(2 * np.pi * f * 3.0 * s)) * env(n, 0.002, 0.13) * 0.8
    if kind == "saw":
        return (saw(f, n) + saw(f * 1.007, n, 0.4)) * 0.5 * env(n, 0.002, 0.055)
    if kind == "hollow":
        return pulse(f, n, 0.5) * env(n, 0.004, 0.1)
    return pulse(f, n, 0.27) * env(n, 0.002, 0.075)


def voice(kind, f, n):
    s = np.arange(n) / SR
    if kind == "square":
        return pulse(f, n, 0.42 + 0.08 * np.sin(2 * np.pi * 0.7 * s)) + saw(f * 0.997, n) * 0.25
    if kind == "glass":                                # soft electric-piano shape
        turn = 2 * np.pi * np.cumsum(f) / SR
        return np.sin(turn + (0.5 + 1.8 * np.exp(-s / 0.18)) * np.sin(turn * 2)) * (0.45 + 0.55 * np.exp(-s / 0.5))
    if kind == "brass":                                # opens up a little late, like a horn section
        x = saw(f, n) + saw(f * 1.008, n, 0.5) + saw(f * 0.5, n, 0.2) * 0.6
        dull = filt(x, 900, None, 2)
        return (dull + (x - dull) * np.clip(s / 0.09, 0, 1) * np.exp(-s / 0.9)) * 0.45
    if kind == "octave":
        return saw(f, n) * 0.45 + saw(f * 2.005, n, 0.3) * 0.25 + saw(f * 1.006, n, 0.6) * 0.45 + pulse(f * 0.5, n) * 0.3
    return saw(f, n) * 0.5 + saw(f * 1.006, n, 0.3) * 0.5 + pulse(f * 0.5, n, 0.5) * 0.35


def line(text):
    """"x..x" -> which of the 16 steps are played."""
    return [i for i, c in enumerate(text) if c == "x"]


ROLL = [0, None, 0, 0, 12, None, 0, 0, 0, None, 0, 0, 12, None, 7, 12]
DRIVE = [0, 0, 12, 0, 0, 12, 0, 12, 0, 0, 12, 0, 0, 12, 7, 12]


def build(name, bpm, chords, roots, melody, busy=False, form=(0, 1, 2, 3), bass=None, kick="x...x...x...x...",
          snare="....x.......x...", hats=None, walk=None, arp="pulse", lead="saw", grit=0.0, swing=0.0, sweeps=4, levels=()):
    """form: what each 8 bars are. 0 intro, 1 theme, 2 second theme, 3 breakdown and build."""
    lead_voice, arp_voice = lead, arp
    pattern = bass or (DRIVE if busy else ROLL)
    hats = hats or ("x" * 16 if busy else "x." * 8)
    walk = walk or ([0, 2, 1, 3, 2, 4, 3, 1] if busy else [0, 1, 2, 3, 4, 3, 2, 1])
    changes = dict(levels)
    total = quick_length(int(round(32 * 16 * 15 / bpm * SR)))
    step = total / SR / (32 * 16)                      # moves the tempo by far less than anyone can hear
    beat = step * 4
    tracks = {k: np.zeros((2, total)) for k in ("pad", "bass", "arp", "lead", "drum", "snare")}

    def put(track, sound, at, gain=1.0, pan=0.0):
        at += swing * (at % 2 == 1)
        start = int(round(at * step * SR)) % total
        for side, g in ((0, np.cos((pan + 1) * np.pi / 4)), (1, np.sin((pan + 1) * np.pi / 4))):
            whole = sound * gain * g
            first = min(len(whole), total - start)
            tracks[track][side][start:start + first] += whole[:first]
            tracks[track][side][:len(whole) - first] += whole[first:]     # runs on into the start of the loop

    for bar in range(32):
        b, part = bar * 16, form[bar // 8]
        rising = part == 3 and bar % 8 >= 4
        chord, root = chords[bar % len(chords)], roots[bar % len(chords)]
        full = part in (1, 2) or rising

        n = int(16.5 * step * SR)
        shape = env(n, 0.18 if part else 0.4, release=0.25)
        for note in chord:
            for i in range(6):                         # wide wall of slightly mistuned saws
                put("pad", saw(freq(note) * (1 + (i - 2.5) * 0.0032), n, rng.random()) * shape, b, 0.05, (i % 2) * 1.6 - 0.8)

        if part != 3 or rising:                     # rolling octave bass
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
            if walk[q % len(walk)] is None:
                continue
            note = ladder[walk[q % len(walk)] % len(ladder)] + 12
            n = int(step * SR * 1.6)
            put("arp", pluck(arp_voice, freq(note), n), b + q, 0.17 if part in (0, 3) else 0.12, 0.35 * (-1) ** q)

        for q in line(kick):
            if part != 3 or bar % 8 >= 6 or q == 0:
                put("drum", KICK, b + q, 0.95)
        if part != 3 or rising:
            for q in (line(snare) if bar >= 2 else ()):
                put("snare", SNARE, b + q, 0.75)
            for q in line(hats):
                put("drum", CLOSED, b + q, 0.16 if q % 4 else 0.1, 0.3)
            for q in range(2, 16, 4):
                if full:
                    put("drum", OPEN, b + q, 0.17, -0.2)
        if bar % 8 == 7:                               # tom fill into the next part
            for q, note, pan in ((8, 50, -0.6), (10, 50, -0.5), (11, 47, -0.1), (12, 45, 0.1), (14, 41, 0.5), (15, 38, 0.6)):
                put("snare", tom(note), b + q, 0.6, pan)
        if part == 3 and bar % 8 == 7:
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
            tone = voice(lead_voice, f, n)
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

    sweep = 0.5 - 0.5 * np.cos(2 * np.pi * np.arange(total) / total * sweeps)       # the pad filter opens and closes
    pad = np.stack([filt(c, 900, 160, 2) * (1 - sweep) + filt(c, 3200, 160, 2) * sweep for c in tracks["pad"]])
    snare = np.stack([tracks["snare"][c] + convolve(filt(tracks["snare"][c], 7000, 200), GATES[c]) * 0.7 for c in (0, 1)])
    bass = np.stack([filt(c, 2400, 35, 2) for c in tracks["bass"]])
    arp = np.stack([filt(c, 6000, 300, 2) for c in tracks["arp"]])
    lead = np.stack([filt(c, 4200, 180, 2) for c in tracks["lead"]])
    parts = {
        "pad": hall(pad, 0.35) * pump, "bass": bass * pump, "arp": hall(echo(arp, 3, 0.5, 0.45), 0.2) * soft,
        "lead": hall(echo(lead, 3, 0.45, 0.35), 0.3) * soft, "drum": tracks["drum"], "snare": hall(snare, 0.08),
    }
    if grit:
        parts["bass"] = np.tanh(parts["bass"] / np.abs(parts["bass"]).max() * grit)
    # Loudness of each part while it plays, set to a fixed balance.
    levels = {"pad": 0.11, "bass": 0.17, "arp": 0.055, "lead": 0.12, "drum": 0.17, "snare": 0.10}
    levels.update(changes)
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
    with soundfile.SoundFile(os.path.join(OUT, name), "w", SR, 2, format="OGG", subtype="VORBIS", compression_level=0.6) as f:
        for i in range(0, total, SR):                  # in pieces: one huge write can crash the encoder
            f.write(mix.T[i:i + SR])


TUNES = {}

# A minor, 100 bpm: a night drive.
AM, F, C, G, DM, E = (57, 60, 64, 67), (53, 57, 60, 64), (55, 60, 64, 67), (55, 59, 62, 67), (57, 62, 65, 69), (56, 59, 64, 68)
TUNES["music"] = lambda: build("assets/music.ogg", 100, [AM, AM, F, F, C, C, G, G] + [AM, F, C, G] * 2 + [DM, F, AM, E] * 2 + [F, G, AM, AM, F, G, E, E],
      [33, 33, 29, 29, 36, 36, 31, 31] + [33, 29, 36, 31] * 2 + [38, 29, 33, 28] * 2 + [29, 31, 33, 33, 29, 31, 28, 28], {
          8: [(0, 76, 6), (6, 74, 2), (8, 72, 8)], 9: [(0, 69, 4), (4, 72, 4), (8, 77, 8)],
          10: [(0, 76, 6), (6, 74, 2), (8, 72, 4), (12, 67, 4)], 11: [(0, 74, 12), (12, 71, 4)],
          12: [(0, 72, 6), (6, 74, 2), (8, 76, 8)], 13: [(0, 81, 6), (6, 79, 2), (8, 77, 8)], 14: [(0, 79, 8), (8, 76, 8)], 15: [(0, 74, 14)],
          16: [(0, 77, 6), (6, 76, 2), (8, 74, 8)], 17: [(0, 72, 4), (4, 74, 4), (8, 77, 8)], 18: [(0, 76, 8), (8, 81, 8)], 19: [(0, 80, 12), (12, 76, 4)],
          20: [(0, 77, 4), (4, 81, 4), (8, 86, 8)], 21: [(0, 84, 6), (6, 81, 2), (8, 77, 8)], 22: [(0, 76, 14)], 23: [(0, 71, 4), (4, 76, 4), (8, 80, 8)],
      }, False)

# E minor, 122 bpm: the chase.
EM, C2, G2, D, AM2, B = (55, 59, 64, 67), (55, 60, 64, 67), (55, 59, 62, 67), (57, 62, 66, 69), (57, 60, 64, 69), (54, 59, 63, 66)
TUNES["music_fast"] = lambda: build("assets/music_fast.ogg", 122, [EM, EM, C2, D] * 2 + [EM, C2, G2, D] * 2 + [AM2, C2, EM, B] * 2 + [C2, D, EM, EM, C2, D, B, B],
      [28, 28, 36, 38] * 2 + [28, 36, 31, 38] * 2 + [33, 36, 28, 35] * 2 + [36, 38, 28, 28, 36, 38, 35, 35], {
          8: [(0, 71, 3), (3, 76, 3), (6, 79, 6), (12, 78, 4)], 9: [(0, 76, 6), (6, 74, 2), (8, 72, 8)],
          10: [(0, 74, 3), (3, 79, 3), (6, 83, 6), (12, 81, 4)], 11: [(0, 78, 12), (12, 74, 4)],
          12: [(0, 71, 3), (3, 76, 3), (6, 79, 6), (12, 83, 4)], 13: [(0, 84, 6), (6, 83, 2), (8, 79, 8)], 14: [(0, 83, 6), (6, 81, 2), (8, 79, 8)], 15: [(0, 81, 14)],
          16: [(0, 84, 3), (3, 83, 3), (6, 81, 6), (12, 76, 4)], 17: [(0, 79, 6), (6, 76, 2), (8, 72, 8)], 18: [(0, 71, 4), (4, 76, 4), (8, 79, 8)], 19: [(0, 78, 12), (12, 75, 4)],
          20: [(0, 76, 3), (3, 81, 3), (6, 84, 6), (12, 88, 4)], 21: [(0, 86, 6), (6, 84, 2), (8, 79, 8)], 22: [(0, 83, 14)], 23: [(0, 78, 4), (4, 83, 4), (8, 87, 8)],
      }, True)


# ---------------------------------------------------------------- one tune per course
#
# A tune is written in steps of its scale. Chords are the step they start on. A motif is a list of
# (sixteenth, steps above the chord, length); two bars of it make a phrase, and phrases go A A' B A".
SCALES = {
    "minor": [0, 2, 3, 5, 7, 8, 10], "dorian": [0, 2, 3, 5, 7, 9, 10], "phrygian": [0, 1, 3, 5, 7, 8, 10],
    "major": [0, 2, 4, 5, 7, 9, 11], "lydian": [0, 2, 4, 6, 7, 9, 11], "harmonic": [0, 2, 3, 5, 7, 8, 11],
}


def compose(name, bpm, key, scale, one, two, motif, reply, top=81, lift=0, **style):
    steps = SCALES[scale]

    def pitch(degree):
        return key + 12 * (degree // 7) + steps[degree % 7]

    form = style.get("form", (0, 1, 2, 3))
    chords, roots, melody = [], [], {}
    for bar in range(32):
        part = form[bar // 8]
        up = lift if part == 2 else 0                  # a change of key for the second theme
        line_of_chords = two if part in (2, 3) else one
        degree = line_of_chords[bar % len(line_of_chords)]
        notes = [pitch(degree + k) + up for k in (0, 2, 4, 6)]
        if scale == "harmonic" or notes[3] - notes[0] == 11 and part != 2:
            notes[3] = notes[0] + 12                   # keep the plain triad where a seventh would bite
        chords.append(tuple(sorted(54 + (n - 54) % 12 + (12 if i == 3 and (n - 54) % 12 < 3 else 0) for i, n in enumerate(notes))))
        roots.append(28 + (pitch(degree) + up - 28) % 12)
        if part not in (1, 2):
            continue
        place = bar % 8
        phrase = (motif if part == 1 else reply) if place // 2 != 2 else (reply if part == 1 else motif)
        tune = []
        for at, offset, length in phrase:
            if at // 16 != place % 2:
                continue
            tune.append((at % 16, degree + offset, length))
        if place in (3, 7):                            # phrases come to rest on a note of the chord
            tune = [n for n in tune if n[0] < 6] + [(8, degree + (4 if place == 3 else 0), 8 if place == 3 else 7)]
        shift = 0
        while pitch(degree + 2) + up + shift < top - 14:
            shift += 12
        def settle(note, length):
            """A long note a semitone from the chord sounds sour, so it moves to the nearest chord note."""
            inside = {c % 12 for c in chords[bar]}
            if length < 4 or note % 12 in inside or not {(note + 1) % 12, (note - 1) % 12} & inside:
                return note
            return min((note + k for k in range(-6, 7) if (note + k) % 12 in inside), key=lambda n: abs(n - note))

        melody[bar] = [(at, min((pitch(d) + up + shift - 12 * k for k in range(4)), key=lambda n: (n > top + 5, abs(n - top + 5))), length) for at, d, length in tune]
        melody[bar] = [(at, settle(note, length), length) for at, note, length in melody[bar]]
    build("music/%s.ogg" % name, bpm, chords, roots, melody, **style)


GALLOP = [0, None, 0, 0, 0, None, 0, 0, 12, None, 0, 0, 0, None, 7, 7]
FUNK = [0, None, None, 0, None, None, 12, None, 0, None, 10, 12, None, 7, None, 5]
TRESILLO = [0, None, None, 0, None, None, 0, None, 12, None, None, 12, None, None, 7, None]
HEAVY = [0, None, 0, None, 0, None, 0, None, 0, None, 0, None, 0, 0, 1, None]
SLOW = [0, None, None, None, None, None, 0, None, 7, None, None, None, 12, None, None, None]
STAB = [0, 0, None, 0, None, 0, 0, None, 0, 0, None, 0, 12, None, 1, None]

TUNES["01"] = lambda: compose("01", 104, 57, "minor", [0, 5, 2, 6], [3, 5, 0, 6],           # First Drop: windows down
    [(0, 4, 6), (6, 3, 2), (8, 2, 6), (14, 3, 2), (16, 4, 4), (20, 2, 4), (24, 0, 8)], [(0, 2, 4), (4, 4, 4), (8, 6, 8), (16, 7, 6), (22, 6, 2), (24, 4, 8)])
TUNES["02"] = lambda: compose("02", 96, 62, "dorian", [0, 0, 3, 3], [5, 6, 0, 3],           # Snake Pipe: slinky
    [(0, 0, 2), (3, 2, 2), (6, 4, 3), (10, 3, 2), (13, 2, 3), (18, 4, 2), (21, 6, 3), (26, 4, 5)], [(0, 6, 3), (3, 4, 3), (6, 2, 4), (12, 3, 4), (16, 4, 6), (24, 2, 6)],
    bass=FUNK, kick="x.....x..x......", snare="....x.......x..x", hats="x.xxx.x.x.xxx.xx", walk=[0, None, 2, None, 3, 1, None, 4], arp="hollow", lead="square", swing=0.28)
TUNES["03"] = lambda: compose("03", 128, 54, "major", [0, 4, 5, 3], [3, 4, 5, 0],           # Big Dipper: hands in the air
    [(0, 2, 4), (4, 4, 4), (8, 7, 6), (14, 6, 2), (16, 4, 6), (22, 2, 2), (24, 4, 8)], [(0, 7, 6), (6, 8, 2), (8, 9, 8), (16, 7, 4), (20, 4, 4), (24, 6, 8)],
    form=(1, 3, 2, 1), bass=[None, None, 0, 0] * 4, hats="..x...x...x...x.", walk=[0, 1, 2, 4, 3, 2, 4, 5], arp="saw", lead="octave", sweeps=2, levels={"pad": 0.14})
TUNES["04"] = lambda: compose("04", 116, 52, "minor", [0, 0, 5, 6], [5, 6, 0, 2],           # Kicker: galloping
    [(0, 0, 3), (3, 0, 1), (4, 2, 4), (8, 4, 6), (14, 6, 2), (16, 7, 6), (22, 4, 2), (24, 2, 8)], [(0, 7, 3), (3, 6, 3), (6, 4, 2), (8, 6, 8), (16, 4, 3), (19, 2, 3), (22, 0, 2), (24, 2, 8)],
    bass=GALLOP, kick="x..xx...x..xx...", walk=[0, 0, 2, 0, 3, 0, 4, 3], lead="brass", grit=2.0)
TUNES["05"] = lambda: compose("05", 110, 60, "minor", [0, 6, 5, 4], [5, 3, 6, 0],           # Corkscrew: winding down
    [(0, 7, 4), (4, 6, 4), (8, 4, 4), (12, 3, 4), (16, 2, 8), (24, 4, 8)], [(0, 4, 2), (2, 6, 2), (4, 7, 4), (8, 9, 8), (16, 8, 4), (20, 7, 4), (24, 4, 8)],
    form=(0, 1, 3, 2), bass=TRESILLO, walk=[5, 4, 3, 2, 1, 0, 4, 3, 2, 1, 0, 3, 2, 1, 0, 1], arp="bell", lead="glass", levels={"arp": 0.09, "lead": 0.11}, sweeps=8)
TUNES["06"] = lambda: compose("06", 88, 59, "phrygian", [0, 1, 0, 6], [5, 1, 3, 0],         # Razorback: don't look down
    [(0, 0, 8), (8, 1, 4), (12, 0, 4), (16, 4, 12), (28, 3, 4)], [(0, 4, 6), (6, 5, 2), (8, 4, 8), (16, 3, 6), (22, 1, 2), (24, 0, 8)],
    top=76, bass=HEAVY, kick="x.....x...x.....", snare="........x.......", hats="x.x.x.x.x.x.x.xx", walk=[0, None, None, 3, None, None, 1, None], arp="hollow", lead="brass", grit=4.0)
TUNES["07"] = lambda: compose("07", 100, 55, "dorian", [0, 2, 6, 3], [2, 6, 0, 3],          # Rough Sea: rocking in threes
    [(0, 4, 3), (3, 6, 3), (6, 7, 4), (12, 6, 4), (16, 4, 3), (19, 3, 3), (22, 2, 10)], [(0, 9, 6), (6, 7, 6), (12, 6, 4), (16, 7, 3), (19, 4, 3), (22, 6, 10)],
    form=(3, 1, 2, 1), bass=TRESILLO, kick="x..x..x...x.x...", hats="x..x..x..x..x.x.", walk=[0, 1, 2, 4, 2, 1], arp="saw", lead="glass", levels={"pad": 0.15})
TUNES["08"] = lambda: compose("08", 92, 53, "harmonic", [0, 5, 3, 4], [3, 0, 5, 4],         # The Drain: down the plughole
    [(0, 0, 4), (4, 2, 4), (8, 4, 8), (16, 5, 4), (20, 4, 4), (24, 2, 8)], [(0, 7, 6), (6, 6, 2), (8, 7, 8), (16, 4, 4), (20, 5, 4), (24, 4, 8)],
    top=77, bass=SLOW, kick="x.......x.x.....", hats="..x...x...x...x.", walk=[0, 2, 4, 5, 4, 2, 3, 1], arp="bell", lead="square", levels={"arp": 0.08})
TUNES["09"] = lambda: compose("09", 84, 52, "lydian", [0, 1, 5, 4], [3, 1, 5, 0],           # Needle: hold your breath
    [(0, 4, 8), (10, 6, 6), (16, 7, 6), (24, 4, 8)], [(0, 2, 6), (8, 4, 4), (12, 6, 4), (16, 8, 10), (28, 7, 4)],
    form=(3, 1, 3, 2), bass=SLOW, kick="x.........x.....", snare="........x.......", hats="..x...x...x...x.", walk=[0, None, 3, None, 4, None, 2, None], arp="bell", lead="glass",
    levels={"arp": 0.10, "pad": 0.16, "drum": 0.11, "bass": 0.13})
TUNES["10"] = lambda: compose("10", 140, 62, "minor", [0, 0, 6, 5], [5, 6, 2, 4],           # Domino Run: never stop
    [(0, 4, 2), (2, 4, 2), (4, 7, 4), (8, 6, 2), (10, 4, 2), (12, 2, 4), (16, 3, 2), (18, 4, 6), (24, 2, 8)], [(0, 7, 4), (4, 8, 2), (6, 9, 6), (12, 7, 4), (16, 6, 4), (20, 4, 4), (24, 6, 8)],
    busy=True, form=(1, 2, 3, 2), lead="octave", walk=[0, 4, 1, 3, 2, 4, 1, 5])
TUNES["11"] = lambda: compose("11", 120, 49, "phrygian", [0, 0, 1, 0], [5, 1, 6, 0],        # Hammer Alley: factory floor
    [(0, 0, 2), (4, 0, 2), (6, 1, 2), (8, 0, 6), (16, 3, 2), (20, 3, 2), (22, 4, 2), (24, 1, 8)], [(0, 4, 6), (6, 5, 2), (8, 7, 8), (16, 5, 4), (20, 4, 4), (24, 1, 8)],
    top=78, bass=STAB, kick="x...x...x..xx...", snare="....x..x....x.x.", hats="x.xx" * 4, walk=[0, None, 0, 1, None, 0, 3, None], arp="saw", lead="brass", grit=6.0, levels={"snare": 0.13})
TUNES["12"] = lambda: compose("12", 132, 55, "minor", [0, 5, 2, 6], [5, 6, 0, 0],           # Meteor: the big finish
    [(0, 0, 4), (4, 4, 6), (10, 3, 2), (12, 4, 4), (16, 7, 8), (24, 6, 4), (28, 4, 4)], [(0, 9, 8), (8, 8, 4), (12, 7, 4), (16, 6, 6), (22, 7, 2), (24, 4, 8)],
    top=84, lift=2, busy=True, form=(0, 1, 3, 2), lead="octave", grit=2.0, levels={"lead": 0.14, "pad": 0.13})


def run(name):
    TUNES[name]()


if __name__ == "__main__":
    os.makedirs(os.path.join(OUT, "music"), exist_ok=True)
    with multiprocessing.Pool(min(4, os.cpu_count())) as pool:
        pool.map(run, sys.argv[1:] or list(TUNES), chunksize=1)
