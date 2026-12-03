class_name GradientSetPanel
extends Control

## The gradient set editor, docked beside the page: stops on a bar (GradientStops), kept as one
## of the user's own sets, saved over the one being edited, or that one deleted.

signal kept(name: String, stops: Array)  # empty stops: the set deleted
signal closed

var _bar: GradientStops


func open(ui_scale: float, stops: Array, editing: String, own: Array, colour: Callable) -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 380 * ui_scale
	panel.add_child(box)
	var title := Label.new()
	title.text = "Gradient set" if editing == "" else "Gradient set: " + editing
	title.theme_type_variation = "Heading"
	box.add_child(title)
	_bar = GradientStops.new()
	_bar.stops = stops
	_bar.new_color = colour.call()
	_bar.handle = 12.0 * ui_scale
	_bar.custom_minimum_size.y = 64 * ui_scale
	_bar.set_meta("ui_name", "Gradient_stops")
	box.add_child(_bar)
	var row := HBoxContainer.new()
	box.add_child(row)
	_button("Colour in use to the stop", "palette", row, "Gradient_stop_color").pressed.connect(func() -> void: _bar.color_chosen(colour.call()))
	_button("Remove stop", "x", row, "Gradient_stop_remove").pressed.connect(_bar.remove_chosen)
	_button("Keep as a new set", "plus", box, "Gradient_keep_new").pressed.connect(func() -> void:
		var n := own.size() + 1
		while own.has("My gradient %d" % n):
			n += 1
		kept.emit("My gradient %d" % n, _bar.stops.duplicate(true))
		close())
	if editing != "":
		_button("Save over " + editing, "save", box, "Gradient_save").pressed.connect(func() -> void:
			kept.emit(editing, _bar.stops.duplicate(true))
			close())
		_button("Delete " + editing, "trash-2", box, "Gradient_delete").pressed.connect(func() -> void:
			kept.emit(editing, [])
			close())
	_button("Cancel", "x", box, "Gradient_cancel").pressed.connect(close)
	await get_tree().process_frame
	UiTheme.place(self, panel)


func _button(text: String, icon: String, parent: Control, ui_name: String) -> Button:
	var b := Button.new()
	b.text = text
	b.icon = UiTheme.icon(icon)
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.set_meta("ui_name", ui_name)
	parent.add_child(b)
	return b


func close() -> void:
	closed.emit()
	queue_free()
