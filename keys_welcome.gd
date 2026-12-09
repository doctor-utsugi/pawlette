class_name KeysWelcome
extends Control

## First launch: which app's keys the hands already know. Answers the set's name, or "" when skipped.

signal chosen(preset: String)

const SETS := [["Default", "Pawlette", "Clip Studio Paint's keys, plus Pawlette's own", ["palette", "radial_menu", "transparent_color", "eraser"]],
		["Clip Studio Paint", "Clip Studio Paint", "As Clip Studio Paint", []], ["Photoshop", "Photoshop", "As Adobe Photoshop", []],
		["Krita", "Krita", "E makes any brush erase", []], ["SAI", "PaintTool SAI", "As SAI", []], ["GIMP", "GIMP", "As GIMP", []]]
const SAMPLES := [["pen", "Pen"], ["brush_tool", "Brush"], ["eraser", "Eraser"], ["transparent_color", "Brush erases"],
		["fill", "Fill"], ["eyedropper", "Eyedropper"], ["palette", "Popup palette"], ["radial_menu", "Radial menu"]]
const WIDE := 760.0  # dp
const CARD := Color("#fbfaf7")
const PICKED := Color("#eef2fe")
const KEYCAP := Color("#cfcac0")

var _unit := 1.0
var _picked := "Default"
var _rows := {}  # set name -> its row button


func open(settings: Settings, ui_scale: float) -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	UiTheme.backdrop(self)
	_unit = minf(ui_scale, size.x * 0.96 / WIDE)
	var narrow := size.x / _unit < 620.0  # a phone: the sample keys do not fit beside the names
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _flat(CARD, 16, 40 if not narrow else 20, 30))
	panel.custom_minimum_size.x = minf(WIDE * _unit, size.x * 0.96)
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", roundi(20 * _unit))
	panel.add_child(box)

	var head := VBoxContainer.new()
	head.add_theme_constant_override("separation", roundi(6 * _unit))
	box.add_child(head)
	_label("Welcome to Pawlette", 9.5, UiTheme.DIM, head)
	_label("Which shortcuts do your hands know?", 20, UiTheme.TEXT, head, "Heading").autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label("Pick the app you come from and its keys work here from the first stroke.", 11, UiTheme.TEXT.lerp(UiTheme.DIM, 0.4), head) \
			.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var list := GridContainer.new()
	list.columns = 1 if narrow else 2
	list.add_theme_constant_override("h_separation", roundi(12 * _unit))
	list.add_theme_constant_override("v_separation", roundi(12 * _unit))
	box.add_child(list)
	var presets := settings.all_key_presets()
	var defaults: Dictionary = Settings.DEFAULTS["keys"]
	for s: Array in SETS:
		var keys: Dictionary = presets.get(s[0], {})
		_row(s[0], s[1], s[2], _samples(defaults if keys.is_empty() else keys, s[3], 2 if narrow else 4), list)
	_pick(_picked)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", roundi(12 * _unit))
	box.add_child(foot)
	var later := _label("Change any key later in Settings › Keys and shortcuts.", 9.5, UiTheme.DIM, foot)
	later.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	later.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_button("Skip", "Welcome_skip", Color(0, 0, 0, 0), UiTheme.TEXT, foot).pressed.connect(_answer.bind(""))
	_button("Start drawing", "Welcome_start", UiTheme.ACCENT, Color.WHITE, foot).pressed.connect(func() -> void: _answer(_picked))

	await get_tree().process_frame
	panel.reset_size()
	panel.position = ((size - panel.size) * 0.5).max(Vector2.ZERO).round()


## The first `n` of the sample actions this set has a key for: [key, what it does].
func _samples(keys: Dictionary, first: Array, n: int) -> Array:
	var out := []
	var order := SAMPLES.filter(func(sample: Array) -> bool: return sample[0] in first)
	order.sort_custom(func(a: Array, b: Array) -> bool: return first.find(a[0]) < first.find(b[0]))
	for sample: Array in order + SAMPLES.filter(func(sample: Array) -> bool: return not sample[0] in first):
		for chord: String in keys:
			if keys[chord] == sample[0] and not chord.contains("Ctrl"):
				out.append([chord, sample[1]])
				break
		if out.size() == n:
			break
	return out


