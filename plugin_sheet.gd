class_name PluginSheet
extends Control

## A catalog plugin before it is downloaded: its icon, name and summary, a before and after
## picture with a handle to drag, how to use it in a few steps, the facts, Cancel and Download.
## An installed one's details (`installed`): the same, what it adds, and Close.

signal chosen(download: bool)

var _ui := 1.0


func open(e: Dictionary, icon: Texture2D, pictures: Array, size_text: String, ui_scale: float, installed := false) -> void:
	_ui = ui_scale
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", roundi(16 * ui_scale))
	box.custom_minimum_size.x = minf(500 * ui_scale, get_viewport_rect().size.x - 48 * ui_scale)
	panel.add_child(box)
	_head(box, e, icon)
	if pictures.size() == 2:
		var compare := Compare.new()
		compare.setup(pictures[0], pictures[1], ui_scale)
		box.add_child(compare)
	elif pictures.size() == 1:
		var one := TextureRect.new()
		one.texture = pictures[0]
		one.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
		one.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		box.add_child(one)
	var how: Variant = e.get("how", [])
	if how is Array and not how.is_empty():
		_steps(box, how.slice(0, 4))
	var actions: Variant = e.get("actions", [])
	if installed and actions is Array and not actions.is_empty():
		_adds(box, actions)
	_facts(box, e, size_text)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", roundi(10 * ui_scale))
	box.add_child(buttons)
	var choices := [["Close", false, "Plugin_sheet_close", "DialogButton"]] if installed else \
			[["Cancel", false, "Plugin_sheet_cancel", "DialogButton"], ["Download", true, "Plugin_sheet_download", "PrimaryButton"]]
	for b: Array in choices:
		var button := Button.new()
		button.text = b[0]
		button.theme_type_variation = b[3]
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size.y = 44 * ui_scale
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.set_meta("ui_name", b[2])
		button.pressed.connect(_answer.bind(b[1]))
		buttons.add_child(button)
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel, "dialog")


func _head(box: VBoxContainer, e: Dictionary, icon: Texture2D) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(14 * _ui))
	box.add_child(row)
	var tile := TextureRect.new()
	tile.texture = icon if icon else UiTheme.icon("sparkles")
	tile.modulate = Color.WHITE if icon else UiTheme.ACCENT
	tile.custom_minimum_size = Vector2.ONE * 52 * _ui
	tile.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tile.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tile.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(tile)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", roundi(3 * _ui))
	row.add_child(words)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", roundi(8 * _ui))
	words.add_child(title_row)
	var badge := Plugins.ai_badge(str(e.get("engine", "")))
	if badge != "":
		title_row.add_child(_pill(badge, UiTheme.ACCENT, Color.WHITE))
	var title := Label.new()
	title.text = str(e.get("name", e.get("id", "")))
	title.theme_type_variation = "Heading"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(title)
	var summary := Label.new()
	summary.text = str(e.get("summary", ""))
	summary.add_theme_color_override("font_color", UiTheme.DIM.darkened(0.25))
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(summary)


func _steps(box: VBoxContainer, how: Array) -> void:
	var caption := Label.new()
	caption.text = "HOW TO USE IT"
	caption.theme_type_variation = "Hint"
	box.add_child(caption)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", roundi(10 * _ui))
	grid.add_theme_constant_override("v_separation", roundi(8 * _ui))
	box.add_child(grid)
	for k in how.size():
		var number := _pill(str(k + 1), UiTheme.ACCENT_SOFT, UiTheme.ACCENT)
		number.custom_minimum_size = Vector2.ONE * 24 * _ui
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		number.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		grid.add_child(number)
		var step := Label.new()
		step.text = str(how[k])
		step.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		step.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(step)


## Its menu entries, each with what it works on and where the result goes.
func _adds(box: VBoxContainer, actions: Array) -> void:
	var caption := Label.new()
	caption.text = "WHAT IT ADDS"
	caption.theme_type_variation = "Hint"
	box.add_child(caption)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", roundi(16 * _ui))
	grid.add_theme_constant_override("v_separation", roundi(6 * _ui))
	box.add_child(grid)
	for a: Dictionary in actions:
		var action_name := Label.new()
		action_name.text = str(a.get("name", ""))
		action_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(action_name)
		var does := Label.new()
		does.text = {"layer": "Current layer, result on a new layer", "selection": "Selection, result on a new layer"}.get(a.get("input"), "Whole page, saved as a picture")
		does.add_theme_color_override("font_color", UiTheme.DIM)
		grid.add_child(does)


