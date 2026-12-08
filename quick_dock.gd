class_name QuickDock
extends Node

## Folding sections of the layer dock, as CSP's palettes have them:
## QUICK ACCESS, the user's own buttons (any action, picked in the toolbar
## editor), AUTO ACTIONS, runs of actions recorded once and replayed with
## one press (both live in the "interface" settings), and BRUSH SIZE, CSP's
## palette of set sizes.


var main: Node
var _removing_size := false
var ui_scale := 1.0
var _quick_head: Button
var _quick_grid: HFlowContainer
var _auto_head: Button
var _auto_box: VBoxContainer
var _record: Button
var _size_head: Button
var _size_grid: HFlowContainer


func setup(m: Node, scale: float, sections: DockSections) -> void:
	main = m
	ui_scale = scale
	_quick_head = _head("Quick access", "Quick_head")
	_quick_grid = HFlowContainer.new()
	_add_section(sections, "quick", _quick_head, _quick_grid)
	_quick_grid.gui_input.connect(_on_quick_input.bind(_quick_grid))
	_auto_head = _head("Auto actions", "Auto_head")
	_auto_box = VBoxContainer.new()
	_add_section(sections, "auto", _auto_head, _auto_box)
	_size_head = _head("Brush size", "Size_head")
	_size_grid = HFlowContainer.new()
	_add_section(sections, "size", _size_head, _size_grid)
	_build_sizes()
	refresh()


func _add_section(sections: DockSections, key: String, head: Button, body: Control) -> void:
	body.visible = false
	sections.add(key, head).add_child(body)
	sections.watch(key, body)
	head.pressed.connect(_fold.bind(head, body))


func _on_quick_input(e: InputEvent, on: Control) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_RIGHT and e.pressed:
		KnobMenu.open(on, [["Choose these buttons...", main._run_action.bind("quick_access_edit")]])
		on.accept_event()


## CSP's brush size palette: the user's own sizes, one added from the size in use, any taken away.
func _build_sizes() -> void:
	_clear(_size_grid)
	var sizes: Array = main.settings.get_value("brush", "sizes")
	for px: int in sizes:
		var b := Button.new()
		b.text = str(px)
		b.icon = _dot(px)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(main.TOUCH * 1.3, main.TOUCH * 1.5) * ui_scale
		b.tooltip_text = "%d px" % px
		b.set_meta("ui_name", "Size_%d" % px)
		b.pressed.connect(func() -> void:
			if not _removing_size:
				main._set_size_preset(float(px))
				return
			var kept: Array = sizes.duplicate()
			kept.erase(px)
			main.settings.set_value("brush", "sizes", kept)
			_build_sizes.call_deferred())
		_size_grid.add_child(b)
	_icon_button("Keep the size in use", "plus", "Size_add", func() -> void:
		var px := clampi(roundi(main.eraser_width if main.tool == main.Tool.ERASER else main.pen_width), 1, 2000)
		var kept: Array = sizes.duplicate()
		if not kept.has(px):
			kept.append(px)
			kept.sort()
			main.settings.set_value("brush", "sizes", kept)
		print("PENSIZES %s" % [kept])
		_build_sizes.call_deferred(), _size_grid)
	var remove := _icon_button("Take sizes away (tap one)", "trash-2", "Size_remove", func() -> void:
		_removing_size = not _removing_size
		_build_sizes.call_deferred(), _size_grid)
	remove.toggle_mode = true
	remove.set_pressed_no_signal(_removing_size)


## A dot for a size button: bigger for a bigger size (by its log, so 1 px
## still shows and 200 px still fits), white for the theme to tint.
func _dot(px: int) -> Texture2D:
	var side := 40
	var img := Image.create(side, side, false, Image.FORMAT_RGBA8)
	var r := lerpf(1.5, side * 0.45, log(float(px)) / log(200.0))
	var c := Vector2(side, side) * 0.5
	for y in side:
		for x in side:
			var a := clampf(r + 0.5 - Vector2(x + 0.5, y + 0.5).distance_to(c), 0.0, 1.0)
			if a > 0.0:
				img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


