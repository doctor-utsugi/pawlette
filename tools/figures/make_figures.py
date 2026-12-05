#!/usr/bin/env python3
"""Pawlette's own figures and poses (figures/), built from MakeHuman's CC0 data.

    python -I tools/figures/make_figures.py DATA

DATA holds mpfb2/ (src/mpfb/data of makehumancommunity/mpfb2, only its data files) and
unpacked/{cartoon01,poses01,poses02}/ (the CC0 asset packs of the same names). Needs numpy
and Pillow. Every bone rests unturned in a T pose, as the app's pose tools expect.
"""
import gzip
import io
import json
import pathlib
import struct
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import anime  # noqa: E402
import furry  # noqa: E402

OUT = pathlib.Path(__file__).resolve().parents[2] / "figures"
SIDES = (("Left", "L"), ("Right", "R"))
FINGERS = ("Thumb", "Index", "Middle", "Ring", "Pinky")

# ---------------------------------------------------------------- skeleton


def skeleton_table():
    """bone, parent, the MakeHuman bone whose head it starts at."""
    t = [("Hips", None, "spine05"), ("Spine", "Hips", "spine04"), ("Spine1", "Spine", "spine03"),
         ("Spine2", "Spine1", "spine02"), ("Neck", "Spine2", "neck01"), ("Head", "Neck", "head"),
         ("HeadTop_End", "Head", None)]
    for side, s in SIDES:
        t += [(side + "Shoulder", "Spine2", "clavicle." + s), (side + "Arm", side + "Shoulder", "upperarm01." + s),
              (side + "ForeArm", side + "Arm", "lowerarm01." + s), (side + "Hand", side + "ForeArm", "wrist." + s)]
        for i, finger in enumerate(FINGERS, 1):
            up = side + "Hand"
            for k in (1, 2, 3):
                t.append((f"{side}Hand{finger}{k}", up, f"finger{i}-{k}.{s}"))
                up = f"{side}Hand{finger}{k}"
            t.append((f"{side}Hand{finger}4", up, None))
        t += [(side + "UpLeg", "Hips", "upperleg01." + s), (side + "Leg", side + "UpLeg", "lowerleg01." + s),
              (side + "Foot", side + "Leg", "foot." + s), (side + "ToeBase", side + "Foot", "toe3-1." + s),
              (side + "Toe_End", side + "ToeBase", None)]
    return t


TABLE = skeleton_table()
BONES = [b for b, _, _ in TABLE]
INDEX = {b: i for i, b in enumerate(BONES)}
PARENT = {b: p for b, p, _ in TABLE}


def target_of(mh):
    """The bone a MakeHuman bone's skin follows."""
    name, _, s = mh.partition(".")
    side = {"L": "Left", "R": "Right"}.get(s, "")
    spine = {"root": "Hips", "pelvis": "Hips", "spine05": "Hips", "spine04": "Spine", "spine03": "Spine1",
             "spine02": "Spine2", "spine01": "Spine2", "breast": "Spine2"}
    if name in spine:
        return spine[name]
    if name.startswith("neck"):
        return "Neck"
    if name in ("clavicle", "shoulder01"):
        return side + "Shoulder"
    for stem, bone in (("upperarm", "Arm"), ("lowerarm", "ForeArm"), ("upperleg", "UpLeg"), ("lowerleg", "Leg")):
        if name.startswith(stem):
            return side + bone
    if name in ("wrist",) or name.startswith("metacarpal"):
        return side + "Hand"
    if name.startswith("finger"):
        i, k = name[6:].split("-")
        return f"{side}Hand{FINGERS[int(i) - 1]}{k}"
    if name == "foot":
        return side + "Foot"
    if name.startswith("toe"):
        return side + "ToeBase"
    return "Head"


# ---------------------------------------------------------------- data


class Data:
    def __init__(self, root):
        self.root = pathlib.Path(root)
        base = self.root / "mpfb2/src/mpfb/data"
        self.targets = base / "targets/macrodetails"
        verts, faces, group = [], {}, None
        for line in open(base / "3dobjs/base.obj"):
            if line.startswith("v "):
                verts.append([float(x) for x in line.split()[1:4]])
            elif line.startswith("g "):
                group = line.split()[1]
            elif line.startswith("f "):
                faces.setdefault(group, []).append([int(c.split("/")[0]) - 1 for c in line.split()[1:]])
        self.verts = np.array(verts)
        self.faces = faces
        self.rig = json.load(open(base / "rigs/standard/rig.default.json"))
        self.rig = self.rig.get("bones", self.rig)
        self.weights = json.load(open(base / "rigs/standard/weights.default.json"))["weights"]
        spans = json.load(open(base / "mesh_metadata/basemesh_vertex_groups.json"))
        self.groups = {k: [i for a, b in v for i in range(a, b + 1)] for k, v in spans.items()}

    def apply(self, verts, path, amount):
        if amount < 1e-4:
            return
        opener = gzip.open if path.name.endswith(".gz") else open
        with opener(path, "rt") as f:
            for line in f:
                p = line.split()
                if len(p) == 4 and not line.startswith("#"):
                    verts[int(p[0])] += amount * np.array([float(p[1]), float(p[2]), float(p[3])])

    def body(self, gender, age="young", muscle=0.5, weight=0.5, ideal=0.0, height=0.0, extra=()):
        """gender 1 male, 0 female; muscle and weight 0..1; ideal 0..1; height -1..1."""
        v = self.verts.copy()

        def spread(x):
            return {"min": max(0.0, 1 - 2 * x), "average": 1 - abs(2 * x - 1), "max": max(0.0, 2 * x - 1)}

        for sex, g in (("male", gender), ("female", 1 - gender)):
            if g <= 0:
                continue
            for race in ("african", "asian", "caucasian"):
                self.apply(v, self.targets / f"{race}-{sex}-{age}.target.gz", g / 3)
            for m, mw in spread(muscle).items():
                for w, ww in spread(weight).items():
                    stem = f"{sex}-{age}-{m}muscle-{w}weight"
                    k = g * mw * ww
                    for path, amount in ((self.targets / f"universal-{stem}.target.gz", k),
                                         (self.targets / f"proportions/{stem}-idealproportions.target.gz", k * ideal),
                                         (self.targets / f"height/{stem}-{'max' if height > 0 else 'min'}height.target.gz", k * abs(height))):
                        if path.exists():
                            self.apply(v, path, amount)
        for name, amount in extra:
            self.apply(v, self.root / f"unpacked/cartoon01/targets/cartoon/{name}.target", amount)
        return v

    def joint(self, v, spec):
        strategy = spec["strategy"]
        if strategy == "CUBE":
            return v[self.groups[spec["cube_name"]]].mean(axis=0)
        if strategy == "VERTEX":
            return v[spec["vertex_index"]]
        if strategy in ("MEAN", "VERTICES"):
            return v[spec["vertex_indices"]].mean(axis=0)
        raise ValueError(strategy)


