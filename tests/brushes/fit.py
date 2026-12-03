#!/usr/bin/env python3
"""Fits a brush's settings to its CSP capture (csp_targets.json) by pattern search.

    fit.py "Brush title" param[:lo:hi] ... [--rounds 6] [--workers 4] [--band] [--scatter]

A param is a Brush setting ("hardness", "texture_opts.contrast", ...) or a curve transform:
curve_gain / curve_gamma (the size curve's values scaled / raised), flow_gain / flow_gamma (the
opacity curve's), curve[i] / flow[i] (one point's value), width_scale (the size the capture
was drawn at, scaled). Each round tries
every param a step up and down, all of them painted at once by render.gd --variants across
`workers` Godot processes, keeps the best and halves the steps that found nothing. Prints the
settings to put in brush.gd; nothing is written to it. --band adds the crossings of a gouache
band to the score (mixing brushes); --scatter judges a scattering brush by the paper it covers
(check.spread) over several throws of its dice instead of its exact marks. Needs a display (or xvfb-run): GODOT
names the editor binary.
"""
import json, os, subprocess, sys, tempfile, re
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
import check  # noqa: E402

GODOT = os.environ.get("GODOT", "godot")
TARGETS = json.load(open(os.path.join(HERE, "csp_targets.json")))


def presets():
    path = os.path.join(tempfile.gettempdir(), "brush_presets.json")
    if not os.path.exists(path) or os.path.getmtime(path) < os.path.getmtime(os.path.join(ROOT, "brush.gd")):
        run_godot([path])
    return json.load(open(path))


def run_godot(args, timeout=3600):
    cmd = [GODOT, "--path", ROOT, "--resolution", "1600x1000", "--position", "-4000,-4000", "--disable-vsync",
           "--script", "tests/brushes/render.gd", "--"] + args
    if not os.environ.get("DISPLAY"):
        cmd = ["xvfb-run", "-a", "-s", "-screen 0 1920x1200x24"] + cmd
    home = tempfile.mkdtemp(prefix="brush_home_")  # the app's defaults, never this machine's saved settings
    env = dict(os.environ, XDG_DATA_HOME=os.path.join(home, "data"), XDG_CONFIG_HOME=os.path.join(home, "config"))
    try:
        subprocess.run(cmd, cwd=ROOT, env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=timeout)
    except subprocess.TimeoutExpired:
        pass  # llvmpipe under load hangs now and then: what it left unpainted is painted again
    subprocess.run(["rm", "-rf", home])


def curve_map(text, fn):
    pts = [p for p in text.split(";") if p]
    return "".join("%s,%s;" % (x, round(min(1.0, max(0.0, fn(float(y)))), 3)) for x, y in (p.split(",") for p in pts))


def settings_of(base, values):
    """The settings a variant passes to Brush.with_settings, from the params' values."""
    out = {}
    for k, v in values.items():
        if k in ("curve_gain", "curve_gamma"):
            out["curve"] = curve_map(out.get("curve", base["curve"]), (lambda y, v=v: y * v) if k == "curve_gain" else (lambda y, v=v: y ** v))
        elif k in ("flow_gain", "flow_gamma"):
            src = out.get("flow_curve", base.get("flow_curve") or base["curve"])
            out["flow_curve"] = curve_map(src, (lambda y, v=v: y * v) if k == "flow_gain" else (lambda y, v=v: y ** v))
        elif k == "width_scale":
            continue
        elif k.startswith("curve[") or k.startswith("flow["):
            key = "curve" if k.startswith("curve[") else "flow_curve"
            src = out.get(key, base.get(key) or base["curve"])
            pts = [p.split(",") for p in src.split(";") if p]
            i = int(k[k.index("[") + 1:-1])
            lo = float(pts[i - 1][1]) if i > 0 else 0.0  # a pressure curve never falls
            hi = float(pts[i + 1][1]) if i + 1 < len(pts) else 1.0
            pts[i][1] = str(round(min(max(v, lo), hi), 3))
            out[key] = "".join("%s,%s;" % (x, y) for x, y in pts)
        elif "." in k:
            head, tail = k.split(".", 1)
            d = dict(out.get(head, base.get(head) or {}))
            d[tail] = v
            out[head] = d
        else:
            out[k] = v
    return out


SEEDS = 3  # a scattering brush is judged on as many throws of its dice


