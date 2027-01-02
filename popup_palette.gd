class_name PopupPalette
extends Control

## The palette that opens under the pen, laid out as Krita's popup palette:
## a track round the rim to turn the canvas (with a dot to set it upright), a
## ring of brush slots, a donut of recently used colours, and the colour
## wheel in the middle. Picking a brush closes it; colours can be tried in
## place. A tap outside closes it.

signal brush_picked(brush: Brush)
signal color_picked(color: Color)
signal turned(angle: float)  # canvas angle, radians
signal closed

const SLOTS := 10

var brushes: Array[Brush] = []
var current_brush: Brush
var recent: Array[Color] = []
var angle := 0.0
var ui_scale := 1.0
var center := Vector2.ZERO

var _wheel: ColorWheel
var _turning := false
var _tag: PanelContainer  # under the circle: the colour in hand and the brush's name
var _tag_swatch: ColorRect
var _tag_name: Label
var _hover := -1  # the brush slot the pen is over


## Shows it centred on `at`, kept inside the screen.
func open(at: Vector2, color: Color) -> void:
	# Covering the whole screen, so a tap anywhere outside the circle reaches
	# it (and closes it). Sized outright: anchors alone left it zero-sized.
	var screen := get_viewport_rect().size
	position = Vector2.ZERO
	size = screen
	mouse_filter = Control.MOUSE_FILTER_STOP
	var r := _outer()
	center = Vector2(clampf(at.x, r, screen.x - r), clampf(at.y, r, screen.y - r))

	_wheel = ColorWheel.new()
	_wheel.size = Vector2.ONE * _wheel_radius() * 2.0
	_wheel.position = center - _wheel.size * 0.5
	_wheel.set_color(color)
	_wheel.color_committed.connect(func(c: Color) -> void: color_picked.emit(c))
	_wheel.color_changed.connect(func(c: Color) -> void: _tag_swatch.color = c)
	add_child(_wheel)

	for k in mini(brushes.size(), SLOTS):
		var preview := BrushPreview.new(brushes[k])
		preview.aspect = 1.3  # a squarer sample than the lists': it fills the round slot, its texture shows
		var d := _slot_radius() * 1.75
		preview.size = Vector2(d, d)
		preview.position = _slot_center(k) - preview.size * 0.5
		add_child(preview)
	_make_tag(color, r, screen)
	queue_redraw()


func _make_tag(color: Color, r: float, screen: Vector2) -> void:
	_tag = PanelContainer.new()
	_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = UiTheme.PANEL
	box.border_color = UiTheme.EDGE
	box.set_border_width_all(maxi(1, roundi(ui_scale)))
	box.set_corner_radius_all(roundi(16 * ui_scale))
	box.content_margin_left = 6 * ui_scale
	box.content_margin_right = 14 * ui_scale
	box.content_margin_top = 5 * ui_scale
	box.content_margin_bottom = 5 * ui_scale
	_tag.add_theme_stylebox_override("panel", box)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", roundi(8 * ui_scale))
	_tag.add_child(row)
	_tag_swatch = ColorRect.new()
	_tag_swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tag_swatch.custom_minimum_size = Vector2(22, 22) * ui_scale
	_tag_swatch.color = color
	row.add_child(_tag_swatch)
	_tag_name = Label.new()
	_tag_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_tag_name)
	add_child(_tag)
	_name_brush(-1)
	# Under the circle, or over it when the screen ends below.
	var below := center.y + r + 8.0 * ui_scale
	_tag.set_meta("y", below if below + 40.0 * ui_scale < screen.y else center.y - r - 8.0 * ui_scale - _tag.size.y)


## The tag names the brush the pen is over, else the one in hand.
func _name_brush(k: int) -> void:
	if _tag_name == null:
		return
	var b: Brush = brushes[k] if k >= 0 and k < brushes.size() else current_brush
	_tag_name.text = b.title if b else ""
	_tag.reset_size()
	var y: float = _tag.get_meta("y", center.y + _outer() + 8.0 * ui_scale)
	_tag.position = Vector2(center.x - _tag.size.x * 0.5, y)


func _outer() -> float:
	return 170.0 * ui_scale


func _track() -> float:  # the rotation track's radius
	return _outer() - 14.0 * ui_scale


func _slot_radius() -> float:
	return 26.0 * ui_scale


func _slot_ring() -> float:
	return _track() - 18.0 * ui_scale - _slot_radius()


func _wheel_radius() -> float:
	return 62.0 * ui_scale


func _recent_inner() -> float:
	return _wheel_radius() + 4.0 * ui_scale


func _recent_outer() -> float:
	return _recent_inner() + 18.0 * ui_scale


