class_name ChoicePanel
extends Control

## A question with a few answers, as a dialog sheet (the recovery offer's
## shape): a heading, a line of text and a button per answer. It closes on
## an answer only; `cancel`, when given, is what a tap outside answers.

signal chosen(answer: String)

var cancel := ""
var clear_of := Vector2(-1, -1)  # a point its buttons keep away from (UiTheme.keep_clear)
var blurred := true  # false: what is behind is only dimmed, still readable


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
	box.add_theme_constant_override("separation", roundi(14 * ui_scale))
	panel.add_child(box)
	var title := Label.new()
	title.text = heading
	title.theme_type_variation = "Heading"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if text == "":
		title.custom_minimum_size.x = 380 * ui_scale  # a wrapping heading alone would shrink to nothing
	box.add_child(title)
	var words := Label.new()
	words.text = text
	words.visible = text != ""
	words.add_theme_color_override("font_color", UiTheme.DIM)
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.custom_minimum_size.x = 420 * ui_scale
	if scroll_height > 0.0:
		var scroll := ScrollContainer.new()
		scroll.scroll_hint_mode = ScrollContainer.SCROLL_HINT_MODE_ALL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.custom_minimum_size = Vector2(560, scroll_height) * ui_scale
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(words)
		box.add_child(scroll)
	else:
		box.add_child(words)
	_add_answers(box, answers, ui_scale)
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel, "dialog" if blurred else "question")
	UiTheme.keep_clear(panel, clear_of, 64 * ui_scale)


## Few and short answers share a row (the expected one last, a destructive one apart); more are listed.
func _add_answers(box: VBoxContainer, answers: Array, ui_scale: float) -> void:
	var row := answers.size() <= 3 and answers.all(func(a: Array) -> bool: return a[0].length() <= 18)
	var holder: BoxContainer = HBoxContainer.new() if row else VBoxContainer.new()
	holder.add_theme_constant_override("separation", roundi(8 * ui_scale))
	box.add_child(holder)
	var buttons: Array[Button] = []
	var apart: Button = null
	for k in answers.size():
		var a: Array = answers[k]
		var danger: bool = a[3] == "trash-2"
		var primary: bool = row and k == 0
		var b := Button.new()
		b.text = a[0]
		b.theme_type_variation = ("DangerPrimaryButton" if danger else "PrimaryButton") if primary else ("DangerButton" if danger else "DialogButton")
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(96 if row else 0, 40) * ui_scale
		b.set_meta("ui_name", a[2])
		b.pressed.connect(_answer.bind(a[1]))
		if not row:
			b.icon = UiTheme.icon(a[3])
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			holder.add_child(b)
		elif danger and not primary:
			apart = b
		else:
			buttons.push_front(b)
	if not row:
		return
	if apart:
		holder.add_child(apart)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(gap)
	for b in buttons:
		holder.add_child(b)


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
