class_name AiPanel
extends Control

## A cloud plugin's setup, from the Plugins window: which service, its model, the user's own
## key and the words for each of its actions. Its actions then run without asking.

signal saved
signal closed

var _provider := "gemini"
var _models := {}  # provider -> the plugin's suggested model
var _service: Button
var _model: LineEdit
var _key: LineEdit
var _prompts := {}  # action name -> its words
var _notice: Label


## Whether a cloud action can run without asking: a service, model and key are kept.
static func ready_to_send() -> bool:
	var provider := AiImage.kept("provider", "gemini")
	return AiImage.kept("model:" + provider, "") != "" and AiImage.kept("key:" + provider, "") != ""


func open(title: String, providers: Dictionary, actions: Array, ui_scale: float) -> void:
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
	for a: Dictionary in actions:
		var said := Label.new()
		said.text = str(a["name"])
		said.theme_type_variation = "Caption"
		box.add_child(said)
		var words := TextEdit.new()
		words.text = AiImage.kept("prompt:" + str(a["name"]), str(a.get("params", {}).get("prompt", "")))
		words.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		words.custom_minimum_size.y = 90 * ui_scale
		words.set_meta("ui_name", "Ai_prompt_" + str(a["name"]).replace(" ", "_"))
		box.add_child(words)
		_prompts[str(a["name"])] = words
	_notice = Label.new()
	_notice.theme_type_variation = "Caption"
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_notice)
	var row := HBoxContainer.new()
	box.add_child(row)
	_button(row, "Cancel", "Ai_cancel", close).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(row, "Save", "Ai_save", _save).size_flags_horizontal = Control.SIZE_EXPAND_FILL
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


func _save() -> void:
	var model := _model.text.strip_edges()
	var key := _key.text.strip_edges()
	if model == "" or key == "":
		_notice.text = "A model and your API key are both needed."
		return
	var keep := {"provider": _provider, "model:" + _provider: model, "key:" + _provider: key}
	for name: String in _prompts:
		keep["prompt:" + name] = (_prompts[name] as TextEdit).text.strip_edges()
	AiImage.keep(keep)
	saved.emit()
	close()


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(_e: InputEvent) -> void:
	accept_event()
