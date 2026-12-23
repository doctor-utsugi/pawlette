class_name AutoEditPanel
extends Control

## An auto action's steps, docked beside the page, as CSP's auto action palette edits them:
## renamed, each step turned off or on (kept with a leading "#"), moved, taken out, and new
## steps found by name among every command.

signal saved(old_name: String, new_name: String, steps: Array)
signal closed

var actions := {}  # command -> its label (Main.ACTIONS)
var ui_scale := 1.0
var _steps: Array = []
var _old := ""
var _name: LineEdit
var _list: VBoxContainer
var _found: VBoxContainer


func open(scale: float, title: String, steps: Array, all_actions: Dictionary) -> void:
	ui_scale = scale
	actions = all_actions
	_old = title
	_steps = steps.duplicate()
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.scroll_hint_mode = ScrollContainer.SCROLL_HINT_MODE_ALL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.custom_minimum_size.x = 380 * ui_scale
	scroll.add_child(box)
	var head := Label.new()
	head.text = "Auto action"
	head.theme_type_variation = "Heading"
	box.add_child(head)
	_name = LineEdit.new()
	_name.text = title
	_name.set_meta("ui_name", "Auto_edit_name")
	box.add_child(_name)
	_list = VBoxContainer.new()
	box.add_child(_list)
	var search := LineEdit.new()
	search.placeholder_text = "Add a step: find a command"
	search.set_meta("ui_name", "Auto_edit_search")
	search.text_changed.connect(_find)
	box.add_child(search)
	_found = VBoxContainer.new()
	box.add_child(_found)
	var row := HBoxContainer.new()
	box.add_child(row)
	_button("Save", "check", row, "Auto_edit_save").pressed.connect(func() -> void:
		saved.emit(_old, _name.text.strip_edges() if _name.text.strip_edges() != "" else _old, _steps)
		close())
	_button("Cancel", "x", row, "Auto_edit_cancel").pressed.connect(close)
	_build()
	await get_tree().process_frame
	UiTheme.place(self, panel)


func _button(text: String, icon: String, parent: Control, ui_name: String, expand := true) -> Button:
	var b := Button.new()
	b.text = text
	b.icon = UiTheme.icon(icon)
	b.focus_mode = Control.FOCUS_NONE
	if expand:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		b.tooltip_text = text
		b.text = ""
	b.set_meta("ui_name", ui_name)
	parent.add_child(b)
	return b


func _build() -> void:
	for c in _list.get_children():
		c.get_parent().remove_child(c)  # out now, freed later: the button pressed may be among them
		c.queue_free()
	for i in _steps.size():
		var step: String = _steps[i]
		var on := not step.begins_with("#")
		var action := step.trim_prefix("#")
		var r := HBoxContainer.new()
		_list.add_child(r)
		_button("Turn off" if on else "Turn on", "eye" if on else "eye-off", r, "Auto_step_on_%d" % i, false).pressed.connect(func() -> void:
			_steps[i] = action if not on else "#" + action
			_build())
		var label := Label.new()
		label.text = "%d. %s" % [i + 1, label_of(action, actions)]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.clip_text = true
		label.modulate.a = 1.0 if on else 0.45
		r.add_child(label)
		_button("Up", "arrow-up", r, "Auto_step_up_%d" % i, false).pressed.connect(_move.bind(i, -1))
		_button("Down", "arrow-down", r, "Auto_step_down_%d" % i, false).pressed.connect(_move.bind(i, 1))
		_button("Take out", "trash-2", r, "Auto_step_delete_%d" % i, false).pressed.connect(func() -> void:
			_steps.remove_at(i)
			_build())


## A step as the list shows it: a command's label, or a setting with its value.
static func label_of(step: String, all_actions: Dictionary) -> String:
	if step.begins_with("set:"):
		var kv := step.trim_prefix("set:").split("=", true, 1)
		var v: String = kv[1] if kv.size() > 1 else ""
		return {"size": "Brush size %s px" % v, "opacity": "Opacity %s%%" % v, "color": "Colour #%s" % v.left(6),
				"brush": "Brush: %s" % v}.get(kv[0], step)
	return all_actions.get(step, step.capitalize())


func _move(i: int, by: int) -> void:
	var j := i + by
	if j < 0 or j >= _steps.size():
		return
	var s: Variant = _steps[i]
	_steps[i] = _steps[j]
	_steps[j] = s
	_build()


## The commands whose name or label holds the words typed, the first few, each a button
## that adds it at the end.
func _find(words: String) -> void:
	for c in _found.get_children():
		c.get_parent().remove_child(c)
		c.queue_free()
	words = words.strip_edges().to_lower()
	if words.length() < 2:
		return
	var shown := 0
	for action: String in actions:
		if shown >= 8:
			break
		if action.contains(words) or String(actions[action]).to_lower().contains(words):
			_button(actions[action], "plus", _found, "Auto_add_" + action).pressed.connect(func() -> void:
				_steps.append(action)
				_build())
			shown += 1


func close() -> void:
	closed.emit()
	queue_free()
