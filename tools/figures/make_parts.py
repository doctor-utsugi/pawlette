#!/usr/bin/env python3
"""Animal ears and tails any figure can wear (figures/parts/), modelled here from simple
shapes so they are ours to ship. Ears sit in head boxes, as the loose hairstyles do: 0 is the
head's middle, 1 its width, height or depth. Tails sit in hip widths from the back of the hips, at
four fifths of their height, x across, y up, z forward.

    python -I tools/figures/make_parts.py

Writes <id>.bin (the hairstyles' PHAI layout), <id>.png and parts.json. Needs numpy and Pillow.
"""
import json
import pathlib
import struct
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from convert_styloo import render  # noqa: E402

OUT = pathlib.Path(__file__).resolve().parents[2] / "figures" / "parts"
GREY = (205, 200, 192)
RING = 24  # points round a cross-section


def smooth_curve(points, count):
    """A Catmull-Rom curve through `points`, `count` samples evenly along its length."""
    p = np.array(points, float)
    p = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    dense = []
    for i in range(1, len(p) - 2):
        for s in np.linspace(0, 1, 24, endpoint=False):
            a, b, c, d = p[i - 1], p[i], p[i + 1], p[i + 2]
            dense.append(0.5 * (2 * b + (c - a) * s + (2 * a - 5 * b + 4 * c - d) * s * s + (3 * b - a - 3 * c + d) * s ** 3))
    dense.append(p[-2])
    dense = np.array(dense)
    run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(dense, axis=0), axis=1))])
    at = np.linspace(0, run[-1], count)
    return np.stack([np.interp(at, run, dense[:, k]) for k in range(3)], axis=1)


def frames(curve, up_hint):
    """A tangent and two cross directions along the curve, turning as little as it can."""
    t = np.gradient(curve, axis=0)
    t /= np.linalg.norm(t, axis=1, keepdims=True)
    side = np.cross(t[0], up_hint)
    if np.linalg.norm(side) < 1e-6:
        side = np.cross(t[0], [1.0, 0.0, 0.0])
    side /= np.linalg.norm(side)
    sides, others = [], []
    for k in range(len(t)):
        side = side - np.dot(side, t[k]) * t[k]
        side /= np.linalg.norm(side)
        sides.append(side)
        others.append(np.cross(t[k], side))
    return t, np.array(sides), np.array(others)


def loft(rings, tip=None):
    """Triangles joining closed rings of RING points; `tip` closes the last ring to a point."""
    v = np.concatenate(rings)
    tris = []
    for r in range(len(rings) - 1):
        for k in range(RING):
            a, b = r * RING + k, r * RING + (k + 1) % RING
            c, d = a + RING, b + RING
            tris += [[a, c, b], [b, c, d]]
    if tip is not None:
        last = (len(rings) - 1) * RING
        v = np.vstack([v, tip])
        tris += [[last + k, len(v) - 1, last + (k + 1) % RING] for k in range(RING)]
    return v, np.array(tris)


def outward(v, tris):
    """Triangles wound so their fronts face away from the middle (glTF's counter-clockwise)."""
    middle = v.mean(axis=0)
    face = np.cross(v[tris[:, 1]] - v[tris[:, 0]], v[tris[:, 2]] - v[tris[:, 0]])
    away = np.einsum("ij,ij->i", face, v[tris].mean(axis=1) - middle)
    return tris if away.sum() >= 0 else tris[:, ::-1]


def normals(v, tris):
    n = np.zeros_like(v)
    face = np.cross(v[tris[:, 1]] - v[tris[:, 0]], v[tris[:, 2]] - v[tris[:, 0]])
    for k in range(3):
        np.add.at(n, tris[:, k], face)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)


