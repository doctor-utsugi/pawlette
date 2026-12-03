#!/usr/bin/env python3
"""A pencil's look, from a screenshot of the pencil tests in strokes.py (ramp, even_slow,
even_fast, cross, scribble): ink as darkness against the paper (0 paper, 1 black), so a
cream paper and a white one compare. Reports the darkness along the ramp, the slow line's
mean darkness, grain contrast (spread of darkness inside the line), grain size (how far
along the line the darkness stays alike), edge (darkness from the centre outwards), the
quick line against the slow one, and how a crossing and a scribble build up."""
import statistics
import sys

from PIL import Image

X0, X1 = 980, 1440
ROW_RAMP, ROW_SLOW, ROW_FAST, ROW_SCRIB = 400, 650, 900, 1100
CROSS_X = 1360


def load(path):
    im = Image.open(path).convert("L")
    px = im.load()
    paper = statistics.median(px[x, y] for x in range(X0 - 60, X0 - 40) for y in range(500, 560))
    return lambda x, y: max(0.0, 1.0 - px[x, y] / paper)


def core(d, x0, x1, y, half):
    return [d(x, yy) for x in range(x0, x1) for yy in range(y - half, y + half + 1)]


def grain_len(d, y):
    """Along the line, the lag at which darkness stops resembling itself (autocorrelation
    below a half), in px: the grain's size."""
    xs = range(1050, 1300)
    rows = [[d(x, yy) for x in xs] for yy in range(y - 6, y + 7, 3)]
    for lag in range(1, 40):
        cs = []
        for r in rows:
            a, b = r[:-lag], r[lag:]
            ma, mb = statistics.mean(a), statistics.mean(b)
            va = sum((v - ma) ** 2 for v in a)
            vb = sum((v - mb) ** 2 for v in b)
            if va and vb:
                cs.append(sum((p - ma) * (q - mb) for p, q in zip(a, b)) / (va * vb) ** 0.5)
        if cs and statistics.mean(cs) < 0.5:
            return lag
    return 40


def measure(path):
    d = load(path)
    out = {}
    out["ramp"] = [round(statistics.mean(sorted(d(X0 + (X1 - X0) * k // 20, y) for y in range(ROW_RAMP - 40, ROW_RAMP + 40))[-8:]), 2) for k in range(1, 20)]
    # The slow line's width: rows whose mean darkness passes a tenth.
    prof = []
    for off in range(-45, 46, 3):
        prof.append(round(statistics.mean(d(x, ROW_SLOW + off) for x in range(1040, 1300)), 2))
    out["edge_profile"] = prof
    c = core(d, 1040, 1300, ROW_SLOW, 6)
    out["slow_mean"] = round(statistics.mean(c), 3)
    out["slow_grain_spread"] = round(statistics.pstdev(c), 3)
    out["slow_bare"] = round(sum(1 for v in c if v < 0.08) / len(c), 3)  # paper showing through
    out["grain_len_px"] = grain_len(d, ROW_SLOW)
    # Salt or pepper: the skew of the darkness inside the line (CSP's pencils, light with dark
    # specks, skew one way; a dark line with light holes the other).
    m, sd = statistics.mean(c), statistics.pstdev(c) or 1.0
    out["slow_skew"] = round(statistics.mean(((v - m) / sd) ** 3 for v in c), 2)
    # How ragged the top edge is: the spread of where ink first passes a fifth, column by column.
    tops = []
    for x in range(1040, 1300):
        ys = [y for y in range(ROW_SLOW - 50, ROW_SLOW + 1) if d(x, y) > 0.2]
        if ys:
            tops.append(ys[0])
    out["edge_rough"] = round(statistics.pstdev(tops), 2) if tops else None
    f = core(d, 1040, 1300, ROW_FAST, 6)
    out["fast_mean"] = round(statistics.mean(f), 3)
    cross = core(d, CROSS_X - 4, CROSS_X + 5, ROW_SLOW, 4)
    single = core(d, CROSS_X - 4, CROSS_X + 5, ROW_SLOW - 75, 4)  # the crossing line alone, above
    out["cross_overlap"] = round(statistics.mean(cross), 3)
    out["cross_single"] = round(statistics.mean(single), 3)
    s = core(d, 1080, 1220, ROW_SCRIB, 6)
    out["scribble_mean"] = round(statistics.mean(s), 3)
    return out


if __name__ == "__main__":
    res = [(p.split("/")[-1], measure(p)) for p in sys.argv[1:]]
    for k in res[0][1]:
        print(k)
        for name, r in res:
            print(f"  {name:>14}: {r[k]}")