def between(a, b):
    """The least rotation taking direction a to direction b."""
    a, b = a / np.linalg.norm(a), b / np.linalg.norm(b)
    c = np.cross(a, b)
    k = np.array([[0, -c[2], c[1]], [c[2], 0, -c[0]], [-c[1], c[0], 0]])
    return np.eye(3) + k + k @ k / (1 + a @ b)


# ---------------------------------------------------------------- building


def figure(data, recipe):
    """Morphed, boned and straightened into the T pose. Returns verts, joints, weights, turns."""
    v = data.body(**recipe.get("body", {}))
    joints = {}
    for bone, _, mh in TABLE:
        if mh:
            joints[bone] = data.joint(v, data.rig[mh]["head"])
    body = v[data.groups["body"]]
    joints["HeadTop_End"] = np.array([joints["Head"][0], body[:, 1].max(), joints["Head"][2]])
    for side, s in SIDES:
        for i, finger in enumerate(FINGERS, 1):
            joints[f"{side}Hand{finger}4"] = data.joint(v, data.rig[f"finger{i}-3.{s}"]["tail"])
        joints[side + "Toe_End"] = data.joint(v, data.rig[f"toe3-3.{s}"]["tail"])

    weight = np.zeros((len(v), len(BONES)))
    for mh, pairs in data.weights.items():
        column = INDEX[target_of(mh)]
        for i, w in pairs:
            weight[i, column] += w
    for name, bone in (("helper-l-eye", "Head"), ("helper-r-eye", "Head")):
        weight[data.groups[name]] = 0
        weight[data.groups[name], INDEX[bone]] = 1
    weight /= np.maximum(weight.sum(axis=1, keepdims=True), 1e-9)

    # How each segment lies in MakeHuman's A pose, as a turn from the T pose's direction.
    turns = {b: np.eye(3) for b in BONES}
    for side, sign in (("Left", 1.0), ("Right", -1.0)):
        out, down = np.array([sign, 0.0, 0.0]), np.array([0.0, -1.0, 0.0])
        turns[side + "Arm"] = between(out, joints[side + "ForeArm"] - joints[side + "Arm"])
        turns[side + "ForeArm"] = between(out, joints[side + "Hand"] - joints[side + "ForeArm"])
        for b in BONES:
            if b.startswith(side + "Hand"):
                turns[b] = turns[side + "ForeArm"]
        for bone, child in (("UpLeg", "Leg"), ("Leg", "Foot")):
            d = joints[side + child] - joints[side + bone]
            turns[side + bone] = between(down, np.array([d[0], d[1], 0.0]))

    return pose_mesh(v, joints, weight, {b: turns[b].T for b in BONES}) + (weight, turns)


def pose_mesh(v, joints, weight, spin, scale=None):
    """Linear blend skinning: each bone turned by spin (from its rest, in world axes) and
    scaled about its joint; returns the new verts and joints."""
    scale = scale or {}
    new, mats = {}, np.zeros((len(BONES), 3, 4))
    for bone, parent, _ in TABLE:
        if parent is None:
            new[bone] = joints[bone]
        else:
            new[bone] = new[parent] + spin[parent] @ (scale.get(parent, np.eye(3)) @ (joints[bone] - joints[parent]))
        m = spin[bone] @ scale.get(bone, np.eye(3))
        mats[INDEX[bone], :, :3] = m
        mats[INDEX[bone], :, 3] = new[bone] - m @ joints[bone]
    blend = np.tensordot(weight, mats, axes=(1, 0))
    out = np.einsum("nij,nj->ni", blend[:, :, :3], v) + blend[:, :, 3]
    return out, new


def reshape(v, joints, weight, shape):
    """Chibi and other proportions: head size, and the lengths of torso, arms and legs."""
    if not shape:
        return v, joints
    head, arms, legs, torso, thick = (shape.get(k, 1.0) for k in ("head", "arms", "legs", "torso", "thick"))
    scale = {}
    for b in BONES:
        if b in ("Head", "HeadTop_End"):
            scale[b] = np.eye(3) * head
        elif "Hand" in b:
            scale[b] = np.eye(3) * shape.get("hands", 1.0)
        elif b.endswith("Arm"):
            scale[b] = np.diag([arms, thick, thick])
        elif b.endswith("UpLeg") or b.endswith("Leg"):
            scale[b] = np.diag([thick, legs, thick])
        elif b in ("Hips", "Spine", "Spine1", "Spine2"):
            scale[b] = np.diag([1.0, torso, 1.0])
    return pose_mesh(v, joints, weight, {b: np.eye(3) for b in BONES}, scale)


