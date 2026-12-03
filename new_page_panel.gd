class_name NewPagePanel
extends Control

## A new drawing: a size to pick from the usual ones at 300 dpi, or any size at any dpi (CSP's
## new canvas), as a comic page with its bleed, safe area and binding. The one open is saved.

signal chosen(size: Vector2, comic: bool, options: Dictionary)
signal closed

const SIZES := [
	["A4", Vector2(2480, 3508)],
	["B4 (manga)", Vector2(2953, 4169)],
	["B5", Vector2(2150, 3035)],
	["A5", Vector2(1748, 2480)],
	["Square", Vector2(3000, 3000)],
	["Screen 16:9", Vector2(3840, 2160)],
	["Webtoon strip", Vector2(800, 8000)],  # 8000: within the 8192 px textures every tablet takes
]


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
	box.custom_minimum_size.x = 340 * ui_scale
	panel.add_child(box)
	var title := Label.new()
	title.text = "New page"
	title.theme_type_variation = "Heading"
	box.add_child(title)
	var note := Label.new()
	note.text = "The drawing open stays in the gallery."
	note.add_theme_color_override("font_color", UiTheme.DIM)
	box.add_child(note)
	# CSP's comic settings: the size picked is the finished page, with a
	# bleed round it and a safe area inside, shown on the canvas.
	var comic := Button.new()
	comic.text = "Comic page: with a bleed and a safe area"
	comic.toggle_mode = true
	comic.focus_mode = Control.FOCUS_NONE
	comic.icon = UiTheme.icon("book-open")
	comic.set_meta("ui_name", "Page_comic")
	box.add_child(comic)
	var spin := func(label: String, value: float, lo: float, hi: float, step: float, ui: String) -> SpinBox:
		var s := SpinBox.new()
		s.min_value = lo
		s.max_value = hi
		s.step = step
		s.value = value
		s.prefix = label
		s.select_all_on_focus = true
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.set_meta("ui_name", ui)
		return s
	var comic_row := HBoxContainer.new()
	box.add_child(comic_row)
	var bleed: SpinBox = spin.call("Bleed mm ", 3.0, 0.0, 20.0, 0.5, "Page_bleed")
	var safe: SpinBox = spin.call("Safe mm ", 10.0, 0.0, 40.0, 0.5, "Page_safe")
	comic_row.add_child(bleed)
	comic_row.add_child(safe)
	var binding := Button.new()
	binding.toggle_mode = true
	binding.focus_mode = Control.FOCUS_NONE
	binding.set_meta("ui_name", "Page_binding")
	var binding_text := func() -> void: binding.text = "Bound on the right (manga, read right to left)" if binding.button_pressed else "Bound on the left (read left to right)"
	binding_text.call()
	binding.toggled.connect(func(_on: bool) -> void: binding_text.call())
	box.add_child(binding)
	var dpi: SpinBox = spin.call("dpi ", 300.0, 72.0, 1200.0, 1.0, "Page_dpi")
	# CSP's expression colour and colour profile for the new canvas; laid out under the sizes.
	var colour_row := HBoxContainer.new()
	var mode_group := ButtonGroup.new()
	var modes := {}
	for m in [["Colour", "color", "palette"], ["Grey", "grey", "blend"], ["Mono", "mono", "contrast"]]:
		var mb := Button.new()
		mb.text = m[0]
		mb.icon = UiTheme.icon(m[2])
		mb.toggle_mode = true
		mb.button_group = mode_group
		mb.button_pressed = m[1] == "color"
		mb.focus_mode = Control.FOCUS_NONE
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mb.set_meta("ui_name", "Page_mode_" + m[1])
		colour_row.add_child(mb)
		modes[m[1]] = mb
	var cmyk := Button.new()
	cmyk.text = "CMYK proof (for print)"
	cmyk.icon = UiTheme.icon("printer")
	cmyk.toggle_mode = true
	cmyk.focus_mode = Control.FOCUS_NONE
	cmyk.set_meta("ui_name", "Page_cmyk")
	var options := func() -> Dictionary:
		var mode := "color"
		for k: String in modes:
			if modes[k].button_pressed:
				mode = k
		return {"dpi": dpi.value, "bleed_mm": bleed.value, "safe_mm": safe.value, "binding": "right" if binding.button_pressed else "left",
				"color_mode": mode, "cmyk": cmyk.button_pressed}
	for entry in SIZES:
		var b := Button.new()
		b.text = "%s   %d x %d" % [entry[0], entry[1].x, entry[1].y]
		b.icon = UiTheme.icon({"Square": "square", "Screen 16:9": "monitor", "Webtoon strip": "scan-line"}.get(entry[0], "file-plus"))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.set_meta("ui_name", "Page_" + String(entry[0]).get_slice(" ", 0))
		b.pressed.connect(func() -> void:
			chosen.emit(entry[1], comic.button_pressed, options.call())
			close())
		box.add_child(b)
	var custom := HBoxContainer.new()
	box.add_child(custom)
	var w: SpinBox = spin.call("W ", 2480.0, 16.0, 8192.0, 1.0, "Page_width")
	var h: SpinBox = spin.call("H ", 3508.0, 16.0, 8192.0, 1.0, "Page_height")
	custom.add_child(w)
	custom.add_child(h)
	custom.add_child(dpi)
	var make := Button.new()
	make.text = "Custom size"
	make.icon = UiTheme.icon("file-plus")
	make.alignment = HORIZONTAL_ALIGNMENT_LEFT
	make.focus_mode = Control.FOCUS_NONE
	make.set_meta("ui_name", "Page_custom")
	make.pressed.connect(func() -> void:
		chosen.emit(Vector2(w.value, h.value), comic.button_pressed, options.call())
		close())
	box.add_child(make)
	box.add_child(colour_row)
	box.add_child(cmyk)
	var cancel := Button.new()
	cancel.text = "Cancel"
	cancel.icon = UiTheme.icon("x")
	cancel.focus_mode = Control.FOCUS_NONE
	cancel.set_meta("ui_name", "Page_cancel")
	cancel.pressed.connect(close)
	box.add_child(cancel)
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel)


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(_e: InputEvent) -> void:
	accept_event()
