class_name PressurePanel
extends Control

## CSP's "Adjust pen pressure detection level": the user draws a few lines in
## a pad with their usual strength, and the pen's pressure curve is fitted so
## that their usual firm press gives the full width. Every pen differs (the XP-Pen tops out near 0.4 at an
## ordinary press), and a hand that never reaches full width draws lines that
## never swell. The curve then applies to every brush, before the brush's own,
## and can be shaped by hand in the editor under the pad.
##
## The pen reaches the pad through main.gd (pen_down/move/up below): the pen
## channel feeds the page, not the GUI.

signal closed

var settings: Settings
var ui_scale := 1.0
var pad: Control
var editor: CurveEditor
var _lines: Array = []  # of [PackedVector2Array, PackedFloat32Array (raw pressure)]
var _drawing := false


func open(s: Settings, scale: float) -> void:
	settings = s
	ui_scale = scale
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var panel := PanelContainer.new()
	add_child(panel)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER  # a column in the middle, as the settings
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	panel.add_child(box)
	var title := Label.new()
	title.text = "Adjust pen pressure"
	title.theme_type_variation = "Heading"
	box.add_child(title)
	var how := Label.new()
	how.text = "Draw a few lines here with your usual strength: some light, some firm.\nThe curve below follows; shape it by hand if you like."
	how.add_theme_color_override("font_color", UiTheme.DIM)
	box.add_child(how)
	pad = Control.new()
	pad.custom_minimum_size = Vector2(520, 220) * ui_scale
	pad.set_meta("ui_name", "Pressure_pad")
	pad.draw.connect(_draw_pad)
	pad.clip_contents = true
	box.add_child(pad)
	var row := HBoxContainer.new()
	box.add_child(row)
	editor = CurveEditor.new()
	editor.custom_minimum_size = Vector2(200, 200) * ui_scale
	editor.handle = 12.0 * ui_scale
	editor.curve = CubicCurve.from_string(settings.get_value("pen", "pressure_curve"))
	editor.set_meta("ui_name", "Pressure_curve")
	editor.changed.connect(func(_c: CubicCurve) -> void: pad.queue_redraw())
	row.add_child(editor)
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(side)
	var note := Label.new()
	note.text = "Across: how hard the pen presses.\nUp: how much of the brush that gives."
	note.add_theme_color_override("font_color", UiTheme.DIM)
	side.add_child(note)
	for b in [["Clear the pad", "eraser", func() -> void:
				_lines.clear()
				pad.queue_redraw(), "Pressure_clear"],
			["Straight (as the pen reports)", "slash", func() -> void:
				editor.curve = CubicCurve.from_string("0,0;1,1;")
				editor.queue_redraw()
				pad.queue_redraw(), "Pressure_reset"]]:
		var btn := Button.new()
		btn.text = b[0]
		btn.icon = UiTheme.icon(b[1])
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.focus_mode = Control.FOCUS_NONE
		btn.set_meta("ui_name", b[3])
		btn.pressed.connect(b[2])
		side.add_child(btn)
	var bottom := HBoxContainer.new()
	box.add_child(bottom)
	for b in [["Cancel", "x", close, "Pressure_cancel"], ["Use this curve", "check", _save, "Pressure_done"]]:
		var btn := Button.new()
		btn.text = b[0]
		btn.icon = UiTheme.icon(b[1])
		btn.focus_mode = Control.FOCUS_NONE
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.set_meta("ui_name", b[3])
		btn.pressed.connect(b[2])
		bottom.add_child(btn)
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel, "page")


func close() -> void:
	closed.emit()
	queue_free()


func _save() -> void:
	settings.set_value("pen", "pressure_curve", editor.curve.to_string_krita())
	print("PENPRESSURE curve=%s" % editor.curve.to_string_krita())
	close()


func _gui_input(_e: InputEvent) -> void:
	accept_event()  # modal: nothing reaches the page while it is open


## Whether a pen at this screen point is for the pad.
func takes(p: Vector2) -> bool:
	return pad != null and pad.get_global_rect().has_point(p)


func pen_down(p: Vector2, pressure: float) -> void:
	_drawing = true
	_lines.append([PackedVector2Array([p - pad.global_position]), PackedFloat32Array([pressure])])
	pad.queue_redraw()


func pen_move(p: Vector2, pressure: float) -> void:
	if not _drawing:
		return
	_lines[-1][0].append(p - pad.global_position)
	_lines[-1][1].append(pressure)
	pad.queue_redraw()


func pen_up() -> void:
	if not _drawing:
		return
	_drawing = false
	_fit()


## The curve from what was drawn: the median of each line's firmest press
## gives 0.95 of the brush, half that press half of it, so the pen's whole
## range scales up to the hand. (A middle point fitted to the hand's usual
## touch too bent the spline below zero when every line was firm: light
## touches would have lost all their say.)
func _fit() -> void:
	var peaks: Array = []
	for line in _lines:
		var prs: PackedFloat32Array = line[1]
		if prs.size() < 4:
			continue  # a tap says little about a hand's strength
		var top := 0.0
		for v in prs:
			top = maxf(top, v)
		peaks.append(top)
	if peaks.is_empty():
		return
	peaks.sort()
	var firm := clampf(peaks[peaks.size() / 2], 0.1, 0.97)
	editor.curve = CubicCurve.from_string("0,0;%.3f,0.5;%.3f,0.95;1,1;" % [firm * 0.5, firm])
	editor.queue_redraw()
	pad.queue_redraw()


func _draw_pad() -> void:
	pad.draw_rect(Rect2(Vector2.ZERO, pad.size), Color(1, 1, 1))
	pad.draw_rect(Rect2(Vector2.ZERO, pad.size), UiTheme.DIM, false, 1.0)
	var widest := 18.0 * ui_scale
	for line in _lines:
		var pts: PackedVector2Array = line[0]
		var prs: PackedFloat32Array = line[1]
		for i in range(1, pts.size()):
			var w := maxf(widest * editor.curve.value((prs[i - 1] + prs[i]) * 0.5), 0.8)
			pad.draw_line(pts[i - 1], pts[i], Color(0.1, 0.1, 0.12), w, true)
			pad.draw_circle(pts[i], w * 0.5, Color(0.1, 0.1, 0.12))
