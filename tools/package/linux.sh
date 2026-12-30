#!/bin/sh
# Packs an exported Linux build as .tar.gz, .deb and, where APPIMAGETOOL names it, AppImage.
# Usage: tools/package/linux.sh <export folder> <version> <output folder> [x86_64|arm64]
set -eu
root="$(cd "$(dirname "$0")/../.." && pwd)"
from="$(cd "$1" && pwd)"
version="$2"
mkdir -p "$3"
out="$(cd "$3" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
arch="${4:-x86_64}"
case "$arch" in arm64) deb=arm64 appimage=aarch64 ;; *) deb=amd64 appimage=x86_64 ;; esac
name="pawlette-$version-linux-$arch"

mkdir -p "$work/$name"
cp "$from"/* "$work/$name/"
tar -C "$work" --owner=0 --group=0 -czf "$out/$name.tar.gz" "$name"

# $1: a root to fill with the app under opt/, its launcher, desktop entry and icon.
lay_out() {
	mkdir -p "$1/opt/pawlette" "$1/usr/bin" "$1/usr/share/applications" "$1/usr/share/icons/hicolor/scalable/apps"
	cp "$from"/* "$1/opt/pawlette/"
	ln -s "../../opt/pawlette/pawlette.$arch" "$1/usr/bin/pawlette"
	cp "$root/tools/package/pawlette.desktop" "$1/usr/share/applications/"
	cp "$root/icons/pawlette.svg" "$1/usr/share/icons/hicolor/scalable/apps/"
	mkdir -p "$1/usr/share/mime/packages" "$1/usr/share/thumbnailers" "$1/usr/share/icons/hicolor/scalable/mimetypes"
	cp "$root/tools/package/pawlette-file.svg" "$1/usr/share/icons/hicolor/scalable/mimetypes/pawlette-drawing.svg"
	cp "$root/tools/package/pawlette-moodboard-file.svg" "$1/usr/share/icons/hicolor/scalable/mimetypes/pawlette-moodboard.svg"
	cp "$root/tools/package/pawlette-mime.xml" "$1/usr/share/mime/packages/pawlette.xml"
	cp "$root/tools/package/pawlette.thumbnailer" "$1/usr/share/thumbnailers/"
	cp "$root/tools/package/pawlette-thumbnailer" "$1/usr/bin/"
	mkdir -p "$1/usr/share/pawlette" "$1/usr/share/metainfo"
	cp "$root/tools/package/pawlette.appdata.xml" "$1/usr/share/metainfo/"  # what software centres show
	cp "$root/tools/package/pawlette-badge.png" "$1/usr/share/pawlette/"
}

lay_out "$work/deb"
mkdir "$work/deb/DEBIAN"
cat > "$work/deb/DEBIAN/control" <<EOF
Package: pawlette
Version: $version
Architecture: $deb
Maintainer: Doctor Utsugi <doctor.utsugi@protonmail.com>
Installed-Size: $(du -sk "$work/deb/opt" | cut -f1)
Depends: libc6, python3, python3-pil, libx11-6, libxcursor1, libxinerama1, libxrandr2, libxi6, libgl1
Section: graphics
Priority: optional
Homepage: https://pawlette.art
Description: Drawing app for illustration, comics and animation
EOF
chmod -R u+w,go-w,a+rX "$work/deb"
dpkg-deb --root-owner-group --build "$work/deb" "$out/pawlette_${version}_${deb}.deb" >/dev/null

if [ -n "${APPIMAGETOOL:-}" ]; then
	lay_out "$work/AppDir"
	cp "$root/tools/package/pawlette.desktop" "$work/AppDir/"
	cp "$root/icons/pawlette.svg" "$work/AppDir/"
	cp "$root/icons/icon.png" "$work/AppDir/.DirIcon"  # a PNG: appimagetool is to refuse the SVG
	ln -s usr/bin/pawlette "$work/AppDir/AppRun"
	ARCH=$appimage "$APPIMAGETOOL" --appimage-extract-and-run "$work/AppDir" "$out/$name.AppImage"
fi
