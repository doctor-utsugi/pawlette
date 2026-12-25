class_name ValueSlider
extends Control

## Krita's slider-spinbox: a bar that fills to the value with the label and
## number written inside it. Drag anywhere along it to set the value; the
## scale is exponential, so small sizes get as much travel as large ones.
## The middle button sets it back to its default; a right click or a long
## press opens its menu (KnobMenu): back to the default, or a set value.

signal value_changed(value: float)
## Fired when a drag ends, with the final value: one edit per gesture.
signal released(value: float)

var label := "Size"
var suffix := " px"
var min_value := 1.0
var max_value := 200.0
var value := 10.0:
	set(v):
		value = v
		if not is_node_ready():
			_given = true  # set by its owner before it showed: that is its default (unless told one)
var _given := false
var linear := false  # an even scale, for ranges that start at zero
var fine := false  # with linear: steps of a tenth, shown so (a fine adjustment)
var _dragging := false
var shown: Callable  # value -> its words with its unit, in place of the number and suffix (CSP's units)
var default_value := NAN  # what the middle button and the menu go back to (NAN: the value it starts with)
var _press_value := 0.0  # the value before a press, put back if the press turns out a long one
var _press_at := Vector2.ZERO
var _moved := 0.0
var _press_id := 0
var held_menu: Callable  # what a long press or a right click opens, in place of the slider's own menu
var in_scroll := false  # in a list that scrolls: a drag up or down scrolls it, only one across (or a tap) sets the value
var _deciding := false  # in_scroll: pressed, the drag not yet telling which way it goes
var _press_screen := Vector2.ZERO  # in_scroll: the finger on screen as it went down (a scrolled list carries the slider along with it)
## CSP's simple mode: a slim track with a round knob and the value in a box at its end, instead
## of the filled bar. "wedge" thin to thick (a size), "alpha" from nothing to `track_color_of`'s colour.
var track := ""
var track_color_of: Callable  # -> Color, for "alpha"
var ui_scale := 1.0
var icon: Texture2D  # a sign before the words, saying what the value is
var snap_of: Callable  # value -> the step it lands on (the compact size's 0.5s, 1s, 5s), in place of the tenths
var ticks := PackedFloat32Array()  # values marked on the track, which pull the knob in when it comes near
const TICK_PULL := 0.025  # how near, as a share of the track
var step_box := 0.0  # with a track: a tap on the value box opens − and + by this step (0: the box is track)
var _box_press := false


func _ready() -> void:
	# Its default: the one it was told, else the value its owner gave it
	# before it showed; else (filled in later, as the colour sliders are) the
	# first value it is shown with. Never the class's own starting 10.
	if is_nan(default_value) and _given:
		default_value = value


## Back to its default, as one edit.
func reset() -> void:
	if is_nan(default_value):
		return  # it was never given a value: nothing to go back to
	value = clampf(default_value, min_value, max_value)
	queue_redraw()
	value_changed.emit(value)
	released.emit(value)


func _text_of(v: float) -> String:
	if shown.is_valid():
		return shown.call(v)
	var whole := (linear and not fine and (step_box <= 0.0 or is_equal_approx(v, roundf(v)))) or (snap_of.is_valid() and is_equal_approx(v, roundf(v)))
	return "%s%s" % [str(int(roundf(v))) if whole else "%.1f" % v, suffix]


func _open_menu() -> void:
	if held_menu.is_valid():
		held_menu.call()
		return
	var items: Array = ([["Reset to %s" % _text_of(default_value), reset], []] if not is_nan(default_value) else [])
	for k in 5:  # five set values along its scale
		var v := value_at(k / 4.0)
		v = snappedf(v, 0.1 if fine or not linear else 1.0)
		items.append([_text_of(v), func() -> void:
			value = v
			queue_redraw()
			value_changed.emit(value)
			released.emit(value)])
	KnobMenu.open(self, items)


## A press held still half a second is a long press: the value goes back to
## what it was before the press set it, and the menu opens.
func _watch_long_press(id: int) -> void:
	await get_tree().create_timer(0.5).timeout
	if id != _press_id or not _dragging or _moved > 10.0:
		return
	_dragging = false
	value = _press_value
	queue_redraw()
	value_changed.emit(value)
	_open_menu()


func set_value_quietly(v: float) -> void:
	if is_nan(default_value):
		default_value = clampf(v, min_value, max_value)
	value = clampf(v, min_value, max_value)
	queue_redraw()


## Where along the bar (0..1) a value sits.
func ratio_of(v: float) -> float:
	if linear:
		return (v - min_value) / (max_value - min_value)
	return log(v / min_value) / log(max_value / min_value)


