#!/usr/bin/env python3
"""The chibi figures (figures/free_chibi*), converted from styloo's CC0 "Chibi Characters".

    python -I tools/figures/convert_styloo.py GLB_DIR PARTS_GLB_DIR

The glb/ folders of the pack and of its separate items (https://styloo.itch.io/chibi).
Needs numpy and Pillow.
The Rigify skin goes to the app's mixamorig skeleton, T posed, every bone resting unturned.
"""
import io
import json
import pathlib
import struct
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from make_figures import BONES, INDEX, OUT, PARENT, TABLE  # noqa: E402

FIGURES = (("free_chibi", "Chibi ninja", "ninjapr"), ("free_chibi_knight", "Chibi knight", "knightpr"),
           ("free_chibi_merchant", "Chibi merchant", "merchantpr"), ("free_chibi_archer", "Chibi archer", "archerpr"),
           ("free_chibi_student", "Chibi student", "studentpr"))
SIZE = 0.6  # the pack's figures stand 2.3 units tall
TEXTURE = 1024
HAIR = (("styloo_bob", "Bob", "hairone"), ("styloo_ponytail", "Ponytail", "hairtail"),
        ("styloo_long", "Long with fringe", "hairT"), ("styloo_loose", "Long layered", "hairvariant"),
        ("styloo_loose_fair", "Long parted", "hairvariant_001"), ("styloo_tail", "Spiky nape", "hairtailknight"))
SHORTS = (38, 42, 56)
SPINE = {"DEF-spine": "Hips", "DEF-spine.001": "Spine", "DEF-spine.002": "Spine1", "DEF-spine.003": "Spine2",
         "DEF-spine.004": "Neck", "DEF-spine.005": "Neck", "DEF-spine.006": "Head"}
LIMBS = {"shoulder": "Shoulder", "upper_arm": "Arm", "forearm": "ForeArm", "hand": "Hand", "palm": "Hand",
         "thigh": "UpLeg", "shin": "Leg", "foot": "Foot", "toe": "ToeBase"}
FINGER_NAMES = {"thumb": "Thumb", "f_index": "Index", "f_middle": "Middle", "f_ring": "Ring", "f_pinky": "Pinky"}
TYPES = {5121: "<u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}
WIDTHS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def target_of(name):
    """The app's bone a Rigify deform bone's skin follows."""
    if name in SPINE:
        return SPINE[name]
    stem, _, rest = name[4:].partition(".")
    if stem in ("face", "eye", "toothup", "toothdown"):
        return "Head"
    if stem == "breast":
        return "Spine2"
    if stem == "pelvis":
        return "Hips"
    side = "Left" if ".L" in name else "Right"
    if stem in FINGER_NAMES:
        return f"{side}Hand{FINGER_NAMES[stem]}{int(rest[:2])}"
    return side + LIMBS[stem]


class Pack:
    def __init__(self, path):
        data = path.read_bytes()
        n = struct.unpack_from("<I", data, 12)[0]
        self.json = json.loads(data[20:20 + n])
        self.bin = data[28 + n:]

    def read(self, i):
        a = self.json["accessors"][i]
        v = self.json["bufferViews"][a["bufferView"]]
        width, kind = WIDTHS[a["type"]], np.dtype(TYPES[a["componentType"]])
        start = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        step = v.get("byteStride", width * kind.itemsize)
        rows = [np.frombuffer(self.bin, kind, width, start + k * step) for k in range(a["count"])]
        return np.stack(rows)

    def image(self, material):
        texture = self.json["materials"][material]["pbrMetallicRoughness"]["baseColorTexture"]["index"]
        picture = self.json["images"][self.json["textures"][texture]["source"]]
        v = self.json["bufferViews"][picture["bufferView"]]
        start = v.get("byteOffset", 0)
        image = Image.open(io.BytesIO(self.bin[start:start + v["byteLength"]])).convert("RGB")
        image.thumbnail((TEXTURE, TEXTURE), Image.LANCZOS)
        return image


def level(arm, hand):
    """The turn about z that lays the line from `arm` to `hand` flat, pointing away from the body."""
    d = hand - arm
    angle = np.arctan2(d[1], abs(d[0]))
    turn = -angle if d[0] > 0 else angle
    c, s = np.cos(turn), np.sin(turn)
    return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])


