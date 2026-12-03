# Clip Studio Paint: Material palette and materials feature inventory

Scope: everything around the Material palette in Clip Studio Paint (CSP) by CELSYS, plus the
"Manage materials" screen of the Clip Studio portal app and Clip Studio Assets integration.
Only what could be read on official CELSYS pages is listed; anything not confirmed on those pages
is marked "(unverified)". Researched 2026-10-05 against CSP 5.1.5 docs.

## Sources

- User guide (current): Material palette - https://help.clip-studio.com/en-us/manual_en/630_material/Material_palette.htm
- User guide (current): Material Properties - https://help.clip-studio.com/en-us/manual_en/630_material/Material_Properties.htm
- User guide (current): Materials in Clip Studio Paint (types) - https://help.clip-studio.com/en-us/manual_en/630_material/Materials_in_Clip_Studio_Paint.htm
- User guide (current): How to use materials - https://help.clip-studio.com/en-us/manual_en/630_material/How_to_use_materials.htm
- User guide (current, older wording): How to load materials - https://help.clip-studio.com/en-us/manual_en/630_material/How_to_load_materials.htm
- User guide (current): Creating your own materials - https://help.clip-studio.com/en-us/manual_en/630_material/Creating_your_own_materials.htm
- User guide (current): Tool settings "I" (Image material / Image settings) - https://help.clip-studio.com/en-us/manual_en/810_subtools/I.htm
- User guide (current): Tool settings "T" (Tiling, Texture settings) - https://help.clip-studio.com/en-us/manual_en/810_subtools/T.htm
- User guide (current): Import image file to canvas / Pattern from Image - https://www.clip-studio.com/site/gd_en/csp/userguide/csp_userguide/500_menu/500_menu_file_read_patern_pic.htm
- Instruction manual (legacy, 2020): Functions of Material Palettes - https://www.clip-studio.com/site/gd_en/csp/userguide/csp_userguide/590_material_plt/590_material_plt_function.htm
- Instruction manual (legacy, 2020): Material property Dialog Box - https://www.clip-studio.com/site/gd_en/csp/userguide/csp_userguide/590_material_plt/590_material_plt_function_property.htm
- Instruction manual (legacy): Types of Materials - https://www.clip-studio.com/site/gd_en/csp/userguide/csp_userguide/590_material_plt/590_material_plt_variation.htm
- Instruction manual (legacy): Swapping a Pasted Material - https://www.clip-studio.com/site/gd_en/csp/userguide/csp_userguide/590_material_plt/590_material_plt_harikae.htm
- Official TIPS (ClipStudioOfficial): How to Use the Manage Materials Screen - https://tips.clip-studio.com/en-us/articles/890
- Official TIPS (ClipStudioOfficial): Publish a material catalog to Assets - https://tips.clip-studio.com/en-us/articles/1323
- Official support FAQ: How to create pattern material - https://support.clip-studio.com/en-us/faq/articles/20200057
- Release notes: https://www.clipstudio.net/en/dl/release_note/latest/ (5.x), /v4/, /v3/, /release_note_old/v3/, /v2/
- Release notes 1.x via Wayback snapshots of https://www.clipstudio.net/en/dl/release_note/ (2016-06, 2017-06, 2018-01, 2018-09, 2019-04 ... 2023-01)
- Feature chart: https://www.clipstudio.net/en/functional_list_ver/

## Material palette and management

### Layout (current guide numbering)
- Material list: materials of the selected folder; drag to canvas or Layer palette; drag onto another folder to move.
- Double-tap a material opens Material properties (name, settings, stored location).
- Cloud icon on a thumbnail = material only in the cloud; dragging it to canvas prompts a download.
- "No" (circle-backslash) icon = material unusable in this CSP version/edition; click shows the reason (legacy manual); since 4.2.0 the icon always shows and hovering offers a link to its Assets page.
- Search for materials (formerly "Search for materials on ASSETS" / "Search for additional materials"): opens Clip Studio portal on Clip Studio Assets; downloads land in the Download folder.
- Material folders: hierarchical tree view; double-click expands subfolders; space+vertical drag scrolls the tree (legacy).
- Folder command bar: Create / Rename / Delete material folder; default folders cannot be renamed, deleted or moved.
- Deleting a folder deletes the materials inside it (confirmation prompt).
- Material filters (tag list): tags shown as buttons; tap one to filter; search box for keywords.
- Tag kinds (legacy manual): "Type" tags (how the material was obtained), "Default tags" (auto by material type), "User tags" (set by the user).
- Material information (details) pane: thumbnail, name, type, tags, storage folder; Assets-downloaded materials show a Clip Studio icon that opens the material page.
- Details pane shows the save location; tapping it jumps to the folder (5.0.0).
- Toning toggle in details: pasted material is shown as black-and-white halftone dots; "Tone settings" button opens Simple tone settings; tone can still be changed later in Layer Property palette.

