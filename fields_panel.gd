class_name FieldsPanel
extends Control

## A few words to type, each in its own labelled field: OK keeps them all.

signal done(values: Dictionary)
signal closed

var _fields := {}


## `rows`: [[key, label, value], ...]; a bool value is a switch.
func open(title: String, note: String, rows: Array, ui_scale: float) -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 420 * ui_scale
	panel.add_child(box)
	var head := Label.new()
	head.text = title
	head.theme_type_variation = "Heading"
	box.add_child(head)
	if note != "":
		var cap := Label.new()
		cap.text = note
		cap.theme_type_variation = "Caption"
		cap.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(cap)
	var grid := GridContainer.new()
	grid.columns = 2
	box.add_child(grid)
	for r: Array in rows:
		var l := Label.new()
		l.text = r[1]
		grid.add_child(l)
		var f: Control
		if r[2] is bool:  # a yes or no
			var c := CheckButton.new()
			c.button_pressed = r[2]
			c.focus_mode = Control.FOCUS_NONE
			f = c
		else:
			var e := LineEdit.new()
			e.text = str(r[2])
			f = e
		f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		f.custom_minimum_size.y = 40 * ui_scale
		f.set_meta("ui_name", "Field_" + String(r[0]))
		grid.add_child(f)
		_fields[r[0]] = f
	var row := HBoxContainer.new()
	box.add_child(row)
	for pair in [["Cancel", "x", close, "Fields_cancel"], ["OK", "check", _ok, "Fields_ok"]]:
		var b := Button.new()
		b.text = pair[0]
		b.icon = UiTheme.icon(pair[1])
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.set_meta("ui_name", pair[3])
		b.pressed.connect(pair[2])
		row.add_child(b)
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel)


func _ok() -> void:
	var out := {}
	for k: String in _fields:
		out[k] = _fields[k].button_pressed if _fields[k] is CheckButton else (_fields[k] as LineEdit).text.strip_edges()
	done.emit(out)
	close()


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(_e: InputEvent) -> void:
	accept_event()
