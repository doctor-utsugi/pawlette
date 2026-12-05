#!/usr/bin/env python3
"""Moves the extra chibis and hairstyles out of figures/ into the advanced pack.

    python -I tools/figures/make_pack.py PACK_DIR

Run after convert_styloo.py and convert_hair.py. The app keeps the first chibi and a few common
hairstyles; the pack (PACK_DIR and PACK_DIR.zip) carries the rest.
"""
import json
import pathlib
import shutil
import sys
import zipfile

FIGURES = pathlib.Path(__file__).resolve().parents[2] / "figures"
CHIBIS = ("merchant", "archer", "student", "knight")
HAIR = ("styloo_loose", "styloo_loose_fair", "styloo_tail")


def main():
    pack = pathlib.Path(sys.argv[1])
    manifest = json.loads((pack / "plugin.json").read_text())
    models = [m for m in json.loads((FIGURES / "models.json").read_text())]
    kept, moved = [], []
    for m in models:
        stem = m["id"].removeprefix("free_chibi_")
        if m["id"].startswith("free_chibi_") and stem in CHIBIS:
            new = "chibi_" + stem
            for ext in ("glb", "png"):
                shutil.copy(FIGURES / f"{m['id']}.{ext}", pack / f"{new}.{ext}")
            moved.append({**m, "id": new})
        else:
            kept.append(m)
    (pack / "models.json").write_text(json.dumps(moved, indent=1))
    listed = json.loads((FIGURES / "hair" / "hair.json").read_text())
    own = [h for h in listed if h["id"] not in HAIR]
    extra = [h for h in listed if h["id"] in HAIR]
    for h in extra:
        for ext in ("bin", "jpg", "png"):
            shutil.copy(FIGURES / "hair" / f"{h['id']}.{ext}", pack / f"{h['id']}.{ext}")
    mine = json.loads((pack / "hair.json").read_text())
    (pack / "hair.json").write_text(json.dumps(extra + mine, indent=1))
    files = ["plugin.json", "models.json", "hair.json", "CREDITS.md"]
    files += sorted(p.name for p in pack.iterdir() if p.suffix in (".glb", ".bin", ".jpg", ".png"))
    manifest["files"] = list(dict.fromkeys(files))
    manifest["summary"] = f"{len(moved)} more figures and {len(extra) + len(mine)} more hairstyles for the 3D figures"
    (pack / "plugin.json").write_text(json.dumps(manifest, indent=2) + "\n")
    credits = pack / "CREDITS.md"
    credits.write_text(credits.read_text() + "\nChibi figures and hairstyles by styloo, CC0: https://styloo.itch.io/chibi\n")
    with zipfile.ZipFile(f"{pack}.zip", "w", zipfile.ZIP_DEFLATED) as z:
        for name in manifest["files"]:
            z.write(pack / name, name)
    (FIGURES / "models.json").write_text(json.dumps(kept, indent=1))
    (FIGURES / "hair" / "hair.json").write_text(json.dumps(own, indent=1))
    for m in models:
        if m not in kept:
            for ext in ("glb", "glb.import", "png", "png.import"):
                (FIGURES / f"{m['id']}.{ext}").unlink(missing_ok=True)
    for h in extra:
        for ext in ("bin", "jpg", "png", "jpg.import", "png.import"):
            (FIGURES / "hair" / f"{h['id']}.{ext}").unlink(missing_ok=True)
    print(f"app keeps {len(kept)} figures and {len(own)} hairstyles; pack has {len(moved)} figures and {len(extra) + len(mine)} hairstyles")


if __name__ == "__main__":
    main()