def figure(pack):
    """The surfaces [(material name, verts, normals, uvs, tris, weights, image)] and the joints."""
    skin = pack.json["skins"][0]
    names = [pack.json["nodes"][i]["name"] for i in skin["joints"]]
    inverse = pack.read(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
    head = {name: np.linalg.inv(inverse[k])[:3, 3] for k, name in enumerate(names)}
    # T pose: each arm turns about its own head until the hand is level with it.
    turn = [np.eye(3)] * len(names)
    moved = dict(head)
    for side, tag in (("Left", ".L"), ("Right", ".R")):
        root = head["DEF-upper_arm" + tag]
        spin = level(root, head["DEF-hand" + tag])
        for k, name in enumerate(names):
            if tag in name and target_of(name)[len(side):].startswith(("Arm", "ForeArm", "Hand")):
                turn[k] = spin
                moved[name] = root + spin @ (head[name] - root)
    shift = [moved[n] - turn[k] @ head[n] for k, n in enumerate(names)]

    parts = []
    for node in pack.json["nodes"]:
        if "mesh" not in node:
            continue
        for p in pack.json["meshes"][node["mesh"]]["primitives"]:
            a = p["attributes"]
            v, n = pack.read(a["POSITION"]).astype(float), pack.read(a["NORMAL"]).astype(float)
            joints, w = pack.read(a["JOINTS_0"]), pack.read(a["WEIGHTS_0"]).astype(float)
            w /= np.maximum(w.sum(axis=1, keepdims=True), 1e-9) if w.dtype.kind == "f" else 1
            new_v, new_n = np.zeros_like(v), np.zeros_like(n)
            full = np.zeros((len(v), len(BONES)))
            for c in range(4):
                for k, name in enumerate(names):
                    rows = (joints[:, c] == k) & (w[:, c] > 0)
                    if not rows.any():
                        continue
                    share = w[rows, c][:, None]
                    new_v[rows] += share * (v[rows] @ turn[k].T + shift[k])
                    new_n[rows] += share * (n[rows] @ turn[k].T)
                    full[rows, INDEX[target_of(name)]] += share[:, 0]
            new_n /= np.maximum(np.linalg.norm(new_n, axis=1, keepdims=True), 1e-9)
            tris = pack.read(p["indices"]).reshape(-1, 3).astype(int)
            material = pack.json["materials"][p["material"]]["name"]
            parts.append((material, new_v, new_n, pack.read(a["TEXCOORD_0"]).astype(float), tris, full,
                          pack.image(p["material"])))

    at = {}
    for name in names:
        at.setdefault(target_of(name), moved[name])
    at["Head"] = moved["DEF-spine.006"]
    for side, tag in (("Left", ".L"), ("Right", ".R")):
        at[side + "Hand"] = moved["DEF-hand" + tag]
        for finger in FINGER_NAMES.values():
            b = f"{side}Hand{finger}"
            at[b + "4"] = at[b + "3"] * 2 - at[b + "2"]
        at[side + "Toe_End"] = at[side + "ToeBase"] + np.array([0.0, 0.0, 0.07])
    skull = max(v[:, 1].max() for m, v, *_ in parts if m == "character")
    at["HeadTop_End"] = np.array([at["Head"][0], skull, at["Head"][2]])
    return covered(parts, at), at


def covered(parts, at):
    """The body's hips and upper thighs in plain shorts: a raised leg under a skirt shows clothes."""
    low = (at["LeftUpLeg"][1] + at["LeftLeg"][1]) / 2
    high = at["Spine1"][1]
    out = []
    for material, v, n, uv, tris, w, image in parts:
        if material != "character":
            out.append((material, v, n, uv, tris, w, image))
            continue
        y = v[tris][:, :, 1]
        under = (y.max(axis=1) > low) & (y.min(axis=1) < high)
        out.append((material, v, n, uv, tris[~under], w, image))
        if under.any():
            out.append(("shorts", v, n, uv, tris[under], w, Image.new("RGB", (4, 4), SHORTS)))
    return out


def write_glb(path, parts, joints):
    blob = bytearray()
    views, accessors = [], []

    def view(data):
        while len(blob) % 4:
            blob.append(0)
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(data)})
        blob.extend(data)
        return len(views) - 1

    def add(array, kind, component, bounds=False):
        a = {"bufferView": view(array.tobytes()), "componentType": component, "count": len(array), "type": kind}
        if bounds:
            a["min"], a["max"] = array.min(axis=0).tolist(), array.max(axis=0).tolist()
        accessors.append(a)
        return len(accessors) - 1

    primitives, materials, images, hair = [], [], [], []
    for material, verts, norms, uvs, tris, weight, image in parts:
        top = np.argsort(-weight, axis=1)[:, :4]
        picked = np.take_along_axis(weight, top, axis=1)
        picked /= picked.sum(axis=1, keepdims=True)
        top[picked == 0] = 0
        (hair if "hair" in material.lower() else primitives).append({
            "attributes": {
                "POSITION": add((verts * SIZE).astype("<f4"), "VEC3", 5126, True),
                "NORMAL": add(norms.astype("<f4"), "VEC3", 5126),
                "TEXCOORD_0": add(uvs.astype("<f4"), "VEC2", 5126),
                "JOINTS_0": add(top.astype("<u2"), "VEC4", 5123),
                "WEIGHTS_0": add(picked.astype("<f4"), "VEC4", 5126),
            },
            "indices": add(tris.astype("<u4").reshape(-1), "SCALAR", 5125),
            "material": len(materials),
        })
        png = io.BytesIO()
        image.save(png, "PNG", optimize=True)
        images.append({"name": material, "mimeType": "image/png", "bufferView": view(png.getvalue())})
        materials.append({"name": material, "doubleSided": True, "pbrMetallicRoughness": {
            "baseColorTexture": {"index": len(materials)}, "metallicFactor": 0.0, "roughnessFactor": 1.0}})
    inverse = []
    for b in BONES:
        m = np.eye(4)
        m[:3, 3] = -joints[b] * SIZE
        inverse.append(m.T.reshape(-1))
    skin_matrices = add(np.array(inverse, dtype="<f4"), "MAT4", 5126)
    nodes = []
    for bone, parent, _ in TABLE:
        local = (joints[bone] - (joints[parent] if parent else 0)) * SIZE
        node = {"name": "mixamorig" + bone, "translation": local.tolist()}
        kids = [INDEX[b] for b in BONES if PARENT[b] == bone]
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
    while len(blob) % 4:
        blob.append(0)
    gltf = {"asset": {"version": "2.0", "generator": "Pawlette convert_styloo", "copyright": "CC0, Chibi Characters by styloo"},
            "scene": 0, "scenes": [{"nodes": roots}], "nodes": nodes,
            "meshes": meshes, "materials": materials, "images": images,
            "textures": [{"source": i} for i in range(len(images))],
            "skins": [{"joints": list(range(len(BONES))), "inverseBindMatrices": skin_matrices, "skeleton": 0}],
            "accessors": accessors, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
    text = json.dumps(gltf, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob)))
        f.write(struct.pack("<I4s", len(text), b"JSON") + text)
        f.write(struct.pack("<I4s", len(blob), b"BIN\0") + blob)


