# The plugin system

A plugin is a manifest (`plugin.json`) and its files. The app has the engines that use them, so
one package works on every platform. Only the `script` engine runs code from the plugin. How to write a
plugin is in the plugin repository, `docs/writing-plugins.md`.

## Parts

| File | Job |
|---|---|
| `plugins.gd` | Reads bundled (`res://plugins_bundled`) and installed (`user://plugins`) plugins, checks manifests, deletes and restores |
| `plugin_store.gd` | Reads the catalog, checks its signature, downloads and installs; fetches icons and preview pictures |
| `plugins_panel.gd` | The Plugins page |
| `plugin_sheet.gd` | A catalog plugin's details before downloading: before and after, how to use it, the facts |
| `native/src/upscale.rs` | The `tiled_image` engine |
| `main.gd`, "Plugins" section | Hooks into menus and bars, runs actions, lays results |

## What the catalog adds

`tools/build_catalog.py` in the plugin repository copies each manifest's `how` (steps) and the
union of its actions' `slots` into its entry, and turns `preview` into file entries (url, size,
sha256) beside `files`, fetched like the icon and never installed. A download of the same version
as a bundled plugin does not stand for it; only a newer one does.

## Where a build looks for plugins

`plugins_bundled/source.cfg` names the catalog. Without it Browse has nothing to download, and
bundled plugins work as usual.

```ini
[catalog]
url="https://raw.githubusercontent.com/OWNER/pawlette-plugins/main/catalog.json"
```