## Slot 0 sits at the top; the rest follow clockwise.
func _slot_center(k: int) -> Vector2:
	return center + Vector2.from_angle(-PI / 2.0 + TAU * k / SLOTS) * _slot_ring()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if not e.pressed:
			_turning = false
			return
		var d: float = e.position.distance_to(center)
		var reset := center + Vector2(0, -_track())
		if e.position.distance_to(reset) < 12.0 * ui_scale:
			turned.emit(0.0)
			angle = 0.0
			queue_redraw()
		elif d > _outer():
			close()
		elif d > _track() - 12.0 * ui_scale:
			_turning = true
			_turn_to(e.position)
		elif absf(d - _slot_ring()) < _slot_radius() * 1.2:
			var k := _slot_at(e.position)
			if k < brushes.size():
				brush_picked.emit(brushes[k])
				close()
		elif d >= _recent_inner() and d <= _recent_outer():
			var k := _recent_at(e.position)
			if k < recent.size():
				_wheel.set_color(recent[k])
				_tag_swatch.color = recent[k]
				color_picked.emit(recent[k])
		accept_event()
	elif e is InputEventMouseMotion and _turning:
		_turn_to(e.position)
		accept_event()
	elif e is InputEventMouseMotion:
		var k := -1
		if absf(e.position.distance_to(center) - _slot_ring()) < _slot_radius() * 1.2:
			k = _slot_at(e.position)
		if k != _hover:
			_hover = k
			_name_brush(k)
			queue_redraw()


func _slot_at(p: Vector2) -> int:
	var a := fposmod((p - center).angle() + PI / 2.0, TAU)
	return roundi(a / TAU * SLOTS) % SLOTS


func _recent_at(p: Vector2) -> int:
	var a := fposmod((p - center).angle() + PI / 2.0, TAU)
	return int(a / TAU * maxi(recent.size(), 1))


## The track's angle is the canvas angle; it snaps to every 15 degrees.
func _turn_to(p: Vector2) -> void:
	var a := (p - center).angle() + PI / 2.0
	var snapped := snappedf(a, deg_to_rad(15.0))
	angle = wrapf(snapped if absf(a - snapped) < deg_to_rad(3.0) else a, -PI, PI)
	turned.emit(angle)
	queue_redraw()


func close() -> void:
	closed.emit()
	queue_free()


func _draw() -> void:
	var line := 2.0 * ui_scale
	draw_circle(center, _outer(), UiTheme.PANEL, true, -1.0, true)
	draw_arc(center, _outer(), 0.0, TAU, 96, UiTheme.EDGE, line, true)
	# Rotation track, with the canvas angle on it and the upright dot at the top.
	draw_arc(center, _track(), 0.0, TAU, 96, UiTheme.EDGE, line, true)
	draw_circle(center + Vector2(0, -_track()), 7.0 * ui_scale, UiTheme.PANEL, true, -1.0, true)
	draw_arc(center + Vector2(0, -_track()), 7.0 * ui_scale, 0.0, TAU, 24, UiTheme.TEXT, line, true)
	draw_circle(center + Vector2.from_angle(angle - PI / 2.0) * _track(), 6.0 * ui_scale, UiTheme.ACCENT, true, -1.0, true)
	# Brush slots: filled ones outlined bright, the current one in the accent.
	for k in SLOTS:
		var at := _slot_center(k)
		var used := k < brushes.size()
		var fill := UiTheme.ACCENT_SOFT if used and brushes[k] == current_brush else (UiTheme.BUTTON if used else UiTheme.PANEL)
		draw_circle(at, _slot_radius() * (1.08 if k == _hover and used else 1.0), fill, true, -1.0, true)
		var edge := UiTheme.ACCENT if used and brushes[k] == current_brush else (UiTheme.DIM if used else UiTheme.BUTTON)
		draw_arc(at, _slot_radius(), 0.0, TAU, 32, edge, line * (1.5 if used and brushes[k] == current_brush else 1.0), true)
	# Recent colours, as a donut round the wheel.
	if recent.is_empty():
		draw_arc(center, (_recent_inner() + _recent_outer()) * 0.5, 0.0, TAU, 64, UiTheme.BUTTON, _recent_outer() - _recent_inner(), true)
	for k in recent.size():
		var a0 := -PI / 2.0 + TAU * k / recent.size()
		var a1 := -PI / 2.0 + TAU * (k + 1) / recent.size()
		draw_arc(center, (_recent_inner() + _recent_outer()) * 0.5, a0, a1, maxi(8, 97 / recent.size()), recent[k], _recent_outer() - _recent_inner(), true)
