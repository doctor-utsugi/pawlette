class_name GridOverlay
extends Node2D

## View > Grid: lines across the page every `spacing` page pixels, a
## stronger one every `major`, a screen pixel wide whatever the zoom.

var spacing := 100.0
var major := 4
var offset := Vector2.ZERO  # where a line crosses: the grid moved by this much
var page_size := Vector2.ZERO
var ui_scale := 1.0


func _draw() -> void:
	var line := 1.0 * ui_scale
	var first := Vector2(fposmod(offset.x, spacing * major), fposmod(offset.y, spacing * major))
	var k := 0
	var x := first.x - spacing * major
	while x <= page_size.x:
		if x >= 0.0:  # counted from before the page, so the strong lines keep their place; drawn on it only
			draw_line(Vector2(x, 0), Vector2(x, page_size.y), Color(0.24, 0.42, 0.94, 0.35 if k % major == 0 else 0.15), line)
		x += spacing
		k += 1
	k = 0
	var y := first.y - spacing * major
	while y <= page_size.y:
		if y >= 0.0:
			draw_line(Vector2(0, y), Vector2(page_size.x, y), Color(0.24, 0.42, 0.94, 0.35 if k % major == 0 else 0.15), line)
		y += spacing
		k += 1