func _row(preset: String, title: String, note: String, samples: Array, list: Control) -> void:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.set_meta("ui_name", "Welcome_" + preset)
	b.pressed.connect(_pick.bind(preset))
	list.add_child(b)
	var pad := MarginContainer.new()
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, roundi((16 if side in ["left", "right"] else 12) * _unit))
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(pad)
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", roundi(10 * _unit))
	pad.add_child(stack)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", roundi(12 * _unit))
	stack.add_child(line)
	var dot := Panel.new()
	dot.name = "Dot"
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.custom_minimum_size = Vector2(20, 20) * _unit
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(dot)
	var inner := Panel.new()
	inner.name = "Inner"
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.position = Vector2(5, 5) * _unit
	inner.size = Vector2(10, 10) * _unit
	dot.add_child(inner)
	var names := VBoxContainer.new()
	names.mouse_filter = Control.MOUSE_FILTER_IGNORE
	names.add_theme_constant_override("separation", 0)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(names)
	_label(title, 12, UiTheme.TEXT, names, "Heading")
	var sub := _label(note, 9, UiTheme.DIM, names)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var keys := GridContainer.new()
	keys.mouse_filter = Control.MOUSE_FILTER_IGNORE
	keys.columns = 2
	keys.add_theme_constant_override("h_separation", roundi(10 * _unit))
	keys.add_theme_constant_override("v_separation", roundi(6 * _unit))
	stack.add_child(keys)
	for sample: Array in samples:
		var pair := HBoxContainer.new()
		pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pair.add_theme_constant_override("separation", roundi(6 * _unit))
		pair.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		keys.add_child(pair)
		var cap := PanelContainer.new()
		cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var skin := _flat(Color.WHITE, 6, 6, 1)
		skin.border_color = KEYCAP
		skin.set_border_width_all(maxi(1, roundi(_unit)))
		skin.border_width_bottom = maxi(2, roundi(2 * _unit))
		cap.add_theme_stylebox_override("panel", skin)
		cap.custom_minimum_size = Vector2(26, 26) * _unit
		cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pair.add_child(cap)
		_label(sample[0], 9, UiTheme.TEXT, cap).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_label(sample[1], 9, UiTheme.TEXT.lerp(UiTheme.DIM, 0.4), pair)
	b.custom_minimum_size.y = pad.get_combined_minimum_size().y
	pad.minimum_size_changed.connect(func() -> void: b.custom_minimum_size.y = pad.get_combined_minimum_size().y)
	_rows[preset] = b


func _pick(preset: String) -> void:
	_picked = preset
	for name: String in _rows:
		var b: Button = _rows[name]
		var on := name == preset
		var skin := _flat(PICKED if on else Color.WHITE, 12, 0, 0)
		skin.border_color = UiTheme.ACCENT if on else UiTheme.EDGE
		skin.set_border_width_all(maxi(1, roundi((2 if on else 1) * _unit)))
		for state: String in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(state, skin)
		var ring := _flat(Color.TRANSPARENT, 10, 0, 0)
		ring.border_color = UiTheme.ACCENT if on else KEYCAP.darkened(0.2)
		ring.set_border_width_all(maxi(2, roundi(2 * _unit)))
		var dot: Panel = b.find_child("Dot", true, false)
		dot.add_theme_stylebox_override("panel", ring)
		(dot.get_node("Inner") as Panel).add_theme_stylebox_override("panel", _flat(UiTheme.ACCENT if on else Color.TRANSPARENT, 5, 0, 0))


func _label(text: String, points: float, color: Color, box: Control, variation := "") -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", UiTheme.font_px(points, _unit))
	l.add_theme_color_override("font_color", color)
	box.add_child(l)
	return l


func _button(text: String, ui_name: String, fill: Color, ink: Color, box: Control) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 44) * _unit
	b.add_theme_font_size_override("font_size", UiTheme.font_px(11, _unit))
	for state: String in ["normal", "hover", "pressed"]:
		var skin := _flat(fill if state == "normal" else fill.lerp(Color(ink, maxf(fill.a, 0.12)), 0.1), 10, 20, 4)
		if fill.a == 0.0:
			skin.border_color = KEYCAP
			skin.set_border_width_all(maxi(1, roundi(_unit)))
		b.add_theme_stylebox_override(state, skin)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(state, ink)
	b.set_meta("ui_name", ui_name)
	box.add_child(b)
	return b


func _flat(color: Color, radius: float, pad_x: float, pad_y: float) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.set_corner_radius_all(roundi(radius * _unit))
	b.content_margin_left = pad_x * _unit
	b.content_margin_right = pad_x * _unit
	b.content_margin_top = pad_y * _unit
	b.content_margin_bottom = pad_y * _unit
	return b


func _answer(preset: String) -> void:
	chosen.emit(preset)
	queue_free()


func close() -> void:
	_answer("")


func _gui_input(e: InputEvent) -> void:
	accept_event()  # a question to answer: a tap beside it does not dismiss it
