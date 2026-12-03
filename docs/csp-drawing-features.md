# Clip Studio Paint: drawing features by version (1.9 to 5.1)

Inventory of the drawing, painting, inking and colouring features that Clip Studio Paint (CSP)
added between Ver. 1.9 (2019) and Ver. 5.1.x (2026), scraped from the official CELSYS release notes
and "What's new" pages. Scope is drawing only. 3D models/poses, animation, cloud, subscription,
Companion Mode, materials management and file formats are left out unless they directly change how
you draw.

Sources (all official CELSYS pages):

- Ver. 5.x release notes: https://www.clipstudio.net/en/dl/release_note/latest/
- Ver. 5.0 announcement: https://www.clipstudio.net/en/news/202603/11_01/
- Ver. 4.x release notes: https://www.clipstudio.net/en/dl/release_note/v4/
- Ver. 3.1 to 3.2 release notes: https://www.clipstudio.net/en/dl/release_note/v3/
- Ver. 3.0 release notes: https://www.clipstudio.net/en/dl/release_note_old/v3/
- Ver. 2.x release notes: https://www.clipstudio.net/en/dl/release_note/v2/
- Ver. 1.x release notes: `https://www.clipstudio.net/en/dl/release_note/`. The live site has
  dropped the Ver. 1 page, so these were read from Wayback Machine snapshots of that official URL
  (the snapshot is linked in each 1.x section).
- Feature-by-version chart: https://www.clipstudio.net/en/functional_list_ver/

Notes:

- From Ver. 5.0, CELSYS renamed "Sub Tool" to "Tool", "Tool Property" to "Tool Settings" and
  "Sub Tool Detail" to "Advanced Tool Settings". This file uses whichever name the source used.
- "(EX/PRO)" means the feature is not in DEBUT or Simple Mode.
- Ver. 1.13.0 (Dec 2022), 1.12.3, 1.10.6, 1.9.7 and most x.y.z patch releases contain no new
  drawing features (bug fixes, UI colours, accounts), so they have no section of their own.

---

## Ver. 5.1.4 (September 8, 2026)

Source: https://www.clipstudio.net/en/dl/release_note/latest/

- Smart Shape polyline detection: a V-shaped stroke now becomes a polyline instead of a triangle.
- Smart Shape finger tap: the Smart Shape Launcher opens on a finger tap while editing, even when fingers and pen have different tools.
- Sub View colour pick without lifting (iPad/iPhone/Android, EX/PRO): you can now pick colours from the Sub View image preview without moving the pen.
- Effect filter dialogs: the dialogs for Crystallize, Inflate and Drop shadow were redesigned.

## Ver. 5.1.0 / 5.1.1 (mid-2026; 5.1.1 released July 31, 2026)

Source: https://www.clipstudio.net/en/dl/release_note/latest/ (the page dates 5.1.0 "March 13, 2026", which looks like a typo since 5.0.0 shipped March 11)

- Watercolor edge style, Vivid: a new Style option on the brush Watercolor edge setting draws clear, high-contrast edges.
- Watercolor edge style on layers (EX/PRO): the same Vivid style in Layer Properties > Border effect > Watercolor edge.
- Reflect opacity for Edge border effect (EX/PRO): semi-transparent strokes keep their inner edge free of the outline, so border edges come out smoother.
- Glow filter: Filter > Effect > Glow adds a luminous effect to bright areas. Also in Quick Effects.
- Inflate filter: Filter > Effect > Inflate gives a puffy, inflated texture. Also in Quick Effects.
- Drop shadow filter: Filter > Effect > Drop shadow adds a drop shadow to the drawing. Also in Quick Effects.
- Smart Shape menu commands: Edit > Smart Shape with these options:
  - "Hold at end of stroke" on/off toggle.
  - Correct current stroke: applies Smart Shape to the last stroke drawn.
  - Edit shape.
  - Switch line shape.
  All of them can be bound to shortcuts or the command bar.
- Smoother Smart Shape ellipses on vector layers (EX/PRO): elongated ellipses render more smoothly.
- Smart Shape canvas navigation: in Smart Shape edit mode you can move, rotate and zoom the canvas with modifier key plus drag.
- Lab colour slider: Lab colour space was added to the Color Slider palette, and you can choose any L/a/b parameter as the slider base.
- Lab readout: Lab values can be shown at the bottom of the Color Wheel and Color Set palettes.
- Mesh points editable after moving (EX/PRO): you can change the number of Mesh Transformation points even after moving a point.
- Mesh selection box follows rotation (EX/PRO): the bounding box of multiple selected mesh points aligns with the mesh rotation.
- Rotate mesh in "Select grid points" mode (EX/PRO): in that drag mode the mesh can still be rotated.
- Exclude balloon layers for reference (EX/PRO): Fill, Eyedropper and similar tools can treat text and speech balloons separately as reference.
- Exclude balloon layers in Select layer (EX/PRO): the Select layer tool can pick text and balloons separately.
- Separate Text/Balloon selectable objects (EX/PRO): the Object tool's "Text/Balloon" selectable-object option was split into Text and Balloon.
- Vector click precision (EX/PRO): the Object tool no longer selects a vector line when you click away from it.
- Transformation launcher: the launcher hides while you drag handles, and gains a button that opens Advanced Tool Settings (EX/PRO).
- Limit display scale: Preferences > Canvas can restrict zoom to a range for tools and gestures.
- Navigator canvas frame toggle: the Navigator palette menu can show or hide the red view frame on its preview.
- New cursor types: "Brush size and triangle" and "Brush shape and triangle" in Preferences > Cursor.
- Search Layer multi-select: Shift-click selects several layers in the Search Layer palette.
- Sub View context menu: right-click/long-press on the Sub View preview to import or delete images.
- Longer timelapse presets: export lengths of 120, 180 and 300 seconds.
- Android palm rejection: the OS-standard palm rejection is now supported.
- Stroke preview prediction method (Android): Preferences > Tool can switch the prediction method used for stroke preview.
- Android mouse buttons: right and middle mouse clicks can be configured in Modifier Key Settings.
- Smoother pressure after Smart Shape: pen pressure carries over more smoothly when a stroke is converted to a curve or continuous curve.