### Command bar (material list)
- Show item checkbox (multi-select via checkboxes; also menu > Select with checkbox).
- View material details (show/hide details pane).
- Thumbnail Large / Small / Details (list) views; also menu > View.
- Paste material (Paste to canvas): pastes image/template; for tools, color sets, auto actions it imports into the matching palette instead.
- Swap material: replaces the material on the selected layer with the selected one.
- Material property: opens the Material Property dialog.
- Add to Favorites (heart): adds to Favorites folder and Favorites tag; toggles off if already favourite; also available in Clip Studio Manage materials.
- Delete material.

### Palette menu items
- View: Details / Large thumbnails / Small thumbnails.
- Sorting: by name, date added, frequency (5.0.0), folder name; ascending / descending.
- Show command bar; Show command bar for material folders.
- Select with checkbox.
- Material folder > New folder / Delete / Change name / Lock as top pin (5.1.0).
- Add to favorites.
- Auto-install settings (4.2.0): per material type (Tool, Color Set, Gradient Set, Workspace, Auto Action).
- Display within folders (5.1.0): show all nested materials, or "Subfolders and materials" to hide materials of subfolders.
- Edit user tags (5.1.0): dialog for batch rename/delete of user tags across many materials.
- Register Image as Material (palette menu path for registering).
- Add recommended materials (renamed from "Search new materials" in 2.2.0).

### Search and filtering
- Keyword search over materials in the palette; clear-keyword button (3.1.0).
- Search options (5.1.0): restrict search to Material name, Material catalog name, User tag.
- Material catalog names are searchable (5.1.0).
- View settings in the search box (5.1.0): folder list and tag list can be switched to pop-ups to enlarge the material list.
- "Clear search and tag filters" link below the list (renamed from "Show all materials in folder", 5.1.0).
- When opening Assets from "Search for materials" at the bottom of the list, the palette's search criteria are passed to Assets (5.1.0).
- Default tag "3D image" for image materials registered from a single 3D layer (3.1.0).

### Special folders
- All materials: everything installed.
- Download: materials downloaded from Clip Studio Assets.
- Favorites (Favorite) folder.
- Recently used materials folder (5.0.0); Simple Mode equivalent is the History tab.
- Favorites and Recently used can be pinned to top (Lock as top pin, 5.1.0).

### Add material dialog (filtered picker opened from other palettes)
- Opened from Tool Group/Sub Tool palette (Add tool / Add sub tool / "Add downloaded materials"), Color Set menu (Add color set), Auto Action menu (Add auto action set), Edit gradient (Add gradient set).
- Contains: Search for materials on ASSETS (opens Assets pre-filtered to that type), search box, tag list, filtered material list, thumbnail size / list toggle.
- Download directly from Assets via the material selection dialog (1.10.10).
- Related pickers with a material tag list: Template dialog, Select brush tip shape dialog, Select paper texture material dialog (1.5.x release note).

### Clip Studio portal: Manage materials screen
- Folder tree; drag materials to folders; create / delete / rename folders.
- Select all; batch sync toggle; sync selected with cloud; delete from device.
- Per-material sync switch, shown only on self-made materials; only self-made materials can be synced (not Assets downloads).
- Favorite toggle per material; Favorites filter.
- Per-material menu: enter material info and publish to Assets; "Get latest information from Assets" for downloaded ones.
- Cloud tab: download selected, download-and-overwrite, "Display materials used in app settings" (brush tip images, paper textures, layer templates, framing templates), download all search results, delete all except app-settings materials.
- Material catalogs: create with "+", up to 200 materials and 1 GB per catalog, 240x240 thumbnail (settable since 2.1.0), up to 49 categories, reorder materials, publish to Assets.
- Adding a material to a catalog duplicates it as "material name - catalog name"; the duplicate cannot be published alone.
- "Search materials in this catalog" toggle (5.1.x fixes reference it).
- Display within folders and Lock as top pin exist here too (5.1.0).
- Design of Material palette and Manage materials made consistent (1.9.5).
- Maintenance menu: "Overwrite any conflicting materials with cloud data" (1.7.8).
- Install material / Organize Materials / Initialize Materials moved from CSP's File menu to the Clip Studio portal (1.6.2).
- Default materials are downloaded from the server on first Clip Studio launch (1.6.2); "Download additional materials at launch" option (2.0.5 note).

