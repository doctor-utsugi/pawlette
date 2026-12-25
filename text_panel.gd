class_name TextPanel
extends Control

## Writing or editing lettering: the text (several lines allowed) and its
## size, in a small modal panel.

signal done(text: String, size: float, style: Dictionary)  # style: {"font", "outline", "outline_color"}
signal closed
signal font_import_requested  # main picks a file and calls font_imported

var _edit: TextEdit
var _size: ValueSlider
var _outline: ValueSlider
var _style := {"font": "comic_neue", "outline": 0.0, "outline_color": Color.WHITE, "vertical": false, "line_gap": 1.25, "letter_gap": 0.0, "align": "left", "squeeze": 1.0, "arc": 0.0, "across": 0, "background": Color(0, 0, 0, 0)}
var _line_b: Button
var _letter_b: Button
var _align_b: Button
const LINE_GAPS := [1.0, 1.25, 1.5, 1.75, 2.0]
const LETTER_GAPS := [-0.05, 0.0, 0.05, 0.1, 0.2]
const SQUEEZES := [0.6, 0.75, 0.9, 1.0, 1.15, 1.3, 1.5]
const ARCS := [0.0, 60.0, 120.0, 180.0, 270.0, 360.0, -60.0, -120.0, -180.0]
const BACKGROUNDS := [Color(0, 0, 0, 0), Color.WHITE, Color.BLACK]
const ALIGNS := ["left", "center", "right", "justify"]
var _vertical_b: Button
var _squeeze_b: Button
var _back_b: Button
var _across_b: Button
var _arc_b: Button
var _font_b: Button
var settings: Settings  # for the font list's favourites (set by main)
var _ui_scale := 1.0
var _edge_b: Button


func open(text: String, size_px: float, ui_scale: float, style := {}) -> void:
	_style.merge(style, true)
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
	panel.add_child(box)
	_edit = TextEdit.new()
	_edit.text = text
	_edit.custom_minimum_size = Vector2(440, 150) * ui_scale
	_edit.wrap_mode = TextEdit.LINE_WRAPPING_NONE
	box.add_child(_edit)
	_size = ValueSlider.new()
	_size.label = "Size"
	_size.min_value = 12.0
	_size.max_value = 400.0
	_size.value = size_px
	_size.custom_minimum_size.y = 34 * ui_scale
	_size.set_meta("ui_name", "Text_size")
	box.add_child(_size)
	# The face, and CSP's text edge.
	var faces := HBoxContainer.new()
	box.add_child(faces)
	_font_b = _small_button("", "type", "Text_font", _next_font)
	_font_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	faces.add_child(_font_b)
	var import_b := _small_button("", "import", "Text_font_import", func() -> void: font_import_requested.emit())
	import_b.tooltip_text = "Import font..."
	faces.add_child(import_b)
	var chars_b := _small_button("", "omega", "Text_chars", func() -> void:
		var cp := CharPanel.new()
		add_child(cp)
		cp.chosen.connect(func(ch: String) -> void: _edit.insert_text_at_caret(ch))
		cp.open(_ui_scale))
	chars_b.tooltip_text = "Special characters"
	faces.add_child(chars_b)
	# CSP's line and letter spacing and alignment: in the face's row (a row
	# of their own would push OK under the on-screen keyboard).
	_line_b = _small_button("", "move-vertical", "Text_line_gap", func() -> void:
		PickPanel.of(self, "Line spacing", LINE_GAPS, LINE_GAPS.map(func(v: float) -> String: return "%.2f" % v), _style["line_gap"], _set_style.bind("line_gap")))
	Dropdown.mark(_line_b)
	faces.add_child(_line_b)
	_letter_b = _small_button("", "move-horizontal", "Text_letter_gap", func() -> void:
		PickPanel.of(self, "Letter spacing", LETTER_GAPS, LETTER_GAPS.map(func(v: float) -> String: return "%+d%%" % roundi(v * 100.0)), _style["letter_gap"], _set_style.bind("letter_gap")))
	Dropdown.mark(_letter_b)
	faces.add_child(_letter_b)
	_align_b = _small_button("", "align-left", "Text_align", func() -> void:
		PickPanel.of(self, "Alignment", ALIGNS, ["Left (top)", "Centre (middle)", "Right (bottom)", "Justified"], _style["align"], _set_style.bind("align")))
	Dropdown.mark(_align_b)
	faces.add_child(_align_b)
	var edge := HBoxContainer.new()
	box.add_child(edge)
	_outline = ValueSlider.new()
	_outline.label = "Edge"
	_outline.min_value = 0.0
	_outline.max_value = 30.0
	_outline.suffix = " px"
	_outline.value = _style["outline"]
	_outline.linear = true
	_outline.custom_minimum_size.y = 34 * ui_scale
	_outline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_outline.set_meta("ui_name", "Text_outline")
	_outline.value_changed.connect(func(v: float) -> void: _style["outline"] = v)
	edge.add_child(_outline)
	_edge_b = _small_button("", "palette", "Text_outline_color", func() -> void:
		_style["outline_color"] = Color.BLACK if _style["outline_color"].get_luminance() > 0.5 else Color.WHITE
		_show_style())
	edge.add_child(_edge_b)
	# CSP's text direction: across, or top to bottom in columns from the right.
	# (An icon in the edge's row: a row of its own pushed OK under the keyboard.)
	_vertical_b = _small_button("", "arrow-down", "Text_vertical", func() -> void:
		_style["vertical"] = not _style.get("vertical", false)
		_show_style())
	_vertical_b.toggle_mode = true
	edge.add_child(_vertical_b)
	_squeeze_b = _small_button("", "unfold-horizontal", "Text_squeeze", func() -> void:
		PickPanel.of(self, "Width of the letters", SQUEEZES, SQUEEZES.map(func(v: float) -> String: return "%d%%" % roundi(v * 100.0)), _style["squeeze"], _set_style.bind("squeeze")))
	Dropdown.mark(_squeeze_b)
	faces.add_child(_squeeze_b)
	_back_b = _small_button("", "highlighter", "Text_background", func() -> void:
		PickPanel.of(self, "Background", BACKGROUNDS, ["None", "White", "Black"], _style["background"], _set_style.bind("background")))
	Dropdown.mark(_back_b)
	edge.add_child(_back_b)
	_across_b = _small_button("", "hash", "Text_across", func() -> void:
		PickPanel.of(self, "Short numbers across", [0, 2, 3, 4], ["Off", "Up to 2", "Up to 3", "Up to 4"], int(_style["across"]), _set_style.bind("across")))
	Dropdown.mark(_across_b)
	edge.add_child(_across_b)
	_arc_b = _small_button("", "rotate-ccw", "Text_arc", func() -> void:
		var names := ARCS.map(func(v: float) -> String: return "Straight" if v == 0.0 else "Round a circle, %d°" % roundi(v))
		PickPanel.of(self, "Arc", ARCS, names, float(_style["arc"]), _set_style.bind("arc")))
	Dropdown.mark(_arc_b)
	edge.add_child(_arc_b)
	_show_style()
	var row := HBoxContainer.new()
	box.add_child(row)
	for pair in [["Cancel", close, "Text_cancel"], ["OK", _ok, "Text_ok"]]:
		var b := Button.new()
		b.text = pair[0]
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.set_meta("ui_name", pair[2])
		b.pressed.connect(pair[1])
		row.add_child(b)
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel)  # a sheet's top: clear of the on-screen keyboard
	_edit.grab_focus()


