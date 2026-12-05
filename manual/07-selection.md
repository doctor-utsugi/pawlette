<!-- icon: square-dashed -->
# Selection and transform

## Selecting {#selecting}

Choose the [Selection tool](#tool-selection) and a shape.

- **Rectangle** and **Ellipse**: drag a box or an oval, for panels of colour and round shapes.
- **Lasso**: draw freely around something, to move a hand or an eye you placed wrong.
- **Magnetic lasso**: the lasso clings to edges as you trace them, around a clear outline.
- **Polyline**: tap corners and tap the first again to close, for buildings and straight shapes.
- **Selection pen** and **Erase selection**: paint the area in or out, to tidy a wand selection.
- **Magic wand**: tap an area of one colour, such as the inside of closed lines.
- **Colour gamut**: tap a colour to select it everywhere at once.
- **Shrink to lines**: draw loosely around a shape and the selection tightens onto its lines.

**New**, **Add**, **Subtract** and **Intersect** decide how a new area combines with what is already selected. The wand also has a tolerance (how different a colour may be), a grow amount (to reach under the lines) and antialiasing (a soft edge).

## Working with a selection {#selection-actions}

The **Select** menu and the selection tool's buttons work on what is selected.

- **Select all** (Ctrl+A): the whole page, to move or copy everything on a layer.
- **Deselect** (Ctrl+D): drops the selection so you can draw anywhere again.
- **Reselect** (Ctrl+Shift+D): brings back the last selection you dropped.
- **Invert selection** (Ctrl+Shift+I): select a figure, invert, and paint only the background.
- **Expand selection** and **Shrink selection**: grow or reduce by 8 px, so a fill reaches under the lines or stays clear of them.
- **Soften edge**: blurs the edge by 16 px, for gradual shading or a soft cut-out.
- **Border of the selection**: keeps only a band along the edge, to paint a rim light.
- **Quick mask**: shows the selection as a red layer you paint with any brush and erase with the eraser; switch it off to select what is painted.
- **Fill selection**: fills it with the main colour, on a raster layer.
- **New tone from selection**: a new layer with a grey screentone in that shape, at the Density chosen (30 percent to start), for quick toning of clothes or shadows.
- **Stroke selection**: draws an outline just outside it, about half the brush size wide, on a raster layer. Use it for a white edge or a frame.
- **Clear selected pixels** (Backspace): erases inside.
- **Delete outside** (Shift+Delete): erases everything but the selection, to trim paint to a shape.
- **Transform pixels** and **Mesh transformation**: see [Transform](#transform).
- **Selection from layer**: selects whatever the layer has painted, to paint shading in that shape. You can also add it to, take it from or overlap it with the current selection.
- **Selection to layer**: keeps the shape as a green draft layer you can come back to.
- **Mask from selection**: hides what is outside the selection without erasing it. **Mask selection** hides what is inside.

Copy, cut and paste work on the selection as usual.

## Transform {#transform}

**Transform** (Ctrl+T) moves, scales and turns the selected pixels, to resize a head or tilt an object. **Mesh** bends them on a grid, to fit a pattern to folded cloth. **Puppet** places pins that you drag to bend the picture, to pose an arm again. Apply or cancel when you are done.

Drag a corner to resize from the opposite corner, keeping the proportions. With Shift, width and height move on their own; with Alt, it resizes from the middle. To pull one corner by itself, hold Ctrl or switch **Distort corners** on. Drag inside to move and the round handle to turn. Undo takes back one change at a time, and with none left it cancels the transform.

- **Interpolation**: nearest keeps hard pixels, bilinear and bicubic are smooth, smart smoothing keeps line art crisp when enlarging.
- **Mesh grid**: 3 to 20 points a side. More points give finer bends.
- **X, Y, Width, Height, Turn, Skew** and the flips: type exact values when things must match.
