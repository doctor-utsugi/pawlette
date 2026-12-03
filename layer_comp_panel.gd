class_name LayerCompPanel
extends Control

## CSP's layer comps: which layers show, at what opacity and in what blend
## mode, kept by name in the drawing and brought back in one tap (a page
## with and without its background, the line art alone, a colour option).
## Each comp can be updated from the layers as they are, or deleted.

signal chosen(name: String)
signal saved(name: String)  # a new comp, or an old one updated, from the layers as they are
signal deleted(name: String)
signal closed

var _name_field: LineEdit


func open(names: Array, ui_scale: float) -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 400 * ui_scale
	panel.add_child(box)
	var title := Label.new()
	title.text = "Layer comps"
	title.theme_type_variation = "Heading"
	box.add_child(title)
	var about := Label.new()
	about.text = "Which layers show, their opacity and blend mode, kept by name in this drawing."
	about.theme_type_variation = "Caption"
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(about)
	if names.is_empty():
		var none := Label.new()
		none.text = "None yet: set the layers as you want them, then keep them below"
		none.theme_type_variation = "Caption"
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(none)
	for name: String in names:
		var row := HBoxContainer.new()
		box.add_child(row)
		var b := _button(name, "layers-2", "Comp_" + name.replace(" ", "_"), ui_scale, row)
		b.text = name
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = "Show the layers as kept in \"%s\"" % name
		b.pressed.connect(func() -> void:
			chosen.emit(name)
			close())
		var up := _button("Update \"%s\" from the layers as they are" % name, "refresh-cw", "Comp_update_" + name.replace(" ", "_"), ui_scale, row)
		up.pressed.connect(func() -> void:
			saved.emit(name)
			close())
		var del := _button("Delete \"%s\"" % name, "trash-2", "Comp_delete_" + name.replace(" ", "_"), ui_scale, row)
		del.pressed.connect(func() -> void:
			deleted.emit(name)
			close())
	var save_row := HBoxContainer.new()
	box.add_child(save_row)
	_name_field = LineEdit.new()
	_name_field.placeholder_text = "Name for the layers as they are now"
	_name_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_field.set_meta("ui_name", "Comp_name")
	_name_field.text_submitted.connect(func(_t: String) -> void: _save())
	save_row.add_child(_name_field)
	var keep := _button("Keep", "bookmark-plus", "Comp_save", ui_scale, save_row)
	keep.text = "Keep"
	keep.pressed.connect(_save)
	var shut := _button("Close", "x", "Comp_close", ui_scale, box)
	shut.text = "Close"
	shut.pressed.connect(close)
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel, "dialog")


func _button(tip: String, icon: String, ui_name: String, ui_scale: float, parent: Control) -> Button:
	var b := Button.new()
	b.icon = UiTheme.icon(icon)
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(40, 40) * ui_scale
	b.set_meta("ui_name", ui_name)
	parent.add_child(b)
	return b


func _save() -> void:
	var name := _name_field.text.strip_edges()
	if name == "":
		name = "Comp %d" % (Time.get_ticks_msec() % 1000)
	saved.emit(name)
	close()


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(e: InputEvent) -> void:
	accept_event()
	if e is InputEventMouseButton and e.pressed:
		close()  # a tap outside the sheet