func _ok() -> void:
	if _edit.text.strip_edges() != "":
		done.emit(_edit.text.strip_edges(), _size.value, _style)
	close()


func _small_button(text: String, icon_name: String, ui_name: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.icon = UiTheme.icon(icon_name)
	b.focus_mode = Control.FOCUS_NONE
	b.set_meta("ui_name", ui_name)
	b.pressed.connect(cb)
	return b


func _set_style(value: Variant, key: String) -> void:
	_style[key] = value
	_show_style()


func _next_font() -> void:
	var panel := FontPanel.new()
	add_child(panel)
	panel.chosen.connect(func(id: String) -> void:
		_style["font"] = Fonts.mixed(Fonts.latin_of(_style["font"]), id)
		_show_style())
	panel.open(Fonts.main_of(_style["font"]), settings, _ui_scale, _edit.text)


## A font just imported (main.gd): it becomes the one in use.
func font_imported(id: String) -> void:
	if id != "":
		_style["font"] = id
	_show_style()


func _show_style() -> void:
	_font_b.text = "Font: " + Fonts.name_of(_style["font"])
	_font_b.add_theme_font_override("font", Fonts.font(_style["font"]))
	_edge_b.text = "White edge" if _style["outline_color"].get_luminance() > 0.5 else "Black edge"
	if _line_b:
		_line_b.text = "%.2f" % _style["line_gap"]
		_line_b.tooltip_text = "Line spacing, in font sizes"
		_letter_b.text = "%+d%%" % roundi(_style["letter_gap"] * 100.0)
		_letter_b.tooltip_text = "Letter spacing"
		var upright: bool = _style.get("vertical", false)
		_across_b.visible = upright
		_across_b.text = "" if int(_style["across"]) == 0 else str(_style["across"])
		_across_b.tooltip_text = "Short numbers across: off" if int(_style["across"]) == 0 else "Numbers up to %d across" % _style["across"]
		_squeeze_b.visible = not upright
		_arc_b.visible = not upright
		_arc_b.text = "" if float(_style["arc"]) == 0.0 else "%d°" % roundi(_style["arc"])
		_arc_b.tooltip_text = "Straight" if float(_style["arc"]) == 0.0 else "Round a circle, %d°" % roundi(_style["arc"])
		_squeeze_b.text = "%d%%" % roundi(_style["squeeze"] * 100.0)
		_squeeze_b.tooltip_text = "Width of the letters"
		var back: Color = _style["background"]
		_back_b.tooltip_text = "No background" if back.a == 0.0 else ("White background" if back.get_luminance() > 0.5 else "Black background")
		_back_b.modulate = Color(1, 1, 1, 0.5) if back.a == 0.0 else Color.WHITE
		_align_b.icon = UiTheme.icon({"left": "align-left", "center": "align-center", "right": "align-right"}.get(_style["align"], "align-justify"))
		_align_b.tooltip_text = ({"left": "Top", "center": "Middle", "right": "Bottom"} if upright else {"left": "Left", "center": "Centre", "right": "Right"}).get(_style["align"], "Justified")
	if _vertical_b:
		_vertical_b.set_pressed_no_signal(_style.get("vertical", false))
		_vertical_b.tooltip_text = "Vertical: top to bottom, columns from the right" if _style.get("vertical", false) else "Horizontal"
		_vertical_b.icon = UiTheme.icon("arrow-down" if _style.get("vertical", false) else "arrow-right")


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(_e: InputEvent) -> void:
	accept_event()
