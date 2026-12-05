#!/usr/bin/env python3
"""The advanced model pack's hairstyles, from neutralize's CC BY 4.0 Sketchfab models.

    python -I tools/figures/convert_hair.py PACK_DIR HAIR.glb [HAIR.glb ...]

Each .glb is hair on a head: the head sizes the hair and is left out. PACK_DIR gets a
"model_pack" plugin and PACK_DIR.zip, to install from the Plugins window. Needs numpy and Pillow.
"""
import json
import pathlib
import struct
import sys
import zipfile

import numpy as np
from PIL import Image

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from convert_styloo import Pack, render  # noqa: E402

HEAD = "Front_parts14_78"  # the head the first models carry; the rest share its place
SAME_HEAD = (np.array([-0.1347, 1.7035, -0.1550]), np.array([0.1347, 2.0145, 0.1205]))
FACE = ("EyeLashes", "Eyebrow", "new_animetest", "EyeSocket")
VERSION = 1


def local(node):
    if "matrix" in node:
        return np.array(node["matrix"], float).reshape(4, 4).T
    m = np.eye(4)
    x, y, z, w = node.get("rotation", (0, 0, 0, 1))
    turn = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
    m[:3, :3] = turn * np.array(node.get("scale", (1, 1, 1)), float)
    m[:3, 3] = node.get("translation", (0, 0, 0))
    return m


def primitives(pack):
    """(mesh name, primitive, world matrix) for all the scene shows."""
    def walk(i, above):
        node = pack.json["nodes"][i]
        here = above @ local(node)
        if "mesh" in node:
            mesh = pack.json["meshes"][node["mesh"]]
            for p in mesh["primitives"]:
                yield mesh["name"], p, here
        for child in node.get("children", []):
            yield from walk(child, here)

    for root in pack.json["scenes"][pack.json.get("scene", 0)]["nodes"]:
        yield from walk(root, np.eye(4))


def hairstyle(pack):
    """The hair's points, normals and triangles, and the box of the head under it."""
    points, normals, triangles, head, count = [], [], [], None, 0
    for name, p, m in primitives(pack):
        if name.startswith(FACE):
            continue
        v = pack.read(p["attributes"]["POSITION"]).astype(float) @ m[:3, :3].T + m[:3, 3]
        if name.startswith(HEAD):
            head = (v.min(axis=0), v.max(axis=0))
            continue
        n = pack.read(p["attributes"]["NORMAL"]).astype(float) @ np.linalg.inv(m[:3, :3])
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
        tris = pack.read(p["indices"]).reshape(-1, 3).astype(int)
        if np.linalg.det(m[:3, :3]) < 0:  # a mirrored piece winds the other way
            tris = tris[:, ::-1]
        points.append(v)
        normals.append(n)
        triangles.append(tris + count)
        count += len(v)
    if not points:
        sys.exit("no hair in that model")
    head = head or SAME_HEAD
    v, tris = np.concatenate(points), np.concatenate(triangles)
    # The skull cap reaches behind the face, where another head would let it through.
    at = (v[tris].mean(axis=1) - (head[0] + head[1]) / 2) / (head[1] - head[0])
    face = (np.abs(at[:, 0]) < 0.3) & (at[:, 1] < 0.1) & (at[:, 2] > 0) & (at[:, 2] < 0.4)
    return v, np.concatenate(normals), tris[~face], head


def colour(pack):
    """The hair's flat colour, from the model's linear factor."""
    for name, p, _ in primitives(pack):
        if not name.startswith((HEAD, *FACE)):
            factor = pack.json["materials"][p["material"]].get("pbrMetallicRoughness", {})
            linear = np.array(factor.get("baseColorFactor", (0.5, 0.5, 0.5, 1))[:3])
            return tuple(int(c) for c in np.round(255 * linear ** (1 / 2.2)))


def main():
    out = pathlib.Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    listed, credits, files = [], [], ["plugin.json", "hair.json", "CREDITS.md"]
    for source in sys.argv[2:]:
        pack = Pack(pathlib.Path(source))
        about = pack.json["asset"]["extras"]
        if not about["license"].startswith("CC-BY-4.0"):
            sys.exit(f"{source}: not CC BY 4.0")
        title, author = about["title"], about["author"].split(" (")[0]
        ident = f"{author}_{title}".lower().replace(" ", "_")
        v, n, tris, (low, high) = hairstyle(pack)
        uv = np.zeros((len(v), 2))
        image = Image.new("RGB", (4, 4), colour(pack))
        blob = b"PHAI" + struct.pack("<II", len(v), len(tris))
        blob += ((v - (low + high) / 2) / (high - low)).astype("<f4").tobytes()
        blob += n.astype("<f4").tobytes() + uv.astype("<f4").tobytes() + tris.astype("<i4").tobytes()
        (out / f"{ident}.bin").write_bytes(blob)
        image.save(out / f"{ident}.jpg", quality=95)
        render([("hair", v, n, uv, tris, None, image)], 256, yaw=0.55).save(out / f"{ident}.png")
        listed.append({"id": ident, "name": title, "by": author, "licence": "CC BY 4.0", "url": about["source"]})
        credits.append(f"- \"{title}\" by {author}, {about['source']}")
        files += [f"{ident}.bin", f"{ident}.jpg", f"{ident}.png"]
        print("hair", ident, len(tris), "triangles")
    (out / "hair.json").write_text(json.dumps(listed, indent=1))
    (out / "CREDITS.md").write_text(
        "# Credits\n\nHairstyles licensed under CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/).\n"
        "Changes: head, face and the cap behind it removed, one mesh in head-relative units, flat colour.\n\n" + "\n".join(credits) + "\n")
    manifest = {"id": "advanced-models", "version": VERSION, "name": "Advanced model pack",
                "summary": f"{len(listed)} more hairstyles for the 3D figures, by neutralize (CC BY 4.0)",
                "licence": "CC-BY-4.0", "engine": "model_pack", "files": files, "actions": []}
    (out / "plugin.json").write_text(json.dumps(manifest, indent=2) + "\n")
    with zipfile.ZipFile(f"{out}.zip", "w", zipfile.ZIP_DEFLATED) as z:
        for name in files:
            z.write(out / name, name)


if __name__ == "__main__":
    main()
