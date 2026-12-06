class_name AiPanel
extends Control

## What goes to the image service, asked before each send: which one, its model, the user's
## own key and the words.

signal sent(provider: String, model: String, key: String, prompt: String)
signal closed

var _provider := "gemini"
var _models := {}  # provider -> the plugin's suggested model
var _service: Button
var _model: LineEdit
var _key: LineEdit
var _prompt: TextEdit
var _notice: Label


func open(title: String, providers: Dictionary, prompt: String, ui_scale: float) -> void:
	for p: String in AiImage.PROVIDERS:
		_models[p] = str(providers.get(p, {}).get("model", ""))
	_provider = AiImage.kept("provider", "gemini")
	if not _provider in AiImage.PROVIDERS:
		_provider = "gemini"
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
	_service = _button(box, "", "Ai_service", func() -> void:
		var ids: Array = AiImage.PROVIDERS.keys()
		PickPanel.of(self, "Service", ids, AiImage.PROVIDERS.values(), _provider, _show_provider))
	Dropdown.mark(_service)
	_model = _field(box, "Model", "Ai_model", ui_scale)
	_key = _field(box, "Your API key", "Ai_key", ui_scale)
	_key.secret = true
	_prompt = TextEdit.new()
	_prompt.text = AiImage.kept("prompt:" + title, prompt)
	_prompt.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_prompt.custom_minimum_size.y = 110 * ui_scale
	_prompt.set_meta("ui_name", "Ai_prompt")
	box.add_child(_prompt)
	_notice = Label.new()
	_notice.theme_type_variation = "Caption"
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_notice)
	var row := HBoxContainer.new()
	box.add_child(row)
	_button(row, "Cancel", "Ai_cancel", close).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(row, "Send", "Ai_send", func() -> void: _send(title)).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_show_provider(_provider)
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel)


func _button(into: Container, text: String, ui_name: String, act: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = 36.0
	b.set_meta("ui_name", ui_name)
	b.pressed.connect(act)
	into.add_child(b)
	return b


func _field(into: Container, hint: String, ui_name: String, ui_scale: float) -> LineEdit:
	var f := LineEdit.new()
	f.placeholder_text = hint
	f.custom_minimum_size.y = 36 * ui_scale
	f.set_meta("ui_name", ui_name)
	into.add_child(f)
	return f


func _show_provider(id: String) -> void:
	_provider = id
	_service.text = "Service: " + str(AiImage.PROVIDERS[id])
	_model.text = AiImage.kept("model:" + id, _models[id])
	_key.text = AiImage.kept("key:" + id, "")
	_notice.text = "Your picture is sent to this company, which may charge your account. Your key stays on this device and goes only to them."


func _send(title: String) -> void:
	var model := _model.text.strip_edges()
	var key := _key.text.strip_edges()
	var prompt := _prompt.text.strip_edges()
	if model == "" or key == "" or prompt == "":
		_notice.text = "A model, your API key and a prompt are all needed."
		return
	AiImage.keep({"provider": _provider, "model:" + _provider: model, "key:" + _provider: key, "prompt:" + title: prompt})
	sent.emit(_provider, model, key, prompt)
	close()


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(_e: InputEvent) -> void:
	accept_event()
