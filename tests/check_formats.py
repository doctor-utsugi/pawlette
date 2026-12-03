#!/usr/bin/env python3
"""Opens what tests/run.gd exported with another program's reader (Pillow),
to be sure the files are readable outside Pawlette:

    godot --headless --path . -s tests/run.gd   # writes user://exports/test.psd
    tests/check_formats.py
"""
import sys
from pathlib import Path

from PIL import Image

user = Path.home() / ".local/share/godot/app_userdata/DigiCanva"
psd = Image.open(user / "exports/test.psd")
ok = psd.format == "PSD" and psd.size == (8, 6) and getattr(psd, "n_frames", 1) >= 2
print(("PASS" if ok else "FAIL") + f"  PSD opens: {psd.format} {psd.size}, {getattr(psd, 'n_frames', 1)} frames (layers)")
sys.exit(0 if ok else 1)
