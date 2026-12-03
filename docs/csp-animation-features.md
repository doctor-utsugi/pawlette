# Clip Studio Paint: animation feature inventory

An inventory of every animation feature in Clip Studio Paint (CSP), from 1.5.4, when animation first shipped, to 5.1.5 (October 2026). It was collected from official CELSYS pages only on 2026-10-05.

Conventions:
- `Menu > Item` paths use the names in the current English user guide. The names used in older release notes are given where they differ.
- Edition limits: **EX** means unlimited frames and the full Animation project. **PRO / DEBUT** are capped at 24 frames.
- **(unverified)** means the item is not stated on an official page, or its version could not be pinned down.

## Sources

Release notes (clipstudio.net):
- Ver. 5.x (5.0.0-5.1.5): https://www.clipstudio.net/en/dl/release_note/latest/
- Ver. 4.x: https://www.clipstudio.net/en/dl/release_note/v4/ and https://www.clipstudio.net/en/dl/release_note_old/v4/ (4.0.x)
- Ver. 3.x: https://www.clipstudio.net/en/dl/release_note/v3/ and https://www.clipstudio.net/en/dl/release_note_old/v3/ (3.0.x)
- Ver. 2.x: https://www.clipstudio.net/en/dl/release_note/v2/ and https://www.clipstudio.net/en/dl/release_note_old/v2/ (2.0.x)
- Ver. 1.x (1.4.1-1.13.2, complete): https://www.clipstudio.net/en/dl/release_note/ (the "Version 1" page). Wayback snapshots from 2016-2023 were used to cross-check it.
- Feature chart: https://www.clipstudio.net/en/functional_list_ver/

User guide (help.clip-studio.com/en-us/manual_en/), chapter `600_animation/600_animation.htm`:
- Animating_in_Clip_Studio_Paint, Animation_folders_and_cels, Timeline_Palette, Using_frames, Assigning_cels_to_the_timeline, Onion_skin, Animation_cels_palette_and_Light_table, Animation_Cels_palette, Using_light_table_layers, Using_clips, Track_operations, Using_keyframes, Using_the_Graph_Editor, Show_animation_cels, Label_operations, Importing_and_exporting_a_timeline_(EX), Checking_your_animation, Export_animation
- `210_file/Creating_a_New_Canvas.htm`: the New dialog with its Animation and animated illustration settings
- `720_preferences/Preferences.htm`: the Animation category

Other official pages:
- Legacy 1.x user guide, Animation menu shortcut table (Wayback, 2018-01-15): clip-studio.com/site/gd_en/csp/userguide/csp_userguide/900_shortcut/900_shortcut_menu_animation.htm
- ClipStudioOfficial TIPS: https://tips.clip-studio.com/en-us/articles/11421 (Simple Mode animation) and https://tips.clip-studio.com/en-us/articles/9951 (animation features overview)

---

## Timeline and frames

**Creating a timeline**
- A canvas needs a timeline before it can animate. Use File > New > Project: Animation, then Window > Timeline. Without one, use Animation > Timeline > New timeline.
- Animated illustration: in the New dialog's Illustration project, turn on "Create animated illustration" to set Number of cels (max 24), Frame rate and Playback time. DEBUT has this option too.
- New-dialog Timeline settings:
  - Timeline name
  - Frame rate
  - Playback time display: Frame number (from 1), Frame number (from 0), Seconds + frame, or Time code mm:ss:ff
  - Scene number and Shot number
  - Division line: shown every N frames
  - Set timeline name automatically: for example Story name + Number of stories + Scenes + Shots
  - Image interpolation: bilinear, nearest, bicubic, or average colors
- More New-dialog Animation settings:
  - Output frame size and resolution
  - Title-safe area
  - Overflow frame, set by scale or by size, with a reference point
  - Blank space around the frame
  - Template, Shot template and Cel template
  - Record timelapse
- File > Create new from movie (4.0) builds a canvas with a timeline whose size and frame rate match the video, and adds a movie track plus a sound track.
- Since 4.0 the New dialog has presets for vertical and square video in the Animation project type.

**Multiple timelines**
- One canvas can hold several timelines. You switch between them from the Timeline list pull-down in the palette.
- Animation > Timeline > Manage timeline offers New, Duplicate (asks for name, scene and cut number), Delete, Change settings, Move up and Move down.
- Animation > Timeline > Go to previous timeline and Go to next timeline appear in the 1.7-era shortcut table. Whether they are still in the current menu is (unverified).
- Animation > Timeline > Enable timeline turns the timeline on or off for the canvas. While it is off, every cel in an animation folder shows and can be edited.
- Animation > Timeline > Change settings edits the timeline settings, including the start and end frames. Some settings cannot be changed after creation.

**Frame rate**
- Animation > Timeline > Change frame rate sets the timeline's fps.
- The "Change total number of frames" option (EX only) rescales the frame count and the cel positions to keep the same duration. For example, going from 8 to 24 fps triples the frames. Movie, audio and dialog tracks are not rescaled.

**Frames**
- Animation > Timeline > Insert frame (1.9.1) opens a dialog with:
  - Number of frames
  - Show selected layer only (inserts on that track only)
  - Split clip
  - Preview
- Inserting shifts clips, assigned cels, labels and keyframes later and extends the clip or ranged label.
- Animation > Timeline > Delete frame (1.9.1) has the same options. Keyframes inside the deleted range merge into one, and later content shifts earlier.
- 3.1: Edit > Canvas Properties can add or delete the animation frame (the binding/animation frame), EX/PRO.
- Playback range: drag the blue Start frame and End frame markers. A context menu on the frame numbers offers "Set as start frame" and "Set as end frame" (3.1, recordable in an Auto Action).
- DEBUT cannot move the start frame before 0. DEBUT and PRO cannot move the end frame past 24.
- In PRO and DEBUT a timeline holds at most 24 frames.

**Navigation (Animation > Move frame)**
- Go to start / Go to end
- Go to previous frame / Go to next frame
- Previous keyframe / Next keyframe, on the selected track
- Go to specified frame: a dialog with a frame number
- Go to timeline label: moved here from the Label submenu in 1.8.4

