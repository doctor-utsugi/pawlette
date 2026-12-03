# Pawlette

A drawing app for pen tablets, after Clip Studio Paint's vector ink: every
stroke stays editable (width, colour, smoothing, moving, an eraser that cuts
back to the nearest crossing), on layers, with brushes that answer pressure
through editable pressure curves. Android first; the same project builds for
Linux, Windows and macOS.

Godot 4.7 draws the UI and the ink; the vector geometry is a Rust extension
(`native/`). On Android the pen and the fingers reach the canvas through the
app's own channel (`android/build/src/.../PenChannel.java`), not through
Godot's input, which drops batched stylus samples and sends no finger drags
during a pinch.

## Building

Pawlette is paid software whose source code you may build for your own use
(see `LICENSE`). Only the desktop builds are documented and supported here:

```
cd native && cargo build --release      # the Rust extension (Rust stable)
cp target/release/libdigicanva_core.so ../bin/libdigicanva_core.linux.x86_64.so
godot --headless --path . --export-release Linux build/pawlette.x86_64
```

Windows and macOS are built the same way with the "Windows Desktop" and
"macOS" export presets; `.github/workflows/desktop.yml` shows each step.

## Files

Drawings are kept in Pawlette's own format, `.can`: a zip holding
`mimetype` (`application/x-digicanva`), a readable `manifest.json` (each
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

Pawlette is proprietary: (c) 2026 Doctor Utsugi, all rights reserved. The
source is public so you can read it and build it for yourself, as the
`LICENSE` describes; distributing builds is not allowed.

The components it is built on keep their own licences; see
`THIRD_PARTY_NOTICES.md`. The interface's icons are
[Lucide](https://lucide.dev) (ISC), kept as SVG in `art/lucide/` and rendered
by `art/make-ui-icons.sh`. The app icon and splash are drawn from the logo,
`icons/pawlette.svg`.