### Clip Studio Assets integration
- Assets service launched with 1.6.2 era (over 8,000 free materials: tones, brushes, 3D data).
- Thumbnail icon on Assets-downloaded materials opens their Assets page (1.6.2; moved to the details pane in 5.0.0).
- Auto-install downloaded materials into Tool, Color Set, Gradient Set, Workspace, Auto Action (4.2.0); per-palette toggles in each palette menu.
- Downloads tool group in Tool palette collects auto-installed tools.
- Download with translated material names (2.2.2; Assets settings > Downloaded material name).
- Login status carried over when opening Assets in a browser from the app (2.2.0).
- Simple Mode: recommended materials can be browsed/added inside the app (2.2.0/2.2.2).
- Materials uploaded to Assets from Clip Studio can be synced to the cloud after downloading from Uploads (2.1.0).
- Image and template materials containing 3D layers with third-party 3D content cannot be published (2.2.0).
- Image and template materials (including 3D hand model materials) can be synced to cloud and published to Assets (5.1.0).
- Explanation file upload limit for Assets raised to 10 MB (1.10.10).
- Communication Management dialog shows download/upload status (1.9.9).

## Registering a material

### Entry points
- Edit menu > Register Material > Image (renamed/moved from "Register Image as Material" in 1.6.2).
- Edit menu > Register Material > Template (formerly "Register Layer as Template Material").
- Edit menu > Register Material > Animation (1.6.x, EX/PRO).
- Material palette menu > Register Image as Material.
- Drag a layer from the Layer palette onto the material list.
- Drag a tool from the Tool Group / Sub Tool palette onto the material list.
- Tool Group palette menu or context menu > Register tool as material; multiple sub tools at once as separate materials (4.0.0/4.0.3).
- Color Set palette menu > Register color set as material.
- Auto Action palette menu > Register set as material.
- Window > Workspace > Register Workspace as Material.
- 3D: Object Launcher icons or Tool Settings/Advanced Tool Settings categories (Pose, Body shape, Head model, Hand model, 3D object, Primitive, Panorama, Character).
- Gradient set registered as material (type exists; exact command not found in pages read) (unverified).

### What can be registered (and resulting type)
- Selection limits the region; without a selection the whole layer is used.
- Single raster layer -> image material layer (usable as brush tip / texture).
- Vector layer -> image material vector layer; convert first to a vector image material layer (Layer > Convert layer) to get tiling etc.
- Multiple layers -> image material made of layers of the original types (layer structure kept).
- Image material layer -> image material layer.
- Balloon layer -> balloon material.
- Template: all layers except the paper layer; with a frame folder it becomes a frame (framing) template, otherwise a layer template.
- Gradient map and tonal correction layers can be in template materials (3.0.0).
- Draft-layer setting survives registration and paste (2.3.0).
- Tool (brush / sub tool settings) materials.
- Color set, Auto Action set, Workspace (palette layout, shortcuts, command bar, unit setting).
- Animation: track or clip from the Timeline, including keyframes; 2D camera folder contents included.
- 3D: pose (full body, left hand, right hand; hand poses apply to either hand), body shape, head model, hand model (5.0+), 3D object (2.2.0), 3D primitive (1.11.9), panorama (1.11.6/1.11.9), 3D character from VRM (4.0.0), sequential poses from BVH (3.1.0).
- 3D image material: a 3D layer with several primitives / figures / heads via Register material > Image.
- Text layers as material (unverified; not listed among registrable layer kinds).
- Thumbnail of registered body shape / pose / hand model shows the actual figure (4.0.0, 5.1.0).

### Options at registration time
- Same Material Property dialog as editing: name, thumbnail, brush settings, paste operation, save location, tags.
- Material details and Scale up/down only configurable when registering a single raster or image material layer without layer mask or rulers (legacy manual).
- Turning on Scale up/down or Tiling registers the raster as an image material layer.

