class_name PressurePanel
extends RefCounted

## CSP's "Adjust pen pressure detection level": lines drawn in a pad fit the pen's pressure curve
## so the user's usual firm press gives full width (pens differ; the XP-Pen tops out near 0.4).
##
## The pen reaches the pad through main.gd (pen_down/move/up below): the pen
## channel feeds the page, not the GUI.

var settings: Settings
var ui_scale := 1.0
var pad: Control
var editor: CurveEditor
var _lines: Array = []  # of [PackedVector2Array, PackedFloat32Array (raw pressure)]
var _drawing := false


func build(box: VBoxContainer, s: Settings, scale: float, host: SettingsPanel) -> void:
	settings = s
	ui_scale = scale
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", roundi(8 * ui_scale))
	stack.add_child(host._words("Adjust pen pressure", "Draw a few lines in the pad with your usual strength, some light, some firm: the curve follows. Across: how hard the pen presses; up: how much of the brush that gives."))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(10 * ui_scale))
	stack.add_child(row)
	pad = Control.new()
	pad.custom_minimum_size = Vector2(160, 160) * ui_scale
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.set_meta("ui_name", "Pressure_pad")
	pad.draw.connect(_draw_pad)
	pad.clip_contents = true
	row.add_child(pad)
	editor = CurveEditor.new()
	editor.custom_minimum_size = Vector2(160, 160) * ui_scale
	editor.handle = 12.0 * ui_scale
	editor.curve = CubicCurve.from_string(settings.get_value("pen", "pressure_curve"))
	editor.set_meta("ui_name", "Pressure_curve")
	editor.changed.connect(func(_c: CubicCurve) -> void: _keep())
	row.add_child(editor)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", roundi(8 * ui_scale))
	stack.add_child(buttons)
	for b in [["Clear the pad", "eraser", func() -> void:
				_lines.clear()
				pad.queue_redraw(), "Pressure_clear"],
			["Straight (as the pen reports)", "slash", func() -> void:
				editor.curve = CubicCurve.from_string("0,0;1,1;")
				editor.queue_redraw()
				_keep(), "Pressure_reset"]]:
		var btn := host._value_button(b[0], b[3])
		btn.icon = UiTheme.icon(b[1])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(b[2])
		buttons.add_child(btn)
	host._line(box, stack)


func _keep() -> void:
	settings.set_value("pen", "pressure_curve", editor.curve.to_string_krita())
	print("PENPRESSURE curve=%s" % editor.curve.to_string_krita())
	pad.queue_redraw()


## Whether a pen at this screen point is for the pad.
func takes(p: Vector2) -> bool:
	return is_instance_valid(pad) and pad.is_visible_in_tree() and pad.get_global_rect().has_point(p)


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
	_keep()


func _draw_pad() -> void:
	pad.draw_rect(Rect2(Vector2.ZERO, pad.size), Color(1, 1, 1))
	pad.draw_rect(Rect2(Vector2.ZERO, pad.size), UiTheme.EDGE, false, 1.0)
	var widest := 18.0 * ui_scale
	for line in _lines:
		var pts: PackedVector2Array = line[0]
		var prs: PackedFloat32Array = line[1]
		for i in range(1, pts.size()):
			var w := maxf(widest * editor.curve.value((prs[i - 1] + prs[i]) * 0.5), 0.8)
			pad.draw_line(pts[i - 1], pts[i], Color(0.1, 0.1, 0.12), w, true)
			pad.draw_circle(pts[i], w * 0.5, Color(0.1, 0.1, 0.12))