def anime_parts(data, v, weight, style):
    """surfaces() with the anime face and hair in place of the plain eyes."""
    parts = surfaces(data, v)[:2]  # skin and the eyeballs
    _, verts, tris, source = parts[0]
    head = verts[weight[source][:, [INDEX["Head"], INDEX["HeadTop_End"]]].sum(axis=1) > 0.5]
    drawn = anime.eyes_on(data, v, style, anime.Surface(verts, tris))
    return parts + [(m, pv, pt, None) for m, pv, pt in drawn + [anime.hair(data, v, style, head)]]


# ---------------------------------------------------------------- meshes and files


def disc(centre, radius, depth, n=20):
    pts = [centre + [0, 0, depth]]
    pts += [centre + [radius * np.cos(a), radius * np.sin(a), 0] for a in np.linspace(0, 2 * np.pi, n, endpoint=False)]
    return np.array(pts), [[0, 1 + k, 1 + (k + 1) % n] for k in range(n)]


COVERED = ("Hips", "Spine", "Spine1", "Spine2", "LeftShoulder", "RightShoulder", "LeftUpLeg", "RightUpLeg")


def smoothed(data, v, weight, rounds=150):
    """The covered part of the body evened out, as a doll's: no anatomical detail."""
    inside = np.isin(np.argmax(weight, axis=1), [INDEX[b] for b in ("Hips", "Spine", "Spine1", "Spine2")])
    edges = np.array([(f[k], f[(k + 1) % len(f)]) for f in data.faces["body"] for k in range(len(f))])
    edges = np.concatenate([edges, edges[:, ::-1]])
    count = np.bincount(edges[:, 0], minlength=len(v))
    out = v.copy()
    for k in range(rounds * 2):  # smoothed then swelled back (Taubin), so it does not shrink
        step = 0.6 if k % 2 == 0 else -0.62
        total = np.zeros_like(out)
        np.add.at(total, edges[:, 0], out[edges[:, 1]])
        move = inside & (count > 0)
        out[move] += step * (total[move] / count[move, None] - out[move])
    return out


NIPPLES = (8454, 1782)  # the base mesh's vertex at each nipple's tip
TIP, NEAR = 0.55, 0.8  # decimetres: flattened inside TIP, smoothed fading out past it


def without_nipples(data, v):
    """The chest evened out where the nipples were, so no figure shows them."""
    edges = np.array([(f[k], f[(k + 1) % len(f)]) for f in data.faces["body"] for k in range(len(f))])
    edges = np.concatenate([edges, edges[:, ::-1]])
    count = np.bincount(edges[:, 0], minlength=len(v))
    tip, near = np.zeros(len(v), bool), np.zeros(len(v))
    for i in NIPPLES:
        far = np.linalg.norm(v - v[i], axis=1)
        tip |= far < TIP
        near = np.maximum(near, np.clip(1.5 - far / NEAR, 0, 1))
    tip &= count > 0
    near[count == 0] = 0
    out = v.copy()

    def towards_neighbours():
        total = np.zeros_like(out)
        np.add.at(total, edges[:, 0], out[edges[:, 1]])
        return total / np.maximum(count, 1)[:, None] - out

    for _ in range(120):  # the tip flattened into the breast's curve
        out[tip] += 0.5 * towards_neighbours()[tip]
    for k in range(500):  # then smoothed round it without shrinking (Taubin)
        out += ((0.6 if k % 2 == 0 else -0.62) * near)[:, None] * towards_neighbours()
    return out


GUIDE_TRUNK = ("Hips", "Spine", "Spine1", "Spine2", "Neck", "LeftShoulder", "RightShoulder")
# Laid out like the grid bodysuit in AdorkaStock's pose reference: 4 rings from the hips to the
# chest, 5 down each leg, 4 down each arm; 8 lines round the trunk, 2 round each limb.
GUIDE_TRUNK_RINGS, GUIDE_TRUNK_ROUND = 3.7, 8  # ring spacing: hip to shoulder joint over 3.7
# (chain, ring spacing as a share of its length, first ring's offset in spacings, rings, lines round, facing)
GUIDE_LIMBS = ((("Arm", "ForeArm", "Hand"), 1 / 4.0, 0.6, 4, 2, (0.0, 1.0, 0.0)),
               (("UpLeg", "Leg", "Foot"), 1 / 5.6, 0.83, 5, 2, (0.0, 0.0, 1.0)))


def guides(v, joints, weight):
    """Where the guide lines fall on each vertex, as the app's shader reads its UV2: a line
    wherever x or y is a whole number. x counts rings along the trunk or the limb (kept between
    rings past the last one), y the lines round it, starting at the back; y is -1 where no line
    is drawn (head, hands, feet)."""
    bone = np.argmax(weight, axis=1)
    out = np.full((len(v), 2), -1.0)
    trunk = np.isin(bone, [INDEX[b] for b in GUIDE_TRUNK])
    middle = v[np.isin(bone, [INDEX[b] for b in ("Spine", "Spine1")]), 2].mean()
    hip, shoulder = joints["LeftUpLeg"][1], joints["LeftArm"][1]
    out[trunk, 0] = np.clip((v[trunk, 1] - hip) / ((shoulder - hip) / GUIDE_TRUNK_RINGS), -0.5, 3.5)
    out[trunk, 1] = (np.arctan2(v[trunk, 0], v[trunk, 2] - middle) / (2 * np.pi) + 0.5) * GUIDE_TRUNK_ROUND
    for side in ("Left", "Right"):
        for chain, share, offset, rings, round_, facing in GUIDE_LIMBS:
            pairs = list(zip(chain, chain[1:]))
            length = sum(np.linalg.norm(joints[side + b] - joints[side + a]) for a, b in pairs)
            step, done = length * share, 0.0
            for upper, lower in pairs:
                a, b = joints[side + upper], joints[side + lower]
                axis = (b - a) / np.linalg.norm(b - a)
                front = np.array(facing) - np.dot(facing, axis) * axis
                front /= np.linalg.norm(front)
                across = np.cross(axis, front)
                here = bone == INDEX[side + upper]
                r = v[here] - a
                out[here, 0] = np.clip((done + r @ axis) / step - offset, -0.5, rings - 0.5)
                out[here, 1] = (np.arctan2(r @ across, r @ front) / (2 * np.pi) + 0.5) * round_
                done += np.linalg.norm(b - a)
    return out