def ear(height, width, thick, profile, bend=0.0, lean=0.0, splay=0.0, flap=False, steps=18):
    """One right ear (x > 0) standing on the origin: a cupped blade `width` across, narrowing up
    its `height` as `profile(t)` says, bent outward by `bend` radians along it, leaning back by
    `lean` and turned out by `splay`. A `flap` lies flat against the side of the head instead."""
    t = np.linspace(0, 1, steps)
    angle = bend * (t ** 0.35 if flap else t ** 1.5)  # a flap folds over at once and hangs
    step = height / (steps - 1)
    curve = np.zeros((steps, 3))
    for k in range(1, steps):
        a = (angle[k] + angle[k - 1]) / 2
        curve[k] = curve[k - 1] + step * np.array([np.sin(a), np.cos(a), 0.0])
    s = np.cos(np.linspace(0, 2 * np.pi, RING, endpoint=False))
    c = np.sin(np.linspace(0, 2 * np.pi, RING, endpoint=False))
    rings = []
    for k in range(steps - 1):
        w = width / 2 * profile(t[k])
        across = np.array([np.cos(angle[k]), -np.sin(angle[k]), 0.0])  # in the bend's plane
        depth = np.array([0.0, 0.0, 1.0])
        if flap:
            across, depth = depth, across
        cup = thick * (0.35 + 0.65 * (1 - t[k]))
        # a crescent: the back rounded out, the front hollowed in
        back = -cup * (1 - s ** 2) - cup * 0.25
        front = -cup * 0.6 * (1 - s ** 2)
        z = np.where(c >= 0, front, back) if not flap else -np.where(c >= 0, front, back)
        rings.append(curve[k] + np.outer(s * w, across) + np.outer(z, depth))
    v, tris = loft(rings, curve[-1])
    turn_back = np.array([[1, 0, 0], [0, np.cos(lean), np.sin(lean)], [0, -np.sin(lean), np.cos(lean)]])
    turn_out = np.array([[np.cos(splay), 0, np.sin(splay)], [0, 1, 0], [-np.sin(splay), 0, np.cos(splay)]])
    return v @ turn_back.T @ turn_out.T, tris


def pair(one, at):
    """Both ears: the right one moved to `at`, the left its mirror."""
    v, tris = one
    right = v + at
    left = right * [-1, 1, 1]
    return np.vstack([right, left]), np.vstack([outward(right, tris), outward(left, tris)[:, ::-1] + len(v)])


def tube(points, radius, steps=40, pointed=True):
    """A tail: a round tube along a curve, `radius(t)` thick, closed at the tip."""
    curve = smooth_curve(points, steps)
    t, side, other = frames(curve, [0.0, 0.0, 1.0])
    a = np.linspace(0, 2 * np.pi, RING, endpoint=False)
    rings = [curve[k] + radius(k / (steps - 1)) * (np.outer(np.cos(a), side[k]) + np.outer(np.sin(a), other[k]))
             for k in range(steps - 1)]
    end = curve[-1] if pointed else curve[-1] + t[-1] * radius(1.0)
    v, tris = loft(rings, end)
    return v, outward(v, tris)


def ball(centre, r, squash=(1.0, 1.0, 1.0)):
    lat, lon = 12, RING
    rings = []
    for i in range(1, lat):
        phi = np.pi * i / lat
        a = np.linspace(0, 2 * np.pi, lon, endpoint=False)
        rings.append(np.stack([np.sin(phi) * np.cos(a), np.cos(phi) * np.ones(lon), np.sin(phi) * np.sin(a)], axis=1))
    v, tris = loft(rings[::-1], np.array([0.0, 1.0, 0.0]))
    v = np.vstack([v, [0.0, -1.0, 0.0]])
    bottom = len(v) - 1
    tris = np.vstack([tris, [[k, (k + 1) % lon, bottom] for k in range(lon)]])
    v = centre + v * r * np.array(squash)
    return v, outward(v, tris)


pointed = lambda t: (1 - t) ** 0.9  # noqa: E731
rounded = lambda t: np.sqrt(max(1 - t ** 2.2, 0.0))  # noqa: E731
soft = lambda t: (1 - t ** 1.3) ** 0.85  # noqa: E731
long_leaf = lambda t: (0.75 + 0.35 * np.sin(np.pi * t)) * np.sqrt(max(1 - t ** 4, 0.0))  # noqa: E731

