class_name LightPad
extends Control

## Where the 3D light comes from, as a sun dragged over the sky seen from above: the centre is
## straight overhead, the ring the horizon, and the figure's front at the bottom.

signal moved(around: float, height: float)  # degrees, as the pose's "light" holds them
signal released

const LOWEST := -10.0  # degrees: the edge of the pad, just under the horizon

var around := 56.0
var height := 59.0
var ui_scale := 1.0
var _held := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE


func set_light(a: float, h: float) -> void:
	around = a
	height = h
	queue_redraw()


func _radius() -> float:
	return minf(size.x, size.y) * 0.5 - 14.0 * ui_scale


func _sun_at() -> Vector2:
	var r := (90.0 - height) / (90.0 - LOWEST) * _radius()
	var a := deg_to_rad(around)
	return size * 0.5 + Vector2(sin(a), cos(a)) * r


func _draw() -> void:
	var c := size * 0.5
	var r := _radius()
	draw_circle(c, r, Color(UiTheme.DOCK, 1.0).lerp(Color.WHITE, 0.35))
	for deg: float in [0.0, 30.0, 60.0]:  # rings of equal height
		var rr := (90.0 - deg) / (90.0 - LOWEST) * r
		draw_arc(c, rr, 0.0, TAU, 64, Color(UiTheme.EDGE, 0.9 if deg == 0.0 else 0.5), maxf(1.0, ui_scale))
	var font := get_theme_font("font", "Label")
	var px := UiTheme.font_px(10, ui_scale)
	var words := "Front"
	var w := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	draw_string(font, Vector2(c.x - w * 0.5, size.y - 2.0 * ui_scale), words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, UiTheme.DIM)
	draw_circle(c, 5.0 * ui_scale, UiTheme.DIM)  # the figure, from above
	draw_line(c, c + Vector2(0, 11.0 * ui_scale), UiTheme.DIM, 2.0 * ui_scale)  # which way it faces
	var sun := _sun_at()
	var gold := Color(0.98, 0.72, 0.2)
	for k in 8:
		var d := Vector2.from_angle(TAU * k / 8.0)
		draw_line(sun + d * 9.0 * ui_scale, sun + d * 13.0 * ui_scale, gold, 2.0 * ui_scale)
	draw_circle(sun, 7.0 * ui_scale, gold)
	draw_arc(sun, 7.0 * ui_scale, 0.0, TAU, 24, gold.darkened(0.35), maxf(1.0, ui_scale))


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_held = e.pressed
		if e.pressed:
			_put(e.position)
		else:
			released.emit()
		accept_event()
	elif e is InputEventMouseMotion and _held:
		_put(e.position)
		accept_event()


func _put(at: Vector2) -> void:
	var d := at - size * 0.5
	var r := clampf(d.length() / maxf(_radius(), 1.0), 0.0, 1.0)
	around = roundf(rad_to_deg(atan2(d.x, d.y)))
	height = roundf(90.0 - r * (90.0 - LOWEST))
	queue_redraw()
	moved.emit(around, height)
