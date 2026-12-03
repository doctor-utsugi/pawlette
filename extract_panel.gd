class_name ExtractPanel
extends Control

## CSP's extract line (its line and tone conversion): how thick the lines
## are, how faint an edge still makes one, how dark counts as solid black,
## and whether the mid greys come out too, as a screentone layer.

signal chosen(thickness: float, detail: float, black: float, tone: bool)
signal closed

var _thickness: ValueSlider
var _detail: ValueSlider
var _black: ValueSlider
var _tone: Button
var settings: Settings  # set by main: where presets are kept
var _presets_row: HFlowContainer
var _name: LineEdit


func open(ui_scale: float) -> void:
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
	box.custom_minimum_size.x = 360 * ui_scale
	panel.add_child(box)
	var title := Label.new()
	title.text = "Extract line"
	title.theme_type_variation = "Heading"
	box.add_child(title)
	var note := Label.new()
	note.text = "The current layer's lines, as a new layer above it."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(note)
	_thickness = _slider(box, "Line width", 1.0, 12.0, 3.0, " px", "Extract_width", ui_scale)
	_detail = _slider(box, "Detail", 0.0, 100.0, 50.0, "%", "Extract_detail", ui_scale)
	_black = _slider(box, "Solid black below", 0.0, 60.0, 20.0, "%", "Extract_black", ui_scale)
	_tone = Button.new()
	_tone.text = "Greys as screentone too"
	_tone.toggle_mode = true
	_tone.icon = UiTheme.icon("grid-3x3")
	_tone.focus_mode = Control.FOCUS_NONE
	_tone.set_meta("ui_name", "Extract_tone")
	box.add_child(_tone)
	# CSP 4.0's presets for line and tone extraction: the settings kept by name, one tap back.
	var cap := Label.new()
	cap.text = "PRESETS"
	cap.theme_type_variation = "Caption"
	box.add_child(cap)
	_presets_row = HFlowContainer.new()
	box.add_child(_presets_row)
	var keep_row := HBoxContainer.new()
	box.add_child(keep_row)
	_name = LineEdit.new()
	_name.placeholder_text = "Name for these settings"
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.set_meta("ui_name", "Extract_preset_name")
	keep_row.add_child(_name)
	var keep := Button.new()
	keep.text = "Keep"
	keep.icon = UiTheme.icon("bookmark-plus")
	keep.focus_mode = Control.FOCUS_NONE
	keep.set_meta("ui_name", "Extract_preset_keep")
	keep.pressed.connect(_keep_preset)
	keep_row.add_child(keep)
	_fill_presets()
	var row := HBoxContainer.new()
	box.add_child(row)
	for pair in [["Cancel", close, "Extract_cancel"], ["Extract", _ok, "Extract_ok"]]:
		var b := Button.new()
		b.text = pair[0]
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.set_meta("ui_name", pair[2])
		b.pressed.connect(pair[1])
		row.add_child(b)
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel)


func _slider(box: Control, label: String, lo: float, hi: float, v: float, suffix: String, ui_name: String, ui_scale: float) -> ValueSlider:
	var s := ValueSlider.new()
	s.label = label
	s.linear = true
	s.min_value = lo
	s.max_value = hi
	s.value = v
	s.suffix = suffix
	s.custom_minimum_size.y = 34 * ui_scale
	s.set_meta("ui_name", ui_name)
	box.add_child(s)
	return s


func _fill_presets() -> void:
	for c in _presets_row.get_children():
		c.queue_free()
	if settings == null:
		return
	for p: Dictionary in settings.get_value("canvas", "extract_presets"):
		var b := Button.new()
		b.text = p["name"]
		b.icon = UiTheme.icon("bookmark")
		b.focus_mode = Control.FOCUS_NONE
		b.set_meta("ui_name", "Extract_preset_" + String(p["name"]).replace(" ", "_"))
		b.pressed.connect(func() -> void:
			_thickness.value = p["width"]
			_detail.value = p["detail"]
			_black.value = p["black"]
			_tone.button_pressed = p["tone"])
		_presets_row.add_child(b)


func _keep_preset() -> void:
	var name := _name.text.strip_edges()
	if name == "" or settings == null:
		return
	var list: Array = settings.get_value("canvas", "extract_presets").filter(func(p: Dictionary) -> bool: return p["name"] != name)
	list.append({"name": name, "width": _thickness.value, "detail": _detail.value, "black": _black.value, "tone": _tone.button_pressed})
	settings.set_value("canvas", "extract_presets", list)
	_name.text = ""
	_fill_presets()


func _ok() -> void:
	chosen.emit(_thickness.value, _detail.value / 100.0, _black.value / 100.0, _tone.button_pressed)
	close()


func close() -> void:
	closed.emit()
	queue_free()