**Edit timeline tool (Operation > Edit timeline, 1.5.4)**
- Dragging on the canvas scrubs: left goes to the previous frame, right to the next.
- Tapping steps one frame. The Click option sets the direction to Previous or Next.
- Pressing Enter on a selected frame assigns a cel.

**Tracks**
- Tracks mirror the Layer palette structure. There are track types for animation folders, layer folders, layers, audio, movie (file object), and the 2D camera folder.
- Dragging a track reorders it and also reorders the Layer palette. On tablets you drag the grip.
- Tracks can go into layer folders, but not into an animation folder.
- Right-clicking a track name opens a menu (1.6.2). "Create folder and insert layer" and "Ungroup layer folder" were added to it in 1.9.1.
- Show/hide track: the eye icon, or the space next to the track name. The hit area was enlarged in 1.6.2.
- A track's details (+) icon expands its sub-rows: Transform (Position, Scale ratio, Rotate, Center of rotation), Mask, Cel specification, Opacity, Track label and Volume.

**Clips**
- A clip is the unit of display. A cel or layer only shows where a clip exists.
- Select a clip by tapping above it. Ctrl adds more clips. Selected clips can be moved together, across tracks, but cannot be moved onto another track.
- Trim: drag a clip's top edge. Cels that fall outside the clip are dropped.
- Dragging a layer-folder clip also extends the clips inside it. Hold Alt to stop that.
- Time stretch: Alt-drag a clip's edge to rescale the spacing of its assigned cels. Audio and movie clips are only trimmed.
- Animation > Edit track:
  - Set as first displayed frame
  - Set as last displayed frame
  - Delete
  - Merge clips (formerly "Clip > Combine" / "Combine clips")
  - Split clip (formerly "Clip > Divide")
  - Copy / Cut / Paste: clips can be pasted to another track of the same type, and audio and movie clips paste with their content
- Preferences > Animation > Automatically extend clip length (2.2): dragging the end or start frame also extends the clip, including clips nested in 2D camera or layer folders.

**Timeline palette UI**
- Command bar:
  - Graph Editor
  - Edit timeline
  - New timeline
  - Zoom out / Zoom in
  - Go to start / Go to previous frame / Play/Stop / Go to next frame / Go to end
  - Loop play
  - New animation folder
  - New animation cel
  - Assign cel to frame / Remove assigned cel
  - Enable onion skin
  - Add keyframe / Keyframe interpolation / Delete keyframe
  - Enable keyframes on this layer
  - Edit layers with active keyframes
- Header fields: Current frame, Start frame, End frame, Timeline list, and the frame-number ruler (its format follows the Playback time setting).
- Palette menu:
  - Show split view (1.6.2): two views, each able to show a different timeline with its own thumbnail settings
  - Thumbnail size: None to Largest (1.6.7)
  - Thumbnail display settings: Show only animation folder, Display transparent area
  - Show palette color: on clips or on cels (3.1)
- Thumbnails (1.6.7): the cel name sits under the thumbnail (1.8.4). Double-tap the name to rename it.
- Each second of the timeline gets its own background colour (1.6.2), and the current second highlights during playback.
- Zoom with pinch (1.6.2) or by Ctrl+Space drag. The palette scrolls with Space+drag (1.6.7).
- Commands can be added to the palette's menu (1.6.2).
- 3.1 adjusted the palette colours for visibility. Layer palette colours show on clips and cels.
- Tablet/touch: the command bar grows with "Adjust an interface to suit touch operations" (Windows, 1.7.1). The Surface Dial and the Tabmate stick can move along the timeline (1.6.7).

## Cels and animation folders

**Animation folders**
- Every layer and layer folder inside an animation folder is a cel. A layer folder counts as one multi-layer cel.
- Create one with Animation > New animation layer > Animation folder, or the New animation folder button. It was "New animation folder" before 1.8.4.
- An animation folder cannot be nested in another animation folder, but it can sit inside a layer folder.
- Folder auto-naming: a single-letter name increments (A, then B). A folder inserted between B and C becomes "Ba".
- While the timeline is disabled, animation folders behave as ordinary layer folders.
- Layer palette Exclusion option "Outside edited animation folder" (1.5.4).
- 2.2: renaming a cel to a name already used in its folder triggers a warning.

**Cels**
- Animation > New animation cel, also in the Timeline palette button, the track long-press menu and the Layer menu. It creates the layer and assigns it at the selected frame, or at the next frame if that one is taken.
- Cel auto-naming is numeric: 1, then 2. A cel inserted between 1 and 2 becomes "1a". If the first cel was renamed to a letter, naming continues alphabetically.
- With a cel template set in the New dialog, every new cel copies the template's layer structure. Without one, a new cel copies the previous layer-folder cel's structure.
- Importing images while an animation folder is selected makes each file a cel. Several files can be imported at once.
- Pasting into an animation folder creates a new cel. Preferences > Animation > How to paste to cels chooses "Paste to selected layer" or "Paste to new layer" (2.2).
- Preferences > Animation (2.2):
  - **Add cel to frame when adding layer**: a new layer in an animation folder is assigned on the timeline automatically
  - **Remove cel when deleting/moving layer**: deleting or moving a layer out of the folder removes its cel from the timeline
- A cel must be assigned on the timeline before you can draw on it. With a layer-folder cel, the folder name must match the assigned name.
- Renaming a cel in the Layer palette updates every timeline, even with the timeline disabled. A cel name longer than 64 characters can be assigned (3.2).

**Assigning cels ("cel specification")**
- Right-click (desktop) or long-press (tablet) a frame to get a pop-up list of cels. Typing a name in the field assigns a cel that does not exist yet.
- Animation > Edit track > Assign cel to frame opens a "Select layer" dialog. Older name: "Specify cel".
- Animation > Edit track > Assign multiple cels. Older name: "Batch specify cels". Settings:
  - Assign by value (Start/End number) or Assign by cel name (Start/End cel)
  - Number of frames per cel: the exposure, so 2 means "on 2s"
  - Number of repeats or Repeat to end
  - Add empty frames between cels
  - Skip cel numbers: for example, skipping 1 of cels 1-5 gives 1, 3, 5
