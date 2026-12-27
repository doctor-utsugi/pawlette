class_name PoseObjectsPanel
extends Control

## CSP's object list for a 3D layer: every object in the scene by name, tapped to pick it,
## hidden or shown, or deleted. It stays open while it is used; the list follows each change.

signal picked(index: int)
signal toggled(index: int)  # hidden or shown
signal deleted(index: int)
signal closed

var _ui_scale := 1.0
var _panel: PanelContainer


func open(props: Array, chosen: int, ui_scale: float) -> void:
	_ui_scale = ui_scale
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	show_list(props, chosen)


func show_list(props: Array, chosen: int) -> void:
	if _panel:
		_panel.queue_free()
	_panel = PanelContainer.new()
	add_child(_panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 400 * _ui_scale
	_panel.add_child(box)
	var title := Label.new()
	title.text = "3D objects"
	title.theme_type_variation = "Heading"
	box.add_child(title)
	if props.is_empty():
		var none := Label.new()
		none.text = "No objects yet: add a box, a ball, a room or a model from the 3D menu"
		none.theme_type_variation = "Caption"
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(none)
	for i in props.size():
		var p: Dictionary = props[i]
		var row := HBoxContainer.new()
		box.add_child(row)
		var b := _button("Pick it", "box", "Object_%d" % i, row)
		b.text = name_of(p, i)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.toggle_mode = true
		b.button_pressed = i == chosen
		b.pressed.connect(func() -> void: picked.emit(i))
		var hidden: bool = p.get("hidden", false)
		var eye := _button("Show it" if hidden else "Hide it", "eye-off" if hidden else "eye", "Object_eye_%d" % i, row)
		eye.pressed.connect(func() -> void: toggled.emit(i))
		var del := _button("Delete it", "trash-2", "Object_delete_%d" % i, row)
		del.pressed.connect(func() -> void: deleted.emit(i))
	var shut := _button("Close", "x", "Objects_close", box)
	shut.text = "Close"
	shut.pressed.connect(close)
	await get_tree().process_frame
	_panel.reset_size()
	UiTheme.place(self, _panel, "dialog")


static func name_of(p: Dictionary, i: int) -> String:
	var kind := String(p.get("kind", "object"))
	if kind == "pfigure":
		return "%d. %s" % [i + 1, PoseLibrary.model_name(String(p.get("model", "")))]
	var what: String = String(p.get("prop", "")).get_file().get_basename() if p.has("prop") else {"model": "model"}.get(kind, kind)
	return "%d. %s" % [i + 1, what.capitalize()]


func _button(tip: String, icon: String, ui_name: String, parent: Control) -> Button:
	var b := Button.new()
	b.icon = UiTheme.icon(icon)
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(40, 40) * _ui_scale
	b.set_meta("ui_name", ui_name)
	parent.add_child(b)
	return b


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(e: InputEvent) -> void:
	accept_event()
	if e is InputEventMouseButton and e.pressed:
		close()  # a tap outside the sheet
