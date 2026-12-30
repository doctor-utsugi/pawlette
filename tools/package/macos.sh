#!/usr/bin/env bash
# Builds the macOS disk image (Apple silicon and Intel in one) of this checkout into dist/. What it
# downloads stays in the folder it is given, for the next time.
# Usage: tools/package/macos.sh <downloads folder>
set -euo pipefail
mkdir -p "$1"
kept="$(cd "$1" && pwd)"
cd "$(dirname "$0")/../.."
godot_version=$(sed -n 's/^ *GODOT_VERSION: *//p' .github/workflows/build.yml)
ncnn_version=20261020
moltenvk_version=1.4.2

# fetch <url> <folder>: unpacks an archive into its own folder of the downloads, once
fetch() {
	local to="$kept/$2"
	[ -d "$to" ] && return
	rm -rf "$to.new"
	mkdir -p "$to.new"
	curl -sSfL --retry 3 -o "$to.archive" "$1"
	case "$1" in *.tar) tar xf "$to.archive" -C "$to.new";; *) unzip -q "$to.archive" -d "$to.new";; esac
	rm "$to.archive"
	mv "$to.new" "$to"
}

# ncnn runs the image models on the GPU, through Vulkan and so MoltenVK
export NCNN_DIR="$kept/ncnn-$ncnn_version"
fetch "https://github.com/Tencent/ncnn/releases/download/$ncnn_version/ncnn-$ncnn_version-macos-vulkan.zip" "ncnn-$ncnn_version"
fetch "https://github.com/KhronosGroup/MoltenVK/releases/download/v$moltenvk_version/MoltenVK-macos.tar" "moltenvk-$moltenvk_version"
cp "$kept/moltenvk-$moltenvk_version/MoltenVK/MoltenVK/static/MoltenVK.xcframework/macos-arm64_x86_64/libMoltenVK.a" "$NCNN_DIR/"

(
	cd native
	# the builder's paths out of the library: it is shipped to others
	export RUSTFLAGS="--remap-path-prefix=${CARGO_HOME:-$HOME/.cargo}=/cargo --remap-path-prefix=${RUSTUP_HOME:-$HOME/.rustup}=/rustup --remap-path-prefix=$PWD=/native"
	export CFLAGS="-ffile-prefix-map=${CARGO_HOME:-$HOME/.cargo}=/cargo -ffile-prefix-map=$PWD=/native"
	export CXXFLAGS="$CFLAGS"
	cargo build --release --target aarch64-apple-darwin
	cargo build --release --target x86_64-apple-darwin
	mkdir -p ../bin
	lipo -create -output ../bin/libpawlette_core.macos.dylib \
		target/aarch64-apple-darwin/release/libpawlette_core.dylib \
		target/x86_64-apple-darwin/release/libpawlette_core.dylib
	install_name_tool -id @rpath/libpawlette_core.macos.dylib ../bin/libpawlette_core.macos.dylib  # it was the build folder's path
)

godot_url="https://github.com/godotengine/godot/releases/download/$godot_version-stable/Godot_v$godot_version-stable"
fetch "${godot_url}_macos.universal.zip" "godot-$godot_version"
templates="$HOME/Library/Application Support/Godot/export_templates/$godot_version.stable"
if [ ! -s "$templates/macos.zip" ]; then
	fetch "${godot_url}_export_templates.tpz" "templates-$godot_version"
	mkdir -p "$templates"
	cp "$kept/templates-$godot_version/templates/"* "$templates/"
	rm -r "$kept/templates-$godot_version"
fi

godot="$kept/godot-$godot_version/Godot.app/Contents/MacOS/Godot"
rm -rf build/macos image
mkdir -p build/macos dist
"$godot" --headless --path . --import || true
"$godot" --headless --path . --export-release "macOS" build/macos/Pawlette.zip
test -s build/macos/Pawlette.zip

version=$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)
ditto -x -k build/macos/Pawlette.zip image
cp tools/package/pawlette-file.icns image/Pawlette.app/Contents/Resources/  # the .paw icon Info.plist names
cp tools/package/pawlette-moodboard-file.icns image/Pawlette.app/Contents/Resources/  # and the .moo one
codesign --force --deep -s - image/Pawlette.app  # the bundle changed: signed again, ad hoc as Godot did
ln -s /Applications image/Applications
lipo -info image/Pawlette.app/Contents/MacOS/*
for i in 1 2 3 4 5; do  # hdiutil now and then answers "Resource busy"
	hdiutil create -volname Pawlette -srcfolder image -ov -format UDZO "dist/pawlette-$version-macos-universal.dmg" && break
	[ $i = 5 ] && exit 1
	sleep 10
done
