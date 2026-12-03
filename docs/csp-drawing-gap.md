# What Pawlette lacks of CSP's drawing features

Checked on 5 Oct 2026 against `csp-drawing-features.md` (250 features from CSP's release notes,
1.9 to 5.1), each searched for in the code. About 99 were in place, 50 partly, 99 missing.
Ticked when built. Order: what matters most while drawing first.

## 1. Brushes
- [x] Perceptual colour mixing (OkLab) with brightness correction for blend, running colour, smear
- [x] Per-dab hue/saturation/brightness jitter on every brush
- [x] Jitter target main/sub/both
- [x] Dual brush: second tip follows the main tip's direction (or tumbles, by a slider)
- [x] Dual brush blend mode (multiply, subtract)
- [x] Texture brightness; texture modes overlay, dodge, burn, hard mix, height
- [x] Velocity curve, applied to opacity too
- [x] Taper at stroke ends for mouse and finger input
- [x] Default brushes: rough pen, dynamic eraser, tapered pencil, tapered watercolour, wet wash, watercolour splash, dry ink, watery ink, wet blotting ink, dappled light, zipper, thick oil
- [x] Blur, smudge and mixing tools kept inside the selection and within the lines (anti-overflow)
- [x] Watercolour edge style "Vivid"
- [x] Several sub tools picked at once (move, delete, export as one group file)

## 2. Vector
- [x] Curve and Bezier tools: Alt for a corner, Shift for 45-degree handles, undo takes back the last point
- [x] Ctrl to drag a placed point and Space to move an anchor with its handle while placing
- [x] Shift keeps a dragged control point to 45 degrees; moving a corner keeps the straight segments beside it straight
- [x] Vector magnet range as a number (up to 200); post correction snaps to the grid
- [x] Control points drawn by kind (corner, smooth, end), and their size as a setting
- [x] Convert a line's curve type (polyline, spline, Bezier) (polyline and curve; a Bezier through the same points is the same line here)

## 3. Fill and gradients
- [x] Balloons left out of fill and eyedropper references
- [x] Gradient and gradient map mixing: perceptual, linear light
- [x] Gradient flip; the gradient editor opens on a new gradient layer

## 4. Colour
- [x] Lab in the colour slider and readout
- [x] Colour sets reordered by dragging
- [x] Eyedropper ring: current against new colour; finger offset setting
- [x] Color Match: recolour a layer from a picture's colours (Layer menu)
- [x] Shading assist: highlights, presets, shadow colour per flat colour
- [x] The CMYK proof and its intent kept with each drawing

## 5. Filters
- [x] Inflate, Drop shadow
- [x] Line and tone extraction presets
- [x] Quick effects with preview thumbnails

## 6. Comic tools
- [x] Rough balloon outline, rough panel border; square-cornered box balloon
- [x] Text box made by dragging (its width wraps)
- [x] Flipped text mirrors its letters
- [x] Resizing a text box rewraps it
- [x] Recently used fonts

## 7. Selection, transform, rulers
- [x] Select-layer pick goes through balloons
- [x] Lasso that mixes freehand and click-to-add points
- [x] Liquify anti-aliasing switch
- [x] Liquify: live preview while dragging
- [x] Liquify on several layers at once
- [x] Shift line preview from the last stroke's end; Shift+click liquifies along a line
- [x] One snap menu, and the snapping distance as a setting
- [x] Draw along ruler
- [x] Ruler from a vector line
- [x] Align and distribute layers (several picked); effect lines aligned as one set
- [x] Perspective rulers: vanishing points from two lines drawn along the picture, points at infinity
- [x] Perspective rulers: lines drawn with angle steps (Shift), fisheye lens handle

## 8. View
- [x] Navigator frame on/off
- [x] Zoom limits as a setting
- [x] Smoother display below 50%
- [x] Focus on the picked lines, the selection or the layer (View menu)
- [x] Auto-scroll at the canvas edge while drawing
- [x] Sub view: several pictures in a list, paste from clipboard, pick colours from it

## 9. Other
- [x] Timelapse 120/180/300 s and a smaller-file option
