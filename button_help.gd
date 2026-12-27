extends RefCounted

## What a button does, said in the help box while it is held or hovered. Keyed by
## the button's ui_name; short, to fit the box's two lines.

const TEXTS := {
	"Toggle_tools": "Shows or hides the tool and colour panels",
	"Toggle_layers": "Shows or hides the layer panel",
	"Undo": "Undo: takes back the last change. Hold: history",
	"Redo": "Redo: puts back what was undone. Hold: history",
	"C_undo": "Undo: takes back the last change. Hold: history",
	"C_redo": "Redo: puts back what was undone. Hold: history",
	"Cmd_flip_view": "Mirrors the view only, not the drawing",
	"Symmetry": "Symmetry: what you draw is mirrored too",
	"Hand": "Hand: the pen moves the page, no drawing",
	"Eyedropper": "Eyedropper: tap the page to pick a colour",
	"Fit": "Fits the page to the screen, or shows it at 100%",
	"Turn_lock": "Stops two fingers from turning the page",
	"Stab": "Stabilizer: smooths lines. Hold for fine control",
	"Predict": "Prediction: draws ahead of the pen to hide lag",
	"Menu": "Menu: every command, by section",
	"UI_compact": "Switches between compact and full interface",
	"Cmd_save": "Saves the drawing now",
	"Cmd_gallery": "Gallery: your drawings, to open or manage",
	"Cmd_moodboard": "Moodboard: tap to switch with the canvas, hold to look while held",
	"C_moodboard": "Moodboard: tap to switch with the canvas, hold to look while held",
	"Mb_menu": "The moodboard: new, open, rename, copy, link to this drawing",
	"Mb_import": "Pictures onto the board: a file, the clipboard or the materials",
	"Mb_note": "A note to write on",
	"Mb_snapshot": "A still picture of the drawing as it is now",
	"Mb_tidy": "Puts everything side by side again",
	"Mb_pick": "A tap on the board takes its colour",
	"Cmd_export": "Exports the drawing to a file",
	"Cmd_select_all": "Selects the whole page",
	"Cmd_deselect": "Drops the selection",
	"Color_fast": "Fast palette: collect colours off the picture",
	"Add_layer": "New vector layer: lines you can edit",
	"Add_raster_layer": "New raster layer: pixels, for painting",
	"Add_more": "More new layers: panel, fill, folder, 3D...",
	"Mask_quick": "Layer mask: adds one, or edits mask or layer",
	"Clip_quick": "Shows this layer only over the one below",
	"Lock_quick": "Locks the layer against drawing and erasing",
	"Delete_layer": "Deletes the layer",
	"Layer_menu": "Everything else for this layer",
}


## The words for button `b`: a tool's first lines, what is listed above, or else its tooltip
## or its label. "" when it has nothing to say.
static func of(b: Button) -> String:
	if b.has_meta("tool"):
		var entry := ToolHelp.of(int(b.get_meta("tool")))
		if entry[1] != "":
			return "%s: %s" % [entry[0], str(entry[1]).get_slice(".", 0)]
	var key := str(b.get_meta("ui_name", ""))
	if TEXTS.has(key):
		return TEXTS[key]
	return b.tooltip_text if b.tooltip_text != "" else b.text