- Assign cels at regular intervals (desktop): right-drag a span, pick a cel, and keep picking. Each pick is placed at the same spacing. Esc finishes.
- Holds and exposure: a cel stays on screen from its assigned frame until the next assigned cel or the end of the clip. A cel shows for N frames because the clip has no new assignment for N frames (manual model, not stated as a rule).
- Replace a cel by tapping the assigned cel and choosing another. Move it by dragging it to another frame on the same track.
- Duplicate an assigned cel with Copy/Paste, which also pastes to another track (only the assignment is copied), or by Alt-dragging within the track.
- Remove an assignment with Delete, or by leaving the pop-up field blank and pressing Shift+Enter. Leaving it blank and pressing Enter deletes the clip and all its assignments.
- Animation > Edit track > Create all supported cels creates a real layer for every assigned name that has none.
- Batch rename:
  - Animation > Edit track > Rename in timeline order (formerly "Standardize in order of timeline") renumbers cels by timeline order and reorders the Layer palette to match
  - Rename in layer order (formerly "Standardize in order of layers") renumbers cels by layer order
- Animation > Edit track > Select previous cel / Select next cel. These moved from the top of the Animation menu in 1.8.4.
- With 1.8.6, Layer > Change Selected Layer > Layer Above/Below, and Auto Actions that switch layers, also move the timeline frame.
- No dedicated "Set cels at regular intervals" menu command exists under that name. The function is the Assign multiple cels dialog plus the right-drag method. Older versions called it "Batch specify cels".
- Drawing on 2s or 3s is done by setting "Number of frames" in Assign multiple cels, or by right-drag spacing. There is no separate "on 2s" toggle (unverified that none exists).
- Frame duplication means copying the assignment (the same cel is reused, nothing is redrawn) or copying the clip. No "duplicate cel as a new drawing" command was found in the animation chapter (unverified). Simple Mode has a Duplicate frame command (see below).

**Animation materials (1.6.2)**
- Clips selected in the Timeline can be registered as an "Animation" material with Edit > Register material > Animation, then reused from the Material palette.

## Onion skin and light table

**Onion skin**
- Turn it on with Enable onion skin (Timeline palette command bar, or Animation > Show animation cels).
- With the timeline on, it shows the cels before and after the current one in timeline order. With the timeline off, it shows the cels above and below in layer order.
- Animation > Show animation cels > Onion skin settings:
  - Number of views, set separately for previous and next cels
  - Color mode: Color, Half color or Monochrome. Half color and Monochrome were added in 1.6.7, and Half color mimics the Stylos halftone.
  - Display color, separate for Previous frame and Next frame
  - Specify opacity level, with a start Opacity and a Step opacity that decreases per extra cel. The opacity UI was redesigned in 1.6.2.
- The onion skin colour is not applied inside a folder whose blending mode is Through.
- Show edited cel only (Animation > Show animation cels) cannot be turned on while onion skin is on.
- Animation > Light table > Register onion skin images freezes the current onion images into the cel-specific light table. The colour is kept, the opacity is not.
- A cel registered as a light table layer is not drawn as onion skin.

**Animation Cels palette (Window > Animation cels, 1.5.4)**
- Three areas:
  - Target cel: the cel being edited
  - Cel-specific light table: references linked to the target cel, which change when the target changes
  - General light table: references shown on every cel
- Property bar:
  - Reset position of layers on light table
  - Reverse layers horizontally / vertically on light table
  - Switch opacity target between All and Individual
  - Opacity
  - Color mode: Color, Half color or Monochrome, plus Change layer color
- Command bar:
  - Enable light table
  - Lock current animation cel as editing target (formerly "Fix current animation cel as editing target")
  - Select previous cel / Select next cel
  - New animation cel
  - Select and register file
  - Register selected layer
  - Deregister all images, or Deregister the selected image
  - Enable/disable light table tool
  - Show cel-specific light table
  - Show general light table
- Palette menu: Thumbnail size, Thumbnail display settings, Show properties bar, Show command bar.

**Light table layers**
- Registering a layer:
  - Drag a layer from the Layer palette onto either light table
  - Animation > Light table > Register selected layer (several layers at once is fine)
  - Select and register file: clip, BMP, JPEG, PNG, WebP, TIFF, Targa, PSD, PSB. Multi-layer files are merged. Files can also be dragged in from the OS on Windows, macOS and iPad.
  - Register layer copied from another canvas
  - Register onion skin images
- File registrations are stored by path. They disappear if the file or the canvas moves.
- Folders and layer masks are merged in the registered copy.
- Light table layers can be reordered by drag, and moved between the cel-specific and general light tables.
- Light table tool (Operation > Light table) moves, scales (green handles), rotates and flips the reference without changing its source. It has a Reset, numeric input and Advanced settings (Light table, Correction, Reference, Transformation settings, Image material).
- Light table tool snapping: since 4.0, through Enable snapping in Sub Tool Detail. Since 4.1, tapping outside the frame moves the reference point, and Shift-tap moves it in 45° steps. Since 5.1, dragging outside the handles rotates several selected light table layers.
- Animation > Light table > Move canvas to center: with two references, a slider repositions and rotates the canvas between them (the "rotate to the in-between" workflow).
- Animation > Light table > Deregister selected image from light table / Deregister all images from light table.
- Preferences > Animation (formerly the "Light table" category from 1.6.7, renamed to Animation in 2.2):
  - default Opacity, Color mode, Layer color and Sub color for new light table layers
  - Overall light table default opacity
- "Canvas light table" vs "layer light table": in CSP these are the General light table (every cel) and the Cel-specific light table (one cel). There are no separate features under those other names.

**Checking cel motion with keys (paper-style flipping)**
- Animation > Show animation cels > Check cel motion by key input:
  - number keys 1-9, F1-F9 or tablet edge keys T1-T9 jump to cels by layer order
  - the arrow keys flip through cels while held; up and left revert on release, right and down keep the last cel
