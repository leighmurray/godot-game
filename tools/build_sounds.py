"""Synthesises the game's sound effects (music: build_music.py). Run: pip install numpy && python tools/build_sounds.py"""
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