## Material properties

Material Property dialog (double-click a material, command bar button, or shown on registration).

- Material name.
- Thumbnail (Material image): replace via file picker; JPEG, PNG, BMP, TIFF, Targa ("Select file" added 1.6.x).
- Video thumbnail: animation materials only; pick a frame by playing the clip.
- Material settings for brush: toggle; "Use for brush tip shape" and "Use for paper texture".
- Scale up/down (paste sizing):
  - Adjust after pasting - pasted with resize handles.
  - Expand in full - covers the destination area completely (backgrounds).
  - Fit to scale - fits entirely inside the destination (sound effects).
  - Adjust according to destination - scaled relative to the destination size (partial illustrations).
  - Fit to text - scaled to the size of text at the paste position.
  - Destination = frame border folder -> resized to the frame border.
- Tiling: on/off; repeat type dropdown; direction dropdown (Vertical and horizontal / Only horizontal / Only vertical).
- Specify overlay / Order in Layer palette: off = new layer above current; on = slider picks insertion position in the layer stack (radio buttons since 1.9.5).
- Save location (Location to save material): folder in the tree.
- Search tags: click existing tags to toggle; "+" / New Tag to create.
- Resolution field in the dialog (unverified; not present in either manual version read).

### Properties of a pasted image material layer (Object tool, Tool Property / Advanced Tool Settings)
- Scale ratio W/H (%), Keep aspect ratio, Rotation angle (0.1 deg since 1.5.x), Flip horizontal / vertical.
- Adjust position: Canvas, Free position, Bleed / Cropped / Default border when shown.
- Interpolation: bilinear, nearest neighbour, bicubic, average colors (no oversampling for image materials).
- Tiling: Repeat / Reverse / Flip; direction Vertical and horizontal / Horizontal / Vertical; not for vector image layers.
- Toning via Layer Property palette.
- Rasterize (Layer > Rasterize) needed to draw on it.
- 3D primitive texture settings: Repeat/Reverse, scale ratio, keep aspect, position.

## Pasting/using materials

- Image materials: drag to canvas or Layer palette, or Paste to canvas; creates an image material layer.
- Swap: drag a material onto an existing image material layer, or select layer + material and Paste/Swap.
- Swap constraints: one unlocked, visible, non-correction/paper/3D/frame/folder layer; material must be a single-layer image material not in a folder; quick mask/selection layer becomes a layer mask.
- Active selection while importing an image -> layer mask hides outside the selection.
- File > Import > Pattern from Image: creates a tiled image material layer from a file.
- Template materials: drag/paste, or New dialog > Template checkbox applies at canvas creation; message if template cannot load (2.0.1).
- Tools: drag onto Tool Group palette (multi-drop ok), Add tool dialog, or Paste to canvas adds to current group.
- Color sets: drag to Color Set palette, Add color set, or Paste.
- Gradient sets: Paste registers into gradient set list; or Edit gradient > Add gradient set.
- Auto Actions: drag to Auto Action palette, Add auto action set, or Paste.
- Workspace: drag to canvas or Paste; asks to register the current workspace first; multiple dropped = added to Window menu list.
- Animation: needs a timeline; adds a track starting at the selected frame; playback time kept if frame rates differ.
- 3D objects/models/heads/primitives: drag to canvas, Layer palette, or All sides view (EX); multi-drop ok.
- 3D drop creates a new 3D layer at drop position (1.10.5); camera slightly zoomed out (1.13.0 era); aligned to perspective ruler when present (4.2.0/5.0.0 rules).
- Dropping a 3D material while a 3D layer outside a frame is selected adds it to that layer (4.1.0).
- Pose / body shape: drop on a figure to apply, or on empty canvas to get a new default figure; or Paste with a 3D layer selected.
- 3D character dropped on a drawing figure replaces it keeping the pose (4.1.0).
- Image material dropped on a 3D primitive applies it as texture; dropped on a 3D layer becomes a textured plane primitive (1.11.6/1.11.9).
- Panorama: drag, Paste, or Panorama category > Material; pasting onto a layer that already has one creates a new 3D layer (2.3.0).
- Brush tip / paper texture pickers read image materials; recently used stays updated (5.1.0).
- Toning on paste from the details pane.
- DEBUT: balloon and frame template materials converted to image material layers; tone fills become raster.

