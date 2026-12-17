#!/usr/bin/env python3
"""MOTE -- title point cloud.

Rasterises the title with Pillow and draws 8192 blue-noise-ish samples from the
ink, so the swarm can assemble real typography without shipping a font or a
texture.  Output: assets/text_points.json  (flat [x0,y0,x1,y1,...], x in [-1,1]).

Usage:  python3 pipeline/make_text_points.py [TEXT] [FONT.ttf]
"""
import json
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

TEXT = sys.argv[1] if len(sys.argv) > 1 else "MOTE"
FONT = sys.argv[2] if len(sys.argv) > 2 else "/usr/share/fonts/truetype/dejavu/DejaVuSans-ExtraLight.ttf"
COUNT = 8192
SIZE = 420
TRACK = 0.42  # extra letter spacing, in em

font = ImageFont.truetype(FONT, SIZE)
widths = [font.getlength(ch) for ch in TEXT]
total = int(sum(widths) + TRACK * SIZE * (len(TEXT) - 1)) + 80
img = Image.new("L", (total, int(SIZE * 1.4)), 0)
draw = ImageDraw.Draw(img)
x = 40.0
for ch, w in zip(TEXT, widths):
    draw.text((x, SIZE * 0.1), ch, fill=255, font=font)
    x += w + TRACK * SIZE
ink = np.asarray(img, dtype=np.float64) / 255.0
ys, xs = np.nonzero(ink > 0.5)
rng = np.random.default_rng(7)

# best-candidate sampling: evenly spread points instead of clumpy white noise
grid = {}
cell = np.sqrt(len(xs) / COUNT) * 0.72
pts = []
order = rng.permutation(len(xs))
for i in order:
    px, py = xs[i] + rng.random(), ys[i] + rng.random()
    gx, gy = int(px / cell), int(py / cell)
    ok = True
    for ax in (gx - 1, gx, gx + 1):
        for ay in (gy - 1, gy, gy + 1):
            for qx, qy in grid.get((ax, ay), ()):
                if (qx - px) ** 2 + (qy - py) ** 2 < cell * cell:
                    ok = False
    if ok:
        grid.setdefault((gx, gy), []).append((px, py))
        pts.append((px, py))
        if len(pts) == COUNT:
            break
while len(pts) < COUNT:  # top up if the dart throwing ran dry
    i = rng.integers(len(xs))
    pts.append((xs[i] + rng.random(), ys[i] + rng.random()))
pts = np.array(pts)
x0, x1 = xs.min(), xs.max()
y0, y1 = ys.min(), ys.max()
half = (x1 - x0) / 2.0
out = np.empty((COUNT, 2))
out[:, 0] = (pts[:, 0] - (x0 + x1) / 2.0) / half
out[:, 1] = -(pts[:, 1] - (y0 + y1) / 2.0) / half
rng.shuffle(out)

dst = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "text_points.json"))
with open(dst, "w") as f:
    json.dump({"text": TEXT, "count": COUNT, "aspect": float((y1 - y0) / (x1 - x0)),
               "points": [round(float(v), 4) for v in out.reshape(-1)]}, f, separators=(",", ":"))
print("wrote", dst, "points:", len(out), "aspect:", (y1 - y0) / (x1 - x0))
