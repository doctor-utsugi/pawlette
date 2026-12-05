#!/usr/bin/env python3
"""Pawlette's own 3D objects (figures/props*), modelled here from boxes, turned profiles and tubes.

    python tools/figures/make_props.py

Needs numpy and Pillow. Units are centimetres, Y up, standing on the floor, facing +Z.
"""
import io
import json
import pathlib
import struct
import sys

import numpy as np

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from make_figures import COLOURS, OUT, normals, render  # noqa: E402

PAINT = {"wood": (0.28, 0.15, 0.07), "darkwood": (0.12, 0.06, 0.03), "cloth": (0.07, 0.12, 0.25), "white": (0.75, 0.74, 0.72),
         "metal": (0.42, 0.44, 0.47), "darkmetal": (0.07, 0.07, 0.08), "gold": (0.6, 0.4, 0.07), "red": (0.35, 0.03, 0.03),
         "green": (0.05, 0.2, 0.04), "leather": (0.17, 0.07, 0.03), "glass": (0.45, 0.65, 0.7), "stone": (0.3, 0.29, 0.27),
         "screen": (0.02, 0.05, 0.09)}
COLOURS.update(PAINT)


# ---------------------------------------------------------------- shapes: (material, verts, tris)


def outward(material, v, tris):
    """The shape wound so its faces look out (its signed volume positive)."""
    v, tris = np.array(v, float), np.array(tris, int)
    a, b, c = (v[tris[:, k]] - v.mean(axis=0) for k in range(3))
    if np.einsum("ij,ij->i", a, np.cross(b, c)).sum() < 0:
        tris = tris[:, ::-1]
    return material, v, tris


def prism(material, outline, depth, at=(0, 0, 0)):
    """A convex outline in XY given a thickness along Z; every face keeps its own corners."""
    n = len(outline)
    front = [(x, y, depth / 2) for x, y in outline]
    back = [(x, y, -depth / 2) for x, y in outline]
    v, tris = [], []
    faces = [front, back[::-1]] + [[front[k], back[k], back[(k + 1) % n], front[(k + 1) % n]] for k in range(n)]
    for face in faces:
        base = len(v)
        v += face
        tris += [[base, base + k, base + k + 1] for k in range(1, len(face) - 1)]
    material, v, tris = outward(material, v, tris)
    return material, v + np.array(at, float), tris


def box(material, w, h, d, x=0, y=0, z=0):
    """A box w by h by d, its bottom's middle at (x, y, z)."""
    return prism(material, [(-w / 2, 0), (w / 2, 0), (w / 2, h), (-w / 2, h)], d, (x, y, z))


def lathe(material, profile, x=0, y=0, z=0, n=24):
    """A profile [(radius, height), ...] turned round the vertical axis."""
    around = np.linspace(0, 2 * np.pi, n, endpoint=False)
    v, tris = [], []
    for (r0, y0), (r1, y1) in zip(profile, profile[1:]):  # a ring pair per segment: creases stay sharp
        base = len(v)
        v += [(r0 * np.cos(a), y0, r0 * np.sin(a)) for a in around]
        v += [(r1 * np.cos(a), y1, r1 * np.sin(a)) for a in around]
        for k in range(n):
            a, b, c, d = base + k, base + (k + 1) % n, base + n + (k + 1) % n, base + n + k
            tris += [[a, c, b], [a, d, c]]
    return material, np.array(v) + (x, y, z), np.array(tris)


def cylinder(material, r, h, x=0, y=0, z=0, top=None, n=24):
    top = r if top is None else top
    return lathe(material, [(0, 0), (r, 0), (top, h), (0, h)], x, y, z, n)


def ball(material, r, x=0, y=0, z=0, squash=1.0):
    angles = np.linspace(-np.pi / 2, np.pi / 2, 13)
    return lathe(material, [(r * np.cos(a), r * squash * np.sin(a)) for a in angles], x, y, z)


def tube(material, path, radius, n=10):
    """A round rod along a polyline."""
    path = np.array(path, float)
    v, tris = [], []
    for i, p in enumerate(path):
        along = path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]
        along /= np.linalg.norm(along)
        side = np.cross(along, (0, 0, 1) if abs(along[2]) < 0.9 else (1, 0, 0))
        side /= np.linalg.norm(side)
        up = np.cross(along, side)
        v += [p + radius * (np.cos(a) * side + np.sin(a) * up) for a in np.linspace(0, 2 * np.pi, n, endpoint=False)]
    for i in range(len(path) - 1):
        for k in range(n):
            a, b = i * n + k, i * n + (k + 1) % n
            tris += [[a, b, b + n], [a, b + n, a + n]]
    for end, order in ((0, 1), (len(path) - 1, -1)):
        tris += [[end * n, end * n + k, end * n + k + 1][::order] for k in range(1, n - 1)]
    return material, np.array(v), np.array(tris)


