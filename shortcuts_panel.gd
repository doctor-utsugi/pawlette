class_name ShortcutsPanel
extends Control

## Keys and shortcuts: every named action with its key chord (press "Change"
## and then the keys), and what the pen's side button and two-, three- and
## four-finger taps do. Written to the settings as they change. The sections
## run down the left, the one picked shows its bindings on the right; a
## search looks through all of them.

signal closed

## The actions a finger tap or the pen's button can be given; "none" leaves
## it doing nothing.
const GESTURE_ACTIONS := ["none", "undo", "redo", "palette", "radial_menu", "eraser", "eyedropper", "fit", "actual", "flip_view", "pen", "select", "next_frame", "prev_frame", "play"]

var settings: Settings
var actions: Dictionary  # action -> label, from main.gd
var ui_scale := 1.0
var _capturing := ""  # the action waiting for its new chord
var _capture_button: Button
var _key_buttons := {}  # action -> Button


## The actions in groups, as CSP's shortcut settings list them; what
## matches no group goes under Other.
const GROUPS := [
	["Tools", ["pen", "brush_tool", "airbrush_tool", "select", "eraser", "fill", "shape", "ruler", "text", "frame", "balloon", "marquee", "eyedropper", "blur", "smudge", "mixer", "liquify", "palette"]],
	["Edit", ["undo", "redo", "copy", "cut", "paste", "duplicate", "delete", "clear_pixels", "transform_pixels", "mesh_transform", "fill_selection", "stroke_selection"]],
	["Selection", ["select_all", "deselect", "reselect", "invert_selection", "expand_selection", "shrink_selection", "blur_selection", "quick_mask", "tone_from_selection"]],
	["Colour and brush", ["swap_colors", "transparent_color", "size_up", "size_down", "brush_settings", "eyedrop_source"]],
	["View", ["zoom_in", "zoom_out", "fit", "actual", "zoom_200", "flip_view", "rotate_left", "rotate_right", "toggle_panels", "toggle_tools", "toggle_layers", "page_rulers", "grid", "snap_grid", "snap_guides", "fullscreen", "navigator"]],
	["Layers", ["add_layer", "add_raster_layer", "new_folder", "merge_down", "merge_visible_new", "flatten", "duplicate_layer", "delete_layer", "rename_layer", "layer_up", "layer_down", "clear_layer", "lock_layer", "clip_layer", "add_mask", "edit_mask", "pick_layer_at"]],
	["Pages and animation", ["next_page", "prev_page", "pages", "next_frame", "prev_frame", "add_frame", "duplicate_frame", "play", "hold_cel", "specify_cel", "camera_key", "light_table"]],
	["Files and the app", ["save", "gallery", "new_page", "export", "sync", "settings", "quit"]],
]

const SECTION_ICONS := {"Presets": "library", "Modifier keys": "keyboard", "Pen and fingers": "pen-tool", "Tools": "mouse-pointer-2", "Edit": "undo-2",
		"Selection": "square-dashed", "Colour and brush": "palette", "View": "scan", "Layers": "layers",
		"Pages and animation": "film", "Files and the app": "save", "Other": "ellipsis"}

var _rows := {}  # action -> its row, for the search
var _pages := {}  # section -> its bindings (shown one at a time)
var _section_buttons := {}  # section -> its button down the left
var _section := "Pen and fingers"
var _scroll: ScrollContainer
var _note: Label  # what the last chord took over
var _presets_page: VBoxContainer


