extends PanelContainer

## Temporary palette gathered off the picture: collects every pick until something else is done.
## Dragged by its grip, resized by its right strip, holding removes a colour; saved with the drawing.

const SWATCH := 40.0  # dp
const GAP := 4.0
const HOLD := 0.75  # s a colour is held to take it out
const WARN_AFTER := 0.22  # s: from here the cross shows, and letting go does nothing
const CROSS := 22.0  # dp, the cross's disc
const EDGE := 14.0  # dp, the strip that widens the bar

var main: Node
var ui_scale := 1.0
var _suck: Button
var _flow: HFlowContainer
var _close: Button
var _edge: Control
var _swatches: Array[Button] = []
var _width := 0.0  # px the colours may run across; 0 while the bar sizes itself
var _mark: Control  # the cross and its ring, under the colour being held
var _held: Button
var _held_k := -1
var _held_ms := 0
var _area := Rect2()
var _spot := Vector2(INF, INF)  # where it was dragged to; INF until it is
var beside_of: Callable  # -> [the bar to sit before, the x it must stay right of], or [] for the top centre


func setup(owner_main: Node, scale: float) -> void:
	main = owner_main
	ui_scale = scale
	theme_type_variation = "Pill"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(4 * scale))
	add_child(row)
	_flow = HFlowContainer.new()
	_flow.add_theme_constant_override("h_separation", roundi(GAP * scale))
	_flow.add_theme_constant_override("v_separation", roundi(GAP * scale))
	row.add_child(_flow)
	var grip := _button("move", "Fast_move", "Drag to move the Fast palette")
	grip.gui_input.connect(_on_grip)
	_flow.add_child(grip)
	_suck = _button("pipette", "Fast_suck", "Fast palette: tap the picture to collect colours")
	_suck.toggle_mode = true
	_suck.pressed.connect(func() -> void: main._toggle_fast_palette())
	_flow.add_child(_suck)
	_close = _button("x", "Fast_close", "Puts the Fast palette away (its colours are kept)")
	_close.pressed.connect(func() -> void: main._fast_close())
	_flow.add_child(_close)
	_edge = Control.new()  # a slim line down the right side: no icon, a wide enough touch
	_edge.custom_minimum_size = Vector2(EDGE * scale, 0)
	_edge.mouse_filter = Control.MOUSE_FILTER_STOP
	_edge.mouse_default_cursor_shape = Control.CURSOR_HSIZE
	_edge.tooltip_text = "Drag to make the palette wider or narrower"
	_edge.set_meta("ui_name", "Fast_width")
	_edge.gui_input.connect(_on_edge)
	_edge.draw.connect(_draw_edge)
	row.add_child(_edge)
	_mark = Control.new()
	_mark.top_level = true  # outside the bar's layout, under it
	_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mark.draw.connect(_draw_mark)
	add_child(_mark)
	set_process(false)


func _button(icon_name: String, ui_name: String, tip: String) -> Button:
	var b := Button.new()
	b.icon = UiTheme.icon(icon_name)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.focus_mode = Control.FOCUS_NONE
	b.theme_type_variation = "PillButton"
	b.custom_minimum_size = Vector2(SWATCH, SWATCH) * ui_scale
	b.tooltip_text = tip
	b.set_meta("ui_name", ui_name)
	return b


## As the colours and the collecting now stand, placed along the top of `area`.
func refresh(area: Rect2) -> void:
	_let_go()
	_suck.set_pressed_no_signal(main.fast_on)
	for c in _swatches:
		_flow.remove_child(c)  # out now, freed later: the one pressed may be among them, still in its signal
		c.queue_free()
	_swatches.clear()
	var colors: Array = main.fast_colors
	for k in colors.size():
		var b := _swatch(k, colors[k])
		_flow.add_child(b)
		_flow.move_child(b, 2 + k)  # between the pipette and the cross
		_swatches.append(b)
	show_current(main.pen_color)
	place(area)


## The colour being painted with, outlined when it is one of these.
func show_current(c: Color) -> void:
	var want := c.to_html(false)
	for b in _swatches:
		var box: StyleBoxFlat = b.get_theme_stylebox("normal")
		var on := box.bg_color.to_html(false) == want
		box.set_border_width_all(roundi(3 * ui_scale) if on else maxi(1, roundi(ui_scale)))
		box.border_color = UiTheme.ACCENT if on else UiTheme.EDGE


## Under the top of the work area, onto more lines once the colours reach the width.
func place(area: Rect2) -> void:
	var step := (SWATCH + GAP) * ui_scale
	var most := maxf(step, floorf((area.size.x - (EDGE + 24.0) * ui_scale) / step) * step)
	var run := _width if _width > 0.0 else _flow.get_child_count() * step
	_flow.custom_minimum_size.x = clampf(roundf(run / step) * step - GAP * ui_scale, SWATCH * ui_scale, most)  # whole columns
	_area = area
	_put()
	_put.call_deferred()  # the rows' height is known once they are laid out


