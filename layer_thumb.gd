class_name LayerThumb
extends Control

## A layer's live picture in a layer list: its texture where it lies on the
## page (a layer's viewport covers only what is drawn on, see Layer._area),
## the page fitted in the box and centred.

var layer: Layer


## The thumbnail's box: the document's shape within `room`, never a sliver.
static func fit(page: Vector2, room: Vector2) -> Vector2:
	var k := minf(room.x / page.x, room.y / page.y)
	return (page * k).max(room * 0.3).round()


func show_layer(l: Layer) -> void:
	layer = l
	material = Layer.premul_material()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.area_changed.connect(queue_redraw)
	resized.connect(queue_redraw)
	queue_redraw()


func _draw() -> void:
	if layer == null or not layer.area().has_area():
		return
	var page := Vector2(layer.page_px())
	var k := minf(size.x / page.x, size.y / page.y)
	var o := (size - page * k) / 2.0
	var a := layer.area()
	draw_texture_rect(layer.ink.get_texture(), Rect2(o + Vector2(a.position) * k, Vector2(a.size) * k), false)
