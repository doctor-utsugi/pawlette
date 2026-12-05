#!/usr/bin/env python3
"""The app's plain chibis (figures/free_chibi, free_chibi_broad): a chibi in one plain suit,
no mask, prints or painted detail, its trunk smoothed into a doll's. The body has no skin
under the clothes, so the clothes stay as the suit.

    python -I tools/figures/make_chibi_doll.py CHIBI_GLB SHORT_HAIR

CHIBI_GLB is a chibi made by convert_styloo.py (the ninja: git show 838abac:figures/free_chibi.glb),
SHORT_HAIR the loose hairstyle the broad one wears, without extension (the advanced pack's
neutralize_anime_hair_2, CC BY 4.0), tinted the colour of the other one's hair.
The broad one has wider shoulders and narrower hips. Needs numpy and Pillow.
"""
import json
import pathlib
import sys
import warnings

import numpy as np
from PIL import Image

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from convert_styloo import SIZE, Pack, head_box, render, write_glb  # noqa: E402
from make_figures import BONES, INDEX, OUT, TABLE  # noqa: E402

OWN = ("character", "eyebrows", "hair")  # by material name; the rest are clothes, worn as the suit
SUIT = (64, 82, 112)  # a dark slate blue
TORSO = ("Hips", "Spine", "Spine1", "Spine2")
BODY = TORSO + ("LeftUpLeg", "RightUpLeg")  # the garments evened out: the top and the shorts
HEM = 0.2  # where the shorts end, down the thigh from the hip joint
SMALL = 150  # garments with fewer vertices are trims, left off
FIGURES = (("free_chibi", "Chibi", 1.0, 1.0, False), ("free_chibi_broad", "Chibi, broad", 1.18, 0.88, True))


def read(path):
    """[(material, verts, normals, uvs, triangles, weights, image)] and the joints, as written."""
    pack = Pack(path)
    j = pack.json
    joints, parent = {}, {b: p for b, p, _ in TABLE}
    for bone, _, _ in TABLE:
        local = np.array(j["nodes"][INDEX[bone]]["translation"]) / SIZE
        joints[bone] = local + (joints[parent[bone]] if parent[bone] else 0)
    parts = []
    for mesh in j["meshes"]:
        for p in mesh["primitives"]:
            a = p["attributes"]
            name = j["materials"][p["material"]]["name"]
            v = pack.read(a["POSITION"]).astype(float) / SIZE
            weight = np.zeros((len(v), len(BONES)))
            np.put_along_axis(weight, pack.read(a["JOINTS_0"]).astype(int), pack.read(a["WEIGHTS_0"]).astype(float), axis=1)
            head = weight[:, [INDEX["Head"], INDEX["Neck"]]].sum(axis=1).mean() > 0.5
            if not name.lower().startswith(OWN) and head:
                continue  # a mask, a hat
            parts.append([name, v, pack.read(a["NORMAL"]).astype(float), pack.read(a["TEXCOORD_0"]).astype(float),
                          pack.read(p["indices"]).reshape(-1, 3).astype(int), weight, pack.image(p["material"])])
    return parts, joints


def loose_hair(stem, parts):
    """A hairstyle written by convert_styloo.write_hair, put on this chibi's head."""
    raw = stem.with_suffix(".bin").read_bytes()
    nv, nt = np.frombuffer(raw, "<u4", 2, 4)
    at = 12
    v = np.frombuffer(raw, "<f4", nv * 3, at).reshape(-1, 3).astype(float)
    n = np.frombuffer(raw, "<f4", nv * 3, at + nv * 12).reshape(-1, 3).astype(float)
    uv = np.frombuffer(raw, "<f4", nv * 2, at + nv * 24).reshape(-1, 2).astype(float)
    tris = np.frombuffer(raw, "<i4", nt * 3, at + nv * 32).reshape(-1, 3).astype(int)
    centre, size = head_box([tuple(p) for p in parts])
    w = np.zeros((nv, len(BONES)))
    w[:, INDEX["Head"]] = 1
    grey = np.asarray(Image.open(stem.with_suffix(".jpg")).convert("L"), float) / 255
    tone = next(np.median(np.asarray(p[6]).reshape(-1, 3), axis=0) for p in parts if p[0].lower().startswith("hair"))
    tinted = np.clip(grey[:, :, None] * tone * 1.6, 0, 255).astype(np.uint8)
    return ("hair", v * size + centre, n, uv, tris, w, Image.fromarray(tinted))


