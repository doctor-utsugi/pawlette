# Moodboard

A reference board that replaces the canvas on a tap and returns to it on another tap. Every decision below was confirmed with the owner on 2026-12-27; ask before changing any detail.

## What the person gets

- A Moodboard button: located in the studio top bar (`command_bar`) and as a round button in the compact interface's top-right group, beside Menu. A tap toggles between the canvas and the board. Holding the button longer than "Hold to peek" (default 0.3 s) keeps the board visible only until released.
- The board covers only the canvas area (`canvas_rect`); panels, colours, and tools remain visible.
- An infinite space that uses the canvas navigation controls: mouse wheel zooms, middle drag / Space drag / two fingers pan, pinch zooms, and touchpad gestures work as expected. It opens framed around its contents.
- Board contents: pictures, coloured notes (post-its), still snapshots of the drawing (stamped with the time), and palettes extracted from a picture. Every item moves by dragging and scales from a corner handle; pictures and snapshots retain their aspect ratio.
- The pen moves and resizes items. "Pick colour" (and Alt-tap) samples a colour from a picture; tapping a palette swatch sets the primary colour.
- A toolbar centred along the board's foot: the board's name (which opens its menu), Import (File..., Paste, From materials...), Note, Snapshot, Tidy up, and Pick colour.
- An item context menu (opened by right click or hold, via `PickPanel.ask(..., listed=true)`, showing as a dropdown in the desktop layout and a modal list on compact displays): Put in the drawing, Palette from this, Bring to front, Send to back, and Remove from the board.
- The board menu: New moodboard, Open moodboard..., up to five recent entries, Rename..., Save a copy as..., Show in folder (desktop), Use another for this drawing..., and Unlink from this drawing.
- Dedicated undo: while the board is visible, Ctrl+Z and the interface undo buttons revert only board changes.
- Automatic saving without a dedicated save button: the title area displays "saved" or "saving".
- Empty state: the Pawlette paw is faintly embossed in the center with MOODBOARD beneath it. The app writes no file to disk until the user adds the first item.
- Settings > Interface > Moodboard: "Switch effect" (Grows from the button by default; Cards crossing; Flip over) and "Hold to peek" (configurable from 0.15 to 1.0 s).
- Settings > Keys: "Moodboard" (tap toggles, hold peeks; bound to K by default across all key sets), "Moodboard: switch", and "Moodboard: peek while held" (unbound by default). Users can map all three actions to pen buttons, the radial menu, or a remote; because these inputs send no release events, they act as direct toggles.

## The .moo file

A zip archive structured like a `.paw` file (`ZIPPacker`, written to `.tmp` before renaming over the target file):

- `mimetype`: `application/x-pawlette-moodboard`, stored as the first entry. Godot 4.7's `ZIPPacker` deflates every entry (matching `.paw` behavior, which prevents the offset-30 magic bytes from matching), so file managers identify both formats by file extension alone.
- `board.json`: `{"format": "pawlette-moodboard", "version": 1, "id": "<uuid>", "title", "items": [...], "view": {"zoom", "x", "y"}}`. Items are listed from back to front: `{"id", "kind": "picture"|"note"|"palette"|"snapshot", "x", "y", "w", "h"}` in board units, alongside `"file": "images/<sha1>.<png|jpg|webp>"` (for pictures and snapshots), `"taken"` (snapshot unix timestamp), `"text"` and `"tint"` (for notes), and `"colours"` (palette HTML hex strings).
- `images/`: original imported bytes for each image (PNG, JPEG, or WebP; pasted images convert to PNG), keyed by content hash to prevent duplicate storage.
- `thumbnail.png`: a 512 px rendered preview for desktop file managers.

The drawing file stores only a reference, matching the document-level handling of `folio`: `extra["moodboard"] = {"path", "id"}`. It follows the exact lifecycle of folio: it writes to every page in `doc_pages` on assignment, modification, or removal (following `_open_folio`, main.gd ~23660); `_live_page` updates the active display; `_load_document` loads it alongside folio and refreshes it in `_apply_page_after`; it resets whenever folio resets (`_new_page`, the tab switch in `_stash_doc`, and `_show_no_drawing`), skipping `_clear_canvas` to survive regular page changes; and `DocState` preserves it across tab transitions. The `path` field stores only the filename when the board resides in the drawing's directory, falling back to an absolute path otherwise.