def even_edge(verts, tris, suit, rounds=12):
    """The line where the suit ends, without the mesh's zigzag."""
    sides = {}
    for tri, covered in zip(tris, suit):
        for a, b in ((tri[0], tri[1]), (tri[1], tri[2]), (tri[2], tri[0])):
            sides.setdefault((min(a, b), max(a, b)), set()).add(bool(covered))
    line = {}
    for (a, b), found in sides.items():
        if len(found) == 2:
            line.setdefault(a, []).append(b)
            line.setdefault(b, []).append(a)
    out = verts.copy()
    for _ in range(rounds):
        moved = out.copy()
        for i, near in line.items():
            moved[i] = (out[i] + out[near].mean(axis=0)) / 2
        out = moved
    return out


def surfaces(data, v, covered=None):
    """[(material, verts, triangles, source vertex of each, or None)]; with `covered` (the
    weights), the torso and thighs are a suit."""
    def part(names):
        tris = [t for g in names for f in data.faces[g] for t in ([f[0], f[1], f[2]], [f[0], f[2], f[3]])[: len(f) - 2]]
        used = sorted({i for t in tris for i in t})
        at = {i: k for k, i in enumerate(used)}
        return v[used], np.array([[at[i] for i in t] for t in tris]), np.array(used)

    out = [("skin",) + part(["body"]), ("eye",) + part(["helper-l-eye", "helper-r-eye"])]
    if covered is not None:
        _, verts, tris, source = out[0]
        suit = np.isin(np.argmax(covered[source], axis=1), [INDEX[b] for b in COVERED])[tris].all(axis=1)
        verts = even_edge(verts, tris, suit)
        out[0:1] = [("skin", verts, tris[~suit], source), ("suit", verts, tris[suit], source)]
    iris, pupil = [], []
    for name in ("helper-l-eye", "helper-r-eye"):
        ball = v[data.groups[name]]
        centre = (ball.max(axis=0) + ball.min(axis=0)) / 2
        r = (ball[:, 0].max() - ball[:, 0].min()) / 2
        front = np.array([centre[0], centre[1], ball[:, 2].max() + r * 0.03])
        iris.append(disc(front, r * 0.5, r * 0.04))
        pupil.append(disc(front + [0, 0, r * 0.08], r * 0.22, r * 0.02))
    for material, discs in (("iris", iris), ("pupil", pupil)):
        verts = np.concatenate([d[0] for d in discs])
        tris, base = [], 0
        for pts, faces in discs:
            tris += [[base + i for i in f] for f in faces]
            base += len(pts)
        out.append((material, verts, np.array(tris), None))
    return out


def normals(verts, tris):
    n = np.zeros_like(verts)
    face = np.cross(verts[tris[:, 1]] - verts[tris[:, 0]], verts[tris[:, 2]] - verts[tris[:, 0]])
    for k in range(3):
        np.add.at(n, tris[:, k], face)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)


COLOURS = {"skin": (0.62, 0.47, 0.39), "eye": (0.85, 0.85, 0.84), "iris": (0.12, 0.08, 0.05), "pupil": (0.01, 0.01, 0.01),
           "suit": (0.08, 0.12, 0.2), "iris_low": (0.2, 0.45, 0.6), "glint": (1.0, 1.0, 1.0), "lash": (0.015, 0.01, 0.012),
           "brow": (0.07, 0.035, 0.025), "lip": (0.22, 0.07, 0.07), "hair_woman": (0.14, 0.05, 0.03), "hair_man": (0.025, 0.03, 0.07)}
# The anime figures' own eyes: a coloured iris, a fairer skin.
ANIME_COLOURS = {"skin": (0.78, 0.57, 0.47), "iris": (0.035, 0.09, 0.2)}


