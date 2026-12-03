class_name EyeLoupe
extends Control

## The eyedropper's magnifier above the pen: enlarged pixels, the picked one framed,
## and a ring with the colour taken (top) against the one in use before (bottom).

const SIDE := 13  # pixels across
const DIAMETER := 150.0  # dp
const RING := 14.0  # dp
const POINTS := 72

var picked := Color.BLACK
var before := Color.BLACK  # the colour in use when picking began
var offset := 60.0  # how far above the pen it shows (a finger hides more than a pen tip)
var _tex: ImageTexture
var _scale := 1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 100
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


## Shown over `at` (a screen point) from `shown`, the screen as an image.
func show_at(at: Vector2, shown: Image, colour: Color, ui_scale: float, was: Variant = null) -> void:
	_scale = ui_scale
	picked = colour
	before = colour if was == null else was
	var half := SIDE / 2
	var crop := Image.create(SIDE, SIDE, false, Image.FORMAT_RGBA8)
	var src := shown
	if src.get_format() != Image.FORMAT_RGBA8:
		src = shown.get_region(Rect2i(Vector2i(at) - Vector2i(half, half), Vector2i(SIDE, SIDE)))
		src.convert(Image.FORMAT_RGBA8)
		crop = src
	else:
		crop.blit_rect(src, Rect2i(Vector2i(at) - Vector2i(half, half), Vector2i(SIDE, SIDE)), Vector2i.ZERO)
	if _tex and Vector2i(_tex.get_size()) == crop.get_size():
		_tex.update(crop)
	else:
		_tex = ImageTexture.create_from_image(crop)
	var side := DIAMETER * ui_scale
	size = Vector2(side, side)
	position = at - Vector2(side * 0.5, side + offset * ui_scale)
	if position.y < 0.0:  # no room above: below the pen instead
		position.y = at.y + offset * ui_scale
	visible = true
	queue_redraw()


func _draw() -> void:
	if _tex == null:
		return
	var radius := DIAMETER * 0.5 * _scale
	var centre := Vector2(radius, radius)
	var inner := radius - RING * _scale
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	for k in POINTS:
		var d := Vector2.from_angle(TAU * k / POINTS)
		points.append(centre + d * inner)
		uvs.append(Vector2(0.5, 0.5) + d * 0.5)
	draw_circle(centre, inner, UiTheme.DIM)
	draw_colored_polygon(points, Color.WHITE, uvs, _tex)
	var cell := inner * 2.0 / SIDE
	var mid := Rect2(centre - Vector2(cell, cell) * 0.5, Vector2(cell, cell))
	draw_rect(mid, Color.BLACK, false, 2.0 * _scale)
	draw_rect(mid.grow(-2.0 * _scale), Color.WHITE, false, 1.0 * _scale)
	var band := radius - RING * 0.5 * _scale
	draw_arc(centre, band, PI, TAU, POINTS, Color(picked, 1.0), RING * _scale, true)
	draw_arc(centre, band, 0.0, PI, POINTS, Color(before, 1.0), RING * _scale, true)
	draw_arc(centre, radius, 0.0, TAU, POINTS, UiTheme.DIM, 1.5 * _scale, true)
	draw_arc(centre, inner, 0.0, TAU, POINTS, UiTheme.DIM, 1.0 * _scale, true)
