#!/usr/bin/env python3
"""textures — the small painted textures: wood, stone, and the grass tuft.

    python3 art/painted/textures.py     ->  godot/assets/textures/{wood,rock}_painted.jpg, grass_tuft.png
"""
import os
import numpy as np
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "src")
OUT = os.path.join(HERE, "..", "..", "godot", "assets", "textures")

Image.open(os.path.join(SRC, "tex_wood.png")).convert("RGB").save(os.path.join(OUT, "wood_painted.jpg"), quality=92)
Image.open(os.path.join(SRC, "tex_rock.png")).convert("RGB").save(os.path.join(OUT, "rock_painted.jpg"), quality=92)

# The tuft sheet was drawn on magenta; the first tuft (top left) is the one used.
a = np.asarray(Image.open(os.path.join(SRC, "spr_grass.png")).convert("RGB"), dtype="int32")
r, g, b = a[..., 0], a[..., 1], a[..., 2]
alpha = np.where((r - g > 60) & (b - g > 25), 0, 255).astype("uint8")
ys, xs = np.where(alpha[:512, :512] > 0)
x0, x1, y0, y1 = xs.min() - 4, xs.max() + 4, ys.min() - 4, ys.max() + 2
rgba = np.dstack([a.astype("uint8"), alpha])[y0:y1, x0:x1]
im = Image.fromarray(rgba, "RGBA")
w, h = im.size
side = max(w, h)
sq = Image.new("RGBA", (side, side), (60, 80, 50, 0))
sq.paste(im, ((side - w) // 2, side - h))
sq.resize((256, 256), Image.LANCZOS).save(os.path.join(OUT, "grass_tuft.png"))
print("LK_TEXTURES_OK")
