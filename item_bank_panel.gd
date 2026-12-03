class_name ItemBankPanel
extends Control

## CSP's item bank: the files a drawing refers to, each with how it stands. File objects
## (followed on disk: found, changed since read, or missing; read again or pointed at another
## file), and what was taken in whole (the animation's sound, 3D models, panoramas), each a
## tap away from the layer it is on.

signal went(layer: Layer)
signal reload(layer: Layer)
signal relink(layer: Layer)
signal closed

var _ui_scale := 1.0


## `items`: [{"title", "detail", "state" ("ok", "changed", "missing", "kept"), "layer" (or null)}].
func open(items: Array, ui_scale: float) -> void:
	_ui_scale = ui_scale
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 520 * ui_scale
	panel.add_child(box)
	var title := Label.new()
	title.text = "Item bank"
	title.theme_type_variation = "Heading"
	box.add_child(title)
	var about := Label.new()
	about.text = "The files this drawing refers to. File objects follow their file; the rest was taken in whole."
	about.theme_type_variation = "Caption"
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(about)
	if items.is_empty():
		var none := Label.new()
		none.text = "None: no file objects, sound, 3D models or panoramas in this drawing"
		none.theme_type_variation = "Caption"
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(none)
	for k in items.size():
		var it: Dictionary = items[k]
		var row := HBoxContainer.new()
		box.add_child(row)
		var b := _button(String(it["title"]) + "\n" + String(it["detail"]), {"ok": "file-image", "changed": "refresh-cw", "missing": "circle-slash", "kept": "box"}[it["state"]], "Item_%d" % k, row)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.tooltip_text = "Go to its layer"
		var layer: Layer = it.get("layer")
		b.disabled = layer == null
		b.pressed.connect(func() -> void:
			went.emit(layer)
			close())
		if it["state"] in ["ok", "changed", "missing"]:
			var again := _button("", "refresh-cw", "Item_reload_%d" % k, row)
			again.tooltip_text = "Read the file again"
			again.disabled = it["state"] == "missing"
			again.pressed.connect(func() -> void:
				reload.emit(layer)
				close())
			var other := _button("", "folder-open", "Item_relink_%d" % k, row)
			other.tooltip_text = "Follow another file"
			other.pressed.connect(func() -> void:
				relink.emit(layer)
				close())
	var shut := _button("Close", "x", "Item_close", box)
	shut.pressed.connect(close)
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel, "dialog")


func _button(text: String, icon: String, ui_name: String, parent: Control) -> Button:
	var b := Button.new()
	b.text = text
	b.icon = UiTheme.icon(icon)
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(44, 44) * _ui_scale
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
