#!/usr/bin/env python3
"""The brush regression suite's judge: measures what render.gd painted and compares it.

    check.py <out dir>             compare every brush with baseline.json; exit 1 if one moved
    check.py <out dir> --update    take this run as the new baseline (after a change meant to)
    check.py <out dir> --csp       also show how far each brush is from CSP's (csp_targets.json)
    check.py <out dir> --only "G-pen,Brush"   just those brushes

The measures are the ones the brushes were fitted to CSP with: the ramp's darkness across in ten
steps along its length, and the tremor's and the quick flick's width and depth; a brush that
mixes or waters paint down also has the grey down each of its three crossings of a gouache band.
"""
import json, os, sys
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
# Taken under Xvfb (llvmpipe): a GPU samples the paper textures apart. BRUSH_BASELINE picks another.
BASELINE = os.path.join(HERE, os.environ.get("BRUSH_BASELINE", "baseline.json"))
TARGETS = os.path.join(HERE, "csp_targets.json")
REL, ABS, GREY = 0.04, 0.6, 6  # what counts as unchanged
SOLID = 0.98  # a line this dark inside has no grain: its spread is only where its edges fall on the pixels


def darkness(path):
    """0 the paper, 1 the black ink (CSP's was 2% grey): a grey's own value, not clipped early."""
    a = np.asarray(Image.open(path).convert("RGB")).astype(float)
    lum = a @ np.array([0.299, 0.587, 0.114])
    paper = lum[500, 940]
    return np.clip((paper - lum) / max(paper - 5.0, 1.0), 0, 1), a