func value_at(ratio: float) -> float:
	if linear:
		return lerpf(min_value, max_value, clampf(ratio, 0.0, 1.0))
	return min_value * pow(max_value / min_value, clampf(ratio, 0.0, 1.0))


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_MIDDLE and e.pressed:
		reset()
		accept_event()
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_RIGHT and e.pressed:
		_open_menu()
		accept_event()
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and (_box_press or (e.pressed and step_box > 0.0 and track != "" and e.position.x >= size.x - _box_w())):
		if not e.pressed:  # a tap on the value box: the steps, not a jump to the track's end
			_box_press = false
			_open_stepper()
		else:
			_box_press = true
		accept_event()
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_press_value = value
			_press_at = e.position
			_moved = 0.0
			_press_id += 1
			_watch_long_press(_press_id)
			_dragging = true
			_deciding = in_scroll
			_press_screen = get_global_transform_with_canvas() * e.position
			if not _deciding:
				_set_from(e.position.x)
		elif _dragging:
			_dragging = false
			if _deciding:  # never moved on screen: a tap, the value where it touched
				_deciding = false
				if (get_global_transform_with_canvas() * e.position).distance_to(_press_screen) < 10.0:
					_set_from(e.position.x)
			released.emit(value)
		accept_event()
	elif e is InputEventMouseMotion and _dragging:
		_moved = maxf(_moved, e.position.distance_to(_press_at))
		if _deciding:
			var d: Vector2 = e.position - _press_at
			if absf(d.y) > 10.0 and absf(d.y) > absf(d.x):  # up or down: the list scrolling, the value left as it was
				_dragging = false
				_deciding = false
				return
			if absf(d.x) < 10.0:
				return
			_deciding = false
		_set_from(e.position.x)
		accept_event()


## The width the value runs along: the whole bar, or a track's length before its value box.
func _span() -> Vector2:
	if track == "":
		return Vector2(0.0, size.x)
	var knob := size.y * 0.32
	return Vector2(knob, size.x - _box_w() - knob * 2.0 - 8.0 * ui_scale)


func _box_w() -> float:
	return 74.0 * ui_scale


func _set_from(x: float) -> void:
	var span := _span()
	var ratio := clampf((x - span.x) / maxf(span.y - span.x, 1.0), 0.0, 1.0)
	var v := value_at(ratio)
	v = snap_of.call(v) if snap_of.is_valid() else snappedf(v, 0.1 if fine or not linear else 1.0)
	for t in ticks:
		if absf(ratio_of(t) - ratio) < TICK_PULL:
			v = t  # the marked values are easy to hit
			break
	value = clampf(v, min_value, max_value)
	queue_redraw()
	value_changed.emit(value)


func _draw() -> void:
	if track != "":
		_draw_track()
		return
	# Square, and framed: the box is the whole range, the fill how much of it.
	var pad := size.y * 0.25
	draw_rect(Rect2(Vector2.ZERO, size), UiTheme.BUTTON)
	var w := size.x * ratio_of(value)
	if w > 0.0:
		draw_rect(Rect2(Vector2.ZERO, Vector2(w, size.y)), UiTheme.SLIDER_FILL)
	var line := maxf(1.0, roundf(size.y / 28.0))
	draw_rect(Rect2(Vector2.ZERO, size).grow(-line * 0.5), UiTheme.DIM, false, line)
	var font := get_theme_default_font()
	var fs := get_theme_default_font_size()
	var text := "%s: %s" % [label, _text_of(value)]
	var at := Vector2(pad, (size.y + fs * 0.7) * 0.5)
	if icon:
		var side := roundf(fs * 1.1)
		draw_texture_rect(icon, Rect2(pad, roundf((size.y - side) * 0.5), side, side), false, UiTheme.TEXT)
		at.x += side + pad * 0.6
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, maxf(1.0, size.x - at.x - line), fs, UiTheme.TEXT)