def render(parts, size, yaw=0.0):
    """A textured, softly shaded picture on a clear background."""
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
    for _, verts, norms, uvs, tris, _, image in parts:
        p = verts @ turn.T
        shade = 0.7 + 0.3 * np.clip((norms @ turn.T) @ light, 0, 1)
        xy = np.stack([(p[:, 0] - mid[0]) * fit + s / 2, s / 2 - (p[:, 1] - mid[1]) * fit], axis=1)
        pixels = np.asarray(image)
        th, tw = pixels.shape[:2]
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
            uv = u[seen][:, None] * uvs[t[0]] + w[seen][:, None] * uvs[t[1]] + q[seen][:, None] * uvs[t[2]]
            tx = (np.mod(uv[:, 0], 1) * (tw - 1)).astype(int)
            ty = (np.mod(uv[:, 1], 1) * (th - 1)).astype(int)
            lit = (u * shade[t[0]] + w * shade[t[1]] + q * shade[t[2]])[seen]
            pix = picture[y0:y1, x0:x1]
            pix[seen, :3] = (pixels[ty, tx] * lit[:, None]).astype(np.uint8)
            pix[seen, 3] = 255
    return Image.fromarray(picture).resize((size, size), Image.LANCZOS)


def head_box(parts):
    """The skin's box round the head: what a hairstyle is measured against (as hair.gd does)."""
    own = (INDEX["Head"], INDEX["HeadTop_End"])
    points = np.concatenate([v[w[:, own].sum(axis=1) > 0.5] for m, v, _, _, _, w, _ in parts if m == "character"])
    return (points.min(axis=0) + points.max(axis=0)) / 2, points.max(axis=0) - points.min(axis=0)