Resolution order for a linked board: check the stored path (relative to the drawing directory first, then as an absolute path); search for a matching board ID within the drawing folder, inside `user://drawings`, and throughout the recent board history (`files/recent_boards`, parsing only `board.json`). If resolution fails, the view shows "This drawing's moodboard is missing" with Find moodboard... and Start a new one.

New boards are created in the drawing's directory, using the document's base name with a `.moo` extension. Every active document receives a `doc_path` upon creation (`_new_doc_path()`, resolved in `_save_dir()`) regardless of save state, ensuring a directory is always available; the lone exception is the empty state with no active drawing, where the button opens a detached board. On Android, drawings reside in `user://drawings` or an external Places directory, where the same sibling-directory logic applies.

## Code

### moodboard.gd (`class_name Moodboard`, RefCounted)
Handles the data model and storage serialization: item records, keyed raw image bytes, board ID, title, and file path. `read(path)` and `read_id(path)` (reading `board.json` only) handle loading; `packed()` produces an isolated copy for background thread saves, and `write(path, pack)` writes the payload via an intermediate `.tmp` file. `add_bytes(bytes)` and `add_image(img)` store image assets and return their content keys; `shown(key)` decodes an image on demand, clamping the longest side to 2048 px while the archive preserves original source bytes. `add_item()` inserts elements through `place(w, h, among)`: it selects the first available slot adjacent to the existing layout, evaluating candidate points to the right and bottom of each item in reading order across a row at least `ROW_MIN` (1400) wide, or as wide as the group. `tidy()` lays everything out again in rows, in reading order, each row as tall as its tallest item and as wide as the square root of the total area times `SHAPE` (2.6), so the result is about as wide as a screen; a snapshot's time caption counts toward its height; `palette_of(image)` extracts 6 colours (running k-means clustering over a 64 px thumbnail, sorted darkest to lightest); and `thumbnail()` renders the 512 px preview.

### moodboard_view.gd (`class_name MoodboardView`, Control)
The board's display surface. Its internal `_space` Control manages item nodes, using its position and scale properties to reflect board panning and zoom; `_draw` renders the background dot grid beneath it. The empty canvas renders the paw mark (`res://icons/paw_silhouette.svg`) with highlighted and shadowed contour edges, accompanied by the MOODBOARD label below.
- Items: `TextureRect` handles pictures and snapshots (snapshots display their capture time beneath the image), a combined `Panel` and `Label` renders notes (double-tapping or choosing Write... opens an overlay `TextEdit`), and an `HBoxContainer` of colour swatches displays palettes. Active selections display a boundary stroke and a corner resize handle.
- Input: `_gui_input` processes single-pointer input (mouse, stylus, or single touch) using standard Godot event streams: dragging repositions elements, pulling the corner handle scales them, and right-clicking or holding for 0.5 s opens the item menu. Canvas navigation handles mouse wheel scrolling, middle-click panning, and Space-drag inside `_gui_input`; two-finger panning and pinching route through `finger()`, forwarded from `_on_finger` in main while the board is active (Android touch routing relies on `PenChannel` because the engine suppresses drag events during pinch gestures there). Each discrete interaction registers an undo point.
- Undo: an array-state stack capped at 100 entries (lightweight because image assets are shared by key references).
- Signals: `colour_picked`, `changed`, `board_menu_requested`, `import_menu_requested`, `item_menu_requested`, `snapshot_requested`, `find_requested`, and `start_new_requested`.

### moodboard_host.gd (`class_name MoodboardHost`, Node, a child of main)
Coordinates presentation animations, display staging, hold-timing logic for buttons and shortcuts, linked file resolution, initial file creation on edit, menus, asset imports, snapshot generation, and the "Put in the drawing" export. Persistence workflow: the `changed` signal arms a 2 s debounce timer, after which `WorkerThreadPool` executes `write()` with `packed()`. Immediate saves trigger before running background tasks whenever the user hides the board, switches tabs, or triggers `NOTIFICATION_APPLICATION_PAUSED`, `FOCUS_OUT`, or the main application exit handler. Android `content://` targets selected via the system picker copy locally to the drawing directory before parsing, matching the `.paw` pipeline.