def skin_colour(parts):
    """The body texture's colour where the forearms are: bare skin on every chibi."""
    for name, v, n, uv, tris, w, image in parts:
        if name == "character" and len(v) > 1000:
            arm = w[:, [INDEX["LeftForeArm"], INDEX["RightForeArm"]]].sum(axis=1) > 0.5
            px = np.asarray(image)
            at = (np.mod(uv[arm], 1) * (np.array(image.size) - 1)).astype(int)
            return tuple(int(c) for c in np.median(px[at[:, 1], at[:, 0]], axis=0))
    return (236, 200, 178)


def normals(v, tris):
    n = np.zeros_like(v)
    face = np.cross(v[tris[:, 1]] - v[tris[:, 0]], v[tris[:, 2]] - v[tris[:, 0]])
    for k in range(3):
        np.add.at(n, tris[:, k], face)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)


def taubin(v, tris, rounds):
    """Small bumps evened out without shrinking the whole."""
    edges = np.concatenate([tris[:, [0, 1]], tris[:, [1, 2]], tris[:, [2, 0]]])
    edges = np.concatenate([edges, edges[:, ::-1]])
    count = np.maximum(np.bincount(edges[:, 0], minlength=len(v)), 1)[:, None]
    out = v.copy()
    for k in range(rounds * 2):
        total = np.zeros_like(out)
        np.add.at(total, edges[:, 0], out[edges[:, 1]])
        out += (0.6 if k % 2 == 0 else -0.62) * (total / count - out)
    return out


def smooth_torso(v, tris, w, rounds=120):
    """The trunk evened out (Taubin, so it keeps its size): no anatomy, a doll's."""
    edges = np.concatenate([tris[:, [0, 1]], tris[:, [1, 2]], tris[:, [2, 0]]])
    edges = np.concatenate([edges, edges[:, ::-1]])
    count = np.bincount(edges[:, 0], minlength=len(v))
    move = np.isin(np.argmax(w, axis=1), [INDEX[b] for b in TORSO]) & (count > 0)
    out = v.copy()
    for k in range(rounds * 2):
        total = np.zeros_like(out)
        np.add.at(total, edges[:, 0], out[edges[:, 1]])
        out[move] += (0.6 if k % 2 == 0 else -0.62) * (total[move] / count[move, None] - out[move])
    return out