func open(s: Settings, labels: Dictionary, scale: float) -> void:
	settings = s
	actions = labels
	ui_scale = scale
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	add_child(panel)
	var outer := VBoxContainer.new()
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(outer)
	var title := Label.new()
	title.text = "Keys and shortcuts"
	title.theme_type_variation = "Heading"
	outer.add_child(title)
	# Find an action by name, as CSP's shortcut settings have.
	var search := LineEdit.new()
	search.placeholder_text = "Find a command..."
	search.clear_button_enabled = true
	search.set_meta("ui_name", "Keys_search")
	search.text_changed.connect(_filter)
	outer.add_child(search)
	_note = Label.new()
	_note.theme_type_variation = "Caption"
	outer.add_child(_note)
	# The sections down the left, their bindings on the right.
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", roundi(16 * ui_scale))
	outer.add_child(split)
	var sections := VBoxContainer.new()
	sections.custom_minimum_size.x = 200 * ui_scale
	split.add_child(sections)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.custom_minimum_size.x = 460 * ui_scale
	split.add_child(_scroll)
	var pages := VBoxContainer.new()
	pages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(pages)
	var group := ButtonGroup.new()
	var add_section := func(name: String) -> VBoxContainer:
		var b := Button.new()
		b.text = name
		b.icon = UiTheme.icon(SECTION_ICONS.get(name, "keyboard"))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size.y = 34 * ui_scale
		b.set_meta("ui_name", "Keys_section_" + name.replace(" ", "_"))
		b.pressed.connect(_show_section.bind(name))
		sections.add_child(b)
		_section_buttons[name] = b
		var page := VBoxContainer.new()
		pages.add_child(page)
		_heading(page, name)
		_pages[name] = page
		return page

	_presets_page = add_section.call("Presets")
	_fill_presets()
	var mods: VBoxContainer = add_section.call("Modifier keys")
	for m in [["Alt held", "alt"], ["Ctrl held", "ctrl"], ["Ctrl+Shift held", "ctrl_shift"], ["Shift held", "shift"]]:
		_modifier_row(mods, m[0], m[1])
	var pen: VBoxContainer = add_section.call("Pen and fingers")
	_gesture(pen, "Pen button 1 (upper)", "side_button")
	_gesture(pen, "Pen button 2 (lower)", "side_button_2")
	_gesture(pen, "Two-finger tap", "two_finger_tap")
	_gesture(pen, "Three-finger tap", "three_finger_tap")
	_gesture(pen, "Four-finger tap", "four_finger_tap")

	var placed := {}
	for g in GROUPS:
		var page: VBoxContainer = add_section.call(g[0])
		for action: String in g[1]:
			if actions.has(action):
				_key_row(page, action)
				placed[action] = true
	var other: VBoxContainer = add_section.call("Other")
	for action: String in actions:
		if not placed.has(action):
			_key_row(other, action)
	_refresh()
	_show_section(_section)

	var bottom := HBoxContainer.new()  # under the list, always in sight
	outer.add_child(bottom)
	for pair in [["Reset all keys", func() -> void:
				settings.reset_keys()
				_note.text = "Every key back to the defaults"
				_refresh()], ["Close", close]]:
		var b := Button.new()
		b.text = pair[0]
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.set_meta("ui_name", "Reset_keys" if pair[0].begins_with("Reset") else pair[0].replace(" ", "_"))
		b.pressed.connect(pair[1])
		bottom.add_child(b)

	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel, "page")


## Key sets: the default, other apps', then the user's own, each taken with
## a tap (the one in use stays marked); the keys as they are kept as a new one.
func _fill_presets() -> void:
	for c in _presets_page.get_children().slice(1):  # the heading stays
		_presets_page.remove_child(c)
		c.queue_free()
	var builtin := {Settings.DEFAULT_PRESET: {}}
	builtin.merge(Settings.KEY_PRESETS)
	for name: String in builtin:
		_preset_row(name, false)
	var own: Dictionary = settings.get_value("interface", "key_presets")
	if not own.is_empty():
		var mine := Label.new()
		mine.text = "YOURS"
		mine.theme_type_variation = "Caption"
		_presets_page.add_child(mine)
	for name: String in own:
		_preset_row(name, true)
	var save_row := HBoxContainer.new()
	_presets_page.add_child(save_row)
	var field := LineEdit.new()
	field.placeholder_text = "Name for the keys as they are now"
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.set_meta("ui_name", "Keys_preset_name")
	save_row.add_child(field)
	var keep := Button.new()
	keep.text = "Save"
	keep.icon = UiTheme.icon("save")
	keep.focus_mode = Control.FOCUS_NONE
	keep.set_meta("ui_name", "Keys_preset_save")
	keep.pressed.connect(func() -> void:
		var name := field.text.strip_edges()
		if name == "":
			_note.text = "Give the key set a name first"
			return
		var sets: Dictionary = settings.get_value("interface", "key_presets").duplicate(true)
		sets[name] = settings.key_bindings()
		settings.set_value("interface", "key_presets", sets)
		_note.text = "Keys kept as %s" % name
		print("PENKEYS saved=%s" % name.replace(" ", "_"))
		_fill_presets())
	save_row.add_child(keep)


