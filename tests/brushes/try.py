#!/usr/bin/env python3
"""Paints a few hand-made variants of a brush and shows how far each is from CSP's.

    try.py "Brush title" '{"opacity": 0.8}' '{"grain": 0}' ...   (settings as fit.py writes them)
"""
import json, sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import fit, check  # noqa: E402

brush = sys.argv[1]
base = fit.presets()[brush]
width = float(fit.TARGETS[brush].get("width", base["width"]))
variants = [json.loads(a) for a in sys.argv[2:]] or [{}]
tmp = fit.tempfile.mkdtemp(prefix="try_")
jobs = [{"name": "t%02d" % i, "brush": brush, "width": width * v.pop("width_scale", 1.0), "app": v.pop("app", {}), "settings": v} for i, v in enumerate(variants)]
json.dump(jobs, open(os.path.join(tmp, "jobs.json"), "w"))
fit.run_godot(["--variants", os.path.join(tmp, "jobs.json"), tmp])
t = fit.TARGETS[brush]
print("CSP      tremor %s tone %s flick tone %s ramp %s" % (t["tremor"], t["tremor_tone"], t["flick_tone"], t["ramp"]))
for i, v in enumerate(variants):
    m = check.measure(os.path.join(tmp, "t%02d.png" % i))
    print("%-40s %.3f %s  tremor %s tone %s flick tone %s" % (json.dumps(v)[:40], sum(check.csp_distance(m, t)), tuple(round(x, 3) for x in check.csp_distance(m, t)), m["tremor"], m["tremor_tone"], m["flick_tone"]) + "\n" + " " * 41 + "ramp %s" % m["ramp"])
print("images in", tmp)
