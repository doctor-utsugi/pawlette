class_name EraseObjectPanel
extends Control

## Erase an object: what to remove painted over (or lassoed) on the page, nothing touched until
## Erase is pressed; then the result shown in place, to keep, to go back and mark again, or to drop.

signal kind_chosen(kind: String)  # "pen" (a brush) or "lasso"
signal size_changed(px: float)
signal cleared
signal erase_pressed
signal back_pressed
signal kept
signal closed

var has_mask: Callable  # -> bool: something is marked
var _panel: PanelContainer
var _say: Label
var _marking: Control
var _result: Control
var _size: ValueSlider
var _erase: Button
var _kinds: Array[Button] = []
var _working := false


func open(ui_scale: float, size_px: float) -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # the page is where the marking is done
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 320 * ui_scale
	box.add_theme_constant_override("separation", roundi(8 * ui_scale))
	_panel.add_child(box)
	var head := Label.new()
	head.text = "Erase an object"
	head.theme_type_variation = "Heading"
	box.add_child(head)
	_say = Label.new()
	_say.add_theme_color_override("font_color", UiTheme.DIM)
	_say.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_say)

	_marking = VBoxContainer.new()
	_marking.add_theme_constant_override("separation", roundi(8 * ui_scale))
	box.add_child(_marking)
	var kinds := HBoxContainer.new()
	kinds.add_theme_constant_override("separation", roundi(6 * ui_scale))
	_marking.add_child(kinds)
	var group := ButtonGroup.new()
	for k in [["Brush", "pen", "brush"], ["Lasso", "lasso", "lasso"]]:
		var b := Button.new()
		b.text = k[0]
		b.icon = UiTheme.icon(k[2])
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = k[1] == "pen"
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size.y = 36 * ui_scale
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.set_meta("ui_name", "Erase_kind_" + k[1])
		b.pressed.connect(func() -> void:
			_size.visible = k[1] == "pen"
			kind_chosen.emit(k[1]))
		kinds.add_child(b)
		_kinds.append(b)
	_size = ValueSlider.new()
	_size.label = "Brush size"
	_size.min_value = 4.0
	_size.max_value = 400.0
	_size.value = size_px
	_size.custom_minimum_size.y = 34 * ui_scale
	_size.set_meta("ui_name", "Erase_size")
	_size.value_changed.connect(func(v: float) -> void: size_changed.emit(v))
	_marking.add_child(_size)
	var clear := Button.new()
	clear.text = "Clear the marks"
	clear.icon = UiTheme.icon("eraser")
	clear.focus_mode = Control.FOCUS_NONE
	clear.custom_minimum_size.y = 36 * ui_scale
	clear.set_meta("ui_name", "Erase_clear")
	clear.pressed.connect(func() -> void: cleared.emit())
	_marking.add_child(clear)
	_marking.add_child(_row([["Cancel", close, "Erase_cancel", "DialogButton"], ["Erase", func() -> void: erase_pressed.emit(), "Erase_go", "PrimaryButton"]], ui_scale))
	_erase = _marking.get_child(_marking.get_child_count() - 1).get_child(1)

	_result = _row([["Back", func() -> void: back_pressed.emit(), "Erase_back", "DialogButton"], ["Keep", func() -> void: kept.emit(), "Erase_keep", "PrimaryButton"]], ui_scale)
	box.add_child(_result)
	show_marking()
	await get_tree().process_frame
	_panel.reset_size()
	UiTheme.place(self, _panel)


func _row(pairs: Array, ui_scale: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(8 * ui_scale))
	for pair in pairs:
		var b := Button.new()
		b.text = pair[0]
		b.theme_type_variation = pair[3]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size.y = 40 * ui_scale
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.set_meta("ui_name", pair[2])
		b.pressed.connect(pair[1])
		row.add_child(b)
	return row


func show_marking() -> void:
	_working = false
	_marking.visible = true
	_result.visible = false
	_say.text = "Paint over what should go, a little past its edges. Paint again to add to it. Nothing is erased until you press Erase."
	_fit()


func show_working() -> void:
	_working = true
	_say.text = "Erasing..."


func show_result() -> void:
	_working = false
	_marking.visible = false
	_result.visible = true
	_say.text = "This is how it looks with the object gone. Keep puts it on a new layer over this one; Back lets you mark more or less."
	_fit()


func _fit() -> void:
	if _panel:
		_panel.reset_size()


func covers(screen: Vector2) -> bool:
	return _panel != null and _panel.get_global_rect().has_point(screen)


func _process(_delta: float) -> void:
	if _erase and _marking.visible:
		_erase.disabled = _working or not (has_mask.is_valid() and has_mask.call())


func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE and not _working:
		get_viewport().set_input_as_handled()
		close()


func close() -> void:
	closed.emit()
	queue_free()