def measure(path):
    d, rgb = darkness(path)
    if path.endswith("@band.png"):
        grey = rgb.mean(2)
        return {"cross": [[round(float(v)) for v in grey[470:771, x - 3:x + 4].mean(1)[::15]] for x in (1050, 1200, 1350)]}
    xs = [980 + (1440 - 980) * j // 20 for j in range(1, 20, 2)]
    out = {"ramp": [round(float(d[340:460, x].sum()), 1) for x in xs],
           "ramp_peak": [round(float(np.sort(d[340:460, x])[-5:].mean()), 2) for x in xs]}
    for name, y in (("tremor", 650), ("flick", 900)):
        b = d[y - 60:y + 60, 1100:1300]
        out[name] = [round(float(b.sum(0).mean()), 1), round(float(np.sort(b.ravel())[-200:].mean()), 2)]
        inside = b[b > 0.15]
        out[name + "_tone"] = [round(float(np.median(inside)) if inside.size else 0.0, 3), round(float(inside.std()) if inside.size else 0.0, 3)]
    return out


def spread(path):
    """A scattering brush's measures, alike however its dice fall: the paper it covers in each
    tenth of the ramp, in the tremor and in the flick, and how deep its covered pixels are."""
    d, _ = darkness(path)
    ink = d > 0.2
    xs = range(980, 1440, 46)
    return {"ramp_cover": [int(ink[300:500, x:x + 46].sum()) for x in xs],
            "tremor_cover": int(ink[560:760, 1000:1400].sum()), "flick_cover": int(ink[820:980, 1000:1400].sum()),
            "depth": round(float(np.median(np.concatenate([d[300:500, 980:1440][ink[300:500, 980:1440]], d[560:760, 1000:1400][ink[560:760, 1000:1400]],
                                                           d[820:980, 1000:1400][ink[820:980, 1000:1400]]])) if ink.any() else 0.0), 3)}


def spread_distance(dc, csp):
    ramp = sum(abs(a - b) for a, b in zip(dc["ramp_cover"], csp["ramp_cover"])) / max(sum(csp["ramp_cover"]), 1)
    t = abs(dc["tremor_cover"] - csp["tremor_cover"]) / max(csp["tremor_cover"], 1)
    f = abs(dc["flick_cover"] - csp["flick_cover"]) / max(csp["flick_cover"], 1)
    return ramp, t, f, abs(dc["depth"] - csp["depth"]) * 2.0


def flat(m):
    """The measures as one list of (label, value, kind)."""
    if "cross" in m:
        return [("cross%d[%d]" % (c, i), v, "grey") for c, col in enumerate(m["cross"]) for i, v in enumerate(col)]
    rows = [("ramp[%d]" % i, v, "num") for i, v in enumerate(m["ramp"])]
    rows += [("ramp_peak[%d]" % i, v, "peak") for i, v in enumerate(m["ramp_peak"])]
    rows += [("tremor width", m["tremor"][0], "num"), ("tremor depth", m["tremor"][1], "peak"),
             ("flick width", m["flick"][0], "num"), ("flick depth", m["flick"][1], "peak")]
    for name in ("tremor_tone", "flick_tone"):
        if name in m:
            rows += [(name, m[name][0], "peak"), (name + " grain", m[name][1], "peak")]
    return rows


def moved(a, b, kind):
    if kind == "grey":
        return abs(a - b) > GREY
    if kind == "peak":
        return abs(a - b) > 0.05
    return abs(a - b) > max(ABS, REL * max(abs(a), abs(b)))


def csp_distance(dc, csp):
    """How far from CSP's: the ramp's summed difference as a share of CSP's, the widths', and the
    tone inside the line (its grey and how grainy it is) at half pressure."""
    ramp = sum(abs(x - y) for x, y in zip(dc["ramp"], csp["ramp"])) / max(sum(csp["ramp"]), 1)
    t = abs(dc["tremor"][0] - csp["tremor"][0]) / max(csp["tremor"][0], 1)
    f = abs(dc["flick"][0] - csp["flick"][0]) / max(csp["flick"][0], 1)
    tone = sum(abs(dc[k][0] - csp[k][0]) + (abs(dc[k][1] - csp[k][1]) if min(dc[k][0], csp[k][0]) < SOLID else 0.0)
               for k in ("tremor_tone", "flick_tone")) / 2.0
    return ramp, t, f, tone


def main():
    args = sys.argv[1:]
    if not args:
        print(__doc__)
        return 2
    out = args[0]
    only = None
    if "--only" in args:
        only = set(args[args.index("--only") + 1].split(","))
    runs = {}
    for f in sorted(os.listdir(out)):
        if f.endswith(".png"):
            name = f[:-4].replace("_", " ")
            if only and name.split("@")[0] not in only:
                continue
            runs[name] = measure(os.path.join(out, f))
    base = json.load(open(BASELINE)) if os.path.exists(BASELINE) else {}
    if "--update" in args:
        base.update(runs)
        json.dump(base, open(BASELINE, "w"), indent=1, sort_keys=True)
        print("baseline: %d measured, %d in all" % (len(runs), len(base)))
        return 0
    failed = []
    for name, m in runs.items():
        if name not in base:
            print("NEW      %s (no baseline yet: --update to keep it)" % name)
            continue
        diffs = [(lab, b, a) for (lab, a, kind), (_, b, _) in zip(flat(m), flat(base[name])) if moved(a, b, kind)]
        if diffs:
            failed.append(name)
            print("CHANGED  %s: %s" % (name, ", ".join("%s %s -> %s" % d for d in diffs[:6]) + (" ..." if len(diffs) > 6 else "")))
    for name in sorted(set(base) - set(runs)):
        if not only or name.split("@")[0] in only:
            print("MISSING  %s (in the baseline, not painted)" % name)
    print("%d brushes, %d changed" % (len(runs), len(failed)))
    if "--csp" in args and os.path.exists(TARGETS):
        targets = json.load(open(TARGETS))
        rows, crosses = [], []
        for name, t in targets.items():
            here = runs.get(name + "@csp", runs.get(name))
            if here and "spread" in t:  # a scattering brush: the paper it covers, not its exact marks
                path = os.path.join(out, (name + ("@csp" if name + "@csp" in runs else "")).replace(" ", "_") + ".png")
                parts = spread_distance(spread(path), t["spread"])
                rows.append((sum(parts), name + " (cover)", parts[0], parts[1], parts[2], t["spread"]["tremor_cover"], 0, t["spread"]["flick_cover"], 0, parts[3], t["spread"]["depth"], 0))
            elif here and "ramp" in here and "ramp" in t:
                r, tw, fw, tn = csp_distance(here, t)
                rows.append((r + tw + fw + tn, name, r, tw, fw, t["tremor"][0], here["tremor"][0], t["flick"][0], here["flick"][0], tn, t["tremor_tone"][0], here["tremor_tone"][0]))
            elif here and "cross" in here and "cross" in t:
                off = np.mean([abs(a - b) for ca, cb in zip(here["cross"], t["cross"]) for a, b in zip(ca, cb)])
                crosses.append((name, off))
        print("\nFrom CSP's (ramp, tremor and flick off by, as shares of CSP's; tone: grey and grain inside the line):")
        for r in sorted(rows, reverse=True):
            print("  %-24s %.2f   ramp %.2f   tremor %.2f (CSP %.1f, here %.1f)   flick %.2f (CSP %.1f, here %.1f)   tone %.2f (CSP %.2f, here %.2f)" % (r[1], r[0], r[2], r[3], r[5], r[6], r[4], r[7], r[8], r[9], r[10], r[11]))
        for name, off in crosses:
            print("  %-24s crossings off by %.0f grey levels on average" % (name, off))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