def write_glb(path, parts, joints, weight, colours=COLOURS, guide=None):
    blob = bytearray()
    views, accessors = [], []

    def add(array, kind, component, bounds=False):
        data = array.tobytes()
        while len(blob) % 4:
            blob.append(0)
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(data)})
        blob.extend(data)
        a = {"bufferView": len(views) - 1, "componentType": component, "count": len(array), "type": kind}
        if bounds:
            a["min"], a["max"] = array.min(axis=0).tolist(), array.max(axis=0).tolist()
        accessors.append(a)
        return len(accessors) - 1

    primitives, materials, hair = [], [], []
    for material, verts, tris, source in parts:
        w = weight[source] if source is not None else np.eye(len(BONES))[[INDEX["Head"]] * len(verts)]
        top = np.argsort(-w, axis=1)[:, :4]
        picked = np.take_along_axis(w, top, axis=1)
        picked /= picked.sum(axis=1, keepdims=True)
        top[picked == 0] = 0
        attributes = {
            "POSITION": add((verts * 0.1).astype("<f4"), "VEC3", 5126, True),
            "NORMAL": add(normals(verts, tris).astype("<f4"), "VEC3", 5126),
            "JOINTS_0": add(top.astype("<u2"), "VEC4", 5123),
            "WEIGHTS_0": add(picked.astype("<f4"), "VEC4", 5126),
        }
        if guide is not None and material in ("skin", "front", "nose"):
            attributes["TEXCOORD_0"] = add(np.zeros((len(verts), 2), "<f4"), "VEC2", 5126)  # glTF needs it before TEXCOORD_1
            attributes["TEXCOORD_1"] = add(guide[source].astype("<f4"), "VEC2", 5126)
        (hair if material.startswith("hair") else primitives).append({
            "attributes": attributes,
            "indices": add(tris.astype("<u4").reshape(-1), "SCALAR", 5125),
            "material": len(materials),
        })
        materials.append({"name": material, "pbrMetallicRoughness": {
            "baseColorFactor": list(colours[material]) + [1.0], "metallicFactor": 0.0, "roughnessFactor": 0.75}})
    inverse = []
    for b in BONES:
        m = np.eye(4)
        m[:3, 3] = -joints[b] * 0.1
        inverse.append(m.T.reshape(-1))
    skin_matrices = add(np.array(inverse, dtype="<f4"), "MAT4", 5126)
    nodes = []
    for bone, parent, _ in TABLE:
        local = (joints[bone] - (joints[parent] if parent else 0)) * 0.1
        node = {"name": "mixamorig" + bone, "translation": local.tolist()}
        kids = [INDEX[b] for b, p, _ in TABLE if p == bone]
        if kids:
            node["children"] = kids
        nodes.append(node)
    roots = [0, len(nodes)]
    nodes.append({"name": "Body", "mesh": 0, "skin": 0})
    meshes = [{"primitives": primitives}]
    if hair:  # its own node, so another hairstyle can take its place
        roots.append(len(nodes))
        nodes.append({"name": "Hair", "mesh": 1, "skin": 0})
        meshes.append({"primitives": hair})
    gltf = {"asset": {"version": "2.0", "generator": "Pawlette make_figures", "copyright": "CC0, from MakeHuman data"},
            "scene": 0, "scenes": [{"nodes": roots}], "nodes": nodes,
            "meshes": meshes, "materials": materials,
            "skins": [{"joints": list(range(len(BONES))), "inverseBindMatrices": skin_matrices, "skeleton": 0}],
            "accessors": accessors, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
    text = json.dumps(gltf, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    blob += b"\0" * (-len(blob) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob)))
        f.write(struct.pack("<I4s", len(text), b"JSON") + text)
        f.write(struct.pack("<I4s", len(blob), b"BIN\0") + blob)


def render(parts, size, yaw=0.0, colours=COLOURS):
    """A shaded picture of the surfaces on a clear background."""
    s = size * 2
    c, k = np.cos(yaw), np.sin(yaw)
    turn = np.array([[c, 0, k], [0, 1, 0], [-k, 0, c]])
    everything = np.concatenate([p[1] for p in parts]) @ turn.T
    lo, hi = everything.min(axis=0), everything.max(axis=0)
    fit = s * 0.92 / max(hi[0] - lo[0], hi[1] - lo[1])
    mid = (lo + hi) / 2
    depth = np.full((s, s), -np.inf)
    picture = np.zeros((s, s, 4), np.uint8)
    light = np.array([0.4, 0.5, 0.75])
    light /= np.linalg.norm(light)
    for material, verts, tris, _ in parts:
        p = verts @ turn.T
        n = normals(p, tris)
        shade = 0.35 + 0.65 * np.clip(n @ light, 0, 1)
        xy = np.stack([(p[:, 0] - mid[0]) * fit + s / 2, s / 2 - (p[:, 1] - mid[1]) * fit], axis=1)
        colour = np.clip(np.array(colours[material]) ** (1 / 2.2) * 255, 0, 255)
        for t in tris:
            a, b, d = xy[t]
            x0, y0 = np.maximum(np.floor(np.min([a, b, d], axis=0)).astype(int), 0)
            x1, y1 = np.minimum(np.ceil(np.max([a, b, d], axis=0)).astype(int) + 1, s)
            area = (b[0] - a[0]) * (d[1] - a[1]) - (b[1] - a[1]) * (d[0] - a[0])
            if abs(area) < 1e-9 or x1 <= x0 or y1 <= y0:
                continue
            gx, gy = np.meshgrid(np.arange(x0, x1) + 0.5, np.arange(y0, y1) + 0.5)
            u = ((b[0] - gx) * (d[1] - gy) - (b[1] - gy) * (d[0] - gx)) / area
            w = ((d[0] - gx) * (a[1] - gy) - (d[1] - gy) * (a[0] - gx)) / area
            q = 1 - u - w
            inside = (u >= -1e-6) & (w >= -1e-6) & (q >= -1e-6)
            z = u * p[t[0], 2] + w * p[t[1], 2] + q * p[t[2], 2]
            window = depth[y0:y1, x0:x1]
            seen = inside & (z > window)
            window[seen] = z[seen]
            lit = u * shade[t[0]] + w * shade[t[1]] + q * shade[t[2]]
            pix = picture[y0:y1, x0:x1]
            pix[seen, :3] = (colour * lit[seen][:, None]).astype(np.uint8)
            pix[seen, 3] = 255
    return Image.fromarray(picture).resize((size, size), Image.LANCZOS)


# ---------------------------------------------------------------- poses