- Animation > Show animation cels > Check surrounding cels by key input:
  - number keys 1-4 and 6-9 show up to 4 cels on either side, and 5 returns to the selected cel
  - F1-F9 and T1-T9 work the same way
- Dialog options:
  - When command is finished, go to the last shown layer
  - Only check visible layers
  - Prioritize display speed over quality (1.8.4)
  - Revert to original view
- Function keys were added in 1.7.1. 1.8.4 made hidden cels visible while flipping.
- With the light table on, flipping cycles through the light table layers instead of the folder's layers.

## Keyframes and 2D camera

**Layer keyframes (1.8.4)**
- Animation > Edit track > Enable keyframes on this layer, also a Timeline command-bar toggle. It works on layers, layer folders (applies to every child) and animation folders (applies to the whole folder).
- Keyframes are always on for 2D camera folder and audio tracks.
- Properties a keyframe can hold:
  - Transform: Position, Scale ratio, Rotate, Center of rotation
  - Opacity
  - Keyframe interpolation
  - Layer mask transform: Position, Scale, Rotate. Mask keyframes have their own track sub-row.
  - Audio volume
- Effects and filters cannot be keyframed (unverified as an explicit statement; the manual never lists them).
- Keyframes are set with the Object tool. Each canvas handle edit, or each Tool Property value change, writes a keyframe at the current frame. The Move layer tool also creates keyframes.
- Animation > Edit track > Edit layers with active keyframes temporarily lets you draw on a keyframed layer. Other tracks go semi-transparent until you switch track.
- Turning keyframes off hides them and keeps them. Turning keyframes back on restores them.
- Rasterizing a keyframed layer bakes the current frame's transform and turns the layer into a clip without keyframes (1.8.4).

**Keyframe editing**
- Add keyframe: Timeline button, Animation > Edit track > Add keyframe, or the pop-up menu. It records the current values.
- Select by tapping or by box-drag, across tracks. Shift+drag adds to the selection, Ctrl+drag removes from it. A box-drag also picks up track labels inside it.
- Move by drag, or by Cut/Paste. Duplicate by Alt+drag, or by Copy/Paste. Since 2.3, pasting onto a clip-less frame creates a clip, except on audio and movie tracks.
- Delete keyframe (button, menu Delete). Animation > Edit track > Delete all keyframes clears a whole track.
- Settings can only be changed one keyframe at a time. Interpolation can be changed for many keyframes at once.
- Interpolation types:
  - **Hold** (yellow icon): the value jumps at the next keyframe
  - **Linear** (green)
  - **Smooth** (blue): ease in and ease out
- Animation > Edit track > Switch keyframe to hold / linear / smooth interpolation (1.8.4) also works on a multi-keyframe selection.
- A keyframe icon shows smaller when it changes nothing compared with the previous keyframe.
- Since 4.0.3, objects and control points snap to rulers on keyframe-enabled layers.

**Graph Editor (1.8.4)**
- Open it with the Timeline palette's Graph Editor icon, or Animation > Animation curve > Graph Editor.
- Layout: a settings list with eye toggles and a "Show in list" filter. View toggles for animation curves, X graph, Y graph and Other (opacity, volume). The X curve is red, Y green, and other curves orange.
- Command bar:
  - Drag to zoom
  - Transport buttons
  - Loop play
  - Snap to X-axis / Snap to Y-axis
  - Add keyframe / Keyframe interpolation / Delete keyframe
  - Unpair handles
- Add keyframe adds to every curve in the frame. Alt+tap adds a key on one curve only, and Alt+click removes keys.
- Dragging a key moves it. Shift constrains the move to one axis. Ctrl+Shift+drag scales a selection of keys in time (pivot on the leftmost key) or in value (pivot on 0). Dragging empty curve space moves the whole curve.
- Bezier tangent handles adjust easing. Animation > Animation curve > Unpair handles breaks a key's tangents (the key turns square). Repeating the command restores them.
- Desktop: right-drag or the mouse wheel zooms.

**2D camera folder (1.8.4)**
- Animation > New animation layer > 2D camera folder. Since 3.1 a dialog sets the folder name and the output frame size.
- Layers and animation folders placed inside the folder are affected by the camera.
- Camera keyframes hold Position, Scale ratio, Rotate, Center of rotation, Opacity and interpolation. Set them with the Object tool by dragging the camera frame (the viewfinder) on the canvas, or numerically in Tool Property.
- Object tool Advanced settings for the camera: Operation, Correction, 2D camera, Transform image, Layer.
- The camera frame is the export area. Since 2.2 quick masks can go inside 2D camera folders.
- Animation > Playback settings > Render 2D camera toggles camera playback. Image sequence and movie export have an "Apply 2D camera effects" option, and GIF export always includes the camera.
- Animation > Show 2D camera frames, Show camera path and Show all field guides (1.8.4). The current guide groups the first two under "Show field guides".
- Motion paths, set in Preferences > Animation > Camera path:
  - Show these layers: Editing layers or 2D camera
  - Color and Opacity
  - Show field guides: Keyframe or All frames
  - Display in different colors, a gradient from First color to Final color
  - Show lines: Corners or Center of rotation
- The camera-path colours lived in Preferences > "Camera path/Camera" until 3.2 merged that category into Animation.
- The top edge of the camera frame is drawn with a thicker line.
- Changing the canvas size or resolution keeps the camera aspect ratio and the animation frames (3.1 fixes).
- Camera track labels can carry Toei Digital Exposure Sheet camera instructions (1.13). 2D camera data exports to xdts (1.13).

## Timesheet / exposure

- **No Toonz-style X-sheet view exists inside CSP.** The timeline palette is the exposure editor. The vertical sheet is the external Toei Animation Digital Exposure Sheet program, and CSP links to it.
- File > Export animation > Exposure sheet (EX):
  - CSV: row 1 holds the parent folder path joined by "/", row 2 the animation folder names, and the following rows the cel name and track label per frame. In-between labels are written as 〇 or ●, and frames are numbered from 1. CSP cannot re-import its CSV. This export was "Export time sheet (CSV)" in 1.5.4.
  - xdts (Digital Exposure Sheet Information, 1.8.4): only visible animation folders and 2D camera folders are written. Folders named S0-S9 become sound fields, and 2D camera data goes to the Camera field (1.13).
