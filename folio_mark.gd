class_name FolioMark
extends Node2D

## CSP EX's folio: the page's number, drawn on the page where the work's
## page number settings put it (see main.gd's `folio`). The same node draws
## it on screen over the page and in the page's render for export.

var marks := []  # [text, its centre on the page] each: one a page, two on a spread
var font_size := 36.0
var font: Font
var ink := Color.BLACK


func _draw() -> void:
	if font == null:
		return
	for m: Array in marks:
		var w := font.get_string_size(m[0], HORIZONTAL_ALIGNMENT_LEFT, -1, int(font_size)).x
		var base: Vector2 = m[1] + Vector2(-w * 0.5, font.get_ascent(int(font_size)) * 0.5 - font.get_descent(int(font_size)) * 0.25)
		draw_string(font, base, m[0], HORIZONTAL_ALIGNMENT_LEFT, -1, int(font_size), ink)


## Where and what, for page k of the work as `folio` sets it, on a page of
## that size with that trim and safe area (Rect2() when it has none).
static func place(folio: Dictionary, k: int, page: Vector2, trim: Rect2, safe: Rect2) -> Dictionary:
	if not folio.get("on", false):
		return {}
	var n := int(folio.get("start", 1)) + k
	# Facing pages: the first right-hand or left-hand as the work starts.
	var right: bool = (k % 2 == 0) == bool(folio.get("first_right", true))
	var box := trim if trim.size.x > 0.0 else Rect2(Vector2.ZERO, page)
	var inner := safe if safe.size.x > 0.0 else box.grow(-60.0)
	var size := float(folio.get("size", 36.0))
	var y_bottom := (inner.end.y + box.end.y) * 0.5
	var y_top := (box.position.y + inner.position.y) * 0.5
	var outer_x := (inner.end.x + box.end.x) * 0.5 if right else (box.position.x + inner.position.x) * 0.5
	var inner_x := (box.position.x + inner.position.x) * 0.5 if right else (inner.end.x + box.end.x) * 0.5
	var at := Vector2(box.get_center().x, y_bottom)
	match String(folio.get("place", "bottom_center")):
		"bottom_outer":
			at = Vector2(outer_x, y_bottom)
		"bottom_inner":
			at = Vector2(inner_x, y_bottom)
		"top_outer":
			at = Vector2(outer_x, y_top)
		"top_center":
			at = Vector2(box.get_center().x, y_top)
	return {"text": str(n), "at": at, "size": size}