def even_suit(v, w, joints, bins=(32, 24)):
    """A garment pulled onto its own outer envelope, part by part (the trunk and each
    thigh), blended by the parts' skin weights: folds, lapels and wraps flatten into a
    plain, even cloth."""
    groups = [(("Hips", "Spine", "Spine1", "Spine2"), None)]
    groups += [((s + "UpLeg", s + "Leg"), (s + "UpLeg", s + "Leg")) for s in ("Left", "Right")]
    bone = np.argmax(w, axis=1)
    move, total = np.zeros_like(v), np.zeros(len(v))
    for names, ends in groups:
        ids = [INDEX[b] for b in names]
        core, share = np.isin(bone, ids), w[:, ids].sum(axis=1)
        touch = share > 0.02
        if core.sum() < 20:
            continue
        if ends is None:
            a, axis = np.array([0.0, 0.0, v[core, 2].mean()]), np.array([0.0, 1.0, 0.0])
        else:
            a = joints[ends[0]]
            axis = (joints[ends[1]] - a) / np.linalg.norm(joints[ends[1]] - a)
        front = np.array([0.0, 0.0, 1.0]) if abs(axis[2]) < 0.9 else np.array([0.0, 1.0, 0.0])
        front = front - np.dot(front, axis) * axis
        front /= np.linalg.norm(front)
        side = np.cross(axis, front)
        t = (v - a) @ axis
        radial = v - a - np.outer(t, axis)
        r = np.linalg.norm(radial, axis=1)
        angle = np.arctan2(radial @ side, radial @ front)
        low, span = t[core].min(), max(np.ptp(t[core]), 1e-9)
        ti = np.clip(((t - low) / span * bins[0]).astype(int), 0, bins[0] - 1)
        ai = ((angle + np.pi) / (2 * np.pi) * bins[1]).astype(int) % bins[1]
        grid = np.full(bins, np.nan)
        for i, j, x in zip(ti[core], ai[core], r[core]):
            grid[i, j] = x if np.isnan(grid[i, j]) else max(grid[i, j], x)
        for _ in range(bins[0] + bins[1]):  # empty cells take their neighbours' radius
            gap = np.isnan(grid)
            if not gap.any():
                break
            near = np.stack([np.roll(grid, 1, 1), np.roll(grid, -1, 1),
                             np.vstack([grid[:1], grid[:-1]]), np.vstack([grid[1:], grid[-1:]])])
            with warnings.catch_warnings():
                warnings.simplefilter("ignore", RuntimeWarning)
                grid[gap] = np.nanmean(near, axis=0)[gap]
        for _ in range(6):
            grid = (2 * grid + np.roll(grid, 1, 1) + np.roll(grid, -1, 1)) / 4
            grid = (2 * grid + np.vstack([grid[:1], grid[:-1]]) + np.vstack([grid[1:], grid[-1:]])) / 4
        target = a + np.outer(t, axis) + radial * (grid[ti, ai] / np.maximum(r, 1e-9))[:, None]
        if ends is None:  # fading out towards the armholes, which keep their cut
            reach = abs(joints["LeftArm"][0])
            share = share * np.clip((reach - np.abs(v[:, 0])) / (0.45 * reach), 0, 1)
        move[touch] += share[touch, None] * (target[touch] - v[touch])
        total[touch] += share[touch]
    return v + move / np.maximum(total, 1.0)[:, None]


def chain(w, names):
    return w[:, [INDEX[b] for b in BONES if any(b.startswith(s + x) for s in ("Left", "Right") for x in names)]].sum(axis=1)


def build(v, w, joints, shoulders, hips):
    """Shoulders and hips widened by these factors: the trunk scaled across, arms and legs moved with it."""
    y_hip, y_arm, y_neck = joints["LeftUpLeg"][1], joints["LeftArm"][1], joints["Neck"][1]

    def across(y):
        t = np.clip((y - y_hip) / (y_arm - y_hip), 0, 1)
        s = hips + (shoulders - hips) * t * t * (3 - 2 * t)
        above = np.clip((y - y_arm) / max(y_neck - y_arm, 1e-6), 0, 1)
        return s + (1 - s) * above

    arms, legs = chain(w, ("Arm", "ForeArm", "Hand")), chain(w, ("UpLeg", "Leg", "Foot", "Toe"))
    arm_x, leg_x = abs(joints["LeftArm"][0]), abs(joints["LeftUpLeg"][0])
    head = w[:, [INDEX["Head"], INDEX["Neck"]]].sum(axis=1)
    out = v.copy()
    side = np.sign(v[:, 0])
    trunk = np.clip(1 - arms - legs - head, 0, 1)
    out[:, 0] = (v[:, 0] * (trunk * across(v[:, 1]) + head)
                 + arms * (v[:, 0] + side * (across(y_arm) - 1) * arm_x)
                 + legs * (v[:, 0] + side * (hips - 1) * leg_x))
    moved = {}
    for bone, p in joints.items():
        q = p.copy()
        if any(bone.startswith(s + x) for s in ("Left", "Right") for x in ("Arm", "ForeArm", "Hand")):
            q[0] += np.sign(p[0]) * (across(y_arm) - 1) * arm_x
        elif any(bone.startswith(s + x) for s in ("Left", "Right") for x in ("UpLeg", "Leg", "Foot", "Toe")):
            q[0] += np.sign(p[0]) * (hips - 1) * leg_x
        elif bone.endswith("Shoulder"):
            q[0] *= across(p[1])
        moved[bone] = q
    return out, moved