## Ver. 5.0.4 (April 21, 2026)

Source: https://www.clipstudio.net/en/dl/release_note/latest/

- Smart Shape angle snap: holding Shift in Smart Shape edit mode snaps shapes and control points to fixed angles.
- Smart Shape regularisation: a triangle can always become equilateral, a quadrilateral a rectangle or square, and an ellipse a perfect circle.
- Smart Shape launcher order: the shape detected first now appears at the left end of the launcher.

## Ver. 5.0.0 (March 11, 2026)

Sources: https://www.clipstudio.net/en/dl/release_note/latest/ and https://www.clipstudio.net/en/news/202603/11_01/

- Smart Shape: hold the pen still at the end of a stroke and any pen or brush stroke turns into a clean straight line, curve, polyline or figure (ellipse, triangle, rectangle and so on), with no switch to a Figure tool. A launcher lets you change the shape and edit control points. Toggle it in Preferences > Tool > Smart Shape.
- Tonal Correction on multiple layers: every Edit > Tonal Correction command can be applied to several selected layers at once.
- Faster raster transforms: rotate, scale, Free Transform, Mesh Transformation and Puppet Warp on raster layers are faster.
- Hide all visible draft layers (EX/PRO): one Layer menu command hides every draft layer, and a second tap restores them.
- Control point Shift constraint (EX/PRO): Shift-dragging with the Control point tool moves points horizontally, vertically or at 45 degrees even with snapping off.
- Correction snaps to grid (EX/PRO): Post correction and Vector magnet adjustments snap to the canvas grid when only grid snapping is on.
- Sub View import from clipboard: images on the clipboard can be loaded into the Sub View palette.
- Pop-up tool palettes: tapping the active tool icon pops up its Tool Group and Tool Settings palettes, and tapping the colour icons pops up the Color Wheel and Color Set palettes.
- Ver. 5.0 bundle (listed as new in 5.0 for perpetual-licence users, actually shipped across 4.x): Blending quality, Speed and Quality anti-aliasing, stroke preview to cut lag, Velocity dynamics graph, faster Fill, bounding box aligned to the object, Delete empty/hidden layers, colour profile per canvas.

## Ver. 4.2.0 (December 2, 2025)

Source: https://www.clipstudio.net/en/dl/release_note/v4/

- Blending quality (Ink): High quality gives smoother blending with the Running color mixing mode.
- Blur tool respects selection: the Blend > Blur tool no longer pulls colours from outside the selection.
- Blur tool respects reference lines: with Anti-overflow > "Do not cross lines of reference layer", Blur does not mix colours across reference lines.
- Direction-independent blur: the blended area of the Blur tool no longer depends on stroke direction.
- Stroke preview to reduce brush lag: shows a predicted line while you draw with high stabilization. Its Display settings (Automatic, etc.) decide when the preview appears.
- Speed and Quality anti-aliasing: a new Anti-aliasing option renders large brushes faster at slightly blurrier quality.
- Faster watercolor-edge brushes: brushes with Watercolor edge draw faster.
- Faster and more accurate Fill: the Fill tool responds faster and fills more accurately.
- Faster Watercolor edge layer effect: Border effect > Watercolor edge processes faster.
- Pen tilt on Android: brush tip angle can follow pen tilt.
- Puppet warp in Simple Mode (EX/PRO, tablet/phone).
- Colour profile per canvas: a Color profile can be set in the New dialog and Canvas Properties, which keeps RGB/CMYK display consistent.
- Wide colour gamut display (iPad/iPhone/Android, EX/PRO): a preference that switches the whole app to wide gamut.

## Ver. 4.1.0 / 4.1.4 (July 29, 2025 / September 4, 2025)

Source: https://www.clipstudio.net/en/dl/release_note/v4/

- Velocity dynamics graph: a Velocity graph in the brush Dynamics settings makes size, opacity and so on grow with stroke speed.
- Velocity shown in stroke preview: the palette stroke preview reflects velocity dynamics.
- Rotatable transform bounding box: the Edit > Transform bounding box can be rotated to match the object's orientation.
- Delete layers (empty/hidden): one Layer menu command deletes all empty layers or all hidden layers.
- Dynamic Eraser: a new Eraser sub tool.
- Better colour mixing: Blend and Running color mix more naturally at opacity below 100, with textures, with Watercolor edge, and inside selections.
- Smoother slow-stroke stabilization: "Increase stabilization when drawing slowly" now keeps the line smooth when the pen lifts.
- Colour profile preview in colour palettes (EX/PRO): the Color Wheel and other palettes reflect the profile preview.
- Sub View Shift multi-select (EX/PRO).
- Parallel eye level (EX/PRO): drawing two horizontal lines with the Perspective ruler tool now creates a parallel eye level.
- Edge border effect always visible when zoomed out (EX/PRO).
- Stroke preview direction (4.1.4): the left edge of the palette stroke preview now shows the slowest-speed settings and the right edge the fastest.
- Chromebook pen orientation (4.1.4): pen orientation can drive brushes.