`catalog.sig`, next to the catalog, is its RSA signature (PKCS#1 v1.5, SHA-256). The public
key is `plugins_bundled/catalog_key.pub`. The private key stays off the repository and off the
server.

## The bundled model

`plugins_bundled/upscale-anime/model.onnx` is built from Real-ESRGAN's release weights by
`tools/convert_realesrgan.py` of the plugin repository.

`plugins_bundled/line-art/model.onnx` is informative-drawings' line generator (MIT), the
`sk_model.pth` weights of ControlNet's lineart annotator, built by `tools/convert_lineart.py`.
It is the `line_art` engine: Extract line art reads the page with it when it is switched on.

## Installing from a zip

Plugins > From zip takes a zip with `plugin.json` at its root or in one folder. Only the files
the manifest names are unpacked. Zips are not signed, so install only ones you trust.

## The pose library

The `pose_library` engine has no actions. Its files sit in one folder: `models.json`, the
poses, animations, props and thumbnails, and one `.glb` and `.png` per figure.

The app's own figures and poses are in `figures/`, with ids that start with `free_`, and are
listed together with the library's. `tools/figures/make_figures.py` builds them from
MakeHuman's CC0 data. `tools/figures/make_props.py` models the app's own objects.

## Model packs

The `model_pack` engine has no actions either. Any number can be installed, and each adds to
what the app ships: `models.json` with a `.glb` and `.png` per figure, and `hair.json` with a
`.bin`, `.jpg` and `.png` per hairstyle, and `props.json` with `props.bin` and
`props_thumbs.bin` for objects. An entry with a `licence` is credited where it is picked.
`tools/figures/convert_hair.py` builds the hair of the advanced pack, and
`tools/figures/make_pack.py` then moves the app's extra figures and hairstyles into it.

## Brush packs

The `brush_pack` engine has no actions either. It ships `brushes.json`,
`{"group": "Nature", "brushes": [...]}`, and the tip PNGs. Each brush takes the keys of
`Brush.to_dict` plus `tip_png`, the name of one of the pack's files: white with alpha, square,
256 px at most. The group becomes a tab in the brush list (12 characters at most, 100 brushes
per pack), and a brush whose title is already taken is skipped. Switching the plugin off
removes its tab.

## Engines without a model of their own

`flats` fills every area closed by the lines with its own colour, on a layer under them;
`params.gap` is how much of a break in a line is closed. `matte` runs a segmentation model
(`model`: `file`, `tile` for its square side, `mean`, `std`) and clears what it calls
background.

`local_ai` works on the selection; every action has `"input": "selection"` and a `kind`.

`"erase"` fills the selection from its surroundings on the device (`native/src/inpaint.rs`). It
needs `model.file`, an ONNX network taking `1x4x512x512` (`known - 0.5`, then RGB in -1..1
zeroed where unknown) and returning `1x3x512x512` in -1..1.

## Repositories the user adds

`plugin_sources.gd` keeps them in `user://plugin_sources.cfg` (address and token). Their plugins
are not signed. Files are always read from the repository itself, never from an address the
manifest gives, so the token goes to that server only, and redirects are refused with one.

`script` plugins run a GDScript of their own (`_run_script` in `main.gd`). The code runs only
while its SHA-256 is the one agreed to, in `user://plugins/trusted.json`: those of the app's
signed catalog are trusted as they are installed, the rest when the user agrees.

With `"settings": true` the Plugins window shows a Settings button, and `setup(manifest, ui_scale)`
of the plugin's code returns the panel (signals `saved` and `closed`). `ready_to_run()` false
opens it before the first run. `"online": true` marks a plugin that sends the picture away.
Improve with AI is one of these (`ai-improve` in the plugin repository), none of it in the app.

## The palette engine

`palette` works out colours on the device from the colour in use, with no model and no files.
Its actions take no `input` (or `"input": "none"`) and these `params`, all optional: `count`
(2-16, 5), `harmony` (`analogous`, `complementary`, `triad`, `split` or `random`, the default),
`spread` in degrees (0-180, 30), `keep_base` (true: the first colour is the one in use) and
`seed` (the same seed gives the same colours; without one each run differs).
`Plugins.run_palette(params, base)` returns the colours.

## Panels

A manifest may add `panels`, at most 8, each `{"id", "title", "icon"?, "items"}` with 1-32
items:

| Kind | Fields |
|---|---|
| `action` | `action` (one of the plugin's own action ids), `label`? |
| `slider` | `key`, `label`, `min`, `max`, `step`, `default` |
| `toggle` | `key`, `label`, `default` (bool) |
| `choice` | `key`, `label`, `options` (strings), `default` (one of them) |
| `colors` | `from` (one of the plugin's own actions), `label`?; `palette` plugins only |

```json
"panels": [{"id": "random", "title": "Palette", "icon": "palette", "items": [
  {"kind": "slider", "key": "count", "label": "Colours", "min": 2, "max": 16, "step": 1, "default": 5},
  {"kind": "choice", "key": "harmony", "label": "Harmony", "options": ["analogous", "triad", "random"], "default": "random"},
  {"kind": "action", "action": "shuffle"},
  {"kind": "colors", "from": "shuffle"}]}]
```

- A widget's `key` is `[a-z_][a-z0-9_]*`, used by one widget only, and never `out_scale`, `model`
  or `prompt`.
- Values are kept in `settings.cfg`, section `plugin_settings`, key the plugin id
  (`Plugins.widget_values`).
- Before a run, `Plugins.merged_params` lays only the declared keys over the action's `params`,
  clamped to the widget's range and step again.
- `plugin_panel.gd` builds a panel's body. No plugin code runs in it.

## Switching off

A plugin switched off stays on disk but adds nothing: only `Plugins.enabled()` is hooked into
the app. The ids are kept in `user://plugins/disabled.json`.

## Hooks

An installed action is named `plugin:<id>/<action>`. `_load_plugins` adds it to `ACTIONS`, and
to `TOOLBAR_ITEMS` when its slots include `toolbar`, so keys, bars and quick access can hold
it. The `menu` slot puts it in Menu > PLUGINS and in the desktop's Plugins menu. A deleted
plugin's actions stay in the settings and are skipped, so installing it again brings them back.

## Adding a slot

Pick a name, read it in `_load_plugins` or where the surface is built, from
`plugins_installed[key]["action"]["slots"]`, and call `_run_action(key)`.

## Adding an engine

1. Add its name to `Plugins.ENGINES`. Older apps then refuse plugins that need it.
2. Check its part of the manifest in `Plugins.valid`. The manifest comes from outside.
3. Run it from `_run_plugin`, off the main thread, with progress and cancel.
4. Describe it in the plugin repository's guide.

## Measured cost of `tiled_image`

Real-ESRGAN compact, 192 px tiles, `tract`, on the project's test tablet: about 28 s per input
megapixel with 8 threads and 33 s with 4. The app uses half the cores.