func _facts(box: VBoxContainer, e: Dictionary, size_text: String) -> void:
	var engine := str(e.get("engine", ""))
	var slots: Variant = e.get("slots", [])
	var where := "Inside Extract line art" if engine == "line_art" else "In 3D pose" if engine == "model_pack" \
			else "In its own brush tab" if engine == "brush_pack" else "In the Plugins menu and the toolbar" \
			if slots is Array and "toolbar" in slots else "In the Plugins menu"
	var offline := "Sends the picture to the service you choose" if engine == "cloud_image" \
			else "Runs its own code" if engine == "script" \
			else "Runs on this device" if engine in ["tiled_image", "matte", "line_art", "local_ai"] else "Works offline"
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", roundi(6 * _ui))
	row.add_theme_constant_override("v_separation", roundi(6 * _ui))
	box.add_child(row)
	for text: String in [size_text, str(e.get("licence", "")), offline, where]:
		if text != "":
			row.add_child(_pill(text, UiTheme.INSET, UiTheme.TEXT))


func _pill(text: String, fill: Color, ink: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", UiTheme.font_px(11.0, _ui))
	l.add_theme_color_override("font_color", ink)
	var skin := StyleBoxFlat.new()
	skin.bg_color = fill
	skin.set_corner_radius_all(roundi(99 * _ui))
	skin.content_margin_left = 10 * _ui
	skin.content_margin_right = 10 * _ui
	skin.content_margin_top = 4 * _ui
	skin.content_margin_bottom = 4 * _ui
	l.add_theme_stylebox_override("normal", skin)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l


func _answer(download: bool) -> void:
	chosen.emit(download)
	queue_free()


func close() -> void:
	_answer(false)


func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_answer(false)


func _gui_input(e: InputEvent) -> void:
	accept_event()
	if e is InputEventMouseButton and e.pressed:
		_answer(false)  # a tap outside the sheet


## Before on the left of the handle, after on its right; drag anywhere on it to move the handle.
class Compare extends Control:
	var _before: Texture2D
	var _after: Texture2D
	var _ui := 1.0
	var _split := 0.5

	func setup(before: Texture2D, after: Texture2D, ui_scale: float) -> void:
		_before = before
		_after = after
		_ui = ui_scale
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_HSIZE
		set_meta("ui_name", "Plugin_sheet_compare")
		resized.connect(_fit)

	func _fit() -> void:
		var aspect := float(_before.get_height()) / maxf(1.0, _before.get_width())
		custom_minimum_size.y = roundf(size.x * aspect)

	func _gui_input(e: InputEvent) -> void:
		var pressed: bool = e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT
		var dragged: bool = e is InputEventMouseMotion and (e.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
		if pressed or dragged or e is InputEventScreenDrag or (e is InputEventScreenTouch and e.pressed):
			_split = clampf(e.position.x / maxf(1.0, size.x), 0.0, 1.0)
			queue_redraw()
			accept_event()

	func _draw() -> void:
		var whole := Rect2(Vector2.ZERO, size)
		var cut := size.x * _split
		var tex := Vector2(_after.get_size())
		draw_texture_rect(_before, whole, false)
		draw_texture_rect_region(_after, Rect2(cut, 0, size.x - cut, size.y),
				Rect2(tex.x * _split, 0, tex.x * (1.0 - _split), tex.y))
		draw_line(Vector2(cut, 0), Vector2(cut, size.y), Color.WHITE, 3.0 * _ui)
		var knob := Vector2(cut, size.y * 0.5)
		draw_circle(knob + Vector2(0, 2) * _ui, 18 * _ui, Color(0, 0, 0, 0.18), true, -1.0, true)
		draw_circle(knob, 18 * _ui, Color.WHITE, true, -1.0, true)
		var ink := UiTheme.DIM.darkened(0.2)
		for side: float in [-1.0, 1.0]:
			var tip := knob + Vector2(side * 8, 0) * _ui
			draw_polyline(PackedVector2Array([tip + Vector2(-side * 4, -5) * _ui, tip, tip + Vector2(-side * 4, 5) * _ui]), ink, 2.2 * _ui, true)
		_tag("Before", Vector2(10, 10) * _ui, false)
		_tag("After", Vector2(size.x - 10 * _ui, 10 * _ui), true)
		draw_rect(whole, Color(UiTheme.EDGE, 0.8), false, maxf(1.0, _ui))

	func _tag(text: String, at: Vector2, from_right: bool) -> void:
		var font := get_theme_default_font()
		var px := UiTheme.font_px(11.0, _ui)
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var pad := Vector2(9, 3) * _ui
		var box := Rect2(at - Vector2(w + pad.x * 2.0 if from_right else 0.0, 0), Vector2(w, px) + pad * 2.0)
		draw_style_box(_round(Color(0.11, 0.13, 0.19, 0.72)), box)
		draw_string(font, box.position + Vector2(pad.x, pad.y + font.get_ascent(px)), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color.WHITE)

	func _round(fill: Color) -> StyleBoxFlat:
		var s := StyleBoxFlat.new()
		s.bg_color = fill
		s.set_corner_radius_all(roundi(99 * _ui))
		return s
