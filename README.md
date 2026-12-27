# Pawlette

A drawing app for pen tablets with editable vector ink. Every stroke stays
editable (width, colour, smoothing, moving, and an eraser that cuts back to
the nearest crossing) on layers, with brushes that respond to pressure
through editable pressure curves. Built first for Android, the same project
also builds for Linux, Windows and macOS.

Godot 4.7 draws the UI and the ink; the vector geometry is a Rust extension
(`native/`). On Android the pen and the fingers reach the canvas through the
app's own channel (`android/build/src/.../PenChannel.java`), not through
Godot's input, which drops batched stylus samples and sends no finger drags
during a pinch.

## Building

Pawlette is free on Windows, macOS and Linux. The Android and Apple mobile
versions are paid and will be sold in their app stores. You can also build the
app yourself from the source (see `LICENSE`). Only the desktop builds are
documented and supported here:

```
cd native && cargo build --release      # the Rust extension (Rust stable)
cp target/release/libpawlette_core.so ../bin/libpawlette_core.linux.x86_64.so
godot --headless --path . --export-release Linux build/pawlette.x86_64
```

Windows and macOS are built the same way with the "Windows Desktop" and
"macOS" export presets; `.github/workflows/build.yml` shows each step.

A nightly build of `main` is published as a
[prerelease](https://github.com/doctor-utsugi/pawlette/releases) on the days it
has something new. Settings > Files > Updates tells you about them.

## Files

Drawings are kept in Pawlette's own format, `.can`: a zip holding
`mimetype` (`application/x-pawlette`), a readable `manifest.json` (each
page's size and layers), the gallery's `thumbnail.png`, and `document.bin`,
the drawing whole. Drawings made before it stay `.dgc` (the same drawing as
a zstd-compressed Godot Variant) and open as before; see `document.gd`.

## Linux desktop

The project runs under Godot's X11 display driver (through XWayland on a
Wayland desktop). X11 has one fault there, the window changing size without
the root viewport following, which `main.gd`'s `_process` corrects each frame.
Godot's Wayland driver resizes cleanly, but how it carries a pen tablet's
pressure and tilt has not been checked with a real tablet on the desktop. To
try it, start with `--display-driver wayland`; every desktop stroke logs what
the pen sent (`PENDESK`: pressure range, tilt, eraser, driver).

## Testing

```
godot --headless --path . -s tests/run.gd   # geometry, files, brushes, curves
```

## Licence

Pawlette is free software under the GNU General Public License, version 3 (see
`LICENSE`). You can use, study, change and share it, including forks. If you
distribute it or a changed version, whether free or paid, you must publish its
source under the same licence.

Copyright (c) 2026 Doctor Utsugi. As the copyright holder, Doctor Utsugi also
publishes Pawlette on other terms, including the paid Android and Apple mobile
versions in app stores.

The name "Pawlette" and its logo are not covered by the GPL. Forks must use
their own name and logo and must not present themselves as Pawlette. To send a
contribution, see `CONTRIBUTING.md`.

The components it is built on keep their own licences; see
`THIRD_PARTY_NOTICES.md`. The interface's icons are
[Lucide](https://lucide.dev) (ISC), kept as SVG in `art/lucide/` and rendered
by `art/make-ui-icons.sh`. The app icon and splash are drawn from the logo,
`icons/pawlette.svg`.