## Ver. 4.0.0 (March 12, 2025)

Source: https://www.clipstudio.net/en/dl/release_note/v4/

- Puppet warp (EX/PRO): Edit > Transform > Puppet warp builds a mesh over the selection, and you pin points to bend the drawing.
- Snap to objects (EX/PRO): moving or transforming vector layers, rulers, text and so on snaps to other objects. Works with the Object, Light table and Control point tools, Text, and Edit > Transform.
- Snap menu (EX/PRO): View > Snap groups these toggles:
  - canvas edge / inner border
  - frames
  - objects
  - control points
  - rulers
  - special rulers
  - grid
  - snap guides
- Magnetic lasso: a Lasso category for selection tools whose Magnetic lasso option snaps the selection to lines on the reference layer.
- Lasso selection mode, Multiple input: build a lasso selection from several strokes (Single stroke keeps the old behaviour).
- Lens blur: Filter > Blur > Lens blur gives camera-like bokeh blur. Also in Quick Effects.
- Crystallize: Filter > Effect > Crystallize gives a kaleidoscope-like mosaic.
- Colour Settings live preview: changes in the Color Settings dialog preview on the canvas.
- Faster Mesh Transformation (EX/PRO): shows a low-quality preview while dragging.
- Faster Edge border effect (EX/PRO).
- Multi-select sub tools: select, move, delete, export, register and save-as-default several sub tools (brushes) at once, with checkboxes and Ctrl/Shift. Brushes can also be exported as one group file.
- Parallel curve ruler vector snapping (EX/PRO): fewer sharp control points appear on curves drawn snapped to a parallel curve ruler.

## Ver. 3.2.0 (December 3, 2024)

Source: https://www.clipstudio.net/en/dl/release_note/v3/

- Quick Filters and Quick Effects: a preview-driven panel for colour filters and effects (blur and so on) in the Studio Mode Filter menu.
- Sub View multi-select and reorder (EX/PRO): checkboxes, multi-select and drag-reorder in the Sub View image list.
- Selection layers as foreground reference: Auto Select and Eyedropper treat selection layers and quick masks as foreground layers.
- Ruler frame edit commands (EX/PRO): Cut, Copy and Erase act on a ruler while its resize frame is shown.
- Pressure from finger input (Android): "Convert finger input with pressure into pen input" for pens that are not recognised.

## Ver. 3.1.0 (July 30, 2024)

Source: https://www.clipstudio.net/en/dl/release_note/v3/

- Tool Slider palette: a new palette of brush size and opacity sliders on desktop and tablet.
- Tool reorganisation:
  - Pen and Marker merged.
  - Pencil renamed to Sketch and merged with Pastel.
  - Ink brushes moved into Watercolor.
  - New Comic tool group holding Balloon, Frame border, Focus lines and Speed lines.
  - Zoom tool moved under Move.
- Rough pen: a new Pen sub tool.
- Rough rectangle frame (EX/PRO): a hand-drawn-looking frame border tool.
- Rough rounded balloon (EX/PRO): a hand-drawn speech balloon tool.
- Fill tool cleanup: "Leftover pen" (renamed and retuned), and Lasso fill moved into the Fill tool.
- Brush shape presets revamped (EX/PRO).
- Fisheye ruler stroke quality (EX/PRO): lines snapped to a fisheye perspective ruler come out cleaner and more consistent.
- Shift-rotate vector frames in 45-degree steps (EX/PRO).
- Convert to lines and tones presets (EX): the redesigned dialog can save presets.
- Timelapse "Prioritize file size" recording mode.
- Apple Pencil Pro Squeeze support (iPad).
- Palette at Apple Pencil tip (iPad): the colour or ink palette opens at the pencil tip when hover is available.

## Ver. 3.0.5 (May 30, 2024)

Source: https://www.clipstudio.net/en/dl/release_note_old/v3/

- Apple Pencil Pro barrel roll: rotating the pencil rotates the brush tip (Pen tilt direction dynamics).
- Tilt-aware hover cursor (iPad): tilt and bearing show in the cursor while hovering.

## Ver. 3.0.0 (March 14, 2024)

Source: https://www.clipstudio.net/en/dl/release_note_old/v3/

- Color Match (EX/PRO): Edit > Tonal Correction > Color Match recolours artwork from a reference image or gradient.
- Chromatic aberration filter: simulates colour fringing.
- Noise filter: film-grain noise.
- Retro film filter: chromatic aberration plus noise plus exposure variation.
- Pencil drawing filter: turns art into pencil hatching with outlines.
- Normal map filter: generates a normal map from the image.
- Circular text: type text along a circle.
- OpenType features / contextual alternates for text, and the Clip Studio Comic hand-lettering font.
- Template gradient map and tonal correction layers (EX/PRO): they can be registered as template materials.
- Layer masks on locked layers: masks can be shown or hidden on locked layers.
- Rulers on locked layers (EX/PRO): Show ruler and Link ruler to layer work on locked layers.
- Colour set reordering: drag grips reorder sets in Edit Color Set.
- Quick Access search.
- Disable palette touch: palettes ignore finger and mouse, which avoids accidental taps while drawing.
- Text flip with handles: corner handles can flip text both ways with aspect ratio locked.
- Clip Studio Tabmate 2 support (handheld shortcut remote).

## Ver. 2.3.0 (December 5, 2023)

Source: https://www.clipstudio.net/en/dl/release_note/v2/

