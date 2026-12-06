class_name LocalAiPanel
extends Control

## What a redraw asks of the user's ComfyUI: where it is, which model, the words and how far
## from the drawing it may go.

signal sent(server: String, model: String, prompt: String, strength: float)
signal closed

var _server: LineEdit
var _model: Button
var _prompt: TextEdit
var _strength: HSlider
var _notice: Label
var _chosen := ""
var _found: Array = []
var _service: LocalAi
var _asking := false


func open(title: String, prompt: String, ui_scale: float) -> void:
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
	box.custom_minimum_size.x = 440 * ui_scale
	box.add_theme_constant_override("separation", roundi(8 * ui_scale))
	panel.add_child(box)
	var heading := Label.new()
	heading.text = title
	heading.theme_type_variation = "Heading"
	box.add_child(heading)
	_server = LineEdit.new()
	_server.placeholder_text = "ComfyUI address (%s)" % LocalAi.SERVER
	_server.text = AiImage.kept("comfy_server", "")
	_server.custom_minimum_size.y = 36 * ui_scale
	_server.set_meta("ui_name", "Local_server")
	_server.text_submitted.connect(func(_t: String) -> void: _look())
	_server.focus_exited.connect(_look)
	box.add_child(_server)
	_chosen = AiImage.kept("comfy_model", "")
	_model = _button(box, "Model", "Local_model", ui_scale, func() -> void:
		if _found.is_empty():
			_look()
		else:
			PickPanel.of(self, "Model", _found, _found, _chosen, _choose))
	Dropdown.mark(_model)
	_prompt = TextEdit.new()
	_prompt.text = AiImage.kept("comfy_prompt", prompt)
	_prompt.placeholder_text = "What should be there"
	_prompt.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_prompt.custom_minimum_size.y = 90 * ui_scale
	_prompt.set_meta("ui_name", "Local_prompt")
	box.add_child(_prompt)
	var row := HBoxContainer.new()
	box.add_child(row)
	var words := Label.new()
	row.add_child(words)
	_strength = HSlider.new()
	_strength.min_value = 0.2
	_strength.max_value = 1.0
	_strength.step = 0.05
	_strength.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_strength.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_strength.set_meta("ui_name", "Local_strength")
	var show := func(v: float) -> void: words.text = "Change: %d%%" % roundi(v * 100.0)
	_strength.value_changed.connect(show)
	_strength.value = float(AiImage.kept("comfy_strength", "0.65"))
	show.call(_strength.value)
	row.add_child(_strength)
	_notice = Label.new()
	_notice.theme_type_variation = "Caption"
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_notice)
	var buttons := HBoxContainer.new()
	box.add_child(buttons)
	_button(buttons, "Cancel", "Local_cancel", ui_scale, close).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(buttons, "Redraw", "Local_send", ui_scale, _send).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_service = LocalAi.new()
	add_child(_service)
	_choose(_chosen)
	_look()
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel)


func _button(into: Container, text: String, ui_name: String, ui_scale: float, act: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = 36 * ui_scale
	b.clip_text = true
	b.set_meta("ui_name", ui_name)
	b.pressed.connect(act)
	into.add_child(b)
	return b


func _choose(model: String) -> void:
	_chosen = model
	_model.text = "Model: " + (model if model != "" else "none yet")


## The server's models, so one can be picked.
func _look() -> void:
	if _asking:
		return
	_asking = true
	_notice.text = "Looking for ComfyUI..."
	_found = await _service.models(_server.text)
	_asking = false
	if _found.is_empty():
		_notice.text = "No ComfyUI with a checkpoint answered at %s. Start it, or write its address." % LocalAi.address(_server.text)
		return
	if not _chosen in _found:
		_choose(str(_found[0]))
	_notice.text = "The selected part and what surrounds it go to this server."


func _send() -> void:
	var prompt := _prompt.text.strip_edges()
	if _found.is_empty() or not _chosen in _found or prompt == "":
		_notice.text = "A running ComfyUI, one of its models and a few words are all needed."
		return
	AiImage.keep({"comfy_server": _server.text.strip_edges(), "comfy_model": _chosen, "comfy_prompt": prompt,
			"comfy_strength": str(_strength.value)})
	sent.emit(_server.text, _chosen, prompt, _strength.value)
	close()


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(_e: InputEvent) -> void:
	accept_event()
