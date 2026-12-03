#!/bin/sh
# The interface's icons: Lucide (ISC licence, lucide.dev), one SVG per icon
# in art/lucide, rendered white at 96 px (4x their 24 px grid) so the theme
# can tint them by state and they stay sharp from phone to desktop density.
set -e
cd "$(dirname "$0")"
out=../icons/ui
mkdir -p "$out"
for svg in lucide/*.svg; do
	name=$(basename "$svg" .svg)
	sed 's/currentColor/#ffffff/g' "$svg" | rsvg-convert -w 96 -h 96 -o "$out/$name.png"
	# Drawn at about a quarter of this: with mipmaps, or the shrink is jagged.
	# (A new icon's .import appears on Godot's first import: run this again then.)
	[ -f "$out/$name.png.import" ] && sed -i 's/^mipmaps\/generate=false/mipmaps\/generate=true/' "$out/$name.png.import"
done
echo "$(ls "$out"/*.png | wc -l) icons in $out"
