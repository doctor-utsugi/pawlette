class_name RenamePanel
extends Control

## A name to type, in a small modal panel: OK or Enter keeps it.

signal name_chosen(title: String)
signal closed

var _field: LineEdit
var check := Callable()  # set before open: OK hands it the text and waits for refuse() or close()
var _note: Label
var clear_of := Vector2(-1, -1)  # a point its buttons keep away from (UiTheme.keep_clear)
var _ok_button: Button


func _ready() -> void:
	add_to_group("name_question")


func open(title: String, ui_scale: float, heading := "", placeholder := "", note := "") -> void:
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
	panel.add_child(box)
	if heading != "":
		var words := Label.new()
		words.text = heading
		box.add_child(words)
	if note != "":
		_note = Label.new()
		_note.text = note
		_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_note.custom_minimum_size.x = 320 * ui_scale
		box.add_child(_note)
	_field = LineEdit.new()
	_field.text = title
	_field.placeholder_text = placeholder
	_field.custom_minimum_size.x = 320 * ui_scale
	_field.text_submitted.connect(func(_t: String) -> void: _ok())
	box.add_child(_field)
	var row := HBoxContainer.new()
	box.add_child(row)
	for pair in [["Cancel", close, "Rename_cancel"], ["OK", _ok, "Rename_ok"]]:
		var b := Button.new()
		b.text = pair[0]
		b.icon = UiTheme.icon("x" if pair[0] == "Cancel" else "check")
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.set_meta("ui_name", pair[2])
		b.pressed.connect(pair[1])
		row.add_child(b)
		_ok_button = b
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel, "dialog" if check.is_valid() else "sheet")
	UiTheme.keep_clear(panel, clear_of, 64 * ui_scale)
	_field.grab_focus()
	_field.select_all()


func _ok() -> void:
	if check.is_valid():
		if _field.text.strip_edges() != "" and not _ok_button.disabled:
			_ok_button.disabled = true
			_say("Checking...")
			check.call(_field.text.strip_edges())
		return
	if _field.text.strip_edges() != "":
		name_chosen.emit(_field.text.strip_edges())
	close()


## The answer was not taken: say why and let it be typed again.
func refuse(why: String) -> void:
	_ok_button.disabled = false
	_say(why, UiTheme.DANGER)
	_field.grab_focus()
	_field.select_all()


func _say(words: String, color := Color.TRANSPARENT) -> void:
	if _note:
		_note.text = words
		if color.a > 0.0:
			_note.add_theme_color_override("font_color", color)
		else:
			_note.remove_theme_color_override("font_color")


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(_e: InputEvent) -> void:
	accept_event()