- Mesh Transformation multi-point select (EX/PRO): Add Selection (Click/Range) and When dragging let you select and move several grid points.
- Up to 20 mesh grid points (EX/PRO), and the last grid size is remembered.
- Gradient mixing mode: Edit gradient and Gradient map gain Mixing mode (Perceptual, Linear, Photoshop-compatible) with Brightness correction for more vivid gradients.
- Edit gradient on new gradient layer (EX/PRO): the dialog opens when you create a gradient layer.
- Rectangle balloon (EX/PRO): a new Balloon sub tool.
- Kerning: text kerning control.
- Justify: justified text alignment with Wrap text at frame.
- Stylus pressure/tilt on Android phones.

## Ver. 2.2.0 / 2.2.2 (September 26, 2023 / October 31, 2023)

Source: https://www.clipstudio.net/en/dl/release_note/v2/

- Smart Smoothing upscaling: Change image resolution can use Smart Smoothing (AI super-resolution) as the interpolation method.
- Sub View image list (EX/PRO): a list of every image loaded in the Sub View palette.
- Colour profile preview in Navigator (EX/PRO).
- Quick mask improvements (EX/PRO): quick masks work inside 2D camera folders and locked folders.
- Perspective ruler auxiliary lines (EX/PRO): with Add vanishing point, auxiliary lines are created in the intended direction.
- Faster Invert tone on large canvases.
- Faster editing of multi-tip vector lines in monochrome.
- Stroke preview / prediction (iPad): predicted strokes are shown to reduce latency.
- Focus on editing target (2.2.2): the target is re-centred after moving layers or pasting.

## Ver. 2.1.0 (July 27, 2023)

Source: https://www.clipstudio.net/en/dl/release_note/v2/

- Numeric transform position: Edit > Transform gains a Position field.
- Grid/ruler default registration: View > Grid/ruler settings > Register to default.
- Fisheye lens circle handle (EX/PRO): a handle that resizes the fisheye lens circle, linked to Field of view.
- Liquify anti-aliasing toggle (EX/PRO): turn it off to liquify without changing pixel colours (pixel art).
- Align/Distribute on masked fill and gradient layers.
- 80+ new tool-property shortcuts: shortcuts and command-bar items for Tool Property options.
- Layer folder modifier keys: Alt/Ctrl-click opens or closes folders hierarchically.
- More accurate zoomed-out display: canvas below 50% renders more accurately.
- Faster colour changes when the Color Wheel and Approximate Color palettes are hidden.
- Stroke preview and cursor estimation on Galaxy devices.
- Touch position adjustment (tablets).
- Font name search and recent fonts.
- Infinite-angle perspective snapping (EX/PRO): perspective rulers with infinitized angles snap in the right direction.

## Ver. 2.0.1 (April 18, 2023)

Source: https://www.clipstudio.net/en/dl/release_note/v2/

- Larger perspective vanishing points (EX/PRO).
- Shift angle steps when creating perspective rulers (EX/PRO).
- Set parallel line ruler direction by dragging (EX/PRO): drag on a raster layer without moving it.
- Per-object Align/Distribute for speed lines and focus lines (EX/PRO).

## Ver. 2.0.0 (March 14, 2023)

Source: https://www.clipstudio.net/en/dl/release_note/v2/

- Perceptual mixing mode: brush Ink > Mixing mode = Perceptual gives realistic, vivid paint mixing, with Brightness correction.
- Shading Assist: Edit > Shading Assist generates shadows from line art and flat colours, with light position, angle, shadow colour, presets and preview.
- Fisheye perspective ruler (EX/PRO): perspective rulers support fisheye distortion.
- "Only snap to vanishing points with a guide line" (EX/PRO).
- Liquify on multiple layers: Liquify works on several raster layers, selection layers and layer masks at once.
- Align/Distribute (EX/PRO): a palette and Edit menu commands to align and distribute layers, objects and vector control points.
- Spin blur (EX/PRO): Filter > Blur > Spin blur, a rotational motion blur.
- Geometric distortion and Convert to Panorama filters (EX/PRO).
- Multi-layer Object tool: select and move several layers at once, with a rectangle-drag layer selection and Toggle selection.
- Multi-text editing: select, move and transform several text boxes at once.
- Drag-to-create text box with Wrap at frame, better line breaks, and Ligatures.
- Color settings dialog via shortcut: open the colour picker from a shortcut or the command bar.
- Movable Selection Launcher: drag a handle to reposition it.
- Faster layer show/hide.
- Search layers by keyword (EX).
- Change canvas height (EX): insert or remove vertical space, for webtoons.

## Ver. 1.12.7 (September 28, 2022)

Source: https://web.archive.org/web/20230115/https://www.clipstudio.net/en/dl/release_note/

- Eyedropper redesign: a colour-picker ring shows the current and new colours around the cursor, plus a magnified view of the sampled area.
- Finger eyedropper offset: on touch, the ring and magnifier appear above the finger.
- Smoother eyedropper sampling: sampling follows the cursor more smoothly.
- Sub View colour picker ring (EX/PRO): the same ring when picking from Sub View, optionally with a pen as well.
- Keyboard-layout-aware shortcuts: AZERTY and other layouts are supported.

## Ver. 1.12.0 (May 26, 2022)

Source: https://web.archive.org/web/20220601/https://www.clipstudio.net/en/dl/release_note/

- Color Mixing palette: a digital mixing palette where you paint, blend and pick colours.
- Faster Liquify: Liquify is quicker, and it moved to its own Liquify tool in the Tool palette.
- Confirm transforms with double-click/double-tap.
- Brush tip name tooltip: hovering a brush tip shows its material name.
- Shift-line preview for Liquify.

## Ver. 1.11.9 (February 10, 2022)

