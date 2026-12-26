"""Generates the game's textures. Run: pip install pillow numpy && python tools/build_textures.py

The floor maps hold 2x2 dark tiles and repeat seamlessly. All courses share them; the glow map is
white and is tinted per course in main.gd.
"""
import os

import numpy as np
from PIL import Image, ImageFilter

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets")
N = 512


def rgb(h):
    return np.array([int(h[k:k + 2], 16) for k in (0, 2, 4)]) / 255.0


def save(arr, name):
    Image.fromarray((np.clip(arr, 0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(OUT, name), optimize=True)


half = N // 2
yy, xx = np.mgrid[0:N, 0:N]
u, v = (xx % half + 0.5) / half, (yy % half + 0.5) / half
corner = 0.06
qx, qy = np.abs(u - 0.5) - (0.47 - corner), np.abs(v - 0.5) - (0.47 - corner)
dist = corner - (np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0))
tile = np.clip(dist / 0.008, 0, 1)
bevel = np.clip(dist / 0.045, 0, 1)
bevel = bevel * bevel * (3 - 2 * bevel)
checker = ((xx // half + yy // half) % 2)

base = rgb("10121f") * (1 - checker[..., None]) + rgb("262a42") * checker[..., None]
save(base * (0.35 + 0.65 * tile[..., None]), "floor_albedo.png")

edge = np.minimum(np.minimum(u, 1 - u), np.minimum(v, 1 - v))     # distance to the tile border
line = np.clip((0.022 - edge) / 0.006, 0, 1)
halo = np.exp(-edge / 0.05) * 0.28
save(np.repeat(np.maximum(line, halo)[..., None], 3, axis=2), "floor_glow.png")

height = bevel * 7.0
dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) / 2
dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) / 2
normal = np.dstack([-dx, dy, np.ones_like(dx)])
normal /= np.linalg.norm(normal, axis=2, keepdims=True)
save(normal * 0.5 + 0.5, "floor_normal.png")
save(0.7 * (1 - tile) + tile * (0.16 + 0.12 * checker), "floor_rough.png")

# Marble: a dark ball with glowing seams, belt and diamonds. Drawn at 2x and reduced.
w, h = 2048, 1024
yy, xx = np.mgrid[0:h, 0:w]
lat = np.abs((yy + 0.5) / h - 0.5) * 180
pink, cyan, dark, mid = rgb("ff2d95"), rgb("35e8ff"), rgb("12132a"), rgb("34386a")
panel = ((xx * 6 // w) % 2 == 0)[..., None]
albedo = np.where(panel, dark, mid)
glow = np.zeros((h, w, 3))
seam = np.abs((xx * 6 / w + 0.5) % 1 - 0.5) / 6 * 360 * np.cos(np.radians(lat))
glow[(seam < 1.8) & (lat < 74)] = cyan
glow[np.abs(lat - 74) < 2.2] = cyan
glow[lat < 16] = pink
glow[lat < 12] = 0
diamond = np.abs((xx * 12 / w) % 1 - 0.5) / 12 * 360 + lat
glow[diamond < 8] = pink
albedo = np.where(glow.max(axis=2, keepdims=True) > 0, glow * 0.5, albedo)
for arr, name in ((albedo, "marble.png"), (glow, "marble_glow.png")):
    img = Image.fromarray((arr * 255).astype(np.uint8)).resize((1024, 512), Image.LANCZOS)
    img.save(os.path.join(OUT, name), optimize=True)