- File > Import > Exposure sheet (xdts, 1.8.4). Since 1.8.4 xdts can also arrive by copy/paste from another app.
- Animation > Timeline > Apply current exposure sheet to digital exposure sheet and Load changes to digital exposure sheet (Windows/iPad). They were renamed in 5.1.0 from "Apply Toei Animation Digital Exposure Sheet information to current exposure sheet" and "Load changes to Toei Animation Digital Exposure Sheet". They round-trip the total frames, cel timing and camera instructions. Locked folders are not updated.
- Animation > Timeline > Digital exposure sheet settings sets the install path (Windows). It was renamed in 5.1.0 from "Toei Animation Digital Exposure Sheet settings". The iPad equivalent is "Toei Animation Digital Exposure Sheet path".
- The 1.8.4 notes placed these Toei commands under Animation > Exposure sheet. The 5.1 notes place them under Animation > Timeline.

**Labels**
- Timeline labels mark a frame for the whole timeline and act as bookmarks. Animation > Label > Create timeline label / Delete timeline label. Text must be unique per canvas.
- Track labels:
  - Frame label: one frame
  - Ranged label: a span. Animation > Label > Create track label has a Range option (1.8.4).
  - The track label area opens with the "+" on the track. Right-click or long-press creates a label, and right-drag creates a ranged label.
  - Labels can be selected (4.1, with Shift/Ctrl and box-drag), edited, dragged, Alt-dragged to duplicate, cut, copied, pasted to another track, resized (range) and deleted.
  - The animation-folder track context menu has Delete track label (3.1).
- Preferences > Animation > Link clip operations with track labels (4.1): moving, copying or deleting a clip also carries the labels in its range.
- In-between labels:
  - Animation > Label > Create inbetween track label 〇 and Create inbetween track label ● (renamed in 1.13 from "Create inbetween track label" and "Create reverse sheet track label")
  - Desktop shortcut for regular spacing: right-drag between two frames, then Alt+Enter (〇) or Shift+Alt+Enter (●) repeats at the same spacing
- Camera labels on 2D camera tracks: a "Select from List" of Toei camera instructions (1.13). Turning it off allows free text.
- In-betweens in CSP are markers only. There is no automatic in-betweening or tweening of drawings, only keyframe interpolation of transforms and opacity (unverified that none exists; none found on official pages). Simple Mode TIPS mention "Inbetweening (adding intermediate frames)" as a frame operation.

**Storyboard / "Story" (EX)**
- 1.5.4: the Story menu > Change basic page settings / Change basic work settings gained animation settings, so multi-page (multi-cut) works can be animations.
- New-dialog animation projects take Story name, Number of stories, Set file name automatically and Manage files using folders (cmc). 3.1 added an option to show Number of stories on the canvas.
- Timeline names can be generated from Story name + Number of stories + Scene + Shot (3.1 fix).
- Android 4.2.6 fix: Clip Studio storyboard files (.cdnf) import correctly. They come from the separate Clip Studio storyboard app, so this is not a CSP animation feature as such.

## Playback and preview

- Animation > Play/Stop, or the Timeline button. Esc, or tapping another palette, stops playback.
- Animation > Playback settings (formerly "Settings of play"):
  - Play in real time: frames may drop. This is the only mode that plays audio.
  - Play all frames: every frame shows, so playback may run slow, and audio does not play
  - Loop play (also a Timeline button)
  - Render 2D camera
  - Render before starting playback: pre-renders the playback range
  - Prefer speed: playback resolution drops automatically, and keyframed layers use nearest-neighbour interpolation
  - Prefer quality
- Render cache: played frames are cached, and editing the canvas or the timeline discards the cache. With Prefer speed the cache is discarded on zoom change. With Prefer quality the cache for the previous zoom is kept.
- View > Show playback fps overlays the actual fps. Since 1.6.2 the palette shows the playback speed.
- Playback range = the Start frame and End frame markers.
- 2.2: Timeline playback uses less processing power.
- Animation > Show animation cels > Show edited cel only: hides everything except the selected cel.
- The manual documents no playback-speed multiplier (0.5x, 2x). Speed follows the timeline fps (unverified that none exists).
- No reverse or ping-pong playback was found in any official source (unverified that none exists). Export loops are forward only (GIF Loop count).
- Simple Mode playback (4.2.6): changed so "each frame is easier to view". Simple Mode runs at a fixed 12 fps (ClipStudioOfficial TIPS 11421).

## Audio and video

**Audio (1.8.4)**
- File > Import > Audio. Formats: 8- or 16-bit uncompressed WAV, MP3, Ogg. WAV files with extra chunks are accepted since 3.0, and unplayable files raise a message since 3.0. The timeline must be enabled.
- Drag and drop works on Windows, macOS and iPad. Since 1.8.4 audio can also be pasted from another app.
- Animation > New animation layer > Audio creates an empty audio track and layer.
- Several files imported into one audio track share it. Play tracks simultaneously by creating several audio tracks.
- Volume is keyframed with the Object tool: Tool Property > Volume, plus the playback start time in Advanced > Audio.
- Waveforms show on audio clips. Their visibility was improved in 3.0.
- Animation > Audio scrubbing (3.0): selecting a frame plays the audio from that point, and dragging the marker across frames plays that span.
- Audio clips can be trimmed, moved, split, copied and merged. Time-stretch does not apply to audio.
- Lip sync: there is no dedicated feature. The workflow is audio scrubbing plus cel assignment (unverified that none exists; no official mention found).
- Feature chart (Ver. 4.0/5.0 column): "Import sound recordings as an audio layer". It most likely corresponds to 3.2.0, "import the audio data in a movie file as an audio layer when importing a movie file" (mapping unverified).

