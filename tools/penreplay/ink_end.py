#!/usr/bin/env python3
"""Where the ink ends along the ramp's row in a screenshot (the hold test):
the rightmost column with ink near y 400."""
import sys
from PIL import Image
im = Image.open(sys.argv[1]).convert("RGB")
paper = im.getpixel((940, 500))
px = im.load()
def ink(x, y):
    r, g, b = px[x, y]
    return abs(r - paper[0]) + abs(g - paper[1]) + abs(b - paper[2]) > 120
xs = [x for x in range(900, 1470) if any(ink(x, y) for y in range(385, 416))]
print("ink from %d to %d (the pen is at 1440)" % (min(xs), max(xs)) if xs else "no ink")