### main.gd
- State: `moodboard_view`, `moodboard_stage` (a clip Control bound to `canvas_rect`, containing the board and the transitional canvas snapshot), `moodboard_on`, `moodboard_link`, `_mb_peeking`, and `_mb_hold_timer`.
- `_layout()`: the stage tracks `canvas_rect` in the docked view and expands to the full viewport bounds in compact mode, matching how `_veil` allows pages to show beneath floating bars (main.gd ~1432). The stage sits above `view` and above `no_drawing_view` if present (ensuring standalone boards opened without drawings render on top of the empty-state banner), beneath tool docks. The layout hides `page_rulers` and `fast_bar` whenever the board is visible.
- Keyboard handling while active: undo, redo, paste, the three primary moodboard actions, Escape, and application shortcuts (save, settings, quit, tabs) execute normally; `_unhandled_input` blocks every other bound action to prevent modifying the hidden canvas. Materials dropped over the stage add to the board rather than triggering `_use_material`.
- `_over_ui()`: returns true across the stage area while the board is open (`canvas_rect` in docked mode, the full viewport in compact mode) to prevent Android pen and touch input from passing through `PenChannel` to the canvas.
- Compact mode (`compact_shell.gd`): places a fixed circular Moodboard button within `top_right` before Menu; when the board opens, `layout()` hides `bottom` (the size and opacity sliders), the tool pill, the mode button, the options pill and `layer_col` with its handle, so only the top bars stay over the board; `covers()` follows since it checks visibility. The board's room is then the whole window below the top bars.
- Action registrations: registers `moodboard`, `moodboard_switch`, and `moodboard_peek` across `ACTIONS`, `TOOLBAR_ITEMS` (using the `layout-dashboard` icon), `ToolbarSections` (Files category), `keys_page.gd` `GESTURE_ACTIONS`, `button_help.gd` strings, `MENU_SECTIONS` (a dedicated Moodboard group under FILE containing Show moodboard, New moodboard, Open moodboard..., Use another for this drawing..., and Unlink), `COMPACT_MENU`, and the desktop `MENUS` File section (as direct menu items separated by a divider, avoiding nested submenus).
- Keybindings: maps `"K": "moodboard"` inside `DEFAULTS["keys"]` and every `KEY_PRESETS` profile, omitting it from `PAWLETTE_OWN_KEYS` so the CSP profile retains the assignment. Key press and release logic follows `transparent_hold` / `size_hold`: pressing `moodboard` or `moodboard_peek` stores the key code and starts the hold timer; releasing ends a peek, or executes a full view toggle if the user releases `moodboard` before the timer expires.
- Button behavior: the toolbar and compact buttons bind to `button_down` and `button_up` with identical hold timing (matching `_history_on_hold`) rather than relying on `pressed`.
- Configuration defaults and migrations: appends `moodboard` after `gallery` in `command_bar`, migrating legacy configurations via `Settings._migrate()`'s `old["command_bar"]`.
- Settings interface: `_fill_interface` includes a "Moodboard" group with `_choice(..., "moodboard_effect", ["grow", "cards", "flip"], [...])` and a duration slider adapted from `_scale_row` (`interface/moodboard_hold`), and another for how long the switch takes (`interface/moodboard_time`, 0.2 s by default, 0 is instant). Default values live in `settings.gd`.
- Turning: two fingers turn the board (`board.view.angle`, unless turning is locked), or the picked item when they land on it (`rot`, radians about its centre); a picked item also has a turning handle for mouse and pen, and "Set upright" in its menu.
- Own window (desktop layout only): "Own window" in the board's bar moves the view into a native `Window`, and "Dock" brings it back (`interface/moodboard_window`, place in `interface/moodboard_rect`). The canvas stays in use, undo in each window is its own, and the window follows the drawing on screen.
- Undo dispatch: `_undo()` and `_redo()` target the moodboard first while it is active.
- Clipboard and drop actions: while the board is displayed, `_paste()` inserts image clipboard contents onto the board, and `_on_files_dropped()` handles dropped image files (dropping a `.moo` file triggers the board-loading pipeline described below).
- Put in the drawing: creates a new image layer from an Image instance (splitting `_image_layer_from(path)` into a file reader and `_image_layer_from_image(img, name)`), then switches back to the canvas.
- Snapshot capture: runs `await _render_page(false)`, scales the output so the longest side does not exceed 2048 px, and places it at the next available layout point.
- Material import: opens the Materials panel in board-selection mode, transferring selected entries via `Materials.image(entry)` directly to the board (referencing the materials panel implementation and `_use_material`).
- Document tabs: changing tabs hides the board immediately without animations and persists data; `DocState` stores `moodboard_link`.
- Opening `.moo` files (via file associations, CLI arguments, or dragging onto a hidden board): when a drawing lacks an assigned board, the file links to it and opens; when the drawing already links to a different board, a prompt offers "Use it for this drawing" or "Just look" (opening the board view without saving the link); with no drawing open, the board displays over the empty workspace without linking. All invocation paths converge on `_open_file_path()`, which inspects archive contents for `board.json` before calling `Document.looks_like` (accommodating Android pickers that omit file extensions); `OpenWith.KINDS` and drag filters include `moo` support.
- Application termination: the quit action (executed on window close requests) blocks until ongoing board write operations finish; `APPLICATION_PAUSED` and `FOCUS_OUT` trigger background saves for modified boards just as they do for open documents.