Source: https://web.archive.org/web/20220401/https://www.clipstudio.net/en/dl/release_note/

- Open Sub View image on canvas: open the Sub View reference as a canvas.

## Ver. 1.11.6 (December 14, 2021)

Source: https://web.archive.org/web/20220401/https://www.clipstudio.net/en/dl/release_note/

- Liquify tool: a brush-like Liquify sub tool that warps pixels directly on the canvas.
- Gradient flip: a Flip option on the Gradient tool reverses gradient colours.
- Background save and interval autosave (Windows/macOS).

## Ver. 1.11.0 (September 28, 2021)

Source: https://web.archive.org/web/20211201/https://www.clipstudio.net/en/dl/release_note/

- Smear colour mixing mode: mixes using the brush-tip colour with a selectable blending mode.
- Colour mixing with dual brushes: Color mixing can be combined with dual brushes.
- Dual brush Darken applies to whole stroke: "2-Blend brush tips with Darken" works across the full stroke.
- Dual brush tilt/direction exclusivity: the dual tip's tilt dynamics follow the main tip's setting.
- Merge non-consecutive layers: Merge selected layers (and Convert Layer on PRO/EX) work on non-adjacent layers.
- Pressure taper only at ends: "Reduce pen pressure when drawing with finger/mouse" now tapers only the start and end of strokes.
- DPI-aware cursor: Sight and Single pixel dot cursors scale with the monitor.
- Simultaneous multi-touch gestures (Windows): pinch, rotate and swipe at once, plus a three-finger tap.

## Ver. 1.10.10 (May 27, 2021)

Source: https://web.archive.org/web/20210801/https://www.clipstudio.net/en/dl/release_note/

- Dual brush: combine two brush tips in one stroke.
- Default brush revamp, 11 new brushes: Pencil, Wet wash, Watercolor splash, Thick oil paint, Brush pen, Dry ink, Watery ink, Wet blotting ink, Dappled light, Glitter, Zipper.
- Colour jitter target colour: jitter can affect the main colour, the sub colour or both.
- Spray particle size linked to brush size.
- Finger/mouse pressure simulation: brush ends taper by speed when drawing with a finger or mouse.
- Brush shape cursor: the cursor can show the actual brush tip shape.
- Cursor details preferences: settings for how the brush cursor reacts to pen input.
- Add from default: restore default tools and sub tools from the context menu.
- Lock palette position/height in the dock.

## Ver. 1.10.5 (December 10, 2020)

Source: https://web.archive.org/web/20201231/https://www.clipstudio.net/en/dl/release_note/

- Colour Jitter: Change brush tip colour varies hue, saturation and brightness through Color dynamics, and Randomize per stroke changes the colour per stroke. Replaces "Mixing rate of sub drawing color".
- Per-particle jitter colours: each spray particle can get a different colour.
- Flip brush tip horizontally/vertically.
- Texture Brightness/Contrast: adjust the paper texture before it is applied.
- New texture modes: Overlay, Color dodge, Color burn, Hard mix, Height.
- Photoshop brush (.abr) import: load ABR brushes as sub tools.
- Timelapse recording: record the drawing process and export it as video.
- Faster Scale transform and resolution change.
- Webtoon on-screen area guide: View > On-screen area (webtoon) shows the phone viewport.

## Ver. 1.10.0 (September 30, 2020)

Source: https://web.archive.org/web/20201101/https://www.clipstudio.net/en/dl/release_note/

- Correct velocity input: velocity dynamics behave the same across devices.
- Smoother textured brushes.
- Draw along ruler (EX/PRO): Layer > Ruler/Frame > Draw along ruler instantly strokes the visible ruler.
- Ruler from vector (EX/PRO): creates a ruler from the selected vector layer's lines.
- Change curve type when simplifying (EX/PRO): Simplify vector line can convert lines to another curve type, such as cubic Bezier.
- Vector magnet max raised to 200 (EX/PRO).
- SVG copy/paste of vectors (EX/PRO): paste Illustrator paths as vector lines and copy CSP vectors as SVG.
- Shift-preview lines: "Preview lines by pressing modifier key (Shift)" for straight lines.
- Mouse/trackpad on iPad: preview lines and modifier keys on mouse buttons.
- Apple Pencil Scribble: handwriting-to-text in text fields.
- Smoother canvas zoom and rotation (macOS).
- Adjusted ruler snap detection range.

## Ver. 1.9.9 (April 9, 2020)

Source: https://web.archive.org/web/20200701/https://www.clipstudio.net/en/dl/release_note/

- Bezier curve figure tool: a new Bezier curve sub tool in the Figure tool.
- Continuous curve overhaul: click for corners and drag for smooth points, Ctrl-drag to move points, Alt to switch corners or delete, add or delete points while drawing, a line preview, and Step of angle for spline/Bezier.
- Space-drag anchor and handle together on cubic Bezier.
- Shift 45-degree direction handles (EX/PRO).
- Straight-side-preserving corner moves on cubic Bezier.
- Control point tool upgrades (EX/PRO): Switch corners reshapes Bezier curves, Add control point drags new handles, Split line splits at an anchor, and the closed Bezier path shows on hover.
- New control point visuals: new shape and colour for vector control points.
- Handle size preference for vector and ruler handles.
- Confirm shape with double-click/double-tap, or click outside the canvas.
- Figure tool guidelines preference: show control points, simple view or line preview.
- Two-finger tap undoes the last control point.
- Auto-scroll at canvas edge options.
- Paste to shown position: paste into the centre of the view.

## Ver. 1.9.5 (December 5, 2019)

