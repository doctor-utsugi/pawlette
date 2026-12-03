class_name ToolHelp
extends RefCounted

## How each tool is used, in a few plain lines: what the tool info box and the compact shell's
## bulb open. Keyed by main.gd's Tool values.

const FINGERS := "Two fingers: pinch to zoom, twist to turn the page, drag to move it. Tap with two fingers to undo, three to redo, four to fit the page."

const TEXTS := {
	0: ["Pen", "Draw with the stylus: press lightly for a thin line, harder for a thick one.\n\nPick a brush in the list (Pen, Sketch, Paint, Air, Deco). Size and Opacity set how big and how strong it is. Brush settings changes everything else, and Back to its defaults undoes your changes.\n\nWith Smart Shape on, holding the stylus still at the end of a stroke turns it into a clean line or shape."],
	1: ["Object", "Tap a line, a text, a panel or a picture to pick it, then drag it to move it.\n\nThe tool's options work on what is picked: recolour it, thicken it, smooth it or delete it."],
	2: ["Eraser", "Rub out what is on the current layer. Size sets how wide it is, and pressure can make it smaller or softer.\n\nPick an eraser in the list: some erase whole vector lines, or erase them back to where they cross another line."],
	3: ["Fill", "Tap inside an area closed by lines to fill it with the colour in use.\n\nGap closes small breaks in the lines, Grow fills a little under them, and All layers reads the lines of every layer instead of only this one."],
	4: ["Frame", "Drag to make a comic panel. Tap a panel to divide it into columns and rows.\n\nGap and Border set the space between panels and the width of their lines. Draw the shape lets you draw a panel of any shape."],
	5: ["Ruler", "Make a ruler and every stroke follows it: straight lines, curves, perspective grids with vanishing points, symmetry or fisheye.\n\nSnap turns following on and off, Show hides the ruler, and This layer only keeps it to the current layer."],
	6: ["Figure", "Drag to draw a line, a rectangle, an ellipse or a polygon with the brush in use.\n\nLine only draws the outline. Square corners and the number of sides change the shape."],
	7: ["Text", "Tap where the text goes and type. Font, size and Vertical change how it looks.\n\nTo change a text later, pick it with the Object tool."],
	8: ["Balloon", "Drag to draw a speech balloon, then add a tail pointing at whoever speaks.\n\nAround text fits a balloon to a text, Curved rounds the tail, and Fill tone shades the balloon with screen tone dots."],
	9: ["Blur", "Drag over the picture to soften it. Size sets how wide it is.\n\nRefer to other layers blurs what you see on every layer into the current one."],
	10: ["Smudge", "Drag to push paint along, like a finger on wet paint.\n\nRefer to other layers picks up the colours of every layer you see."],
	11: ["Selection", "Draw around an area to select it: rectangle, ellipse, lasso or polygon, or tap a colour with the magic wand.\n\nWhat is selected can be moved, transformed, filled or erased, and drawing stays inside it."],
	12: ["Colour mixing", "Drag over painted colours to blend them together, as you would with a wet brush.\n\nIt mixes the colours already on the layer: on an empty layer there is nothing to mix."],
	13: ["Liquify", "Drag to push the picture around like soft clay. Size sets how much of it moves at once.\n\nTurn anti-aliasing off for pixel art, so the pixels move whole."],
	14: ["Copy stamp", "Copies one part of the picture onto another. Tap Set source, then tap where to copy from; then paint where it goes.\n\nRefer to other layers copies what you see on every layer."],
}


## [title, text] for tool `which`, with the fingers' gestures at the foot.
static func of(which: int) -> Array:
	var entry: Array = TEXTS.get(which, ["Tool", "Pick a tool on the left."])
	return [entry[0], entry[1] + "\n\n" + FINGERS]