def read_bvh(path):
    """The first frame: bone -> (parent, local rotation), in Y-up axes."""
    words = open(path).read().split()
    joints, stack, i, last = [], [], 0, None
    while words[i] != "MOTION":
        w = words[i]
        if w in ("ROOT", "JOINT"):
            joints.append({"name": words[i + 1], "parent": stack[-1] if stack else None, "channels": []})
            last = words[i + 1]
            i += 1
        elif w == "End":
            last = None
            i += 1
        elif w == "{":
            stack.append(last if last else stack[-1])
        elif w == "}":
            stack.pop()
        elif w == "CHANNELS":
            n = int(words[i + 1])
            joints[-1]["channels"] = words[i + 2: i + 2 + n]
            i += 1 + n
        i += 1
    at = words.index("Time:", i) + 2
    z_up = np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]], float)
    out = {}
    for j in joints:
        r = np.eye(3)
        for channel in j["channels"]:
            value = float(words[at])
            at += 1
            if channel.endswith("rotation"):
                a = np.radians(value)
                c, s = np.cos(a), np.sin(a)
                r = r @ {"X": np.array([[1, 0, 0], [0, c, -s], [0, s, c]]),
                         "Y": np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]]),
                         "Z": np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])}[channel[0]]
        out[j["name"]] = (j["parent"], z_up @ r @ z_up.T)
    return out


def source_of(bone):
    """The MakeHuman bone whose whole turn a bone takes (the deepest of its pieces)."""
    side = "L" if bone.startswith("Left") else "R"
    core = bone.replace("Left", "").replace("Right", "")
    table = {"Hips": "root", "Spine": "spine04", "Spine1": "spine03", "Spine2": "spine01", "Neck": "neck03",
             "Head": "head"}
    limbs = {"Shoulder": "shoulder01", "Arm": "upperarm02", "ForeArm": "lowerarm02", "Hand": "wrist",
             "UpLeg": "upperleg02", "Leg": "lowerleg02", "Foot": "foot", "ToeBase": "toe3-1"}
    if bone in table:
        return table[bone]
    if core in limbs:
        return f"{limbs[core]}.{side}"
    if core.startswith("Hand") and core[-1] in "123":
        return f"finger{FINGERS.index(core[4:-1]) + 1}-{core[-1]}.{side}"
    return None


def pose_turns(bvh, rest_turns):
    """Each bone's turn from the T pose, in world axes."""
    world = {}

    def full(name):
        if name not in world:
            parent, local = bvh[name]
            world[name] = (full(parent) if parent else np.eye(3)) @ local
        return world[name]

    spin = {}
    for bone, parent, _ in TABLE:
        mh = source_of(bone)
        if mh and mh in bvh:
            spin[bone] = full(mh) @ rest_turns[bone]
        else:
            spin[bone] = spin[parent] if parent else np.eye(3)
    return spin


def euler_xyz(m):
    y = np.arcsin(np.clip(m[0, 2], -1, 1))
    if abs(m[0, 2]) < 0.9999999:
        return np.arctan2(-m[1, 2], m[2, 2]), y, np.arctan2(-m[0, 1], m[0, 0])
    return np.arctan2(m[2, 1], m[1, 1]), y, 0.0


# ---------------------------------------------------------------- hands

# id, name, then each finger's bend at its three joints in degrees (thumb, index, middle, ring, little).
CURLED, EASY, STRAIGHT = (80, 95, 70), (15, 22, 15), (0, 0, 0)
TUCKED, ACROSS, UP = (35, 45, 50), (20, 20, 20), (-32, -8, 0)  # UP: the thumb sticks out
HANDS = (
    ("open", "Open", STRAIGHT, STRAIGHT, STRAIGHT, STRAIGHT, STRAIGHT),
    ("relaxed", "Relaxed", (8, 10, 10), EASY, (20, 28, 18), (25, 32, 22), (30, 36, 25)),
    ("fist", "Fist", TUCKED, CURLED, CURLED, CURLED, CURLED),
    ("point", "Pointing", TUCKED, STRAIGHT, CURLED, CURLED, CURLED),
    ("victory", "Victory", TUCKED, STRAIGHT, STRAIGHT, CURLED, CURLED),
    ("three", "Three", TUCKED, STRAIGHT, STRAIGHT, STRAIGHT, CURLED),
    ("thumbs_up", "Thumb up", UP, CURLED, CURLED, CURLED, CURLED),
    ("ok", "OK sign", (20, 30, 30), (45, 60, 35), (8, 10, 8), (12, 14, 10), (18, 18, 12)),
    ("pinch", "Pinch", (20, 25, 25), (40, 50, 35), (55, 70, 45), (65, 80, 50), (70, 85, 55)),
    ("grip", "Holding a rod", (25, 30, 30), (55, 70, 40), (60, 72, 42), (62, 74, 44), (64, 76, 46)),
    ("cup", "Holding a cup", (15, 18, 15), (30, 40, 25), (35, 45, 28), (40, 48, 30), (45, 50, 32)),
    ("claw", "Claw", ACROSS, (10, 70, 55), (10, 70, 55), (10, 70, 55), (10, 70, 55)),
    ("horns", "Horns", TUCKED, STRAIGHT, CURLED, CURLED, STRAIGHT),
    ("call", "Phone call", UP, CURLED, CURLED, CURLED, STRAIGHT),
    ("gun", "Finger gun", UP, STRAIGHT, CURLED, CURLED, CURLED),
)


def unit(v):
    return v / np.linalg.norm(v)


def about(axis, degrees):
    x, y, z = axis
    k = np.array([[0, -z, y], [z, 0, -x], [-y, x, 0]])
    a = np.radians(degrees)
    return np.eye(3) + np.sin(a) * k + (1 - np.cos(a)) * k @ k


