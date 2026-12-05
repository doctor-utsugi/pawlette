extends ColorRect

## CSP-style brush size grid, opened by holding the size slider. The node is the backdrop,
## so nothing reaches the page; tap picks, tap beside or Escape closes.

signal picked(px: float)
signal closed

const SIZES := [1.0, 1.5, 2.0, 2.5, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 10.0, 12.0, 15.0, 17.0, 20.0, 25.0, 30.0, 40.0, 50.0, 60.0,
		70.0, 80.0, 100.0, 120.0, 150.0, 170.0, 200.0, 250.0, 300.0, 400.0, 500.0, 600.0, 800.0, 1000.0]
const COLUMNS := 6

var panel: PanelContainer
var _pressed_beside := false


## `beside`: the slider it opened from, on screen; the palette stands under it,
## or over it when it sits low in the window. Sizes past `most` are left out.
func open(beside: Rect2, current: float, most: float, touch: float, ui_scale: float) -> void:
	color = Color(0, 0, 0, 0)  # only catches the press beside; nothing dims
	position = Vector2.ZERO
	size = get_viewport_rect().size
	gui_input.connect(_on_backdrop_input)
	panel = PanelContainer.new()
	var look := StyleBoxFlat.new()
	look.bg_color = UiTheme.DOCK
	look.border_color = UiTheme.EDGE
	look.set_border_width_all(maxi(1, roundi(ui_scale)))
	look.set_corner_radius_all(roundi(10 * ui_scale))
	look.set_content_margin_all(8 * ui_scale)
	look.shadow_color = Color(0, 0, 0, 0.25)
	look.shadow_size = roundi(10 * ui_scale)
	panel.add_theme_stylebox_override("panel", look)
	add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	var title := Label.new()
	title.text = "Brush size"
	title.theme_type_variation = "Heading"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := Button.new()
	close.icon = UiTheme.icon("x")
	close.focus_mode = Control.FOCUS_NONE
	close.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	close.custom_minimum_size = Vector2(touch, touch) * ui_scale
	close.set_meta("ui_name", "Size_palette_close")
	close.pressed.connect(dismiss)
	head.add_child(close)
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	box.add_child(grid)
	var shown := SIZES.filter(func(px: float) -> bool: return px <= most)
	for px: float in shown:
		grid.add_child(_cell(px, is_equal_approx(px, current), float(shown[-1]), ui_scale))
	panel.reset_size()
	var gap := 6.0 * ui_scale
	var y := beside.end.y + gap
	if beside.get_center().y > size.y * 0.5:
		y = beside.position.y - panel.size.y - gap
	panel.position = Vector2(clampf(beside.get_center().x - panel.size.x * 0.5, gap, maxf(gap, size.x - panel.size.x - gap)),
			clampf(y, gap, maxf(gap, size.y - panel.size.y - gap)))


## One size: its dot (bigger sizes, bigger dots, on a log scale so the small
## ones still differ) over its number.
func _cell(px: float, lit: bool, largest: float, ui_scale: float) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.toggle_mode = true
	b.set_pressed_no_signal(lit)
	b.custom_minimum_size = Vector2(54, 54) * ui_scale
	var number := str(roundi(px)) if is_equal_approx(px, roundf(px)) else "%.1f" % px
	b.set_meta("ui_name", "Size_preset_" + number.replace(".", "_"))
	b.draw.connect(func() -> void:
		var ink := Color.WHITE if b.button_pressed else UiTheme.TEXT
		var radius := lerpf(1.0, 15.0, log(px) / log(maxf(largest, 2.0))) * ui_scale
		b.draw_circle(Vector2(b.size.x * 0.5, 20.0 * ui_scale), radius, ink, true, -1.0, true)
		var font := b.get_theme_font("font")
		var points := roundi(11 * ui_scale)
		b.draw_string(font, Vector2(0, b.size.y - 6.0 * ui_scale), number, HORIZONTAL_ALIGNMENT_CENTER, b.size.x, points, ink))
	b.pressed.connect(func() -> void:
		picked.emit(px)
		dismiss())
	return b


func dismiss() -> void:
	closed.emit()
	queue_free()


# Close on release: while down, pen-channel samples must not draw.
# The release of the opening hold is no tap, as no press was seen here.
func _on_backdrop_input(e: InputEvent) -> void:
	if not (e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT):
		return
	accept_event()
	if e.pressed:
		_pressed_beside = true
	elif _pressed_beside:
		dismiss()


func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		dismiss()