func _preset_row(name: String, own: bool) -> void:
	var row := HBoxContainer.new()
	_presets_page.add_child(row)
	var b := Button.new()
	b.text = name
	b.icon = UiTheme.icon("keyboard")
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.y = 36 * ui_scale
	b.set_meta("ui_name", "Keys_preset_" + name.replace(" ", "_"))
	b.toggle_mode = true
	b.button_pressed = settings.current_key_preset() == name
	b.pressed.connect(func() -> void:
		settings.choose_key_preset(name)
		_note.text = "Keys as %s has them" % name
		print("PENKEYS preset=%s" % name.replace(" ", "_"))
		_refresh()
		_fill_presets.call_deferred())
	row.add_child(b)
	if own:
		var del := Button.new()
		del.icon = UiTheme.icon("trash-2")
		del.tooltip_text = "Delete this key set"
		del.focus_mode = Control.FOCUS_NONE
		del.set_meta("ui_name", "Keys_preset_delete_" + name.replace(" ", "_"))
		del.pressed.connect(func() -> void:
			var sets: Dictionary = settings.get_value("interface", "key_presets").duplicate(true)
			sets.erase(name)
			settings.set_value("interface", "key_presets", sets)
			_fill_presets())
		row.add_child(del)


## An action's row: its name, its chord (pressed: the next keys), back to
## its default, and none.
func _key_row(box: Control, action: String) -> void:
	var row := _row(box, actions[action])
	_rows[action] = row
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.x = 140 * ui_scale
	b.set_meta("ui_name", "Key_" + action)
	b.pressed.connect(_capture.bind(action, b))
	row.add_child(b)
	var back := Button.new()
	back.icon = UiTheme.icon("rotate-ccw")
	back.tooltip_text = "Its default key"
	back.focus_mode = Control.FOCUS_NONE
	back.pressed.connect(func() -> void: _bind(action, settings.default_chord_for(action)))
	row.add_child(back)
	var clear := Button.new()
	clear.icon = UiTheme.icon("x")
	clear.tooltip_text = "No key"
	clear.focus_mode = Control.FOCUS_NONE
	clear.pressed.connect(func() -> void: _bind(action, ""))
	row.add_child(clear)
	_key_buttons[action] = b


## The chord given to the action, saying which action had it before.
func _bind(action: String, chord: String) -> void:
	var had := settings.action_for(chord) if chord != "" else ""
	settings.bind_key(action, chord)
	if had != "" and had != action:
		_note.text = "%s now runs %s (it ran %s, which has no key now)" % [chord, actions.get(action, action), actions.get(had, had)]
	elif chord == "":
		_note.text = "%s has no key" % actions.get(action, action)
	else:
		_note.text = "%s runs %s" % [chord, actions.get(action, action)]
	_refresh()