func _head(text: String, ui_name: String) -> Button:
	var b := Button.new()
	b.text = text
	UiTheme.dock_head(b)
	b.icon = UiTheme.icon("chevron-right")
	b.set_meta("ui_name", ui_name)
	return b


func _fold(head: Button, body: Control) -> void:
	body.visible = not body.visible
	head.icon = UiTheme.icon("chevron-down" if body.visible else "chevron-right")
	main._layout.call_deferred()
	main._report_buttons.call_deferred()


func open_auto() -> void:
	if not _auto_box.visible:
		_fold(_auto_head, _auto_box)


func _icon_button(tip: String, icon: String, ui_name: String, cb: Callable, parent: Control) -> Button:
	var b := Button.new()
	b.icon = UiTheme.icon(icon)
	b.tooltip_text = tip
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(main.TOUCH, main.TOUCH) * ui_scale
	b.set_meta("ui_name", ui_name)
	b.pressed.connect(func() -> void: main._hint_name(tip))
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


## Out of the tree now, freed later: the button pressed may be among them,
## still inside its own signal.
func _clear(box: Control) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


func refresh() -> void:
	var icons := {}
	for item in main.TOOLBAR_ITEMS:
		icons[item[0]] = item[1]
	_clear(_quick_grid)
	for action: String in main.settings.get_value("interface", "quick_access"):
		if icons.has(action):
			var b := _icon_button(main.ACTIONS.get(action, action.capitalize()), icons[action], "Q_" + action, main._run_action.bind(action), _quick_grid)
			b.gui_input.connect(_on_quick_input.bind(b))
	if not main.desktop:  # a desktop edits it from the menus (Quick access...), with the other options
		_icon_button("Edit the quick access buttons", "settings", "Quick_edit", main._run_action.bind("quick_access_edit"), _quick_grid)
	_clear(_auto_box)
	var row := HBoxContainer.new()
	_auto_box.add_child(row)
	_record = Button.new()
	_record.focus_mode = Control.FOCUS_NONE
	_record.set_meta("ui_name", "Auto_record")
	_record.icon = UiTheme.icon("square" if main.recording_auto else "circle-dot")
	_record.text = ("Stop (1 step)" if main.auto_steps.size() == 1 else "Stop (%d steps)" % main.auto_steps.size()) if main.recording_auto else "Record"
	_record.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_record.pressed.connect(main._run_action.bind("auto_record"))
	row.add_child(_record)
	var saved: Dictionary = main.settings.get_value("interface", "auto_actions")
	for name: String in saved:
		var r := HBoxContainer.new()
		_auto_box.add_child(r)
		var play := Button.new()
		play.text = "%s (%d)" % [name, saved[name].size()]
		play.icon = UiTheme.icon("play")
		play.alignment = HORIZONTAL_ALIGNMENT_LEFT
		play.focus_mode = Control.FOCUS_NONE
		play.clip_text = true
		play.tooltip_text = ", ".join(saved[name].filter(func(a: String) -> bool: return not a.begins_with("#")).map(func(a: String) -> String: return AutoEditPanel.label_of(a, main.ACTIONS)))
		play.set_meta("ui_name", "Auto_play_" + name.replace(" ", "_"))
		play.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		play.pressed.connect(main._run_action.bind("auto:" + name))
		r.add_child(play)
		_icon_button("Play on every page", "files", "Auto_pages_" + name.replace(" ", "_"), main._play_auto_every_page.bind(name), r)
		_icon_button("Edit the steps of " + name, "square-pen", "Auto_edit_" + name.replace(" ", "_"), main._edit_auto.bind(name), r)
		_icon_button("Delete " + name, "trash-2", "Auto_delete_" + name.replace(" ", "_"), main._delete_auto.bind(name), r)
