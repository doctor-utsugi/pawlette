#!/usr/bin/env bash
# Builds the Rust extension (native/) for Linux, Android arm64 and (with mingw-w64 and the
# x86_64-pc-windows-gnu target installed) Windows, and puts the libraries where
# pawlette.gdextension expects them; CI builds Windows on its own with MSVC. Release on both: the
# geometry is the hot path, and a debug build of it is far too slow to judge.
set -euo pipefail
cd "$(dirname "$0")/native"
export RUSTUP_TOOLCHAIN=stable
export ANDROID_NDK_HOME=${ANDROID_NDK_HOME:-$HOME/Android/Sdk/ndk/27.3.13750724}
# Builder's paths out of the libraries: they are shipped to others.
export RUSTFLAGS="--remap-path-prefix=${CARGO_HOME:-$HOME/.cargo}=/cargo --remap-path-prefix=${RUSTUP_HOME:-$HOME/.rustup}=/rustup --remap-path-prefix=$PWD=/native"
export CFLAGS="-ffile-prefix-map=${CARGO_HOME:-$HOME/.cargo}=/cargo -ffile-prefix-map=$PWD=/native"
cargo build --release
cargo ndk -t arm64-v8a --platform 26 build --release
mkdir -p ../bin
strip --strip-all -o ../bin/libpawlette_core.linux.x86_64.so target/release/libpawlette_core.so
# Symbols and debug info out: the APK would carry them otherwise.
"$ANDROID_NDK_HOME"/toolchains/llvm/prebuilt/*/bin/llvm-strip --strip-all \
	-o ../bin/libpawlette_core.android.arm64.so target/aarch64-linux-android/release/libpawlette_core.so
# Windows, cross-built: without it bin/ keeps an old DLL and a local Windows export
# misses whatever the extension gained since.
if command -v x86_64-w64-mingw32-gcc >/dev/null && rustup target list --installed | grep -q x86_64-pc-windows-gnu; then
	cargo build --release --target x86_64-pc-windows-gnu
	x86_64-w64-mingw32-strip --strip-all -o ../bin/pawlette_core.windows.x86_64.dll target/x86_64-pc-windows-gnu/release/pawlette_core.dll
else
	echo "Windows DLL not rebuilt: needs mingw-w64 and 'rustup target add x86_64-pc-windows-gnu'" >&2
fi
