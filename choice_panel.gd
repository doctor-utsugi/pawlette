class_name ChoicePanel
extends Control

## A question with a few answers, as a dialog sheet (the recovery offer's
## shape): a heading, a line of text and a button per answer. It closes on
## an answer only; `cancel`, when given, is what a tap outside answers.

signal chosen(answer: String)

var cancel := ""


## `answers`: [label, answer, ui_name, icon] each.
## `scroll_height`: above 0, the text scrolls in a box that tall (a long text, as the licences).
func open(heading: String, text: String, answers: Array, ui_scale: float, cancel_answer := "", scroll_height := 0.0) -> void:
	cancel = cancel_answer
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", roundi(12 * ui_scale))
	panel.add_child(box)
	var title := Label.new()
	title.text = heading
	title.theme_type_variation = "Heading"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(title)
	var words := Label.new()
	words.text = text
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.custom_minimum_size.x = 420 * ui_scale
	if scroll_height > 0.0:
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.custom_minimum_size = Vector2(560, scroll_height) * ui_scale
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(words)
		box.add_child(scroll)
	else:
		box.add_child(words)
	for a in answers:
		var b := Button.new()
		b.text = a[0]
		b.icon = UiTheme.icon(a[3])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size.y = 48 * ui_scale
		b.set_meta("ui_name", a[2])
		b.pressed.connect(_answer.bind(a[1]))
		box.add_child(b)
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel, "dialog")


func _answer(what: String) -> void:
	chosen.emit(what)
	queue_free()


func close() -> void:
	if cancel != "":
		_answer(cancel)


func _input(e: InputEvent) -> void:
	if cancel != "" and e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_answer(cancel)


func _gui_input(e: InputEvent) -> void:
	accept_event()
	if cancel != "" and e is InputEventMouseButton and e.pressed:
		_answer(cancel)  # a tap outside the sheet (inside, the buttons take it)