func _draw_track() -> void:
	var span := _span()
	var mid := size.y * 0.5
	var thin := 6.0 * ui_scale  # what shows; the control stays finger-tall
	var r := Rect2(span.x, mid - thin * 0.5, span.y - span.x, thin)
	if track == "alpha":
		var cell := thin * 0.5
		var x := r.position.x
		var k := 0
		while x < r.end.x:  # the checkerboard: what nothing looks like
			for row in 2:
				var c := Color(0.82, 0.82, 0.84) if (k + row) % 2 == 0 else Color(0.97, 0.97, 0.98)
				draw_rect(Rect2(x, r.position.y + row * cell, minf(cell, r.end.x - x), cell), c)
			x += cell
			k += 1
		var col: Color = track_color_of.call() if track_color_of.is_valid() else UiTheme.TEXT
		var steps := 24
		for i in steps:
			var a := float(i) / (steps - 1)
			draw_rect(Rect2(r.position.x + r.size.x * i / steps, r.position.y, r.size.x / steps + 1.0, thin), Color(col, a))
	else:  # a wedge, thin at the small end: how big the brush gets
		var pts := PackedVector2Array([Vector2(r.position.x, mid - 1.0), Vector2(r.end.x, mid - thin * 0.5),
				Vector2(r.end.x, mid + thin * 0.5), Vector2(r.position.x, mid + 1.0)])
		draw_colored_polygon(pts, UiTheme.EDGE)
		var w := r.size.x * ratio_of(value)
		var t := thin * ratio_of(value)
		draw_colored_polygon(PackedVector2Array([Vector2(r.position.x, mid - 1.0), Vector2(r.position.x + w, mid - maxf(t * 0.5, 1.0)),
				Vector2(r.position.x + w, mid + maxf(t * 0.5, 1.0)), Vector2(r.position.x, mid + 1.0)]), UiTheme.ACCENT)
	for t in ticks:
		var tx := r.position.x + r.size.x * ratio_of(t)
		draw_line(Vector2(tx, mid + thin * 0.5 + 3.0 * ui_scale), Vector2(tx, mid + thin * 0.5 + 9.0 * ui_scale),
				UiTheme.ACCENT if is_equal_approx(t, value) else UiTheme.DIM, maxf(1.0, 1.5 * ui_scale))
	var kx := r.position.x + r.size.x * ratio_of(value)
	var kr := size.y * 0.3
	draw_circle(Vector2(kx, mid + 1.5 * ui_scale), kr, Color(0, 0, 0, 0.15))
	draw_circle(Vector2(kx, mid), kr, Color.WHITE)
	draw_arc(Vector2(kx, mid), kr, 0.0, TAU, 32, UiTheme.EDGE, 1.0 * ui_scale, true)
	var box := Rect2(size.x - _box_w(), mid - size.y * 0.32, _box_w(), size.y * 0.64)
	var bg := StyleBoxFlat.new()
	bg.bg_color = UiTheme.BUTTON
	bg.set_corner_radius_all(int(box.size.y * 0.5))
	draw_style_box(bg, box)
	var font := get_theme_default_font()
	var fs := get_theme_default_font_size()
	var text := _text_of(value).replace(suffix, "") if suffix != "" else _text_of(value)
	draw_string(font, Vector2(box.position.x, mid + fs * 0.35), text, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, fs, UiTheme.TEXT)


## Over the value box: − and + by step_box, the value between them; each tap one edit.
func _open_stepper() -> void:
	var pop: PopupPanel = get_meta("stepper") if has_meta("stepper") else null
	if pop == null:
		pop = PopupPanel.new()
		pop.add_theme_stylebox_override("panel", get_theme_stylebox("panel", "PopupMenu"))  # as the app's menus, not Godot's grey
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", roundi(6 * ui_scale))
		pop.add_child(row)
		var shows := Label.new()
		shows.custom_minimum_size.x = 96.0 * ui_scale
		shows.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		shows.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		for d: float in [-1.0, 1.0]:
			var b := Button.new()
			b.text = "−" if d < 0.0 else "+"
			b.custom_minimum_size = Vector2(64, 64) * ui_scale
			b.add_theme_font_size_override("font_size", roundi(get_theme_default_font_size() * 1.6))
			b.set_meta("ui_name", ("Step_down_" if d < 0.0 else "Step_up_") + label.replace(" ", "_"))
			b.pressed.connect(_step.bind(d, shows))
			row.add_child(b)
			if d < 0.0:
				row.add_child(shows)
		add_child(pop)
		set_meta("stepper", pop)
		pop.set_meta("shows", shows)
	(pop.get_meta("shows") as Label).text = _text_of(value)
	pop.reset_size()
	var over := get_global_transform_with_canvas() * Vector2(size.x - _box_w() * 0.5, 0.0)
	var at := Vector2(over.x - pop.size.x * 0.5, over.y - pop.size.y - 8.0 * ui_scale)
	var room := get_viewport_rect().size - Vector2(pop.size)
	pop.position = Vector2i(at.clamp(Vector2.ZERO, room.max(Vector2.ZERO)))
	pop.popup()


func _step(direction: float, shows: Label) -> void:
	value = clampf(snappedf(value + direction * step_box, step_box), min_value, max_value)
	queue_redraw()
	value_changed.emit(value)
	released.emit(value)
	shows.text = _text_of(value)