def palm_of(joints, side):
    """Along the fingers, and out of the palm, for one hand at rest."""
    wrist = joints[side + "Hand"]
    along = unit(joints[side + "HandMiddle1"] - wrist)
    across = joints[side + "HandPinky1"] - joints[side + "HandIndex1"]
    face = unit(np.cross(along, across))
    if face[1] > 0:  # in the T pose the palms look at the floor
        face = -face
    return along, face


def hand_turns(joints, bends):
    """Each finger bone's own turn (every rest is unturned, so world axes at rest)."""
    local = {}
    for side, _ in SIDES:
        _, face = palm_of(joints, side)
        for finger, angles in zip(FINGERS, bends):
            stem = side + "Hand" + finger
            along = unit(joints[stem + "4"] - joints[stem + "1"])
            towards = face
            if finger == "Thumb":  # it folds across the palm, to the other fingers' roots
                towards = unit(unit(joints[side + "HandRing1"] - joints[stem + "1"]) + 0.5 * face)
            axis = unit(np.cross(along, towards))
            for k, angle in enumerate(angles, 1):
                if angle:
                    local[stem + str(k)] = about(axis, angle)
    return local


def hand_picture(data, v, joints, weight, local):
    """The left hand posed, palm to the viewer and fingers up."""
    spin = {}
    for bone, parent, _ in TABLE:
        spin[bone] = (spin[parent] if parent else np.eye(3)) @ local.get(bone, np.eye(3))
    posed, _ = pose_mesh(v, joints, weight, spin)
    own = weight[:, [INDEX[b] for b in BONES if b.startswith("LeftHand")]].sum(axis=1) > 0.5
    along, face = palm_of(joints, "Left")
    view = np.array([np.cross(along, face), along, face])
    material, verts, tris, source = surfaces(data, posed)[0]
    used, tris = np.unique(tris[own[source[tris]].all(axis=1)], return_inverse=True)  # framed by the hand alone
    return render([(material, verts[used] @ view.T, tris.reshape(-1, 3), None)], 160, yaw=0.45)


# ---------------------------------------------------------------- what to make

ANIME_F = "spamrakuen_sr_anime_female_01"
TOON_HEAD = "sonntag78_toonify_head"
ANIME_HEAD = "spamrakuen_anime_stylized_enhanced_head_only"

FIGURES = [
    ("free_man", "Man", "realistic", {"body": {"gender": 1, "ideal": 0.4}}),
    ("free_woman", "Woman", "realistic", {"body": {"gender": 0, "ideal": 0.4}}),
    ("free_man_athletic", "Athletic man", "realistic", {"body": {"gender": 1, "muscle": 0.95, "ideal": 0.8, "height": 0.2}}),
    ("free_woman_athletic", "Athletic woman", "realistic", {"body": {"gender": 0, "muscle": 0.85, "weight": 0.45, "ideal": 0.8}}),
    ("free_man_slim", "Slim man", "realistic", {"body": {"gender": 1, "muscle": 0.4, "weight": 0.1}}),
    ("free_woman_slim", "Slim woman", "realistic", {"body": {"gender": 0, "muscle": 0.4, "weight": 0.15, "ideal": 0.4}}),
    ("free_man_heavy", "Heavy man", "realistic", {"body": {"gender": 1, "weight": 0.95}}),
    ("free_woman_curvy", "Curvy woman", "realistic", {"body": {"gender": 0, "weight": 0.85}}),
    ("free_man_old", "Old man", "realistic", {"body": {"gender": 1, "age": "old"}}),
    ("free_woman_old", "Old woman", "realistic", {"body": {"gender": 0, "age": "old"}}),
    ("free_man_hero", "Hero", "intermediate", {"body": {"gender": 1, "muscle": 1.0, "ideal": 1.0, "height": 0.5},
                                              "shape": {"head": 0.92, "legs": 1.08, "torso": 1.02}}),
    ("free_man_semi", "Semi-anime man", "intermediate", {"body": {"gender": 1, "ideal": 1.0, "extra": [(TOON_HEAD, 0.5)]},
                                                         "shape": {"head": 1.05, "legs": 1.06}}),
    ("free_woman_semi", "Semi-anime woman", "intermediate", {"body": {"gender": 0, "ideal": 1.0, "extra": [(ANIME_F, 0.5)]},
                                                             "shape": {"head": 1.05, "legs": 1.06}}),
    ("free_anime_man", "Anime man", "anime", {"body": {"gender": 1, "muscle": 0.5, "weight": 0.35, "ideal": 1.0, "extra": [(ANIME_HEAD, 0.6), (TOON_HEAD, 0.3)]},
                                              "shape": {"head": 1.06, "legs": 1.1}, "anime": "man", "doll": True}),
    ("free_furry_wolf", "Wolf", "furry", {"body": {"gender": 1, "muscle": 0.7, "ideal": 0.7}, "furry": "wolf"}),
    ("free_furry_fox", "Fox", "furry", {"body": {"gender": 0, "weight": 0.3, "ideal": 0.6}, "furry": "fox"}),
    ("free_furry_cat", "Cat", "furry", {"body": {"gender": 0, "muscle": 0.4, "weight": 0.15, "ideal": 0.5}, "furry": "cat"}),
    ("free_furry_dog", "Dog", "furry", {"body": {"gender": 1, "ideal": 0.4}, "furry": "dog"}),
    ("free_furry_rabbit", "Rabbit", "furry", {"body": {"gender": 0, "ideal": 0.4}, "furry": "rabbit"}),
    ("free_furry_bear", "Bear", "furry", {"body": {"gender": 1, "muscle": 0.6, "weight": 0.9}, "furry": "bear"}),
    ("free_anime_woman", "Anime woman", "anime", {"body": {"gender": 0, "weight": 0.4, "ideal": 1.0, "extra": [(ANIME_F, 1.0)]},
                                                  "shape": {"head": 1.06, "legs": 1.1}, "anime": "woman", "doll": True}),
]


