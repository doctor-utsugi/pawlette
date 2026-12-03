#!/usr/bin/env python3
"""What an app made of the test strokes (strokes.py), from a screenshot:
the ramp's width along it, the tremor line's wobble left, the flick's
reach and the dot's size, in screen pixels. Ink is whatever is far from
the paper's colour (sampled from a clear corner of the page)."""
import statistics
import sys

from PIL import Image

X0, X1 = 980, 1440  # where the strokes run (strokes.py)
ROWS = {"ramp": 400, "tremor": 650, "flick": 900, "dot": 1100}


def ink_mask(im, paper):
    w, h = im.size
    px = im.load()
    def ink(x, y):
        r, g, b = px[x, y][:3]
        return abs(r - paper[0]) + abs(g - paper[1]) + abs(b - paper[2]) > 120
    return ink


def column(ink, x, yc, half=60):
    ys = [y for y in range(yc - half, yc + half) if ink(x, y)]
    return ys


FULL = None  # the full ink's distance from the paper, from an opaque pen's capture (--full=PATH); None: the darkest in each picture


def ink_full(path):
    im = Image.open(path).convert("RGB")
    paper = im.getpixel((X0 - 40, 500))
    px = im.load()
    return max(abs(px[x, y][0] - paper[0]) + abs(px[x, y][1] - paper[1]) + abs(px[x, y][2] - paper[2])
               for x in range(X0, X1, 3) for y in range(ROWS["flick"] - 10, ROWS["flick"] + 10))


def measure(path):
    im = Image.open(path).convert("RGB")
    paper = im.getpixel((X0 - 40, 500))
    ink = ink_mask(im, paper)
    out = {}
    # Ramp: thickness at tenths along.
    widths = []
    for k in range(1, 20):
        x = X0 + (X1 - X0) * k // 20
        widths.append(len(column(ink, x, ROWS["ramp"])))
    out["ramp_width_per_twentieth"] = widths
    # Ink density along it: how dark, as a share of the darkest ink in the
    # picture (a pencil's opacity follows pressure; a pen's does not).
    px = im.load()
    def dist(x, y):
        r, g, b = px[x, y]
        return abs(r - paper[0]) + abs(g - paper[1]) + abs(b - paper[2])
    full = FULL or max(dist(x, y) for x in range(X0, X1, 3) for y in range(ROWS["ramp"] - 30, ROWS["ramp"] + 30)) or 1
    dens = []
    for k in range(1, 20):
        x = X0 + (X1 - X0) * k // 20
        vals = [dist(x, y) for y in range(ROWS["ramp"] - 30, ROWS["ramp"] + 30)]
        top = sorted(vals)[-5:]  # the line's core, not its edge
        dens.append(round(sum(top) / len(top) / full, 2))
    out["ramp_density_per_twentieth"] = dens
    xs = [x for x in range(X0 - 80, X1 + 80) if column(ink, x, ROWS["ramp"])]
    out["ramp_extent"] = (min(xs), max(xs)) if xs else None
    # Tremor: the centre line's wobble (std of the ink centroid), and thickness.
    cents, thick = [], []
    for x in range(X0 + 40, X1 - 40, 2):
        ys = column(ink, x, ROWS["tremor"])
        if ys:
            cents.append(sum(ys) / len(ys))
            thick.append(len(ys))
    out["tremor_wobble_std"] = round(statistics.pstdev(cents), 2) if cents else None
    out["tremor_thickness"] = round(statistics.mean(thick), 1) if thick else None
    xs = [x for x in range(X0 - 80, X1 + 80) if column(ink, x, ROWS["flick"])]
    out["flick_extent"] = (min(xs), max(xs)) if xs else None
    out["flick_thickness"] = len(column(ink, (X0 + X1) // 2, ROWS["flick"]))
    xs = [x for x in range(X0 + 150, X1 - 150) if column(ink, x, ROWS["dot"], 40)]
    # An eraser's bite into the band of ink laid along the ramp (strokes.py
    # base): the band's thickness where untouched, less what is left.
    band = max(len(column(ink, x, ROWS["ramp"], 80)) for x in (X0 - 30, X0 - 20, X1 + 20, X1 + 30))
    out["erased_per_twentieth"] = [max(0, band - len(column(ink, X0 + (X1 - X0) * k // 20, ROWS["ramp"], 80))) for k in range(1, 20)]
    out["band"] = band
    out["dot_diameter"] = (max(xs) - min(xs) + 1) if xs else 0
    return out


if __name__ == "__main__":
    paths = []
    for a in sys.argv[1:]:
        if a.startswith("--full="):
            FULL = ink_full(a.split("=", 1)[1])
        else:
            paths.append(a)
    for p in paths:
        print(p.split("/")[-1])
        for k, v in measure(p).items():
            print(f"  {k}: {v}")
