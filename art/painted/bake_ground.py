#!/usr/bin/env python3
"""bake_ground — the island's one painted ground (DESIGN.md section 6).

Grass, sand, wet sand and rock are four painted tiles (art/painted/src, each
with the prompt that drew it); this lays them over the island by the same
shore function the terrain is built from, blends them softly, and paints in
the bank, the path, the tower's rock and the wrack lines. Deterministic.

    python3 art/painted/bake_ground.py     ->  godot/assets/textures/ground_painted.jpg
"""
import os
HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "src")
OUT = os.path.join(HERE, "..", "..", "godot", "assets", "textures")
import numpy as np, math
from PIL import Image
PPM = 48; X0, X1, Z0, Z1 = -8.0, 72.0, -8.0, 48.0
W, H = int((X1 - X0) * PPM), int((Z1 - Z0) * PPM)
rng = np.random.default_rng(4)
xs = X0 + (np.arange(W) + 0.5) / PPM; zs = Z0 + (np.arange(H) + 0.5) / PPM
x, z = np.meshgrid(xs, zs)
def isle_u(x, z):
    a = 36.0 - z + 2.0 * np.sin(x * 0.17); b = x - 6.0 + 1.5 * np.sin(z * 0.23); k = 3.0
    m = np.minimum(a, b)
    return m - k * np.log(np.exp(-(a - m) / k) + np.exp(-(b - m) / k))
def noise(cell_m):
    w, h = max(2, int((X1 - X0) / cell_m)), max(2, int((Z1 - Z0) / cell_m))
    im = Image.fromarray((rng.random((h, w)) * 255).astype('uint8')).resize((W, H), Image.BICUBIC)
    return np.asarray(im, dtype='float32') / 127.5 - 1.0
def ss(a, b, v): t = np.clip((v - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def tile(name, metres, tint):
    t = Image.open(os.path.join(SRC, name)).convert('RGB'); p = int(metres * PPM)
    t = t.resize((p, p), Image.LANCZOS)
    a = np.asarray(t, dtype='float32') / 255.0
    a = np.concatenate([a, a[:, ::-1]], 1); a = np.concatenate([a, a[::-1]], 0)      # mirror: no seams
    reps = (H // a.shape[0] + 1, W // a.shape[1] + 1, 1)
    return np.tile(a, reps)[:H, :W] * np.array(tint, dtype='float32')
def lerp(a, b, t): return a + (b - a) * t[..., None]
grass = tile('tex_grass.png', 7, (0.50, 0.60, 0.50))
sand = tile('tex_sand.png', 9, (0.62, 0.62, 0.64))
wet = tile('tex_wet.png', 9, (1.22, 1.08, 1.0))
rock = tile('tex_rock.png', 6, (0.78, 0.76, 0.80))
u = isle_u(x, z)
big, mid, fine = noise(9.0), noise(2.2), noise(0.45)
uw = u + 0.9 * big + 0.35 * mid
c = lerp(wet * np.array([0.55, 0.78, 0.82], 'float32'), wet, ss(-1.5, 0.6, uw))       # under the low-water line
damp = wet * 0.45 + sand * np.array([0.66, 0.60, 0.56], 'float32') * 0.55
c = lerp(c, damp, ss(5.2, 8.6, uw))
c = lerp(c, sand, ss(9.6, 12.6, uw))
ue = u + 0.45 * mid + 0.22 * fine                                                      # the turf's brushy edge
c = c * (1.0 - 0.16 * ss(20.6, 22.2, ue) * (1 - ss(22.2, 22.4, ue)))[..., None]        # the bank's soft shade on the sand
c = lerp(c, grass, ss(22.15, 22.55, ue))
c = c * (1.0 - 0.42 * np.exp(-((ue - 22.3) / 0.11) ** 2))[..., None]                   # the drawn line of the bank
def blob(cx, cz, r, soft):
    d = np.hypot(x - cx, z - cz) + 0.5 * mid + 0.2 * fine
    return 1 - ss(r - soft, r + soft, d)
c = lerp(c, rock, blob(47.0, 5.0, 3.6, 0.5))                                            # the tower's rock
earth = rock * np.array([1.05, 0.92, 0.80], 'float32')
c = lerp(c, earth, 0.75 * blob(37.5, 7.4, 2.2, 0.6))                                    # worn ground at the cottage door
path = [(30.5, 10.6), (32.5, 9.6), (34.6, 8.9), (36.2, 8.6), (38.0, 8.9), (40.0, 9.0), (42.0, 8.4), (43.8, 7.6), (45.4, 7.4)]
d = np.full(x.shape, 99.0, 'float32')
for (ax, az), (bx, bz) in zip(path, path[1:]):
    vx, vz = bx - ax, bz - az; t = np.clip(((x - ax) * vx + (z - az) * vz) / (vx * vx + vz * vz), 0, 1)
    d = np.minimum(d, np.hypot(x - ax - t * vx, z - az - t * vz))
c = lerp(c, earth, 0.8 * (1 - ss(0.45, 1.05, d + 0.35 * mid + 0.18 * fine)))            # the path home
for line, wide, amt in ((21.6, 0.45, 0.55), (10.9, 0.35, 0.4)):                      # the wrack lines the tide leaves
    speck = (noise(0.12) > 0.25) * np.exp(-((u + 0.5 * mid - line) / wide) ** 2)
    c = lerp(c, np.array([0.13, 0.16, 0.10], 'float32') * np.ones_like(c), amt * speck.astype('float32'))
c = c * (1.0 + 0.07 * big + 0.04 * mid)[..., None]
Image.fromarray((np.clip(c, 0, 1) * 255).astype('uint8')).save(os.path.join(OUT, 'ground_painted.jpg'), quality=93)
print('baked', W, H)