**Video / rotoscoping**
- File > Import > Movie (1.5.4) creates a file object layer and a movie track. Formats: Windows AVI, MP4, MOV (MP4 and MOV since 1.6.2). macOS, iPad and iPhone MOV and MP4. Android MP4. Codec support depends on the OS.
- Since 1.8.4, MOV and MP4 can be pasted from other apps.
- 3.2: movies can be imported straight from the device (iPad/iPhone via From photo library; Galaxy, Android and Chromebook via From device), together with their audio as an audio layer. File objects now follow the video's rotation metadata.
- 4.0: File > Create new from movie, Create new from photo library (iOS) and Create new from device storage (Android) create a canvas matching the video.
- Movie tracks support keyframes. They cannot be time-stretched, and keyframes cannot sit on clip-less frames of movie tracks (2.3).
- Rotoscoping = drawing on cels above the movie track. The Object tool edits the movie as a file object.

## Export

All of these are under File > Export animation.

**Image sequence (1.5.4)**
- Formats: BMP, JPEG, PNG, WebP, TIFF, Targa.
- Options:
  - Preset (3.0)
  - Export to
  - File prefix (formerly "Name") and File suffix (3.1)
  - Separator (3.1)
  - Start number
  - JPEG quality
  - Export draft (1.8.6)
  - Export frames: output, overflow and title-safe frames (1.8.6)
  - Embed ICC profile (4.0)
  - Drawing area: Output frame, Overflow frame, Entire canvas, Selection area (1.8.6)
  - Output size
  - Apply 2D camera effects (1.8.4)
  - Frame export range
  - Frame rate
- DEBUT lacks Export draft, Export frames, ICC and Drawing area.

**Animated GIF (1.5.4)**
- Width/Height, Export range, Frame rate, Playback time readout, Dithering.
- Loop count: a number or Unlimited (1.6.7).
- Export transparency: added as "Make background transparent" in 2.1 and renamed in 4.1.
- The 2D camera is always applied.

**Animated sticker (APNG) (1.6.7)**
- Same flow as GIF, plus Delete blank spaces and Color reduction (256 colours + alpha).

**Animated WebP**
- Same flow as GIF, plus Export transparency and Compression method: Prioritize quality, or Prioritize file size with a Quality value.
- The version is unverified. Most likely 3.0, when WebP import and export arrived.

**Movie (1.5.4)**
- Formats: Windows AVI or MP4 (MP4 since 1.6.2). macOS MP4 or MOV. iPad MP4 or MOV. Android MP4.
- Options:
  - AVI version (Windows)
  - Audio settings: sampling rate, bits, mono or stereo
  - Width/Height
  - Apply 2D camera effects
  - Frame rate
  - Enable transparency (AVI, Windows)
- Audio has been muxed into movies since 1.8.4. The maximum MP4 size went up in 4.0. Export was made more stable in 5.1.

**Audio (1.8.4)**
- WAV (sampling rate, bits, channels) or Ogg (quality), with an export frame range. The range is not available in DEBUT.

**Export animation cels (EX, 1.5.4)**
- Exports each cel as an image, with one subfolder per animation folder. Formats: BMP, JPEG, PNG, WebP, TIFF, Targa.
- Options:
  - Preset (3.0)
  - Export folder and Export folder name
  - File name format: Cel name, Sequence number, Animation folder name + cel name, Animation folder name + number (folder-name formats since 1.8.6)
  - File prefix, File suffix and Separator (3.1)
  - Export range: Overflow frame or Entire canvas
  - Export drafts within animation cels (renamed in 1.8.6)
  - Export frames
  - Export layers not in animation folders (1.8.6)
  - Embed ICC profile (4.0; disabled with PaintMan)
- Export for PaintMan: separates binary main lines and colour lines, with shadow planes from draft fills.
  - The "Line width" dialog with preview arrived in 1.6.2.
  - It became "Export settings for PaintMan" in 3.1: up to 7 colour lines with per-colour width, a General line width, an eyedropper and a preview target.
  - WebP disables it (3.0.2).

**OpenToonz Scene File (Windows/macOS, 1.6.7)**
- Exports cels as Toonz raster levels (.tlv), colours as a palette (.tpl) and the timeline as a .tnz scene.
- Relative paths since 1.7.8, which need OpenToonz 1.2+.
- Advanced export settings dialog (3.1): Enable anti-aliasing, and the same line-colour and width settings as PaintMan.

**Exposure sheet (EX)**
- CSV or xdts. See Timesheet / exposure.

**Other**
- Export settings now persist across launches (1.7.4).
- iPad Quick Share converts a timeline canvas into a video for sharing (1.9.5).
- Timelapse is a separate feature, not animation export.

## Menu commands (Animation menu, full list)

Built from the current user guide and the release notes. Older names are in brackets.

- **Animation folders and cels** (explanation entry)
- **New animation layer**
  - Animation folder [New animation folder]
  - 2D camera folder
  - Audio
- **New animation cel**
- **Edit track**
  - Assign cel to frame [Specify cel]
  - Assign multiple cels [Batch specify cels]
  - Create all supported cels
  - Rename in timeline order [Standardize in order of timeline]
  - Rename in layer order [Standardize in order of layers]
  - Delete / Cut / Copy / Paste (cels, clips, keyframes, track labels)
  - Set as first displayed frame
  - Set as last displayed frame
  - Merge clips [Clip > Combine / Combine clips]
  - Split clip [Clip > Divide / Divide clip]
  - Select previous cel
  - Select next cel
  - Add keyframe
  - Delete all keyframes
  - Enable keyframes on this layer
  - Edit layers with active keyframes
  - Switch keyframe to hold interpolation
  - Switch keyframe to linear interpolation
  - Switch keyframe to smooth interpolation
- **Animation curve**
  - Graph Editor
  - Unpair handles
- **Play/Stop**
- **Playback settings** [Settings of play]
  - Play in real time
  - Play all frames
  - Loop play
  - Render 2D camera
  - Render before starting playback
  - Prefer speed
  - Prefer quality
- **Audio scrubbing** (3.0)
- **Move frame**
  - Go to start
  - Go to end
  - Go to previous frame
  - Go to next frame
  - Previous keyframe
  - Next keyframe
  - Go to specified frame
  - Go to timeline label
