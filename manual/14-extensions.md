<!-- icon: sparkles -->
# Plugins

A plugin adds an action to the Plugins menu, or content to the 3D galleries.

## Using plugins {#plugins}

**Manage plugins...** browses, installs, switches off and deletes plugins. Their actions appear in the Plugins menu, and you can put them in the toolbar and quick access. **Upscale and clean** comes with Pawlette: it removes noise from a layer, or enlarges the page to twice its size. Zip files you install yourself are not signed, so only install ones you trust.

![The plugin catalogue](img/plugins.png)

A model pack adds figures, hairstyles or objects to the 3D galleries, alongside those included with Pawlette.

## Writing a plugin {#write-plugin}

A plugin is a folder with a manifest, `plugin.json`, and data files. It carries no code: you pick one of the engines Pawlette has and give it what the engine needs.

```
my-plugin/
  plugin.json
  icon.png
  model.onnx
  LICENSE
```

## The manifest {#plugin-manifest}

```
{
  "id": "my-plugin",
  "version": 1,
  "name": "My plugin",
  "summary": "One line about what it does",
  "licence": "BSD-3-Clause",
  "engine": "tiled_image",
  "icon": "icon.png",
  "model": {"file": "model.onnx", "scale": 4, "tile": 192, "overlap": 8},
  "files": ["plugin.json", "icon.png", "model.onnx", "LICENSE"],
  "actions": [
    {"id": "clean", "name": "Clean the picture", "icon": "sparkles",
     "input": "layer", "params": {"out_scale": 1},
     "slots": ["menu", "toolbar"]}
  ]
}
```

| Field | Rule |
|---|---|
| id | Lowercase letters, digits and hyphens. The folder has the same name |
| version | A whole number. Raise it to offer an update |
| files | Every file of the plugin, by plain name, no subfolders |
| icon | Optional: a square PNG from your files, 256 px a side |
| actions, input | "layer": the current layer, the result goes on a new layer. "page": the whole picture, saved as a PNG |
| actions, icon | The name of an icon in the app. Unknown names show a sparkle |
| actions, slots | "menu" (the Plugins menu), "toolbar" (offered when you edit bars and quick access) |

## Engines {#plugin-engines}

| Engine | What it does |
|---|---|
| tiled_image | Runs a model that takes a picture and gives a picture, in tiles |
| matte | Runs a model that finds the subject, and clears the background |
| flats | Fills each area of the line art with its own colour. No model |
| cloud_image | Sends the picture and a prompt to an image service with the user's own key. No model |
| model_pack | Adds figures, hairstyles or objects to 3D. No actions |

**tiled_image** needs `model.file` (ONNX, input 1x3xTxT floats from 0 to 1, output enlarged by `scale`), `model.tile` (T, from 32 to 1024), `model.overlap` (pixels of context on each side that are thrown away) and `model.scale`. `params.out_scale` is how much the result is enlarged, and has to divide `scale`. Transparency does not go through the model.

**matte** needs `model.file`, `model.tile` (the side of the square the model takes) and `model.mean` and `model.std`, three numbers each, to normalise the picture. The first output is read as the mask.

**flats** takes `params.gap`: how wide a break in a line is still closed, in pixels.

**cloud_image** takes `params.prompt`, and `providers.gemini.model` or `providers.openai.model` to suggest a model. The services' addresses are fixed in the app, so a plugin cannot send a key anywhere else.

**model_pack** carries `models.json` with a .glb and a .png per figure, `hair.json` with a .bin, a .jpg and a .png per hairstyle, or `props.json` with `props.bin` and `props_thumbs.bin`.

The app runs ONNX with tract, which does not support every operator, so try your model in the app before publishing. It takes at most 12 megapixels from a layer and 9 from a whole page.

## Trying and publishing {#plugin-publish}

On a computer, open **Manage plugins...**, choose **From folder** and pick your plugin's folder. Errors are written to the log with the PENPLUGIN prefix.

Include the licence of the model's weights along with the licence for its code. Plugins whose weights forbid commercial use are not accepted, because the mobile versions of the app are sold.

To publish, open a pull request on the pawlette-plugins repository adding your folder under `plugins/`, without the .onnx file, and state where the model can be fetched and how it was converted. A maintainer uploads the model, then signs the catalogue. The app refuses a catalogue that is not signed with the project's key.