## Where it was left; else just left of the bar beside_of names when it fits there, or at the top
## centre of the work area; kept on screen.
func _put() -> void:
	reset_size()
	var at := _spot if _spot.x != INF else Vector2(_area.get_center().x - size.x * 0.5, _area.position.y)
	if _spot.x == INF and beside_of.is_valid():
		var b: Array = beside_of.call()
		if not b.is_empty():
			var bar: Rect2 = b[0]
			var gap := 8.0 * ui_scale
			var x := bar.position.x - gap - size.x
			if x >= float(b[1]) + gap:  # it fits after what is on the left
				at = Vector2(x, bar.position.y + maxf(0.0, (bar.size.y - size.y) * 0.5))  # level with it, never above it
	var room := get_viewport_rect().size - size
	position = Vector2(clampf(at.x, 0.0, maxf(room.x, 0.0)), clampf(at.y, 0.0, maxf(room.y, 0.0))).round()
	if _spot.x != INF:
		_spot = position


func _on_grip(e: InputEvent) -> void:
	if e is InputEventMouseMotion and (e.button_mask & MOUSE_BUTTON_MASK_LEFT):
		_spot = position + e.relative
		_put()


## The strip at the right edge: dragged, it sets how wide the colours may run. Narrow, they
## stack into a column.
func _draw_edge() -> void:
	var held := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and _edge.get_global_rect().has_point(_edge.get_global_mouse_position())
	var line := Rect2(Vector2((_edge.size.x - 4.0 * ui_scale) * 0.5, _edge.size.y * 0.25), Vector2(4.0 * ui_scale, _edge.size.y * 0.5))
	var box := StyleBoxFlat.new()
	box.bg_color = Color(UiTheme.DIM, 0.9 if held else 0.45)
	box.set_corner_radius_all(ceili(2.0 * ui_scale))
	box.draw(_edge.get_canvas_item(), line)


func _on_edge(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		_edge.queue_redraw()
	if e is InputEventMouseMotion and (e.button_mask & MOUSE_BUTTON_MASK_LEFT):
		_spot = position  # the left edge stays where it is
		_width = maxf((_width if _width > 0.0 else _flow.size.x) + e.relative.x, SWATCH * ui_scale)  # 0 would mean "sizes itself"
		place(_area)


func _swatch(k: int, c: Color) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(SWATCH, SWATCH) * ui_scale
	b.tooltip_text = "#%s. Tap: paint with it. Hold: take it out" % c.to_html(false)
	b.set_meta("explains", true)  # the cross says what holding does: no words over it
	b.set_meta("ui_name", "Fast_color_%d" % (k + 1))
	var box := StyleBoxFlat.new()
	box.bg_color = c
	box.set_corner_radius_all(roundi(6 * ui_scale))
	box.set_border_width_all(maxi(1, roundi(ui_scale)))
	box.border_color = UiTheme.EDGE
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		b.add_theme_stylebox_override(state, box)
	b.button_down.connect(func() -> void:
		_held = b
		_held_k = k
		_held_ms = Time.get_ticks_msec()
		b.set_meta("down_ms", _held_ms)
		set_process(true))
	b.button_up.connect(_let_go)
	b.mouse_exited.connect(_let_go)
	b.pressed.connect(func() -> void:
		if Time.get_ticks_msec() - int(b.get_meta("down_ms", 0)) >= WARN_AFTER * 1000.0:
			return  # the cross had shown: a change of mind, which picks nothing either
		main._fast_off()  # painting with it: no longer collecting
		main._pick_color(c))
	return b


func _let_go() -> void:
	_held = null
	set_process(false)
	if _mark:
		_mark.queue_redraw()


func _process(_delta: float) -> void:
	if not is_instance_valid(_held) or not is_visible_in_tree():
		_let_go()
		return
	_mark.queue_redraw()
	if Time.get_ticks_msec() - _held_ms >= HOLD * 1000.0:
		var k := _held_k
		_held.disabled = true  # lets go of the press: lifting picks nothing
		_let_go()
		main._fast_remove(k)


func _draw_mark() -> void:
	if not is_instance_valid(_held):
		return
	var held_for := (Time.get_ticks_msec() - _held_ms) / 1000.0
	if held_for < WARN_AFTER:
		return
	var r := CROSS * ui_scale
	var at := Vector2(_held.get_global_rect().get_center().x, get_global_rect().end.y + r + 10.0 * ui_scale)
	_mark.draw_circle(at, r, UiTheme.DOCK, true, -1.0, true)
	_mark.draw_circle(at, r, UiTheme.EDGE, false, maxf(1.0, ui_scale), true)
	var arm := r * 0.36
	for d: Vector2 in [Vector2(1, 1), Vector2(1, -1)]:
		_mark.draw_line(at - d * arm, at + d * arm, UiTheme.TEXT, 3.0 * ui_scale, true)
	var done := clampf((held_for - WARN_AFTER) / (HOLD - WARN_AFTER), 0.0, 1.0)
	_mark.draw_arc(at, r - 3.0 * ui_scale, -PI * 0.5, -PI * 0.5 + TAU * done, 48, Color(0.86, 0.2, 0.2), 4.0 * ui_scale, true)


## A press on any other control ends the collecting (the press goes on to it).
func _input(e: InputEvent) -> void:
	if main.fast_on and e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT \
			and main._over_ui(e.position) and not get_global_rect().has_point(e.position):
		main._fast_off()