## A search shows what matches in every section, each under its heading;
## an empty one goes back to the section picked.
func _filter(text: String) -> void:
	var t := text.strip_edges().to_lower()
	for action in _rows:
		var name: String = String(actions.get(action, action)).to_lower()
		var chord := settings.chord_for(action).to_lower()
		_rows[action].visible = t == "" or name.contains(t) or action.contains(t) or chord.contains(t)
	if t == "":
		_show_section(_section)
		return
	for name: String in _pages:
		var page: VBoxContainer = _pages[name]
		var any := false
		for row in page.get_children().slice(1):
			any = any or (_rows.values().has(row) and row.visible)
		page.visible = any
	for b: Button in _section_buttons.values():
		b.set_pressed_no_signal(false)


func _show_section(name: String) -> void:
	_section = name
	for k: String in _pages:
		_pages[k].visible = k == name
		_section_buttons[k].set_pressed_no_signal(k == name)  # (a group does not let the others go when set quietly)
	_scroll.scroll_vertical = 0


func close() -> void:
	closed.emit()
	queue_free()


func _refresh() -> void:
	for action in _key_buttons:
		var chord := settings.chord_for(action)
		_key_buttons[action].text = chord if chord != "" else "-"


func _capture(action: String, b: Button) -> void:
	_capturing = action
	_capture_button = b
	b.text = "Press keys..."


## While capturing, the next key with something other than a bare modifier
## becomes the action's chord; Escape cancels.
func _input(e: InputEvent) -> void:
	if _capturing == "" or not e is InputEventKey or not e.pressed or e.echo:
		return
	if e.keycode in [KEY_CTRL, KEY_SHIFT, KEY_ALT, KEY_META]:
		return
	get_viewport().set_input_as_handled()
	var action := _capturing
	_capturing = ""
	if e.keycode != KEY_ESCAPE:
		_bind(action, e.as_text_keycode())
	else:
		_refresh()


func _gui_input(e: InputEvent) -> void:
	accept_event()


func _heading(box: Control, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.text = text.to_upper()
	l.theme_type_variation = "Caption"
	box.add_child(l)


func _row(box: Control, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	box.add_child(row)
	var l := Label.new()
	l.text = text
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	return row


## What a press does with a modifier held, for every tool (CSP's modifier
## key settings): a tap lists the choices.
const MODIFIER_ACTIONS := [["none", "Nothing (the tool as it is)"], ["eyedropper", "Eyedropper"], ["select", "Select (for the press)"],
		["pick_layer", "Pick the layer under it"], ["eraser", "Erase (for the press)"]]


func _modifier_row(box: Control, text: String, key: String) -> void:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.x = 220 * ui_scale
	b.set_meta("ui_name", "Modifier_" + key)
	var show := func() -> void:
		var now: String = settings.get_value("modifiers", key)
		for a in MODIFIER_ACTIONS:
			if a[0] == now:
				b.text = a[1]
	show.call()
	Dropdown.mark(b)
	b.pressed.connect(func() -> void:
		var ids := MODIFIER_ACTIONS.map(func(a: Array) -> String: return a[0])
		PickPanel.of(self, text, ids, MODIFIER_ACTIONS.map(func(a: Array) -> String: return a[1]), settings.get_value("modifiers", key), func(v: String) -> void:
			settings.set_value("modifiers", key, v)
			show.call()))
	_row(box, text).add_child(b)


func _gesture(box: Control, text: String, key: String) -> void:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.x = 150 * ui_scale
	b.set_meta("ui_name", "Gesture_" + key)
	var show := func() -> void:
		var action: String = settings.get_value("gestures", key)
		b.text = actions.get(action, "Nothing") if action != "none" else "Nothing"
	show.call()
	Dropdown.mark(b)
	b.pressed.connect(func() -> void:
		var names := GESTURE_ACTIONS.map(func(a: String) -> String: return actions.get(a, "Nothing") if a != "none" else "Nothing")
		PickPanel.of(self, text, GESTURE_ACTIONS, names, settings.get_value("gestures", key), func(v: String) -> void:
			settings.set_value("gestures", key, v)
			show.call()))
	_row(box, text).add_child(b)