### The switch effect
The board is implemented as a Control node and manages its own layout changes. Because the drawing canvas is a `view` Node2D instance that cannot transform in this way, the transition captures a flat image of the stage from the previous frame (`get_viewport().get_texture().get_image()`, cropped to the stage rect, matching the snapshot method in main.gd ~1228) and assigns it to a temporary `TextureRect` inside the stage. The active canvas is immediately hidden while this proxy image animates in its place. The captured frame includes the canvas rulers, which reappear normally when the transition concludes. Returning to the drawing repeats this capture process in reverse (rendering the stage hidden for a single frame beneath a static board screenshot) to reflect updates made via "Put in the drawing". Animations rely on tweens configured with `TRANS_CUBIC` and `EASE_OUT`, canceling active transitions before starting, and execute only when `interface/animations` is enabled; otherwise, the transition swaps states instantly.

- Grows from the button (420 ms): pins `pivot_offset` to the triggering button (or the top-right corner of the canvas during key activations), scaling the board from 0.05 to 1 while fading alpha from 0 to 1; concurrently, the canvas snapshot scales from 1 down to 0.92 and fades out over 300 ms. The return transition reverses these values back toward the origin control.
- Cards crossing (380 ms): shifts the canvas snapshot to -9 % x, -3° rotation, and 0.92 scale, then drops to 0.84 scale and 0 alpha; concurrently, the board animates into position from +9 % x, 3° rotation, 0.86 scale, and 0 alpha, rendering on top.
- Flip over (560 ms): because Control elements lack 3D transforms, the first phase scales the canvas snapshot horizontally to `scale.x = 0` (with `scale.y` dropping to 0.96), followed by the board scaling horizontally from 0 up to 1.

### Files and packaging
- `tools/package/pawlette-mime.xml`: registers `application/x-pawlette-moodboard` mapped to the `*.moo` pattern (omitting byte magic requirements, as noted above).
- `pawlette.desktop` MimeType, `pawlette.thumbnailer` MimeType (the preview extractor reads the embedded `thumbnail.png`), `register-user.sh`, and `linux.sh`.
- `windows.iss`: associates `.moo` with `Pawlette.Moodboard` and assigns a dedicated icon.
- macOS `export_presets.cfg` plist: adds a secondary document type and the `com.doctorutsugi.pawlette.moodboard` UTI with the `moo` extension.
- File system icon for `.moo` following the `pawlette-file.svg` styling: features a four-tile board layout in place of the page sheet, with the paw mark in the corner; produces `.ico` and `.icns` assets using the existing build pipeline (review the build script history for `pawlette-file.ico` and `pawlette-file.icns` before generating).
- Android: requires no additions, matching the configuration of `.paw` files.

## Order of work

1. `moodboard.gd`: data model, file serialization, spatial layout algorithm, palette extraction, and preview rendering.
2. `moodboard_view.gd`: canvas rendering, element views, input handling, undo stack, context menu requests, and empty/missing indicators.
3. main.gd: stage setup, layout binding, `_over_ui` handling, document and tab reference persistence, action hooks, button press/hold behavior, keyboard mappings, settings card, menu wiring, undo/paste/drop routing, snapshot workflows, drawing integration, material imports, `.moo` file loading, and shutdown save routines.
4. Compact shell button integration and visibility management.
5. The three transition effects.
6. Packaging configuration: MIME types, desktop integration, thumbnail generation, Windows installer, macOS configurations, and system icons.
7. Build testing on laptop and tablet environments: verify every UI state visually using screenshots, evaluate the three transition effects, test tap and hold behaviors, validate saving and reopening cycles, and verify that moved boards resolve correctly by ID.
8. Distribution using standard release procedures.

## Not doing

- Storing images by external link instead of copying them into the archive; downsampling images on initial import.
- Merging board and drawing edit histories into a shared stack.
- Real-time mirrored views of the active drawing on the board.
- Opening a `.moo` file in an isolated application tab: tabs are reserved strictly for drawings, so standalone boards render directly over the active canvas area (diverging from the design canvas specification, which called for dedicated tabs).