def write_hair(path, pack, centre, size):
    """A loose hairstyle as a plain mesh, in head boxes: 0 is the head's middle, 1 its width, height or depth."""
    p = pack.json["meshes"][0]["primitives"][0]
    v, n = pack.read(p["attributes"]["POSITION"]).astype(float), pack.read(p["attributes"]["NORMAL"]).astype(float)
    uv = pack.read(p["attributes"]["TEXCOORD_0"]).astype(float)
    tris = pack.read(p["indices"]).reshape(-1, 3).astype(int)
    image = pack.image(p["material"])
    out = {"v": (v - centre) / size, "n": n, "uv": uv, "tris": tris}
    blob = bytearray(b"PHAI" + struct.pack("<II", len(v), len(tris)))
    blob += out["v"].astype("<f4").tobytes() + n.astype("<f4").tobytes() + uv.astype("<f4").tobytes()
    blob += tris.astype("<i4").tobytes()
    path.write_bytes(bytes(blob))
    return [("hair", v, n, uv, tris, None, image)], image


def main():
    source, loose = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
    models = [m for m in json.loads((OUT / "models.json").read_text()) if m["category"] != "chibi"]
    for ident, name, stem in FIGURES:
        parts, joints = figure(Pack(source / f"{stem}.glb"))
        write_glb(OUT / f"{ident}.glb", parts, joints)
        render(parts, 256).save(OUT / f"{ident}.png")
        models.append({"id": ident, "name": name, "category": "chibi", "by": "styloo"})
        print("figure", ident)
    (OUT / "models.json").write_text(json.dumps(models, indent=1))

    centre, size = head_box(figure(Pack(source / "basemeshpr.glb"))[0])
    (OUT / "hair").mkdir(exist_ok=True)
    listed = []
    for ident, name, stem in HAIR:
        shown, image = write_hair(OUT / "hair" / f"{ident}.bin", Pack(loose / f"{stem}.glb"), centre, size)
        image.save(OUT / "hair" / f"{ident}.jpg", quality=90)
        render(shown, 256, yaw=0.55).save(OUT / "hair" / f"{ident}.png")
        listed.append({"id": ident, "name": name, "by": "styloo"})
        print("hair", ident)
    (OUT / "hair" / "hair.json").write_text(json.dumps(listed, indent=1))


if __name__ == "__main__":
    main()