Source: https://web.archive.org/web/20200201/https://www.clipstudio.net/en/dl/release_note/

- Tapered Pen / Tapered Pencil / Tapered Watercolor: sub tools with built-in start and end tapering for finger or mouse drawing.
- Stabilization on swipe gestures (Windows/iPad).
- Finger-friendly transform handles on the Object tool.
- Redesigned UI and icons, with light and dark interface colours.

## Ver. 1.9.4 (September 26, 2019)

Source: https://web.archive.org/web/20191001/https://www.clipstudio.net/en/dl/release_note/

- Stabilization when drawing slowly: "Adjust by speed" gains "Increase stabilization when drawing slowly".
- Artistic filter: Filter > Effect > Artistic gives line-art and painterly effects from images and photos.
- Smart Smoothing becomes standard: AI upscaling and smoothing in the Edit menu.
- Better gradient line tones (EX/PRO).
- macOS trackpad touch gestures, and Sidecar drawing on iPad.

## Ver. 1.9.0 (April 10, 2019)

Source: https://web.archive.org/web/20190701/https://www.clipstudio.net/en/dl/release_note/

- Bug fix only: brush strokes turning into blocks on macOS 10.14.4. No new drawing features.

---

## Consolidated list

Each feature appears once, under its main category, tagged with the version that introduced it.

### Brushes (engine, settings, tools, input)

1. Perceptual mixing mode with Brightness correction (2.0)
2. Smear colour mixing mode (1.11.0)
3. Colour mixing with dual brushes (1.11.0)
4. Blending quality (High quality) for Running color (4.2)
5. More natural Blend/Running color at low opacity, with textures, with watercolor edge, in selections (4.1)
6. Dual brush (1.10.10)
7. Dual brush Darken applied across the whole stroke (1.11.0)
8. Dual brush tilt/direction dynamics follow the main tip (1.11.0)
9. Colour Jitter: Change brush tip colour (hue, saturation, brightness) (1.10.5)
10. Colour Jitter: Randomize per stroke (1.10.5)
11. Colour Jitter target colour (main, sub, both) (1.10.10)
12. Per-particle jitter colours with spray (1.10.5)
13. Flip brush tip horizontally/vertically (1.10.5)
14. Texture Brightness/Contrast (1.10.5)
15. Texture modes Overlay, Color dodge, Color burn, Hard mix, Height (1.10.5)
16. Smoother rendering of textured brushes (1.10.0)
17. Spray particle size linked to brush size (1.10.10)
18. Watercolor edge style "Vivid" (5.1)
19. Faster watercolor-edge brushes (4.2)
20. Speed and Quality anti-aliasing for fast large brushes (4.2)
21. Velocity dynamics graph (4.1)
22. Velocity shown in stroke preview (4.1)
23. Correct velocity input across devices (1.10.0)
24. Reduce pen pressure at stroke ends for finger/mouse (1.10.10, refined 1.11.0)
25. Tapered Pen / Pencil / Watercolor sub tools (1.9.5)
26. 11 new default brushes (Pencil, Wet wash, Watercolor splash, Thick oil paint, Brush pen, Dry ink, Watery ink, Wet blotting ink, Dappled light, Glitter, Zipper) (1.10.10)
27. Revamped default brush settings (1.10.10, 2.0)
28. Rough pen (3.1)
29. Dynamic Eraser (4.1)
30. Pen tool reorganisation (Pen+Marker, Pencil→Sketch+Pastel, Ink→Watercolor) (3.1)
31. Brush shape presets revamped (3.1)
32. Photoshop .abr brush import (1.10.5)
33. Brush tip material name tooltip (1.12.0)
34. Multi-select sub tools: move, delete, export, register, save-as-default (4.0)
35. Export several brushes as one group file (4.0)
36. Add tools/sub tools from default (1.10.10)
37. Tool Slider palette for size and opacity (3.1)
38. Manipulate several tools at once, batch icon/colour change (4.0)
39. Pop-up tool palettes from the tool icon (5.0)
40. Stabilization: increase when drawing slowly (1.9.4)
41. Smoother end of stroke with slow-stroke stabilization (4.1)
42. Stroke preview to reduce brush lag, with display settings (2.1 Galaxy, 2.2 iPad, 4.2 all platforms)
43. Stroke preview prediction method (5.1, Android)
44. Stabilization applied to swipe gestures (1.9.5)
45. Apple Pencil Pro barrel roll rotates the brush tip (3.0.5)
46. Apple Pencil Pro squeeze (3.1)
47. Pen tilt on Android (4.2), pen orientation on Chromebook (4.1.4)
48. Pressure, rotation and tilt on Android phones (2.3)
49. Convert pressure-sensitive finger input to pen input (3.2, Android)
50. Android palm rejection (5.1)
51. Brush shape cursor (1.10.10)
52. Cursor details preferences (1.10.10)
53. Brush size + triangle and Brush shape + triangle cursors (5.1)
54. DPI-aware Sight/Single-pixel cursors (1.11.0)
55. Tilt-aware hover cursor on iPad (3.0.5)
56. Blur tool restricted to selection (4.2)
57. Blur tool respects "Do not cross lines of reference layer" (4.2)
58. Direction-independent Blur blending (4.2)

### Vector

