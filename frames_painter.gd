class_name FramesPainter
extends Node2D

## Draws a frames layer whole, every frame: paper over the page, the panels
## cut out of it (so drawing shows only inside them, and anything that strays
## into the gutters is covered), and each panel's border. The layer's
## viewport clears every frame for it, so these redraw from scratch.

var page_size := Vector2.ZERO
var paper := Color.WHITE
var frames: Array = []

var _holes: Node2D
var _borders: Node2D


func _ready() -> void:
	_holes = _Pass.new()
	_holes.painter = self
	_holes.kind = "holes"
	_holes.material = RunPainter._material("erase")
	add_child(_holes)
	_borders = _Pass.new()
	_borders.painter = self
	_borders.kind = "borders"
	add_child(_borders)


func set_frames(items: Array) -> void:
	frames = items.filter(func(s: Stroke) -> bool: return s is Frame)
	queue_redraw()
	_holes.queue_redraw()
	_borders.queue_redraw()


func _draw() -> void:
	if not frames.is_empty():
		draw_rect(Rect2(Vector2.ZERO, page_size), paper)


class _Pass:
	extends Node2D

	var painter: FramesPainter
	var kind := ""

	func _draw() -> void:
		for f: Frame in painter.frames:
			if kind == "holes":
				draw_colored_polygon(f.polygon, Color.WHITE)  # cleared by the erase material
			else:
				draw_polyline(f.border_path(), Color.BLACK, f.border, true)
