<!-- icon: mouse-pointer-2 -->
# Tools

Each tool shows its options beside it. This chapter takes them one by one.

## Pen {#tool-pen}

Draw with the stylus: press lightly for a thin line, harder for a thick one.

![Where the tool is, and its options](img/tool-pen.png)

Pick a brush in the list. Size and Opacity set how big and how strong it is. **Brush settings** changes everything else. See [Brushes](#size) and [Smart Shape](#smart-shape).

- **Pen, Sketch, Paint, Air, Deco, Mine**: the brush groups. See [every brush](#brushes-pen).
- **Flow**: how much each dab lays down. Lower it to build up shading gradually.
- **Hardness**: crisp or soft edge, soft for blush and glows.
- **Grain**: lets the paper show, for a dry pencil feel.
- **Stabilizer**: steadies long inked curves.
- **Snap to vector lines**: closes gaps between lines so fills do not leak.
- **Lines:** (Colouring brush): the layer whose lines the paint must not cross.

## Object {#tool-object}

Tap a line, a text, a panel or a picture to pick it, then drag it to move it.

![Where the tool is, and its options](img/tool-object.png)

The buttons at the top set what a drag does. Use them to fix inking without drawing it again.

- **Move**: moves, scales and turns what is picked, to shift an eye a little.
- **Bend**: drag a point of the picked line and the stretch around it follows, to correct a curve.
- **Points**: drag a line's control points, or tap the line to add one.
- **Redraw**: draw over part of a line, starting and ending on it, to replace that stretch.
- **Fatten** and **Thin**: pass over lines to widen or narrow them where you pass, to add weight on the shadow side.
- **Pinch**: drag from the end of a line to taper it to a point.
- **Width**: pass over a line to set its width again from your pen pressure.
- **Colour**: pass over lines to give them the main colour.

With **Points**, a tap on a point does one of these: **Delete point** (to remove a wobble), **Corner** (a sharp turn), **Cut line** (two lines) or **Opacity** (fainter at that point, for a line fading into light).

The other buttons act on the picked lines.

- **Copy, Paste, Duplicate, Delete**: reuse or remove lines.
- **Smooth** and **Simplify**: remove shake, or reduce points so a line is easier to edit.
- **To polyline** and **To curve**: straight segments between the points, or a smooth curve.
- **Join**: makes lines that meet into one.
- **Use my brush**: gives the picked lines the brush in use, to change the inking style afterwards.
- **Delete short lines**: removes stray ticks.
- **Left, Centre, Right, Top, Middle, Bottom** and **Across, Down**: line up or space out several things, such as texts or window frames.
- **Flip left-right** and **Flip up-down**: mirror them.
- **Paste in place** and **Copy as SVG**: paste where the copy came from, or take the lines to another program.

The taper settings **In** and **Out** thin a picked line's ends, in px or as a share of its length.

## Eraser {#tool-eraser}

Rub out what is on the current layer. Size sets how wide it is, and pressure can make it smaller or softer.

![Where the tool is, and its options](img/tool-eraser.png)

Pick an eraser in the list. Hold or right-click an eraser for its menu.

![Strokes of the erasers over solid paint](img/fx-erasers.png)

- **Hard**: a clean edge, for tidying line art.
- **Soft** and **Kneaded**: a soft edge that lifts paint gradually, for highlights.
- **Rough**: a broken, grainy patch, for worn textures.
- **Pencil eraser**: a narrow eraser for small corrections.
- **Dynamic**: size follows pressure strongly.
- **Dots**: scattered holes, for snow or sparkle.
- **Snap eraser**: follows the ruler, to cut a straight gap.
- **Multiple layers**: erases every visible, unlocked layer at once.
- **Vector eraser**: on vector lines, removes the part you touch back to where it crosses another line. Overshoot at corners and wipe the ends off.
- **Vector taper**: the same, with the cut ends fading.
- **Vector whole line**: removes the whole line you touch.

**Least size** and the pressure curve set how pressure changes the width. **Refer all layers** lets the vector eraser count crossings with lines on other layers, and **Erase on all layers** erases them too.

## Fill {#tool-fill}

Tap inside an area closed by lines to fill it with the colour in use.

![Where the tool is, and its options](img/tool-fill.png)

- **Bucket**: tap inside lines to fill, for flat colours.
- **Enclose and fill**: draw around many small areas and fill all that are closed off, such as strands of hair.
- **Paint unpainted**: draw over the gaps a fill missed to fill only those.
- **Lasso fill**: fills everything inside the shape you draw, for silhouettes.
- **Gap**: closes small breaks in the lines so colour does not leak.
- **Grow**: fills a little under the lines to leave no white fringe. It grows square, round or to the darkest pixel.
- **Margin**: how different a colour may be and still be filled. Raise it on scans.
- **Area tapped** or **Every area**: only the region you tap, or every region of that colour.
- **Lines ignored** or **Lines fill too**: with the first, a tap on a dark line does nothing.
- **All layers, This layer, Reference layers, Vector centre lines**: what the fill reads as lines.
- **Leave out balloons**: balloons and their text do not stop the fill.
- **Colour from hints**: put dabs of colour on a layer and they spread up to the lines, onto a new layer. Use it for quick first flats.

## Gradients {#tool-gradient}

Pick a gradient kind in the Fill tool and drag across the page, for skies, backgrounds and soft light.

![Gradient kinds and what happens past their ends](img/fx-gradients.png)

- **Gradient** (straight), **Circular** and **Elliptical**: from where you start dragging to where you lift.
- **Contour**: tap an area; the colours run from its edge inwards, for rounded shading.
- **Freeform**: each tap puts a point of the main colour and the colours spread between the points.
- **To clear**, **to sub colour** or a **set**: what the gradient fades to. **Edit gradient set** changes the stops.
- **Ends**: solid, repeat, mirror, not drawn or from the centre. Repeat and mirror make stripes.
- **Dithering**: adds fine noise so smooth gradients do not band.
- **Perceptual mixing**: keeps the middle colours from turning dull.
- **Flip gradient**: swaps the direction.

## Panel {#tool-frame}

Panels are drawn on a panel layer, which you add from the layer side. For a ready-made page, press **1**, **2**, **3**, **4-koma** or **Grid**. This replaces the panels on that layer.

![Where the tool is, and its options](img/tool-frame.png)

- **Cut**: drag across a panel to split it, the usual way to lay out a page.
- **Rectangle, Ellipse, Polygon, Polyline, Free**: draw new panels, for insets and odd shapes.
- **Adjust**: moves edges and corners, to slant a panel for action.
- **To the edge**: tap near a side to push it out to the page edge, for art that bleeds off.
- **Divide**: splits the tapped panel into the columns and rows set.
- **Combine**: tap two panels to join them.
- **Delete**: removes a panel.
- **Gap** and **Border**: the space between panels and the width of their lines.
- **Rough border**: borders drawn as by an unsteady hand, for memories or comedy.
- **Corners**: 3 to 8, for Polygon.

## Ruler {#tool-ruler}

Make a ruler and strokes follow it. See [Rulers](#rulers) for the kinds.

![Where the tool is, and its options](img/tool-ruler.png)

- **1, 2 or 3 points**: perspective, for streets and rooms.
- **Parallel**: lines all one way, for rain and speed.
- **Rings**: concentric circles, for ripples and targets.
- **Mirror**: symmetry; with more lines, a kaleidoscope for mandalas and patterns.
- **Curve**: strokes follow your curve or run beside it.
- **Line**: a straight edge for lines begun near it.
- **Radial**: lines towards a centre, for focus lines.
- **Ellipse** and **Rect**: trace the shape, for plates, wheels and windows.
- **Radial curve**, **Multi curve** (between two curves), **Parallel curve** (the same shape moved to where you start) and **Cross** (along or across a curve): flowing hair, folds and curved hatching.
- **Guide**: an endless straight edge to lay things out.
- **Snap** turns following on and off, **Show** hides the ruler, **This layer only** keeps it to the current layer and **Next ruler** switches between them.
- **Remove** deletes it, **Draw along** inks the ruler itself and **From line** makes a ruler from a picked line.
- **Perspective grid** shows the floor grid, **Point at infinity** makes a set of lines parallel, **Points from lines** builds the vanishing points from lines you trace and **Fisheye** curves the perspective.

## Figure {#tool-figure}

Drag to draw a line, a rectangle, an ellipse or a polygon with the brush in use.

![Where the tool is, and its options](img/tool-figure.png)

- **Line, Rect, Ellipse, Polygon**: drag clean shapes, for windows, signs and plates.
- **Polyline, Curve, Continuous curve, Bezier curve**: tap or drag through points, for exact outlines of objects.
- **Speed**, **Focus**, **Flash** and **Stream lines**: comic effect lines for movement, attention, shock and flow.
- **Draw the shape** or **Make a ruler**: ink it, or keep it as a ruler to draw along.
- **Line only, Fill only, Line and fill**: outline, solid shape or both.
- **Square corners** or rounded by 40 or 120 px, and the number of sides.

For effect lines you also set how many lines, the band's width, how much lengths vary, thickness, curve, bundles, an edge in the sub colour and a round or oval middle. The whole set stays editable.

## Text {#tool-text}

Tap where the text goes and type. Font, size and **Vertical** change how it looks. Vertical text runs top to bottom, with columns from the right.

![Where the tool is, and its options](img/tool-text.png)

To change a text later, pick it with the Object tool.

- **Size**, **Font** and **Latin font**: the Latin font covers Latin letters inside Japanese text. **Import font...** adds your own.
- **Align**, **lines** top, middle or bottom, and **Wrap** (none, 8, 12, 16 or 24 characters): fit dialogue to a balloon.
- **Bold, Italic, Underline, Strikethrough, colour, Bigger, Smaller, closer, apart, Plain**: change just the selected words, to stress a shout.
- **Set picked texts in this look**: gives all dialogue the same font and style. Each text keeps its own size.
- **Outline and spacing...**: line and letter spacing, a white or black outline so text reads over art, letter width, a white or black background, short numbers set across in vertical text and text bent on an arc.
- **Special characters**: types marks your keyboard lacks.

## Balloon {#tool-balloon}

Drag to draw a speech balloon, then add a tail pointing at whoever speaks. Drag from inside a balloon for another tail, and drag a tail back inside to remove it.

![Where the tool is, and its options](img/tool-balloon.png)

- **Ellipse** and **Box**: normal speech and narration. **Square**: captions.
- **Rough**: a shaky voice. **Flash** and **Urchin**: shouting or shock.
- **Cloud** and **Thought**: thoughts. **Pen**: draw the outline yourself.
- **Around text**: fits a balloon to a text.
- **Curved**, **Add tail**, tail width (thin, normal, wide) and **Rounded tail**: point at the speaker clearly.
- **Line and fill** or line only, **Fill opacity** and **Fill tone** (off, 10 to 50 percent): see-through or toned balloons, for whispers or off-stage voices.

## Blur {#tool-blur}

Drag over the picture to soften it. Size sets how wide it is.

![Where the tool is, and its options](img/tool-blur.png)

Size is set in the top bar. The blur appears when you lift the pen and stays inside the selection and locked transparency. Use it to soften the edge of a painted shadow.

![Blur, Smudge, Colour mixing and Copy stamp](img/fx-paint-tools.png)

**Refer to other layers** blurs what you see on every layer into the current one.

## Smudge {#tool-smudge}

Drag to push paint along, like a finger on wet paint.

![Where the tool is, and its options](img/tool-smudge.png)

Use it to blend skin tones or drag out wisps of smoke and hair. It works when you lift the pen.

**Refer to other layers** picks up the colours of every layer you see.

## Selection {#tool-selection}

Draw around an area to select it, or tap a colour with the magic wand.

![Where the tool is, and its options](img/tool-selection.png)

What is selected can be moved, transformed, filled or erased, and drawing stays inside it. See [Selection and transform](#selecting).

## Colour mixing {#tool-mix}

Drag over painted colours to blend them together, as you would with a wet brush.

![Where the tool is, and its options](img/tool-mix.png)

It mixes the colours already on the layer, so on an empty layer there is nothing to mix. **Strength** sets how much it blends. With **Pick up** it lays your colour while taking up what is there, to work a new colour into a painting. The brush setting **Mix colours as paint** also applies.

## Liquify {#tool-liquify}

Drag to push the picture around like soft clay. Size sets how much of it moves at once.

![Where the tool is, and its options](img/tool-liquify.png)

![The Liquify modes](img/fx-liquify.png)

- **Push**: drags the picture with the pen, to adjust a silhouette.
- **Expand** and **Pinch**: swell or shrink, to enlarge eyes or slim a limb.
- **Twirl right** and **Twirl left**: swirls, for smoke, curls and water.
- **Push left** and **Push right**: pushes to one side of the stroke, to move a whole edge over.

Turn **Anti-aliasing** off for pixel art, so the pixels move whole. Picked layers move together, so lines and colour stay aligned.

## Copy stamp {#tool-stamp}

Copies one part of the picture onto another. Tap **Set source**, tap where to copy from, then paint where it goes. With a keyboard, Alt and a press also sets the source.

![Where the tool is, and its options](img/tool-stamp.png)

It copies from the current layer. Use it to repeat leaves, bricks or texture, or to patch over a blemish in a scan.
