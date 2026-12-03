class_name WorkspacePanel
extends Control

## CSP's workspaces: the panels as they are (which docks show, their widths,
## the folded sections, simple or studio mode, the bars' buttons) kept by
## name and brought back in one tap. A few come built in; the user's own are
## saved here from the layout in use, and can be deleted.

signal chosen(name: String)
signal saved(name: String)
signal deleted(name: String)
signal closed

var _name_field: LineEdit


func open(built_in: Array, own: Array, current: String, ui_scale: float) -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 380 * ui_scale
	panel.add_child(box)
	var title := Label.new()
	title.text = "Workspaces"
	title.theme_type_variation = "Heading"
	box.add_child(title)
	for group in [["BUILT IN", built_in, false], ["YOURS", own, true]]:
		if group[1].is_empty() and not group[2]:
			continue
		var head := Label.new()
		head.text = group[0]
		head.theme_type_variation = "Caption"
		box.add_child(head)
		if group[1].is_empty():
			var none := Label.new()
			none.text = "None kept yet: arrange the panels, then save them below"
			none.theme_type_variation = "Caption"
			none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(none)
		for name: String in group[1]:
			var row := HBoxContainer.new()
			box.add_child(row)
			var b := Button.new()
			b.text = name
			b.icon = UiTheme.icon("layout-dashboard")
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.toggle_mode = true
			b.button_pressed = name == current
			b.focus_mode = Control.FOCUS_NONE
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.custom_minimum_size.y = 40 * ui_scale
			b.set_meta("ui_name", "Workspace_" + name.replace(" ", "_"))
			b.pressed.connect(func() -> void:
				chosen.emit(name)
				close())
			row.add_child(b)
			if group[2]:
				var del := Button.new()
				del.icon = UiTheme.icon("trash-2")
				del.tooltip_text = "Delete this workspace"
				del.focus_mode = Control.FOCUS_NONE
				del.custom_minimum_size = Vector2(40, 40) * ui_scale
				del.set_meta("ui_name", "Workspace_delete_" + name.replace(" ", "_"))
				del.pressed.connect(func() -> void:
					deleted.emit(name)
					close())
				row.add_child(del)
	var save_row := HBoxContainer.new()
	box.add_child(save_row)
	_name_field = LineEdit.new()
	_name_field.placeholder_text = "Name for the panels as they are now"
	_name_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_field.set_meta("ui_name", "Workspace_name")
	_name_field.text_submitted.connect(func(_t: String) -> void: _save())
	save_row.add_child(_name_field)
	var save := Button.new()
	save.text = "Save"
	save.icon = UiTheme.icon("save")
	save.focus_mode = Control.FOCUS_NONE
	save.set_meta("ui_name", "Workspace_save")
	save.pressed.connect(_save)
	save_row.add_child(save)
	var cancel := Button.new()
	cancel.text = "Close"
	cancel.icon = UiTheme.icon("x")
	cancel.focus_mode = Control.FOCUS_NONE
	cancel.set_meta("ui_name", "Workspace_close")
	cancel.pressed.connect(close)
	box.add_child(cancel)
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel, "page")


func _save() -> void:
	var name := _name_field.text.strip_edges()
	if name == "":
		_name_field.placeholder_text = "Give it a name first"
		return
	saved.emit(name)
	close()


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(_e: InputEvent) -> void:
	accept_event()