59. Bezier curve figure sub tool (1.9.9)
60. Continuous curve: click for corner, drag for smooth (1.9.9)
61. Ctrl-drag points while drawing, Ctrl-click to confirm (1.9.9)
62. Alt to switch corner or delete point while drawing (1.9.9)
63. Add/delete control points while drawing (1.9.9)
64. Space-drag anchor and direction point together (1.9.9)
65. Shift 45-degree direction handles (1.9.9)
66. Corner anchors move while keeping adjacent straight segments (1.9.9)
67. Step of angle for spline/Bezier curves (1.9.9)
68. Continuous curve line preview (1.9.9)
69. Control point tool: Switch corners reshapes Bezier curves (1.9.9)
70. Control point tool: Add point with draggable handle (1.9.9)
71. Control point tool: Split line at anchor (1.9.9)
72. Closed Bezier path shown on hover (1.9.9)
73. New control point shapes and colours (1.9.9)
74. Handle size preference (1.9.9)
75. Two-finger tap undoes the last control point (1.9.9)
76. Simplify vector line: Change curve type (1.10.0)
77. Vector magnet max 200 (1.10.0)
78. SVG copy/paste of vector paths (1.10.0)
79. Faster editing of multi-tip monochrome vectors (2.2)
80. Control point tool Shift constraint to 45 degrees (5.0)
81. Post correction / vector magnet snap to grid (5.0)
82. Object tool ignores clicks away from a vector line (5.1)
83. Fewer sharp points when snapping to a parallel curve ruler (4.0)

### Fill

84. Faster, more accurate Fill tool (4.2)
85. Leftover pen (renamed and retuned fill-gaps pen) (3.1)
86. Lasso fill moved into the Fill tool (3.1)
87. Exclude balloon layers as Fill/Eyedropper reference (5.1)
88. Selection layers and quick masks treated as foreground reference (3.2)

### Gradients

89. Gradient Mixing mode (Perceptual, Linear, Photoshop-compatible) with brightness correction (2.3)
90. Gradient map mixing mode (2.3)
91. Gradient tool Flip (1.11.6)
92. Edit gradient dialog when creating a gradient layer (2.3)
93. Template gradient map and tonal correction layers (3.0)

### Colour

94. Color Mixing palette (1.12.0)
95. Eyedropper colour ring with current/new colour (1.12.7)
96. Eyedropper magnifier and finger offset (1.12.7)
97. Smoother eyedropper sampling (1.12.7)
98. Sub View colour picker ring (1.12.7)
99. Pick colour from Sub View without moving the pen (5.1.4)
100. Lab colour space in the Color Slider (5.1)
101. Lab values readout on Color Wheel and Color Set (5.1)
102. Color Settings dialog live canvas preview (4.0)
103. Color Settings dialog from a shortcut or the command bar (2.0)
104. Colour set reordering with drag grips (3.0)
105. Colour profile preview in colour palettes (4.1)
106. Colour profile preview in Navigator (2.2)
107. Colour profile per canvas (4.2)
108. Wide colour gamut display (4.2)
109. Faster colour changes with hidden colour palettes (2.1)
110. Shading Assist (auto shadows from lines and flats) (2.0)
111. Color Match recolouring from an image or gradient (3.0)
112. Tonal Correction on multiple layers (5.0)
113. Faster Invert tone (2.2)

### Selection and masking

114. Magnetic lasso snapping to reference lines (4.0)
115. Lasso selection mode: Multiple input (4.0)
116. Quick masks in camera folders and locked folders (2.2)
117. Layer masks toggleable on locked layers (3.0)
118. Movable Selection Launcher (2.0)
119. Exclude balloon layers in the Select layer tool (5.1)

### Transform and warp

120. Puppet warp (4.0)
121. Puppet warp in Simple Mode (4.2)
122. Liquify tool (warp pixels with a brush on the canvas) (1.11.6)
123. Faster Liquify and a dedicated Liquify tool (1.12.0)
124. Liquify on multiple layers and masks (2.0)
125. Liquify anti-aliasing toggle (2.1)
126. Mesh Transformation multi-point selection (2.3)
127. Mesh up to 20×20 points, remembered between uses (2.3)
128. Faster Mesh Transformation with low-quality drag preview (4.0)
129. Change mesh point count after moving points (5.1)
130. Mesh selection box aligned to mesh rotation (5.1)
131. Rotate mesh in Select grid points mode (5.1)
132. Rotatable transform bounding box aligned to the object (4.1)
133. Numeric Position field in Transform (2.1)
134. Confirm transforms with double-click/double-tap (1.12.0)
135. Transformation launcher hides while dragging, plus an advanced settings button (5.1)
136. Faster Scale and resolution change (1.10.5)
137. Faster raster rotate, scale, free, mesh and puppet transforms (5.0)
138. Smart Smoothing as resolution interpolation (2.2)
139. Smart Smoothing standard (1.9.4)
140. Finger-friendly transform handles (1.9.5)
141. Shift-rotate vector frame in 45-degree steps (3.1)
142. Paste to shown position (1.9.9)

### Rulers, snapping and perspective

143. Fisheye perspective ruler (2.0)
144. Fisheye lens circle handle (2.1)
145. Cleaner strokes snapped to fisheye rulers (3.1)
146. Only snap to vanishing points with a guide line (2.0)
147. Larger vanishing point handles (2.0.1)
148. Shift angle increments when creating perspective rulers (2.0.1)
149. Auxiliary lines in the right direction with Add vanishing point (2.2)
150. Correct snapping for infinitized perspective angles (2.1)
151. Parallel eye level from two horizontal lines (4.1)
152. Set parallel line ruler direction by dragging (2.0.1)
153. Draw along ruler (1.10.0)
154. Ruler from vector (1.10.0)
155. Snap to objects (4.0)
156. Snap menu (canvas edge, frames, objects, control points, rulers, special rulers, grid, snap guides) (4.0)
157. Register grid/ruler settings as default (2.1)
158. Rulers usable on locked layers (3.0)
159. Ruler frame Cut/Copy/Erase (3.2)
160. Adjusted ruler/guide/frame snap detection range (1.10.0, 1.11.0)
161. Align/Distribute layers, objects and control points (2.0)
162. Align/Distribute on masked fill and gradient layers (2.1)
163. Per-object align for speed and focus lines (2.0.1)