- **Label**
  - Create timeline label
  - Delete timeline label
  - Create track label (with Range)
  - Delete track label
  - Create inbetween track label 〇 [Create inbetween track label]
  - Create inbetween track label ● [Create reverse sheet track label]
- **Timeline**
  - Enable timeline (moved here in 1.8.4)
  - New timeline
  - Go to previous timeline / Go to next timeline (1.7-era list; current presence unverified)
  - Change settings
  - Change frame rate
  - Manage timeline
  - Insert frame (1.9.1)
  - Delete frame (1.9.1)
  - Apply current exposure sheet to digital exposure sheet (Windows/iPad; renamed in 5.1)
  - Load changes to digital exposure sheet (Windows/iPad; renamed in 5.1)
  - Digital exposure sheet settings (Windows) / Toei Animation Digital Exposure Sheet path (iPad)
  - Delete motion of selected layer / Delete motion of all layers: removed in 1.8.4
- **Show animation cels**
  - Show edited cel only
  - Enable onion skin
  - Onion skin settings
  - Check cel motion by key input
  - Check surrounding cels by key input
- **Light table**
  - Enable light table
  - Lock current animation cel as editing target [Fix current animation cel as editing target]
  - Register selected layer
  - Select and register file
  - Register layer copied from another canvas
  - Register onion skin images
  - Deregister selected image from light table
  - Deregister all images from light table
  - Move canvas to center
- **Show 2D camera frames** / **Show camera path** (grouped as "Show field guides" in the current guide)
- **Show all field guides**

Related commands in other menus:
- File > New (Animation project / Create animated illustration)
- File > Create new from movie
- File > Import > Movie / Audio / Exposure sheet
- File > Export animation > Image sequence / Animated GIF / Animated sticker (APNG) / Animated WebP / Movie / Audio / Export animation cels (EX) / OpenToonz Scene File / Exposure sheet (EX)
- Edit > Register material > Animation
- Edit > Canvas Properties (animation settings and the animation frame)
- View > Show playback fps
- Window > Timeline / Animation cels
- Operation tool > Edit timeline / Light table sub tools
- Preferences > Animation

## Shortcuts

- **Default menu shortcuts:** the 1.x guide's Animation menu shortcut table (2018 snapshot) lists no default key for any Animation menu command. Every command can be assigned in Shortcut Settings. Current defaults are (unverified).
- Documented fixed or modifier interactions:
  - Esc: stop playback, or close the regular-interval assign pop-up
  - Enter in the Edit timeline tool: assign a cel to the selected frame
  - Pop-up cel field: blank + Enter deletes the clip and its assignments. Blank + Shift+Enter removes only that assignment.
  - Right-drag on frames (desktop): assign cels at regular intervals. Right-drag on the track label area creates a ranged label.
  - Alt+Enter / Shift+Alt+Enter after a right-drag: in-between label 〇 / ● at a repeated spacing
  - Alt+drag a cel, keyframe or label: duplicate. Alt+drag a clip edge: time stretch. Alt while dragging a folder clip: do not extend the children.
  - Ctrl/Shift+click: multi-select cels or labels. Ctrl+click: multi-select clips. Shift+drag adds to a keyframe/label selection and Ctrl+drag removes from it.
  - Graph Editor: Shift+drag constrains the axis. Ctrl+Shift+drag scales keys. Alt+tap adds a key to one curve. Right-drag or the wheel zooms.
  - Ctrl+Space+drag zooms the timeline. Space+drag scrolls the Timeline, Layer and Animation cels palettes.
  - Check cel motion/surrounding: 1-9, F1-F9, arrow keys, edge keys T1-T9 (see "Checking cel motion").
- Step frame / next keyframe: Animation > Move frame > Go to previous/next frame and Previous/Next keyframe. All can be assigned as shortcuts or Auto Action steps. No defaults are documented.
- Hardware: Surface Dial (Windows) and Tabmate stick can be set to move along the timeline (1.6.7). Edge keyboard keys can be used on tablets.
- Companion mode (smartphone remote, all platforms since 1.12.0) has no documented animation-specific controls. Animation commands are only reachable as general shortcuts (unverified).

## Mobile / Simple Mode / Companion specifics

- Animation works in Studio Mode on iPad, iPhone, Galaxy, Android and Chromebook with the same palettes. Exports use the Files app or File Picker.
- Simple Mode animation (iPad, iPhone, Android, 4.2.0), per the release notes and ClipStudioOfficial TIPS 11421:
  - Starting points: ... menu > Create animation (copies the illustration), or New canvas > Animation
  - Frame operations: add (+), Duplicate, Delete, long-press drag to reorder
  - Onion skin toggle, ▶ playback, fixed 12 fps
  - Export as MP4
  - Each frame has its own layer palette
  - PRO/DEBUT 24 frames, EX unlimited
- 4.0: Simple Mode New canvas gained Create from movie and the vertical/square video presets.
- 4.2.6 Simple Mode tweaks:
  - Changed playback
  - Confirmation when switching to Studio Mode
  - Faster add, duplicate and delete on long animations
  - Onion skin restored after switching apps
- TIPS 9951 (Studio Mode overview) says Simple Mode cannot use the full animation features.

## Animation-specific tool behaviours (checked against the requested list)

- "Animation cel auto-create when drawing" / "Create new cel on drawing": **not found** in official docs. The closest are Preferences > Animation > "Add cel to frame when adding layer" (2.2, assigns on layer creation) and the pop-up field's ability to assign a cel name that has no layer yet. Drawing on an unassigned layer is blocked (unverified that no such option exists).
- "Show only selected cel" = Animation > Show animation cels > **Show edited cel only**.
- Since 2.2, Edit > Shading Assist and quick masks work inside animation folders: results go into a folder or above the animation folder.
- Since 1.8.6, Colorize places its result above the animation or keyframe folder.

## Version history (feature -> version)

