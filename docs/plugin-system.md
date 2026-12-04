# The plugin system

A plugin is data: a manifest (`plugin.json`) and its files. The app has the engines that use
them, so no downloaded code runs and one package works on every platform. How to write a
plugin is in the plugin repository, `docs/writing-plugins.md`.

## Parts

| File | Job |
|---|---|
| `plugins.gd` | Reads bundled (`res://plugins_bundled`) and installed (`user://plugins`) plugins, checks manifests, deletes and restores |
| `plugin_store.gd` | Reads the catalog, checks its signature, downloads and installs |
| `plugins_panel.gd` | The Plugins page |
| `native/src/upscale.rs` | The `tiled_image` engine |
| `main.gd`, "Plugins" section | Hooks into menus and bars, runs actions, lays results |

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

## Installing from a zip

Plugins > From zip takes a zip with `plugin.json` at its root or in one folder. Only the files
the manifest names are unpacked. Zips are not signed, so install only ones you trust.

## The pose library

The `pose_library` engine has no actions. Its files sit in one folder: `models.json`, the
poses, animations, props and thumbnails, and one `.glb` and `.png` per figure.

The app's own figures and poses are in `figures/`, with ids that start with `free_`, and are
listed together with the library's. `tools/figures/make_figures.py` builds them from
MakeHuman's CC0 data.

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