def coated(data, parts, weight, share, species):
    """The skin split into the coat, its lighter front and the nose, and their colours."""
    out = []
    for material, verts, tris, source in parts:
        if material != "skin":
            out.append((material, verts, tris, source))
            continue
        front, nose = furry.coat(data, verts, weight, INDEX, share, tris, source)
        verts = even_edge(verts, tris, front)
        out += [("skin", verts, tris[~front & ~nose], source), ("front", verts, tris[front & ~nose], source),
                ("nose", verts, tris[nose], source)]
    look = furry.SPECIES[species]
    return out, {**COLOURS, "skin": look["coat"], "front": look["front"], "nose": furry.NOSE}


def main():
    data = Data(sys.argv[1])
    only = sys.argv[2] if len(sys.argv) > 2 else ""  # just the figures whose id has this, no poses
    OUT.mkdir(exist_ok=True)
    shown = []
    rest = None
    for ident, name, category, recipe in FIGURES:
        if only and only not in ident:
            continue
        v, joints, weight, turns = figure(data, recipe)
        v, joints = reshape(v, joints, weight, recipe.get("shape"))
        # Feet on the floor, between them at the origin.
        floor = np.array([joints["Hips"][0], v[data.groups["body"], 1].min(), 0.0])
        v, joints = v - floor, {b: p - floor for b, p in joints.items()}
        if recipe.get("doll"):
            v = smoothed(data, v, weight)
        v = without_nipples(data, v)
        share = None
        if "furry" in recipe:
            v = smoothed(data, v, weight)  # a coat over it, no anatomy
            v, share = furry.muzzle(data, v, weight, INDEX, recipe["furry"])
        colours = COLOURS
        if "anime" in recipe:
            v = anime.face(data, v, recipe["anime"])
            parts, colours = anime_parts(data, v, weight, recipe["anime"]), {**COLOURS, **ANIME_COLOURS}
        else:
            parts = surfaces(data, v, weight if recipe.get("doll") else None)
        if share is not None:
            parts, colours = coated(data, parts, weight, share, recipe["furry"])
        write_glb(OUT / f"{ident}.glb", parts, joints, weight, colours, guides(v, joints, weight))
        render(parts, 256, colours=colours).save(OUT / f"{ident}.png")
        shown.append({"id": ident, "name": name, "category": category})
        if "furry" in recipe:  # worn unless changed
            shown[-1].update({k: furry.SPECIES[recipe["furry"]][k] for k in ("ears", "tail")})
        if rest is None:
            rest = (v, joints, weight, turns)
        print("figure", ident)
    listed = OUT / "models.json"  # figures made by others (convert_styloo.py) stay listed
    before = json.loads(listed.read_text()) if listed.exists() else []
    if only:
        made = {m["id"]: m for m in shown}
        kept = [made.pop(m["id"], m) for m in before]
        listed.write_text(json.dumps(kept + list(made.values()), indent=1))
        return
    shown += [m for m in before if "by" in m]
    listed.write_text(json.dumps(shown, indent=1))

    v, joints, weight, turns = rest
    entries, packed, thumbs = [], bytearray(), []
    packs = (("poses01", "sitting"), ("poses02", "sport"))
    for pack, category in packs:
        for path in sorted((pathlib.Path(sys.argv[1]) / "unpacked" / pack / "poses").glob("*/*.bvh")):
            ident = "free_" + path.stem
            spin = pose_turns(read_bvh(path), turns)
            at, n = len(packed), 0
            for bone, parent, _ in TABLE:
                local = (spin[parent].T if parent else np.eye(3)) @ spin[bone]
                if np.allclose(local, np.eye(3), atol=1e-4):
                    continue
                packed += struct.pack("<Bfff", BONES.index(bone), *euler_xyz(local))
                n += 1
            words = path.stem.split("_")[1:] or [path.stem]
            title = " ".join(words).capitalize()
            entries.append({"id": ident, "name": title, "category": category, "description": "", "thumb": ident,
                            "set": "body", "at": at, "n": n})
            posed, _ = pose_mesh(v, joints, weight, spin)
            buf = io.BytesIO()
            render(surfaces(data, posed), 160, yaw=0.5).save(buf, "WEBP", quality=85)
            thumbs.append((ident, buf.getvalue()))
            print("pose", ident)
    for ident, title, *bends in HANDS:
        ident, local = "free_hand_" + ident, hand_turns(joints, bends)
        at = len(packed)
        for bone, turn in local.items():
            packed += struct.pack("<Bfff", BONES.index(bone), *euler_xyz(turn))
        entries.append({"id": ident, "name": title, "category": "hands", "description": "", "thumb": ident,
                        "set": "hand", "at": at, "n": len(local)})
        buf = io.BytesIO()
        hand_picture(data, v, joints, weight, local).save(buf, "WEBP", quality=85)
        thumbs.append((ident, buf.getvalue()))
        print("hand", ident)
    (OUT / "poses.json").write_text(json.dumps({"bones": ["mixamorig" + b for b in BONES], "poses": entries}))
    (OUT / "poses.bin").write_bytes(bytes(packed))
    with open(OUT / "thumbs.bin", "wb") as f:
        f.write(b"DCTH" + struct.pack("<I", len(thumbs)))
        for name, blob in thumbs:
            f.write(struct.pack("<H", len(name.encode())) + name.encode() + struct.pack("<I", len(blob)) + blob)
    print(len(shown), "figures,", len(entries), "poses")


if __name__ == "__main__":
    main()