| Feature | Version |
|---|---|
| Animation introduced: Timeline palette, animation folders, Animation cels palette, light table, onion skin, Animation menu, Edit timeline and Light table sub tools | 1.5.4 (2016-03) |
| Export animation: image sequence, animated GIF, movie | 1.5.4 |
| Movie import as file object layer | 1.5.4 |
| EX: Export animation cels, time sheet CSV export; Story menu animation settings | 1.5.4 |
| PRO/DEBUT animation capped at 24 frames ("Create moving illustration") | 1.5.4 |
| Timeline split view, right-click track menu, pinch zoom, per-second background colour, playback speed readout | 1.6.2 |
| Animation materials (Register material > Animation) | 1.6.2 |
| MP4 export; MP4/MOV import (Windows), MP4 import (macOS); PaintMan line-width preview | 1.6.2 |
| APNG export | 1.6.7 |
| OpenToonz Scene File export (Windows/macOS) | 1.6.7 |
| Half color / Monochrome for light table and onion skin; Light table preferences category | 1.6.7 |
| Timeline thumbnails, Thumbnail size/display settings, cel numbers on the track | 1.6.7 |
| GIF Loop count; Frame rate in Create moving illustration | 1.6.7 |
| Surface Dial / Tabmate move along the timeline; Space+drag palette scroll | 1.6.7 |
| Function keys for Check cel motion / surrounding | 1.7.1 |
| Export animation settings persist | 1.7.4 |
| OpenToonz relative paths | 1.7.8 |
| Audio tracks: import, export, audio in movies, volume keyframes | 1.8.4 (2018-11) |
| 2D camera folder, Render 2D camera, Apply 2D camera effects on export | 1.8.4 |
| Layer keyframes: transform and opacity; Enable keyframes on this layer; Edit layers with active keyframes | 1.8.4 |
| Hold / Linear / Smooth interpolation commands | 1.8.4 |
| Graph Editor (Animation curve) | 1.8.4 |
| Show 2D camera frames, Show camera path, Show all field guides; Camera path/Camera preferences | 1.8.4 |
| Track label area; ranged track labels | 1.8.4 |
| xdts exposure sheet import/export; Toei Digital Exposure Sheet link (Windows) | 1.8.4 |
| Image interpolation setting for new animations | 1.8.4 |
| Edit track submenu reorganisation; Enable timeline moved to Timeline; Delete motion commands removed | 1.8.4 |
| Prioritize display speed over quality in the key-check dialogs | 1.8.4 |
| Paste MOV/MP4/WAV/MP3/OGG/XDTS from other apps | 1.8.4 |
| Image sequence: Export draft, Export frames, Drawing area | 1.8.6 |
| Export animation cels: Export layers not in animation folders, folder-name file naming | 1.8.6 |
| Insert frame / Delete frame | 1.9.1 |
| "Create folder and insert layer" / "Ungroup layer folder" in the track menu | 1.9.1 |
| iPad Quick Share (video from timeline) | 1.9.5 |
| Clip colours changed for visibility | 1.9.7 |
| Timeline drag threshold adjusted | 1.10.0 |
| Companion mode on all platforms (no animation-specific features) | 1.12.0 |
| Toei camera instructions on 2D camera track labels; 2D camera data in xdts; in-between labels renamed 〇/● | 1.13.0 (2022-12) |
| Transparent animated GIF (Make background transparent) | 2.1.0 |
| Preferences > Animation: Add cel to frame when adding layer, Remove cel when deleting/moving layer, How to paste to cels, Automatically extend clip length; Light Table category renamed Animation | 2.2.0 |
| Lighter timeline playback; quick masks in 2D camera folders; Shading Assist in animation folders | 2.2.0 |
| Pasting keyframes onto clip-less frames creates a clip; no keyframes on clip-less movie/audio frames | 2.3.0 |
| Audio scrubbing | 3.0.0 (2024) |
| Better audio waveform visibility; WAV with extra chunks | 3.0.0 |
| Export presets for image sequence and animation cels | 3.0.0 |
| WebP import/export (animated WebP export version unverified) | 3.0.0 |
| Colour-coded layers/cels in the Timeline (Show palette color); Timeline colour refresh | 3.1.0 |
| Image sequence File prefix/suffix; cels File suffix/Separator | 3.1.0 |
| 2D camera folder dialog (name, output frame size) | 3.1.0 |
| Canvas Properties add/delete the animation frame | 3.1.0 |
| PaintMan / OpenToonz export settings with 7 colour lines | 3.1.0 |
| Delete track label in the track context menu; Set as start/end frame context menu; Change settings recordable in Auto Actions | 3.1.0 |
| Story: Number of stories shown on canvas | 3.1.0 |
| Movie import from device or photo library on mobile; audio track extracted from movie | 3.2.0 |
| Camera Path/Camera preferences merged into Animation | 3.2.0 |
| File > Create new from movie (+ mobile equivalents); vertical/square video presets | 4.0.0 |
| Embed ICC profile in image sequence and animation cels export; larger MP4 export size | 4.0.0 |
| Snapping for the Light table and Object tools (including keyframed layers) | 4.0.0 / 4.0.3 |
| Track labels selectable and multi-select with keyframes; Link clip operations with track labels | 4.1.0 |
| GIF "Transparent background" renamed "Export transparency" | 4.1.0 |
| Light table tool reference-point tap and Shift 45° | 4.1.0 |
| Simple Mode animation (iPad/iPhone/Android) | 4.2.0 |
| Simple Mode animation playback and responsiveness tweaks | 4.2.6 |
| Faster frame switching with the light table on | 5.0.4 (section placement; unverified) |
| Rotate multiple light table layers by dragging outside the handles | 5.1.0 |
| Toei exposure sheet commands renamed to "digital exposure sheet" | 5.1.0 |
| More stable movie export; Light table and Timeline edit tool icons selectable | 5.1.0 |
| Fix: Export animation cels on iPad/iPhone/Android | 5.1.1 |
| Feature chart "Import sound recordings as an audio layer" | 3.1-3.2 era (exact version unverified) |
| Change frame rate command, Go to previous/next timeline | before 1.7.1 (exact version unverified) |
| Command renames (Specify cel -> Assign cel to frame, Standardize -> Rename in ... order, Settings of play -> Playback settings, Fix -> Lock current animation cel) | between 1.8.4 and the current guide (unverified) |
