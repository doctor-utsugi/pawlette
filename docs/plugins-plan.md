# Pawlette plugins: design plan

Status: proposal, nothing implemented.

## Decisions

- A plugin holds only data: a manifest plus files (ONNX model, brushes, colour sets,
  materials). The app ships the engines that use them. Since no downloaded code runs, the same
  package works on tablet, phone and desktop. A new kind of behaviour needs an app update.
- Upscale and clean is bundled in the app. It is installed from the start and can be removed.
- The catalog and the files live in a public GitHub repository, `pawlette-plugins`. The catalog
  is signed with a key that is kept off GitHub.

## Repository

```
pawlette-plugins/
  catalog.json          id, version, name, summary, size, licence, min_app, files[{url, size, sha256}]
  catalog.sig           RSA signature of catalog.json, checked with the public key in the app
  plugins/<id>/         plugin.json, LICENSE, preview image, README
  docs/writing-plugins.md
  tools/                build the catalog, hash, sign, check a plugin
```

- The app reads `catalog.json` over `raw.githubusercontent.com`. No GitHub API and no token.
- Model files are release assets, not committed to git. GitHub allows up to 2 GiB per asset.
- The repository has to be public: a private one would need a token inside the app.

## Package

```json
{
  "id": "upscale-anime", "version": 1, "min_app": "1.0",
  "name": "Upscale and clean", "licence": "BSD-3-Clause",
  "engine": "tiled_image",
  "model": {"file": "model.onnx", "scale": 4, "tile": 192, "overlap": 12},
  "actions": [
    {"id": "clean", "name": "Clean the picture", "icon": "sparkles",
     "params": {"out_scale": 1}, "slots": ["menu:PLUGINS", "toolbar"]},
    {"id": "upscale", "name": "Upscale 2x", "icon": "scaling",
     "params": {"out_scale": 2}, "slots": ["menu:PLUGINS", "toolbar", "export"]}
  ]
}
```

## Files

| File | Job |
|---|---|
| `plugins.gd` | Registry: reads bundled and installed plugins, merges their actions, runs them |
| `plugin_store.gd` | Catalog, signature, download with progress and cancel, hash, install, delete, update |
| `plugins_panel.gd` | The Plugins screen |
| `engine_tiled_image.gd`, `native/src/tiles.rs` | Image to image by overlapping tiles, on a thread, progress and cancel |

Installed plugins live in `user://plugins/<id>/`. Downloads go to a temporary folder, are
hash-checked and then renamed into place.

## Hooks

| Slot | Where it shows |
|---|---|
| `menu:PLUGINS` | The new menu section (tablet menu and desktop menu bar) |
| `toolbar` | Offered in the toolbar, command bar and quick access editors; never forced into them |
| `export` | An option in the Export panel |
| `import` | An offer after importing a picture |
| `tool` | Later: a canvas tool (tap to select) |

Plugin actions are named `plugin:<id>/<action>`. `_run_action` hands them to the registry.
The `ACTIONS` and `TOOLBAR_ITEMS` constants are read today from six files; those reads become
functions that add the plugin entries. A removed plugin's actions stay in the settings and are
skipped when drawing the bars, so installing it again brings them back.

## Documentation

| Where | What it covers |
|---|---|
| `pawlette-plugins/docs/writing-plugins.md` | Writing a plugin: manifest fields, engines and their parameters, slots, converting a model, trying it from a local folder, licences, publishing by pull request |
| `pawlette/docs/plugin-system.md` | Extending the app: adding an engine or a slot, how the registry and the store work |

Both are written together with the code, and each phase below updates them. The app can load a
plugin from a local folder, so an author can try one before publishing it.

## Screen

Menu > PLUGINS > Manage plugins. Two tabs, Installed and Browse. One card per plugin: name,
summary, size, licence, and Download / progress with Cancel / Update / Delete. Full screen and
one column on a phone, a centred panel on a tablet and desktop.

## Upscale and clean

- Candidate: Real-ESRGAN `realesr-animevideov3` (compact, about 2.5 MB, BSD-3), converted once
  to ONNX by a script in `tools/`.
- Result is always a new layer or an exported file; the source is untouched.
- Alpha is scaled apart: the model only sees RGB.
- Cost estimate (not measured): 15 to 40 s per input megapixel on the tablet with `tract`,
  so several minutes for A4 at 300 dpi.

## Phases

0. Measure the model on the tablet with `tract` (decides engine and limits).
1. Registry and hooks, with the bundled plugin's actions showing.
2. Tiled engine, upscale and clean working.
3. Plugins screen and local delete.
4. `pawlette-plugins` repository with its signed catalog, download and update, authoring guide.

## Later plugins

Tap to select (MobileSAM), light with volume for shading assist (Depth Anything V2 Small),
line extraction, brush and material packs, 3D props.
