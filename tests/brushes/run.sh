#!/bin/sh
# The brush regression suite: paints every built-in brush (render.gd), then compares each with
# the baseline (check.py). Needs a display, not --headless: the baseline is taken under Xvfb
# (DISPLAY of an `Xvfb :77 -screen 0 1920x1200x24`), whose llvmpipe a GPU does not match.
#   tests/brushes/run.sh [--update | --csp] [brush title ...]
# GODOT names the editor binary (default: godot); OUT the folder for the paintings.
set -e
cd "$(dirname "$0")/../.."
GODOT=${GODOT:-godot}
OUT=${OUT:-/tmp/brush_suite}
MODE=""
case "$1" in --update|--csp) MODE=$1; shift ;; esac
rm -rf "$OUT"
HOME_DIR=$(mktemp -d)  # the app's defaults, never this machine's saved settings
XDG_DATA_HOME=$HOME_DIR/data XDG_CONFIG_HOME=$HOME_DIR/config "$GODOT" --path . --resolution 1600x1000 --position -4000,-4000 --disable-vsync \
	--script tests/brushes/render.gd -- "$OUT" "$@" 2>&1 | grep -E "SCRIPT ERROR" || true
rm -rf "$HOME_DIR"
if [ $# -gt 0 ]; then
	ONLY=$(printf '%s,' "$@")
	exec python3 tests/brushes/check.py "$OUT" $MODE --only "${ONLY%,}"
fi
exec python3 tests/brushes/check.py "$OUT" $MODE
