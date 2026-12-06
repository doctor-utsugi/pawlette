#!/usr/bin/env python3
"""Hairstyles from Quaternius' CC0 "Universal Base Characters" (free version), into figures/hair.

    python -I tools/figures/convert_quaternius.py "Universal Base Characters[Standard]"

The hairs are skinned to the head bone of the pack's base figure, so both share one bind-pose space:
the figure's head box sizes them, as for the other styles. Needs numpy and Pillow.
"""
import json
import pathlib
import struct
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from convert_styloo import TYPES, WIDTHS, render  # noqa: E402
from make_figures import OUT  # noqa: E402

# The pack's textures are grey, made to be tinted; Pawlette shows a hair's texture as it is.
HAIR = (("quaternius_parted", "Short parted", "Hair_SimpleParted", (92, 62, 40)),
        ("quaternius_buzzed", "Buzz cut", "Hair_Buzzed", (48, 38, 32)),
        ("quaternius_buns", "Messy bun", "Hair_Buns", (150, 104, 62)),
        ("quaternius_long", "Long with fringe", "Hair_Long", (60, 44, 36)))
TEXTURE = 512


class Gltf:
    def __init__(self, path):
        self.dir = path.parent
        self.json = json.loads(path.read_text())
        self.bin = (self.dir / self.json["buffers"][0]["uri"]).read_bytes()

    def read(self, i):
        a = self.json["accessors"][i]
        v = self.json["bufferViews"][a["bufferView"]]
        width, kind = WIDTHS[a["type"]], np.dtype(TYPES[a["componentType"]])
        start = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        step = v.get("byteStride", width * kind.itemsize)
        return np.stack([np.frombuffer(self.bin, kind, width, start + k * step) for k in range(a["count"])])

    def image(self, material, tint):
        texture = self.json["materials"][material]["pbrMetallicRoughness"]["baseColorTexture"]["index"]
        uri = self.json["images"][self.json["textures"][texture]["source"]]["uri"]
        grey = np.asarray(Image.open(self.dir / uri).convert("L"), float) / 255
        image = Image.fromarray(np.clip(grey[..., None] * np.array(tint) * 1.6, 0, 255).astype(np.uint8))
        image.thumbnail((TEXTURE, TEXTURE), Image.LANCZOS)
        return image


def head_box(body):
    """The base figure's skin round its head bone, as hair.gd measures a head."""
    joints = [body.json["nodes"][j]["name"] for j in body.json["skins"][0]["joints"]]
    head = joints.index("Head")
    points = []
    for mesh in body.json["meshes"]:
        for p in mesh["primitives"]:
            v = body.read(p["attributes"]["POSITION"]).astype(float)
            j = body.read(p["attributes"]["JOINTS_0"]).astype(int)
            w = body.read(p["attributes"]["WEIGHTS_0"]).astype(float)
            points.append(v[(w * (j == head)).sum(axis=1) > 0.5])
    points = np.concatenate(points)
    return (points.min(axis=0) + points.max(axis=0)) / 2, points.max(axis=0) - points.min(axis=0)


def main():
    root = pathlib.Path(sys.argv[1])
    centre, size = head_box(Gltf(root / "Base Characters/Godot - UE/Superhero_Male_FullBody.gltf"))
    folder = root / "Hairstyles/Rigged to Head Bone/glTF (Godot -Unreal)"
    listed = json.loads((OUT / "hair" / "hair.json").read_text())
    listed = [h for h in listed if not h["id"].startswith("quaternius_")]
    for ident, name, stem, tint in HAIR:
        g = Gltf(folder / f"{stem}.gltf")
        p = g.json["meshes"][0]["primitives"][0]
        v, n = g.read(p["attributes"]["POSITION"]).astype(float), g.read(p["attributes"]["NORMAL"]).astype(float)
        uv = g.read(p["attributes"]["TEXCOORD_0"]).astype(float)
        tris = g.read(p["indices"]).reshape(-1, 3).astype(int)
        image = g.image(p["material"], tint)
        blob = b"PHAI" + struct.pack("<II", len(v), len(tris))
        blob += ((v - centre) / size).astype("<f4").tobytes() + n.astype("<f4").tobytes() + uv.astype("<f4").tobytes()
        blob += tris.astype("<i4").tobytes()
        (OUT / "hair" / f"{ident}.bin").write_bytes(blob)
        image.save(OUT / "hair" / f"{ident}.jpg", quality=90)
        render([("hair", v, n, uv, tris, None, image)], 256, yaw=0.55).save(OUT / "hair" / f"{ident}.png")
        listed.append({"id": ident, "name": name, "by": "Quaternius"})
        print("hair", ident, len(tris), "triangles")
    (OUT / "hair" / "hair.json").write_text(json.dumps(listed, indent=1))


if __name__ == "__main__":
    main()