### Shapes and smart drawing

164. Smart Shape: hold to turn a stroke into a line, curve, polyline or figure (5.0)
165. Smart Shape launcher to switch shapes and edit points (5.0)
166. Smart Shape Shift angle snapping (5.0.4)
167. Smart Shape regularisation (equilateral triangle, square, circle) (5.0.4)
168. Smart Shape menu commands and shortcuts (Correct current stroke, Edit shape, toggle) (5.1)
169. Smoother Smart Shape ellipses on vector layers (5.1)
170. Smart Shape canvas navigation in edit mode (5.1)
171. Smart Shape V-polyline detection (5.1.4)
172. Shift-line preview for straight lines, including Liquify (1.10.0, 1.12.0)
173. Confirm figure shapes with double-click/tap or by clicking outside the canvas (1.9.9)
174. Figure tool guidelines preference (1.9.9)

### Layers

175. Merge non-consecutive selected layers (1.11.0)
176. Delete empty / hidden layers (4.1)
177. Hide all visible draft layers (5.0)
178. Search layers by keyword (2.0)
179. Search Layer Shift multi-select (5.1)
180. Object tool multi-layer select and move (2.0)
181. Layer folder open/close modifier keys and shortcuts (2.1)
182. Faster layer show/hide (2.0)
183. Watercolor edge layer effect style "Vivid" (5.1)
184. Reflect opacity on Edge border effect (5.1)
185. Faster Edge border effect (4.0)
186. Faster Watercolor edge layer effect (4.2)
187. Edge border effect visible when zoomed out (4.1)
188. Layer Comps (3.0)
189. Change canvas height (insert/remove vertical space) (2.0)

### Filters and effects

190. Artistic filter (1.9.4)
191. Spin blur (2.0)
192. Geometric distortion filter (2.0)
193. Convert to Panorama filter (2.0)
194. Chromatic aberration (3.0)
195. Noise (3.0)
196. Retro film (3.0)
197. Pencil drawing filter (3.0)
198. Normal map filter (3.0)
199. Quick Filters / Quick Effects preview panel (3.2)
200. Lens blur (4.0)
201. Crystallize (4.0)
202. Glow (5.1)
203. Inflate (5.1)
204. Drop shadow (5.1)
205. Convert to lines and tones presets (3.1)
206. Better gradient line tones (1.9.4)

### Comic tools (text, balloons, frames)

207. Rectangle balloon (2.3)
208. Rough rounded balloon (3.1)
209. Rough rectangle frame border (3.1)
210. Comic tool group (Balloon, Frame, Focus/Speed lines) (3.1)
211. Multi-text selection and transform (2.0)
212. Drag-to-create text box and better wrap at frame (2.0)
213. Ligatures (2.0)
214. Kerning (2.3)
215. Justify (2.3)
216. Circular text (3.0)
217. OpenType contextual alternates and Clip Studio Comic font (3.0)
218. Font name search and recent fonts (2.1)
219. Text flip via corner handles (3.0)
220. Separate Text and Balloon selectable objects (5.1)

### View and canvas

221. Limit canvas display scale for tools and gestures (5.1)
222. Navigator canvas frame toggle (5.1)
223. More accurate zoomed-out display below 50% (2.1)
224. Smoother canvas zoom and rotation on macOS (1.10.0)
225. Sub View: open image on canvas (1.11.9)
226. Sub View image list (2.2)
227. Sub View multi-select and reorder (3.2, 4.1)
228. Sub View import from clipboard (5.0)
229. Sub View context menu (5.1)
230. Webtoon on-screen area guide (1.10.5)
231. Focus on editing target re-centring (2.2.2)
232. Auto-scroll at canvas edge options (1.9.9)
233. Disable palette operation with finger/mouse (3.0)
234. Simultaneous multi-touch gestures on Windows (1.11.0)
235. macOS trackpad gestures and Sidecar (1.9.4)
236. Mouse/trackpad support on iPad (1.10.0)
237. Touch position adjustment (2.0.5 phones, 2.1 tablets)
238. Lock palette position/height (1.10.10)

### Other (timelapse, shortcuts, workflow)

239. Timelapse recording and export (1.10.5)
240. Timelapse "Prioritize file size" (3.1)
241. Timelapse 120/180/300 s presets (5.1)
242. Keyboard-layout-aware shortcuts (1.12.7)
243. 80+ Tool Property shortcuts and command-bar items (2.1)
244. Quick Access search (3.0)
245. Clip Studio Tabmate 2 support (3.0)
246. Android right/middle mouse modifier keys (5.1)
247. Apple Pencil Scribble handwriting to text (1.10.0)
248. Palette opens at the Apple Pencil tip on hover (3.1)
249. Save recovery data after every operation (5.0)
250. Background save and interval autosave (1.11.6, 2.0)

### Counts per category

| Category | Items |
|---|---|
| Brushes | 58 |
| Vector | 25 |
| Fill | 5 |
| Gradients | 5 |
| Colour | 20 |
| Selection | 6 |
| Transform | 23 |
| Rulers | 21 |
| Shapes | 11 |
| Layers | 15 |
| Filters | 17 |
| Comic tools | 14 |
| View | 18 |
| Other | 12 |
| **Total** | **250** |
