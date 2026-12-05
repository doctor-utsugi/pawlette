#!/bin/sh
# Draws manual/img/fx-*.png offscreen (Xvfb), optimizes and imports them.
# Usage: tools/manual/make_pictures.sh [filters|adjust|blend|layers|tones|gradients|tools|brushes|settings]
set -e
cd "$(dirname "$0")/../.."
GODOT="${GODOT:-$HOME/Godot/Godot_v4.7.1-stable_linux.x86_64}"
data="$(mktemp -d)"
trap 'rm -rf "$data"' EXIT
env -u WAYLAND_DISPLAY XDG_DATA_HOME="$data" xvfb-run -a "$GODOT" --path . --display-driver x11 \
	--rendering-driver opengl3 --audio-driver Dummy --script tools/manual/make_pictures.gd -- "$@"
optipng -quiet -o2 manual/img/fx-*.png
"$GODOT" --headless --path . --import