EARS = (
    ("ears_cat", "Cat ears", pair(ear(0.46, 0.42, 0.10, pointed, bend=0.15, lean=0.15, splay=0.3), [0.28, 0.26, -0.04])),
    ("ears_fox", "Fox ears", pair(ear(0.62, 0.42, 0.10, pointed, bend=0.25, lean=0.12, splay=0.25), [0.28, 0.25, -0.05])),
    ("ears_wolf", "Wolf ears", pair(ear(0.52, 0.36, 0.10, pointed, bend=0.05, lean=0.25, splay=0.15), [0.26, 0.27, -0.08])),
    ("ears_anime_cat", "Anime cat ears", pair(ear(0.46, 0.50, 0.13, soft, bend=0.1, lean=0.05, splay=0.35), [0.25, 0.26, -0.02])),
    ("ears_anime_fox", "Anime fox ears", pair(ear(0.72, 0.50, 0.13, soft, bend=0.2, lean=0.08, splay=0.3), [0.25, 0.25, -0.03])),
    ("ears_kitten", "Kitten ears", pair(ear(0.30, 0.34, 0.10, soft, bend=0.1, lean=0.1, splay=0.35), [0.29, 0.33, -0.03])),
    ("ears_mouse", "Mouse ears", pair(ear(0.40, 0.52, 0.08, rounded, bend=0.35, lean=0.0, splay=0.1), [0.30, 0.24, -0.04])),
    ("ears_rabbit", "Rabbit ears", pair(ear(1.25, 0.30, 0.08, long_leaf, bend=0.35, lean=0.3, splay=0.1), [0.18, 0.31, -0.08])),
    ("ears_bear", "Round ears", pair(ear(0.28, 0.36, 0.10, rounded, bend=0.3, lean=0.1, splay=0.2), [0.31, 0.24, -0.06])),
    ("ears_dog", "Floppy ears", pair(ear(0.75, 0.42, 0.07, long_leaf, bend=3.0, lean=0.0, flap=True), [0.38, 0.20, -0.05])),
)

TAILS = (
    ("tail_cat", "Cat tail", tube([(0, 0, 0.06), (0, -0.12, -0.3), (0, -0.05, -0.7), (0.05, 0.3, -1.0), (0.12, 0.75, -1.05)],
                                  lambda t: 0.055 - 0.015 * t, pointed=False)),
    ("tail_fox", "Fox tail", tube([(0, 0, 0.06), (0, -0.3, -0.3), (0, -0.6, -0.75), (0, -0.55, -1.2), (0.05, -0.25, -1.5)],
                                  lambda t: 0.3 * np.sin(np.pi * (0.15 + 0.85 * t)) ** 0.7)),
    ("tail_wolf", "Wolf tail", tube([(0, 0, 0.06), (0, -0.3, -0.3), (0, -0.7, -0.42), (0, -1.05, -0.4)],
                                    lambda t: 0.19 * np.sin(np.pi * (0.2 + 0.8 * t)) ** 0.6)),
    ("tail_lizard", "Lizard tail", tube([(0, 0, 0.1), (0, -0.3, -0.4), (0, -0.7, -0.85), (0.1, -0.9, -1.45)],
                                        lambda t: 0.19 * (1 - t) + 0.008)),
    ("tail_rabbit", "Bunny tail", ball(np.array([0.0, -0.02, -0.07]), 0.13)),
    ("tail_bear", "Stub tail", ball(np.array([0.0, 0.0, -0.04]), 0.09, (1.0, 0.9, 0.8))),
)


def write(ident, v, tris):
    n = normals(v, tris)
    uv = np.zeros((len(v), 2))
    blob = bytearray(b"PHAI" + struct.pack("<II", len(v), len(tris)))
    blob += v.astype("<f4").tobytes() + n.astype("<f4").tobytes() + uv.astype("<f4").tobytes()
    blob += tris.astype("<i4").tobytes()
    (OUT / f"{ident}.bin").write_bytes(bytes(blob))
    grey = Image.new("RGB", (4, 4), GREY)
    render([("part", v, n, uv, tris, None, grey)], 256, yaw=0.6).save(OUT / f"{ident}.png")


def main():
    OUT.mkdir(exist_ok=True)
    listed = []
    for kind, table in (("ears", EARS), ("tail", TAILS)):
        for ident, name, (v, tris) in table:
            write(ident, v, tris)
            listed.append({"id": ident, "name": name, "kind": kind})
            print(kind, ident, len(v))
    (OUT / "parts.json").write_text(json.dumps(listed, indent=1))


if __name__ == "__main__":
    main()
