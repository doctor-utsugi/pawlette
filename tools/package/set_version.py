"""Gives a checkout the version it is built as: set_version.py 0.4.15-nightly.12"""

import re
import sys


def put(path, pattern, line):
    text = open(path, encoding="utf-8", newline="").read()
    text, found = re.subn(pattern, lambda m: line, text, flags=re.M)
    if found != 1:
        sys.exit(f"{path}: {found} lines match {pattern}, not 1")
    open(path, "w", encoding="utf-8", newline="").write(text)


version = sys.argv[1]
parts = re.fullmatch(r"(\d+(?:\.\d+)*)(?:-nightly\.(\d+))?", version)
if not parts:
    sys.exit(f"not a version: {version}")
base, run = parts.groups()
put("project.godot", r'^config/version=".*"', f'config/version="{version}"')
# macOS takes only numbers in a bundle's versions
name = 'application/name="Pawlette"'
put("export_presets.cfg", "^" + re.escape(name),
    f'{name}\napplication/short_version="{base}"\napplication/version="{base + "." + run if run else base}"')