def evaluate(brush, base, width, variants, workers, band, scatter=False):
    """[(values, score, parts)] for each variant, painted in `workers` Godot runs at once."""
    tmp = tempfile.mkdtemp(prefix="fit_")
    jobs = []
    for i, vals in enumerate(variants):
        w = width * vals.get("width_scale", 1.0)
        for sd in range(SEEDS if scatter else 1):
            jobs.append({"name": "v%03d_%d" % (i, sd), "brush": brush, "width": w, "settings": settings_of(base, vals), "band": band, "seed": sd})
    chunks = [jobs[k::workers] for k in range(workers)]

    def go(k, again=False):
        todo = [j for j in chunks[k] if not os.path.exists(os.path.join(tmp, j["name"] + ".png"))] if again else chunks[k]
        if not todo:
            return
        path = os.path.join(tmp, "jobs%d%s.json" % (k, "b" if again else ""))
        json.dump(todo, open(path, "w"))
        run_godot(["--variants", path, tmp], timeout=180 + 120 * len(todo))

    with ThreadPoolExecutor(workers) as ex:
        list(ex.map(go, range(workers)))
        list(ex.map(lambda k: go(k, True), range(workers)))
    out = []
    for i, vals in enumerate(variants):
        if scatter:
            parts = []
            for sd in range(SEEDS):
                try:
                    parts.append(check.spread_distance(check.spread(os.path.join(tmp, "v%03d_%d.png" % (i, sd))), TARGETS[brush]["spread"]))
                except FileNotFoundError:
                    parts.append((3.0, 3.0, 3.0, 3.0))
            mean = [sum(p[k] for p in parts) / len(parts) for k in range(4)]
            out.append((vals, sum(mean), tuple(round(v, 3) for v in mean)))
            continue
        try:
            m = check.measure(os.path.join(tmp, "v%03d_0.png" % i))
        except FileNotFoundError:
            out.append((vals, 9.0, None))
            continue
        r = tw = fw = tn = 0.0
        if brush in TARGETS:  # a brush that only mixes (gouache blender) is judged by its crossings alone
            r, tw, fw, tn = check.csp_distance(m, TARGETS[brush])
        total = r + tw + fw + tn
        if band and brush + "@band" in TARGETS:
            b = check.measure(os.path.join(tmp, "v%03d_0@band.png" % i))
            cb = TARGETS[brush + "@band"]["cross"]
            total += sum(abs(x - y) for ca, cc in zip(b["cross"], cb) for x, y in zip(ca, cc)) / (63 * 100.0)
        out.append((vals, total, (round(r, 3), round(tw, 3), round(fw, 3), round(tn, 3))))
    return out


def main():
    args = sys.argv[1:]
    brush = args[0]
    rounds = int(args[args.index("--rounds") + 1]) if "--rounds" in args else 6
    workers = int(args[args.index("--workers") + 1]) if "--workers" in args else 4
    band = "--band" in args
    scatter = "--scatter" in args
    specs = [a for a in args[1:] if not a.startswith("--") and not re.fullmatch(r"\d+", a)]
    base = presets()[brush]
    width = float(TARGETS.get(brush, {}).get("width", base["width"]))
    vals, steps, bounds = {}, {}, {}
    for spec in specs:
        parts = spec.split(":")
        k = parts[0]
        lo, hi = (float(parts[1]), float(parts[2])) if len(parts) == 3 else (None, None)
        if k in ("curve_gain", "curve_gamma", "flow_gain", "flow_gamma", "width_scale"):
            v = 1.0
        elif k.startswith("curve[") or k.startswith("flow["):
            text = base["curve"] if k.startswith("curve[") else (base.get("flow_curve") or base["curve"])
            v = float([p for p in text.split(";") if p][int(k[k.index("[") + 1:-1])].split(",")[1])
        elif "." in k:
            head, tail = k.split(".", 1)
            v = float((base.get(head) or {}).get(tail, 1.0 if tail in ("contrast",) else 0.0))
        else:
            v = float(base[k])
        if lo is not None:
            v = min(max(v, lo), hi)  # a stab of -1 (none of its own) starts at 0
        vals[k] = v
        steps[k] = max(abs(v) * 0.25, (hi - lo) * 0.3 if lo is not None else 0.05)  # a tenth of the range felt too little to follow
        bounds[k] = (lo if lo is not None else -1e9, hi if hi is not None else 1e9)
    best = evaluate(brush, base, width, [dict(vals)], min(workers, SEEDS) if scatter else 1, band, scatter)[0]
    print("start  %.3f %s %s" % (best[1], best[2], vals), flush=True)
    for rnd in range(rounds):
        tries = []
        for k in vals:
            for sign in (1, -1):
                v = dict(best[0])
                v[k] = min(max(v[k] + sign * steps[k], bounds[k][0]), bounds[k][1])
                if v[k] != best[0][k]:
                    tries.append(v)
        results = evaluate(brush, base, width, tries, workers, band, scatter)
        top = min(results, key=lambda r: r[1])
        moved = top[1] < best[1] - 0.002
        if moved:
            changed = [k for k in vals if top[0][k] != best[0][k]]
            best = top
            for k in changed:
                steps[k] *= 1.2
        for k in vals:
            if not moved or best[0][k] == top[0][k]:
                steps[k] *= 0.5 if not moved else 1.0
        print("round %d %.3f %s %s" % (rnd + 1, best[1], best[2], {k: round(v, 4) for k, v in best[0].items()}), flush=True)
    print("SETTINGS", json.dumps(settings_of(base, best[0])), "width_scale", round(best[0].get("width_scale", 1.0), 3))


if __name__ == "__main__":
    main()
