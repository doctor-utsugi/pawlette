#!/bin/sh
# Renders every icon and the splash screen from logo.png (the only file to
# edit; a fountain pen nib, from a Z-Image Turbo generation, cut to its
# rounded outline with a transparent outside): the desktop icon, Android's
# launcher icons (adaptive: the logo inside the safe zone on white, plus a
# monochrome one) and the boot splash.
set -e
cd "$(dirname "$0")"
out=../icons
mkdir -p "$out"
BG="#0c1060"  # the logo's navy outline; the splash and Android's own splash use it

magick logo.png -filter Lanczos -resize 512x512 "$out/icon.png"
magick logo.png -filter Lanczos -resize 192x192 "$out/icon_192.png"

# Adaptive icon: the launcher masks the 432 px layers to its shape and
# shows the middle 66%, so the logo sits inside that, on the outline's navy
# (on white, the launcher's shape showed as a white ring round it).
magick -size 432x432 xc:"rgba(0,0,0,0)" -colorspace sRGB \( logo.png -filter Lanczos -resize 280x280 \) -gravity center -composite \
	-depth 8 -define png:color-type=6 "$out/icon_foreground.png"
magick -size 432x432 xc:"$BG" -define png:color-type=2 "$out/icon_background.png"
# Monochrome (themed icons): the logo's dark parts (outline, nib, blue) as
# the shape, its white frame left out.
magick "$out/icon_foreground.png" \( +clone -alpha off -colorspace gray -negate -level 20%,60% \) \( -clone 0 -alpha extract \) \
	-delete 0 -compose multiply -composite \( +clone -fill white -colorize 100 \) +swap -alpha off -compose CopyOpacity -composite \
	-depth 8 -define png:color-type=6 "$out/icon_monochrome.png"

# The splash: the logo over the name, on the outline's navy.
magick -size 1024x1024 xc:"$BG" \( logo.png -filter Lanczos -resize 360x360 \) -gravity north -geometry +0+250 -composite \
	-font DejaVu-Sans-Bold -pointsize 84 -fill white -gravity north -annotate +0+650 "DigiCanva" "$out/splash.png"
echo "icons written to $out"
