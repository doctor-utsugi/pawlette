#!/usr/bin/env python3
"""How far the ink trails the pen, from a screen recording of the "lag" stroke (strokes.py)
with Android's show_touches on: per frame, the system's touch dot (a light disc with a blue
rim) against the ink's head on the line's row. The dot is drawn by the system, so its own delay
is the same in every app: the difference between apps is theirs. Prints the trail in px and,
at the stroke's pace, in ms."""
import glob
import statistics
import sys

from PIL import Image

ROW = 700
SPEED = 800 / 600  # px per ms (strokes.py lag)


def frame(path):
    im = Image.open(path).convert("RGB")
    px = im.load()
    rim = [x for x in range(640, 1515) for y in (ROW - 17, ROW + 17) if px[x, y][2] > px[x, y][0] + 25]
    if not rim:
        return None
    dot = (min(rim) + max(rim)) / 2
    ink = [x for x in range(640, int(dot) - 20) if sum(px[x, ROW]) < 200]
    if not ink:
        return None
    return dot, max(ink)


def measure(folder):
    trails = []
    for f in sorted(glob.glob(folder + "/f*.png")):
        got = frame(f)
        if got and 800 < got[0] < 1160:  # the steady stretch: the injected pen catches up in jumps near its end
            trails.append(got[0] - got[1])
    return trails


if __name__ == "__main__":
    for folder in sys.argv[1:]:
        t = measure(folder)
        if not t:
            print(folder, "no frames")
            continue
        print(f"{folder.split('/')[-1]}: frames={len(t)} trail median={statistics.median(t):.0f} px (~{statistics.median(t) / SPEED:.0f} ms) min={min(t):.0f} max={max(t):.0f}")
