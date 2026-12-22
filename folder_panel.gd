class_name FolderPanel
extends Control

## A folder's name and colour, for a new folder or one being changed: OK or Enter keeps them.

signal chosen(title: String, color: String)
signal closed

const COLORS := ["#d6457e", "#e0672c", "#d98a1c", "#2f9e8f", "#3d6cf0", "#7a5af0", "#8b6a4e", "#6b6f80"]

var check := Callable()  # set before open: takes the name, returns "" or why it cannot be used
var _field: LineEdit
var _note: Label
var _color := ""
var _swatches: Array[Button] = []
var _preview: PanelContainer
var _preview_icon: TextureRect
var _scale := 1.0
var _panel: PanelContainer
var _centre_y := -1.0


func open(heading: String, title: String, color: String, ok_text: String, ui_scale: float, naming := true) -> void:
	_scale = ui_scale
	_color = color if color in COLORS else COLORS[4]
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var panel := PanelContainer.new()
	_panel = panel
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", roundi(14 * ui_scale))
	panel.add_child(box)
	var words := Label.new()
	words.text = heading
	words.theme_type_variation = "Heading"
	box.add_child(words)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(20 * ui_scale))
	box.add_child(row)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", roundi(8 * ui_scale))
	row.add_child(left)
	_caption("Name", left)
	_field = LineEdit.new()
	_field.text = title
	_field.placeholder_text = "Folder name"
	_field.custom_minimum_size.x = 300 * ui_scale
	_field.set_meta("ui_name", "Folder_name")
	_field.text_submitted.connect(func(_t: String) -> void: _ok())
	_field.text_changed.connect(func(_t: String) -> void: _say(""))
	left.add_child(_field)
	_caption("Colour", left)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", roundi(12 * ui_scale))
	grid.add_theme_constant_override("v_separation", roundi(12 * ui_scale))
	left.add_child(grid)
	for k in COLORS.size():
		var b := Button.new()
		b.custom_minimum_size = Vector2(44, 44) * ui_scale
		b.focus_mode = Control.FOCUS_NONE
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_theme_constant_override("icon_max_width", roundi(22 * ui_scale))
		b.tooltip_text = COLORS[k]
		b.set_meta("ui_name", "Folder_colour_%d" % k)
		b.pressed.connect(func() -> void:
			_color = COLORS[k]
			_paint())
		grid.add_child(b)
		_swatches.append(b)
	_note = Label.new()
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size.x = 300 * ui_scale
	_note.add_theme_color_override("font_color", UiTheme.DANGER)
	_note.visible = false
	left.add_child(_note)
	var right := VBoxContainer.new()
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(right)
	_preview = PanelContainer.new()
	_preview.custom_minimum_size = Vector2(130, 110) * ui_scale
	right.add_child(_preview)
	_preview_icon = TextureRect.new()
	_preview_icon.texture = UiTheme.icon("folder")
	_preview_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview_icon.custom_minimum_size = Vector2(64, 64) * ui_scale
	_preview.add_child(_preview_icon)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", roundi(8 * ui_scale))
	box.add_child(buttons)
	for pair in [["Cancel", close, "Folder_cancel", "DialogButton"], [ok_text, _ok, "Folder_ok", "PrimaryButton"]]:
		var b := Button.new()
		b.text = pair[0]
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 44 * ui_scale
		b.theme_type_variation = pair[3]
		b.set_meta("ui_name", pair[2])
		b.pressed.connect(pair[1])
		buttons.add_child(b)
	_paint()
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel, "dialog")
	_centre_y = panel.position.y
	if naming:
		_field.grab_focus()
		_field.select_all()


## Above the on-screen keyboard while it is up.
func _process(_delta: float) -> void:
	if _centre_y < 0.0:
		return
	var keys := DisplayServer.virtual_keyboard_get_height() / get_viewport().get_final_transform().get_scale().y
	var top := size.y - keys - _panel.size.y - 16 * _scale if keys > 0.0 else _centre_y
	_panel.position.y = roundf(maxf(8.0, minf(_centre_y, top)))


func _caption(text: String, box: Control) -> void:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "Caption"
	box.add_child(l)


## The swatches, the chosen one ringed and ticked, and the preview in its colour.
func _paint() -> void:
	for k in _swatches.size():
		var c := Color(COLORS[k])
		var skin := StyleBoxFlat.new()
		skin.bg_color = c
		skin.set_corner_radius_all(roundi(22 * _scale))
		if COLORS[k] == _color:
			skin.border_color = UiTheme.TEXT
			skin.set_border_width_all(roundi(3 * _scale))
		for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			_swatches[k].add_theme_stylebox_override(state, skin)
		_swatches[k].icon = UiTheme.icon("check") if COLORS[k] == _color else null
		for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color"]:
			_swatches[k].add_theme_color_override(state, Color.WHITE)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(Color(_color), 0.16)
	back.set_corner_radius_all(roundi(12 * _scale))
	back.set_content_margin_all(roundi(20 * _scale))
	_preview.add_theme_stylebox_override("panel", back)
	_preview_icon.modulate = Color(_color)


func _ok() -> void:
	var title := _field.text.strip_edges()
	if title == "":
		_say("Type a name for the folder")
		return
	if check.is_valid():
		var why: String = check.call(title)
		if why != "":
			_say(why)
			return
	chosen.emit(title, _color)
	close()


func _say(words: String) -> void:
	_note.text = words
	_note.visible = words != ""


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(_e: InputEvent) -> void:
	accept_event()
