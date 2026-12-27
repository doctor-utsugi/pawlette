class_name DocState
extends RefCounted

## A drawing open in a tab while another is on the canvas (CSP keeps every
## open drawing in a tab of its own). Its page's layers are kept as the
## very objects they were, detached from the scene, because its history
## points at them: undo in a tab picks up where it was left. Pictures the
## layers drew are let go and drawn again when the tab comes back.
##
## A tab restored at start-up holds only its path until it is first shown
## (`loaded` false): no drawing is read before it is looked at.

var path := ""
var loaded := false
var pages: Array = []  # the document's pages; the page shown held live in `layers`
var page_index := 0
var folio := {}
var moodboard := {}
var layers: Array[Layer] = []  # bottom first, detached
var current: Layer
var layers_made := 0
var undo_stack: Array = []
var redo_stack: Array = []
var unsaved := false  # changed since last written
var selection := PackedByteArray()  # its pixel selection, empty for none
var view := {}  # "transform", "zoom", "angle", "fitted", "mirrored": where the page was on screen


func title() -> String:
	return path.get_file().get_basename() if path != "" else "Untitled"
