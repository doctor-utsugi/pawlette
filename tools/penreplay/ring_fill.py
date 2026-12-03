#!/usr/bin/env python3
"""The ring test checked: finds the ring in a screenshot (its dark pixels'
bounds), says where its middle is, and whether a fill stayed inside it
(the paper well outside the ring untouched) or flooded out."""
import sys
from PIL import Image
im = Image.open(sys.argv[1]).convert("RGB")
px = im.load()
mode = sys.argv[2] if len(sys.argv) > 2 else "find"
if mode == "find":
    xs, ys = [], []
    for y in range(300, 1200, 2):
        for x in range(700, 1700, 2):
            r, g, b = px[x, y]
            if r < 90 and g < 90 and b < 90:
                xs.append(x); ys.append(y)
    if not xs:
        print("none"); sys.exit(1)
    print((min(xs) + max(xs)) // 2, (min(ys) + max(ys)) // 2, (max(xs) - min(xs)) // 2)
else:
    cx, cy, r = (int(v) for v in sys.argv[3:6])
    inside = px[cx, cy]
    outside = px[cx + r + 60, cy]
    filled_in = sum(inside) < 200
    flooded = sum(outside) < 200
    print("inside filled" if filled_in else "inside empty", "/", "flooded out" if flooded else "outside clean")