def hemmed(v, tris, w, joints):
    """The body's shorts as its triangles above an even hem round each thigh, the hem's
    vertices moved onto it: (verts, shorts triangles, bare triangles)."""
    bone = np.argmax(w, axis=1)
    inside = np.isin(bone, [INDEX[b] for b in ("Hips", "Spine")])  # higher up, the top covers it
    for side in ("Left", "Right"):
        a, b = joints[side + "UpLeg"], joints[side + "Leg"]
        axis = (b - a) / np.linalg.norm(b - a)
        leg = np.isin(bone, [INDEX[side + x] for x in ("UpLeg", "Leg")])
        inside |= leg & ((v - a) @ axis < HEM)
    covered = inside[tris].all(axis=1)
    ring = np.zeros(len(v), bool)
    ring[np.intersect1d(tris[covered], tris[~covered])] = True
    out = v.copy()
    for side in ("Left", "Right"):
        a, b = joints[side + "UpLeg"], joints[side + "Leg"]
        axis = (b - a) / np.linalg.norm(b - a)
        here = ring & np.isin(bone, [INDEX[side + x] for x in ("UpLeg", "Leg")])
        out[here] -= np.outer((v[here] - a) @ axis - HEM, axis)
    return out, tris[covered], tris[~covered]


def main():
    parts, joints = read(pathlib.Path(sys.argv[1]))
    skin, suit = Image.new("RGB", (4, 4), skin_colour(parts)), Image.new("RGB", (4, 4), SUIT)
    body = max((p for p in parts if p[0] == "character"), key=lambda p: len(p[1]))
    whole = np.concatenate([p[4] for p in parts if p[0] in ("character", "shorts") and len(p[1]) == len(body[1])])
    parts = [p for p in parts if p[0].lower().startswith(OWN) or len(p[1]) >= SMALL]  # straps, pouches
    for p in parts:
        if p[0] == "character":
            p[6] = skin
        elif not p[0].lower().startswith(OWN):
            p[0], p[6] = "suit", suit
            if len(p[1]) != len(body[1]) and p[5][:, [INDEX[b] for b in BODY]].sum(axis=1).mean() > 0.5:
                p[1] = taubin(even_suit(p[1], p[5], joints), p[4], 20)
                p[2] = normals(p[1], p[4])
    flat = smooth_torso(body[1], whole, body[5])
    flat, legs, bare = hemmed(flat, whole, body[5], joints)
    parts = [p for p in parts if len(p[1]) != len(body[1])]
    parts[:0] = [["character", body[1], body[2], body[3], bare, body[5], skin],
                 ["suit", body[1], body[2], body[3], legs, body[5], suit]]
    short = [loose_hair(pathlib.Path(sys.argv[2]), parts)]
    models = [m for m in json.loads((OUT / "models.json").read_text()) if m["id"] not in [f[0] for f in FIGURES]]
    for ident, name, shoulders, hips, short_hair in FIGURES:
        shown, at = [], None
        worn = [p for p in parts if not p[0].lower().startswith("hair")] + short if short_hair else parts
        for material, v, n, uv, tris, w, image in worn:
            same = len(v) == len(body[1]) and material in ("character", "suit")  # the body, and the shorts' part of it
            v2, at = build(flat if same else v, w, joints, shoulders, hips)
            n2 = normals(v2, whole) if same else n
            shown.append((material, v2, n2, uv, tris, w, image))
        write_glb(OUT / f"{ident}.glb", shown, at)
        render(shown, 256).save(OUT / f"{ident}.png")
        models.append({"id": ident, "name": name, "category": "chibi", "by": "styloo"})
        print("figure", ident)
    (OUT / "models.json").write_text(json.dumps(models, indent=1))


if __name__ == "__main__":
    main()