## Built-in material categories

From the legacy "Types of Materials" table (tree folder -> layer type):

- Color pattern - image material layer: color patterns, backgrounds, textures.
- Monochromatic pattern - image material layer: monochrome patterns, backgrounds, textures (subfolders include Basic and Gradient, with Sand patterns; 2.1.0 note).
- Manga material > Framing template - frame border folder templates.
- Manga material > Balloon - text/balloon layer materials.
- Manga material > Effect line - image material layers.
- Manga material > Sound effect - image material layers.
- Manga material > Signs - image material layers.
- Image material - illustrations (buildings, flowers, decoration) and brush tip images.
- 3D > Body shape, Pose (incl. Pose sequence, 3.1.0), Character, Small object (incl. "Stationery and book"), Background.
- 3D > Primitives (5 types incl. plane, cube; 1.11.9), Panoramas (1.11.9), Head (2.0.1), Hand model (5.0.0).
- All materials, Download, Favorites, Recently used (5.0.0).
- Type list in current guide: Brush/tool settings, Image material, Balloon, Animation, Template, 3D material, Gradient set, Color set, Auto action, Workspace.
- Animation, gradient set, auto action and workspace materials unavailable in DEBUT.
- Additional bundled materials delivered by download (2.0.5 phones, 2.1.0 iPad).

## Version history

| Version | Feature |
|---|---|
| 1.x (≤1.5) | Material palette, Material Property dialog, image/template registration, tags, tiling, scale-up/down paste options, toning (exact versions unverified) |
| 1.5.x | Item bank palette; material tag list in Template / brush tip / paper texture dialogs; rotation angle to 0.1 deg |
| 1.6.0/1.6.2 | Clip Studio Assets launched; "Search for additional materials" in palette; Assets icon on thumbnails; animation materials; Select file for thumbnail; Edit > Register Material submenu; material install/organize moved to Clip Studio portal; new 3D format |
| 1.7.1 | Import color set material, import sub tool material, import auto action material set from Assets |
| 1.7.8 | Overwrite conflicting materials with cloud data (maintenance) |
| 1.9.5 | Palette/Manage materials design unified; Specify overlay as radio buttons; dark-UI thumbnail background; folder command bar reordered; body shape / hand pose registration |
| 1.9.9 | Download/upload status in Communication Management |
| 1.10.5 | 3D drop placed at cursor |
| 1.10.10 | Add sub tool (download from Assets into Sub Tool palette); download from material selection dialog; 10 MB explanation files |
| 1.11.6/1.11.9 | 3D primitives and panoramas in palette; register primitives/panoramas; image material as primitive texture |
| 2.0.1 | 3D Head in palette; template load-failure message |
| 2.0.5 | New bundled materials; "Download additional materials at launch" |
| 2.1.0 | Material catalog thumbnail; cloud sync of uploaded materials |
| 2.2.0 | 3D object materials registrable; "Add recommended materials"; Assets login carry-over; publish restrictions for 3D content |
| 2.2.2 | Translated material names on download; recommended Assets in Simple Mode |
| 2.3.0 | Draft-layer flag kept in materials; panorama paste creates new 3D layer |
| 3.0.0 | Gradient map and tonal correction layers in template materials |
| 3.1.0 | Clear-search button; "3D image" default tag; Pose sequence materials; BVH sequential poses |
| 4.0.0 | 3D character materials registrable/publishable; batch register sub tools; old-format warning icon for Ver. 1.5 3D materials |
| 4.1.0 | 3D tag info kept in catalogs; Add sub tool renamed "Add downloaded materials" |
| 4.2.0 | Auto-install downloaded materials; always-visible unusable icon with Assets link |
| 5.0.0 | Recently used materials folder; sort by Frequency; save location shown in details; Assets icon moved to details; Hand model |
| 5.1.0 | Search options (name / catalog / user tag); view settings in search box; Lock as top pin; Display within folders; Edit user tags; "Search for materials" moved to command bar; image/template materials cloud sync and publishing |
| 5.1.4 | Catalog search works with pinned Favorites/Recently used |

Note: the feature chart lists "Auto-install downloaded materials" and "History folder ... improved search/sort" as 5.0-column features, while the release notes place auto-install in 4.2.0.
