# Materials: what Pawlette lacks against CSP

Checked against docs/csp-materials-features.md. Clip Studio Assets (the online store, cloud sync,
catalogs, downloads) is out of scope: Pawlette fetches nothing from any server.

Already there: a Materials dock with Recent, Images, Patterns (built-in tiles), 3D (scenes) and
Brushes tabs, the user's own folders, find by name, keep the layer or the selection as a
material, add from an image file, delete, tap to use (images float to place, patterns tile on a new
layer, 3D adds to a pose layer, brushes import).

## Palette and management
- [x] Favourites (heart on a material) and a Favourites tab
- [x] Tags: default tags by type, the user's own tags, a tag row to filter by
- [x] Edit tags in batch (rename or delete a tag everywhere)
- [x] Sort by name, date added or how often used
- [x] Thumbnail size: large, small, or a list with names
- [x] Details: the picked material's picture, name, kind, tags, folder
- [x] Several picked at once (checkboxes): delete or move them together
- [x] Move a material to another folder (properties, or several picked)
- [x] Rename and delete folders (hold a folder tab)

## Material properties
- [x] Properties panel: name, favourite, tags, folder
- [x] Thumbnail from a file
- [x] Paste sizing: adjust after pasting, cover the area, fit inside, as it is
- [x] Tiling on or off for an image material
- [x] Use as brush tip, use as paper texture
- [x] Toning: the material pasted as halftone dots

## Registering and pasting
- [x] Template materials: several layers (picked ones, a folder, or the whole page) kept with their
      structure (vector, text, balloons, frames, tones, adjustments) and pasted back as layers
- [x] Frame templates: built-in page layouts, applied to a frames layer
- [x] Colour sets and gradient sets as materials (keep one; using it adds it to its palette)
- [x] Image materials paste as an image layer (kept as a picture, tiling and scale editable after)
- [x] Swap: the picked image layer's picture replaced by a material
- [x] Paste into the selection or the panel: sized to it (and kept to the panel by a mask)
- [x] Drag a material onto the page, dropped where it lands
