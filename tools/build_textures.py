"""Generates the game's textures. Run: pip install pillow numpy && python tools/build_textures.py

Floor textures hold 2x2 tiles and repeat seamlessly; the normal and roughness maps are shared by all courses.
"""
import os

import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets")
N = 512
rng = np.random.default_rng(7)


def noise(cells):
    """Seamless value noise in 0..1."""
    grid = rng.random((cells, cells))
    t = np.arange(N) / N * cells
    i = t.astype(int)
    f = t - i
    f = f * f * (3 - 2 * f)
    j = (i + 1) % cells
    fx, fy = f[None, :], f[:, None]
    top = grid[np.ix_(i, i)] * (1 - fx) + grid[np.ix_(i, j)] * fx
    low = grid[np.ix_(j, i)] * (1 - fx) + grid[np.ix_(j, j)] * fx
    return top * (1 - fy) + low * fy


def rgb(h):
    return np.array([int(h[k:k + 2], 16) for k in (0, 2, 4)]) / 255.0


def save(arr, name):
    Image.fromarray((np.clip(arr, 0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(OUT, name), optimize=True)


half = N // 2
yy, xx = np.mgrid[0:N, 0:N]
u, v = (xx % half + 0.5) / half, (yy % half + 0.5) / half
corner = 0.07                                         # rounded tile corners
qx, qy = np.abs(u - 0.5) - (0.485 - corner), np.abs(v - 0.5) - (0.485 - corner)
dist = corner - (np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0))
tile = np.clip(dist / 0.008, 0, 1)                    # 1 on the tile, 0 in the grout
bevel = np.clip(dist / 0.04, 0, 1)
bevel = bevel * bevel * (3 - 2 * bevel)
cloud = 0.6 * noise(6) + 0.4 * noise(17)
grain = noise(128)
speck = np.clip((noise(90) - 0.80) / 0.08, 0, 1)
checker = ((xx // half + yy // half) % 2)[..., None]

for name, a, b, grout in (("floor_1", "2f7fa8", "dfe6e4", "28404d"),
                          ("floor_2", "c4683a", "eee0c9", "4d3428"),
                          ("floor_3", "6f55a0", "e2dcec", "352b4a")):
    base = rgb(a) * (1 - checker) + rgb(b) * checker
    base = base * (0.86 + 0.22 * cloud[..., None]) * (0.96 + 0.08 * grain[..., None])
    base = base * (1 - 0.35 * speck[..., None]) + 0.35 * speck[..., None] * rgb(grout)
    save(rgb(grout) * (1 - tile[..., None]) + base * tile[..., None], name + ".png")

height = bevel * 9.0 + grain * 0.25 * tile
dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) / 2
dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) / 2
normal = np.dstack([-dx, dy, np.ones_like(dx)])
normal /= np.linalg.norm(normal, axis=2, keepdims=True)
save(normal * 0.5 + 0.5, "floor_normal.png")
save(0.9 * (1 - tile) + tile * (0.24 + 0.22 * cloud + 0.1 * speck), "floor_rough.png")

# Marble: six painted panels, a cream belt with gold piping, and gold caps. Drawn at 2x and reduced.
w, h = 2048, 1024
yy, xx = np.mgrid[0:h, 0:w]
lat = np.abs((yy + 0.5) / h - 0.5) * 180
red, cream, gold, navy = rgb("b3202c"), rgb("f1ead9"), rgb("d29a35"), rgb("1f2f55")
img = np.where(((xx * 6 // w) % 2 == 0)[..., None], red, cream)
seam = np.abs((xx * 6 / w + 0.5) % 1 - 0.5) / 6 * 360 * np.cos(np.radians(lat))
img[seam < 1.3] = gold
img[lat < 15] = gold
img[lat < 12.5] = navy
star = np.abs((xx * 12 / w) % 1 - 0.5) / 12 * 360 + lat
img[star < 8] = cream
img[lat > 70] = gold
img[lat > 73] = navy
big = Image.fromarray((img * 255).astype(np.uint8))
big.resize((1024, 512), Image.LANCZOS).save(os.path.join(OUT, "marble.png"), optimize=True)