def legs(material, w, d, h, thick, y=0):
    return [box(material, thick, h, thick, sx * (w - thick) / 2, y, sz * (d - thick) / 2) for sx in (-1, 1) for sz in (-1, 1)]


def arc(centre, radius, start, end, steps=16):
    return [(centre[0] + radius * np.cos(a), centre[1] + radius * np.sin(a), centre[2])
            for a in np.radians(np.linspace(start, end, steps))]


# ---------------------------------------------------------------- the objects


def chair():
    return legs("wood", 44, 44, 44, 4) + [box("wood", 46, 4, 46, 0, 44), box("wood", 4, 46, 4, -21, 48, -21),
                                          box("wood", 4, 46, 4, 21, 48, -21), box("wood", 46, 14, 3, 0, 78, -21)]


def stool():
    return [cylinder("wood", 17, 5, 0, 60)] + [tube("darkwood", [(sx * 16, 0, sz * 16), (sx * 9, 60, sz * 9)], 2)
                                              for sx in (-1, 1) for sz in (-1, 1)]


def seat(width):
    arms = [box("cloth", 18, 40, 85, side * (width / 2 + 9), 12) for side in (-1, 1)]
    cushions = int(width // 60)
    wide = width / cushions
    return arms + legs("darkwood", width + 30, 80, 12, 6) + [box("cloth", width, 20, 85, 0, 12), box("cloth", width, 55, 18, 0, 32, -34)] + \
        [box("cloth", wide - 1, 12, 64, -width / 2 + wide * (k + 0.5), 32, 9) for k in range(cushions)]


def table():
    return legs("wood", 140, 80, 72, 7) + [box("wood", 150, 5, 90, 0, 72)]


def desk():
    return [box("wood", 140, 4, 70, 0, 72), box("wood", 4, 72, 66, -66), box("wood", 40, 72, 66, 46)] + \
        [box("metal", 14, 2, 2, 46, h, 34) for h in (20, 42, 62)]


def bed():
    return legs("darkwood", 140, 200, 20, 8) + [box("wood", 150, 12, 205, 0, 20), box("white", 144, 18, 195, 0, 32),
                                                box("cloth", 148, 4, 130, 0, 50, 34), box("white", 56, 12, 34, -34, 50, -72),
                                                box("white", 56, 12, 34, 34, 50, -72), box("darkwood", 154, 95, 8, 0, 0, -106)]


def bookshelf():
    parts = [box("wood", 4, 180, 30, side * 40) for side in (-1, 1)] + [box("darkwood", 80, 180, 2, 0, 0, -14)]
    parts += [box("wood", 76, 3, 30, 0, h) for h in (0, 44, 88, 132, 177)]
    paints = ("red", "green", "cloth", "leather", "white")
    for row, h in enumerate((3, 47, 91, 135)):
        x = -34
        for k in range(9):
            wide = 4 + (row + k * 3) % 4
            parts.append(box(paints[(row * 2 + k) % 5], wide, 26 + (k * 7 + row) % 10, 20, x + wide / 2, h))
            x += wide + 0.5
    return parts


def wardrobe():
    return [box("wood", 100, 190, 55, 0, 8), box("darkwood", 106, 4, 60, 0, 198)] + legs("darkwood", 100, 55, 8, 7) + \
        [box("darkwood", 1.5, 180, 1, 0, 13, 28), cylinder("gold", 2, 8, -6, 100, 29), cylinder("gold", 2, 8, 6, 100, 29)]


def floor_lamp():
    return [cylinder("darkmetal", 18, 3), cylinder("darkmetal", 1.5, 145, 0, 3), lathe("white", [(24, 135), (15, 168), (14, 168), (23, 135)])]


def mug():
    return [lathe("white", [(0, 0), (4, 0), (4.4, 10), (3.9, 10), (3.6, 1.2), (0, 1.2)]),
            tube("white", arc((4.1, 5, 0), 3, -85, 85), 0.7)]


def bottle():
    return [lathe("green", [(0, 0), (3.8, 0), (3.8, 19), (1.4, 24), (1.4, 30), (0, 30)]), cylinder("gold", 1.7, 2, 0, 30)]


def wine_glass():
    return [lathe("glass", [(0, 0), (3.5, 0), (3.5, 0.5), (0.5, 1), (0.4, 9), (3.2, 12), (3.9, 15), (3.2, 19),
                            (2.9, 19), (3.5, 15), (2.8, 12.3), (0, 9.8)])]


def teapot():
    return [lathe("red", [(0, 0), (6, 0), (9, 5), (8, 11), (4, 14), (0, 14)]), ball("gold", 1.6, 0, 15),
            tube("red", [(7, 5, 0), (11, 7, 0), (13, 11, 0), (15, 13, 0)], 1.2), tube("red", arc((-7.5, 8, 0), 4.5, 90, 270), 1)]


def books():
    return [box("red", 17, 4, 24), box("white", 16, 3.2, 23.4, 0.7, 0.4, 0.4), box("green", 15, 3, 21, -0.5, 4),
            box("cloth", 13, 5, 19, 0.8, 7)]


def laptop():
    return [box("metal", 34, 1.8, 24), box("darkmetal", 30, 0.3, 11, 0, 1.8, -3), box("metal", 34, 23, 0.9, 0, 1.8, -12.4),
            box("screen", 31, 20, 0.3, 0, 3.3, -11.8)]


def phone():
    return [box("darkmetal", 7.2, 15, 0.9), box("screen", 6.5, 13.6, 0.2, 0, 0.7, 0.5)]


def crate():
    edges = [box("darkwood", 6, 50, 6, sx * 22.5, 0, sz * 22.5) for sx in (-1, 1) for sz in (-1, 1)]
    edges += [box("darkwood", 50, 6, 6, 0, y, sz * 22.5) for y in (0, 44) for sz in (-1, 1)]
    return [box("wood", 48, 48, 48, 0, 1)] + edges


def barrel():
    return [lathe("wood", [(0, 0), (24, 0), (30, 22), (31.5, 45), (30, 68), (24, 90), (0, 90)])] + \
        [lathe("darkmetal", [(r, y), (r + 1, y + 1), (r + 0.6, y + 5), (r - 0.4, y + 4)]) for r, y in ((26, 6), (31, 30), (31, 55), (26, 79))]


def beach_ball():
    return [ball("red", 18, 0, 18)]


def sword():
    return [cylinder("gold", 3, 4), cylinder("leather", 1.8, 15, 0, 3), box("gold", 22, 3, 4, 0, 18),
            prism("metal", [(-3, 21), (3, 21), (2.6, 82), (0, 92), (-2.6, 82)], 1.2)]


def dagger():
    return [ball("gold", 2, 0, 2), cylinder("leather", 1.4, 10, 0, 2), box("gold", 11, 2, 2.5, 0, 12),
            prism("metal", [(-2.2, 14), (2.2, 14), (1.8, 28), (0, 35), (-1.8, 28)], 0.8)]


def staff():
    return [tube("wood", [(0, 0, 0), (0.8, 50, 0), (-0.6, 100, 0), (0, 150, 0)], 2.2), lathe("gold", [(2.2, 148), (6, 155), (5, 157), (2, 152)]),
            ball("glass", 7, 0, 163)]


def spear():
    return [cylinder("wood", 1.6, 180), cylinder("darkmetal", 2.2, 6, 0, 176), prism("metal", [(-4.5, 192), (0, 182), (4.5, 192), (0, 214)], 1.2)]


def axe():
    return [cylinder("wood", 2, 90), prism("metal", [(1, 68), (12, 62), (20, 70), (20, 84), (12, 92), (1, 84)], 2),
            prism("metal", [(-1, 72), (-9, 76), (-1, 82)], 2)]


def hammer():
    return [cylinder("leather", 2.2, 70), box("darkmetal", 30, 16, 16, 0, 66), box("gold", 4, 17, 17, 0, 65.5)]


def round_shield():
    face = [(30 * np.cos(a), 30 + 30 * np.sin(a)) for a in np.linspace(0, 2 * np.pi, 33)[:-1]]
    rim = [(32 * np.cos(a), 30 + 32 * np.sin(a), 0) for a in np.linspace(0, 2 * np.pi, 33)]
    return [prism("wood", face, 4), tube("metal", rim, 2), ball("metal", 7, 0, 30, 3)]


def kite_shield():
    return [prism("cloth", [(-24, 62), (-24, 40), (0, 0), (24, 40), (24, 62), (0, 70)], 4),
            prism("gold", [(-3, 12), (3, 12), (3, 62), (-3, 62)], 1, (0, 0, 2.4)),
            prism("gold", [(-18, 42), (18, 42), (18, 48), (-18, 48)], 1, (0, 0, 2.4))]


def bow():
    limb = [(18 * np.sin(a) - 18, 60 + 60 * np.cos(a), 0) for a in np.linspace(np.pi, 0, 25)]
    limb = [(-x - 36, y, z) for x, y, z in limb]
    return [tube("wood", limb, 1.4), tube("white", [limb[0], limb[-1]], 0.25), cylinder("leather", 2, 14, limb[12][0], 53)]


def wand():
    return [cylinder("darkwood", 1.1, 30, top=0.5), cylinder("gold", 1.4, 3, 0, 8), ball("glass", 1.4, 0, 31)]


def pine():
    return [cylinder("darkwood", 14, 60)] + [lathe("green", [(0, y), (r, y), (0, y + h)]) for y, r, h in ((50, 95, 150), (130, 72, 130), (200, 48, 110))]


def tree():
    crown = [ball("green", r, x, y, z) for x, y, z, r in ((0, 270, 0, 85), (-65, 230, 10, 55), (62, 240, -15, 60), (10, 230, 55, 55), (-5, 335, -5, 55))]
    return [cylinder("darkwood", 20, 220, top=11), tube("darkwood", [(0, 150, 0), (-55, 225, 5)], 6),
            tube("darkwood", [(0, 170, 0), (55, 235, -12)], 6)] + crown


def bush():
    return [ball("green", r, x, y, z, 0.85) for x, y, z, r in ((0, 34, 0, 40), (-34, 24, 8, 28), (36, 26, -4, 30), (6, 22, 28, 26))]


def rock():
    return [ball("stone", 40, 0, 24, 0, 0.62), ball("stone", 22, 32, 12, 14, 0.7), ball("stone", 13, -38, 7, 18, 0.7)]


def fence():
    posts = [prism("wood", [(-5, 0), (5, 0), (5, 88), (0, 96), (-5, 88)], 3, (x, 0, 0)) for x in range(-84, 85, 24)]
    return posts + [box("darkwood", 190, 7, 3, 0, y, -3) for y in (22, 66)]


def bench():
    sides = [box("darkmetal", 6, 42, 50, side * 68) for side in (-1, 1)] + [box("darkmetal", 6, 48, 6, side * 68, 42, -22) for side in (-1, 1)]
    return sides + [box("wood", 150, 4, 13, 0, 42, z) for z in (-15, 0, 15)] + [box("wood", 150, 12, 3, 0, y, -23) for y in (58, 76)]


def street_lamp():
    return [cylinder("darkmetal", 14, 30, top=7), cylinder("darkmetal", 5, 270, 0, 30, top=4), box("glass", 24, 30, 24, 0, 300),
            lathe("darkmetal", [(0, 330), (20, 330), (0, 345)]), box("darkmetal", 28, 4, 28, 0, 297)]


def door():
    return [box("darkwood", 8, 210, 14, side * 49) for side in (-1, 1)] + \
        [box("darkwood", 106, 8, 14, 0, 210), box("wood", 90, 208, 5), box("darkwood", 64, 70, 6, 0, 24), box("darkwood", 64, 70, 6, 0, 112),
         ball("gold", 4, 34, 104, 6)]


def window():
    frame = [box("white", 8, 140, 12, side * 56) for side in (-1, 1)] + [box("white", 120, 8, 12, 0, y) for y in (0, 132)]
    return frame + [box("glass", 104, 124, 1, 0, 8), box("white", 4, 124, 5, 0, 8), box("white", 104, 4, 5, 0, 68),
                    box("stone", 134, 6, 22, 0, -6, 5)]


def stairs():
    return [box("stone", 110, 18 * (k + 1), 28, 0, 0, 70 - 28 * k) for k in range(6)]


def column():
    return [box("stone", 70, 12, 70), cylinder("stone", 30, 8, 0, 12), cylinder("stone", 25, 250, 0, 20, top=21),
            cylinder("stone", 27, 8, 0, 270), box("stone", 66, 14, 66, 0, 278)]


OBJECTS = (
    ("Furniture", (("Chair", chair), ("Stool", stool), ("Armchair", lambda: seat(60)), ("Sofa", lambda: seat(180)),
                   ("Table", table), ("Desk", desk), ("Bed", bed), ("Bookshelf", bookshelf), ("Wardrobe", wardrobe), ("Floor lamp", floor_lamp))),
    ("Everyday", (("Mug", mug), ("Bottle", bottle), ("Wine glass", wine_glass), ("Teapot", teapot), ("Books", books), ("Laptop", laptop),
                  ("Phone", phone), ("Crate", crate), ("Barrel", barrel), ("Ball", beach_ball))),
    ("Weapons", (("Sword", sword), ("Dagger", dagger), ("Staff", staff), ("Spear", spear), ("Axe", axe), ("War hammer", hammer),
                 ("Round shield", round_shield), ("Kite shield", kite_shield), ("Bow", bow), ("Wand", wand))),
    ("Outdoors", (("Pine", pine), ("Tree", tree), ("Bush", bush), ("Rocks", rock), ("Fence", fence), ("Bench", bench),
                  ("Street lamp", street_lamp), ("Door", door), ("Window", window), ("Stairs", stairs), ("Column", column))),
)


# ---------------------------------------------------------------- files


def glb(parts):
    blob, views, accessors, primitives, materials = bytearray(), [], [], [], []

    def add(array, kind, component, bounds=False):
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": array.nbytes})
        blob.extend(array.tobytes())
        a = {"bufferView": len(views) - 1, "componentType": component, "count": len(array), "type": kind}
        if bounds:
            a["min"], a["max"] = array.min(axis=0).tolist(), array.max(axis=0).tolist()
        accessors.append(a)
        return len(accessors) - 1

    for material, v, tris in parts:
        primitives.append({"attributes": {"POSITION": add(v.astype("<f4"), "VEC3", 5126, True),
                                          "NORMAL": add(normals(v, tris).astype("<f4"), "VEC3", 5126)},
                           "indices": add(tris.astype("<u4").reshape(-1), "SCALAR", 5125), "material": len(materials)})
        materials.append({"name": material, "pbrMetallicRoughness": {
            "baseColorFactor": list(PAINT[material]) + [1.0], "metallicFactor": 0.0, "roughnessFactor": 0.75}})
    gltf = {"asset": {"version": "2.0", "generator": "Pawlette make_props"}, "scene": 0, "scenes": [{"nodes": [0]}],
            "nodes": [{"mesh": 0}], "meshes": [{"primitives": primitives}], "materials": materials,
            "accessors": accessors, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
    text = json.dumps(gltf, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    return (struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob)) + struct.pack("<I4s", len(text), b"JSON") + text +
            struct.pack("<I4s", len(blob), b"BIN\0") + blob)


def merged(parts):
    """One surface per material."""
    out = {}
    for material, v, tris in parts:
        have = out.setdefault(material, [[], [], 0])
        have[0].append(v)
        have[1].append(tris + have[2])
        have[2] += len(v)
    return [(m, np.concatenate(v), np.concatenate(t)) for m, (v, t, _) in out.items()]


def picture(parts):
    """A thumbnail seen a little from above."""
    c, s = np.cos(0.35), np.sin(0.35)
    yaw_c, yaw_s = np.cos(0.6), np.sin(0.6)
    turn = np.array([[1, 0, 0], [0, c, -s], [0, s, c]]) @ np.array([[yaw_c, 0, yaw_s], [0, 1, 0], [-yaw_s, 0, yaw_c]])
    out = io.BytesIO()
    render([(m, v @ turn.T, t, None) for m, v, t in parts], 160).save(out, "WEBP", quality=85)
    return out.getvalue()


def pack(path, magic, entries):
    with open(path, "wb") as f:
        f.write(magic + struct.pack("<I", len(entries)))
        for name, blob in entries:
            f.write(struct.pack("<H", len(name.encode())) + name.encode() + struct.pack("<I", len(blob)) + blob)


def main():
    listed, models, pictures = [], [], []
    for category, objects in OBJECTS:
        for name, make in objects:
            ident = "free_" + name.lower().replace(" ", "_")
            parts = merged(make())
            floor = min(v[:, 1].min() for _, v, _ in parts)
            parts = [(m, v - (0, floor, 0), t) for m, v, t in parts]
            listed.append({"id": ident, "name": name, "category": category, "image": ident + ".webp"})
            models.append((ident, glb(parts)))
            pictures.append((ident + ".webp", picture(parts)))
            print("object", ident)
    (OUT / "props.json").write_text(json.dumps(listed, indent=1))
    pack(OUT / "props.bin", b"DCPR", models)
    pack(OUT / "props_thumbs.bin", b"DCTH", pictures)
    print(len(listed), "objects")


if __name__ == "__main__":
    main()
