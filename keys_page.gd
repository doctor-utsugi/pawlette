class_name KeysPage
extends Node

## Settings › Keys: every action's chord, key sets, held modifiers, the pen's buttons and finger
## taps, with a search over every card. Written as it changes.

## The actions a finger tap or the pen's button can be given; "none" leaves it doing nothing.
const GESTURE_ACTIONS := ["none", "undo", "redo", "palette", "radial_menu", "eraser", "eyedropper", "fit", "actual", "flip_view", "pen", "select", "next_frame", "prev_frame", "play", "moodboard_switch"]

## The actions in groups, as CSP's shortcut settings list them; what matches no group goes under Other.
const GROUPS := [
	["Tools", ["pen", "brush_tool", "airbrush_tool", "select", "eraser", "fill", "shape", "ruler", "text", "frame", "balloon", "marquee", "eyedropper", "blur", "smudge", "mixer", "liquify", "palette"]],
	["Edit", ["undo", "redo", "copy", "cut", "paste", "duplicate", "delete", "clear_pixels", "transform_pixels", "mesh_transform", "fill_selection", "stroke_selection"]],
	["Selection", ["select_all", "deselect", "reselect", "invert_selection", "expand_selection", "shrink_selection", "blur_selection", "quick_mask", "tone_from_selection"]],
	["Colour and brush", ["swap_colors", "transparent_color", "transparent_hold", "size_up", "size_down", "size_hold", "brush_settings", "eyedrop_source"]],
	["View", ["zoom_in", "zoom_out", "fit", "actual", "zoom_200", "flip_view", "rotate_left", "rotate_right", "toggle_panels", "toggle_tools", "toggle_layers", "page_rulers", "grid", "snap_grid", "snap_guides", "fullscreen", "navigator"]],
	["Layers", ["add_layer", "add_raster_layer", "new_folder", "merge_down", "merge_visible_new", "flatten", "duplicate_layer", "delete_layer", "rename_layer", "layer_up", "layer_down", "clear_layer", "lock_layer", "clip_layer", "add_mask", "edit_mask", "pick_layer_at"]],
	["Pages and animation", ["next_page", "prev_page", "pages", "next_frame", "prev_frame", "add_frame", "duplicate_frame", "play", "hold_cel", "specify_cel", "camera_key", "light_table"]],
	["Files and the app", ["save", "gallery", "moodboard", "moodboard_switch", "moodboard_peek", "new_page", "export", "sync", "settings", "quit"]],
]

## The toolbars' sections that fold into a group above.
const INTO := {"Edit and view": "Edit", "Colour": "Colour and brush", "Brushes": "Colour and brush", "Files": "Files and the app", "App": "Files and the app",
		"Canvas and pages": "Pages and animation", "Animation": "Pages and animation"}

## What a press does with a modifier held, for every tool (CSP's modifier key settings).
const MODIFIER_ACTIONS := [["none", "Nothing (the tool as it is)"], ["eyedropper", "Eyedropper"], ["select", "Select (for the press)"],
		["pick_layer", "Pick the layer under it"], ["eraser", "Erase (for the press)"], ["resize_brush", "Size the brush (drag sideways)"]]

var host: SettingsPanel
var settings: Settings
var actions: Dictionary
var _capturing := ""  # the action waiting for its new chord
var _first := ""  # the key held while capturing, which a second makes a combo
var _key_buttons := {}  # action -> the buttons showing its chord (its group's page, a search's results)
var _results: VBoxContainer  # what the search found
var _groups := {}  # group -> its actions
var _note: Label  # what the last chord took over


func build(h: SettingsPanel) -> void:
	host = h
	settings = h.settings
	actions = h.actions
	var box := host._card("Keys", "Find")
	var search := LineEdit.new()
	search.placeholder_text = "Find a command or a key..."
	search.clear_button_enabled = true
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search.custom_minimum_size.y = (32.0 if host._desktop else 44.0) * host.ui_scale
	search.set_meta("ui_name", "Keys_search")
	search.text_changed.connect(_filter)
	var holder := VBoxContainer.new()
	holder.add_child(search)
	_results = VBoxContainer.new()
	_results.add_theme_constant_override("separation", 0)
	_results.set_meta("column", box.get_meta("column"))
	holder.add_child(_results)
	_note = Label.new()
	_note.text = "Tap a key to change it, then press the new one: a key, a modifier alone, a pad button, or hold one and press another for a combo. Esc cancels."
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.add_theme_color_override("font_color", UiTheme.DIM)
	holder.add_child(_note)
	host._line(box, holder)
	host._action(box, "Reset all keys", func() -> void:
		settings.reset_keys()
		_note.text = "Every key back to the defaults"
		_refresh(), "Reset_keys")

	_presets(host._card("Keys", "Key set"))
	box = host._card("Keys", "Pen and fingers")
	for g in [["Pen button 1 (upper)", "side_button"], ["Pen button 2 (lower)", "side_button_2"], ["Two-finger tap", "two_finger_tap"],
			["Three-finger tap", "three_finger_tap"], ["Four-finger tap", "four_finger_tap"]]:
		_gesture(box, g[0], g[1])
	box = host._card("Keys", "Modifier keys held")
	for m in [["Alt", "alt"], ["Ctrl", "ctrl"], ["Ctrl+Shift", "ctrl_shift"], ["Ctrl+Alt", "ctrl_alt"], ["Alt+Shift", "alt_shift"], ["Shift", "shift"]]:
		_modifier(box, m[0], m[1])
	var placed := {}
	for g in GROUPS:
		_groups[g[0]] = (g[1] as Array).filter(func(a: String) -> bool: return actions.has(a))
		for a: String in g[1]:
			placed[a] = true
	for section: String in ToolbarSections.ORDER:  # the rest, by the sections the toolbars list them in
		var group: String = INTO.get(section, section)
		var more: Array = actions.keys().filter(func(a: String) -> bool: return not placed.has(a) and ToolbarSections.of(a) == section)
		if not more.is_empty():
			_groups[group] = _groups.get(group, []) + more
	box = host._card("Keys", "Commands")
	for group: String in _groups:
		host._page_action(box, group, "Keys: " + group, _fill_group.bind(group), "%d commands" % _groups[group].size())
	_refresh()


## A group's commands, in two cards side by side where there is room.
func _fill_group(page: String, group: String) -> void:
	var list: Array = _groups[group]
	var half := ceili(list.size() / 2.0) if host._columns > 1 else list.size()
	var box := host._card(page, group)
	for k in list.size():
		if k == half:
			box = host._card(page, " ")
		_key_row(box, list[k])
	_refresh()


## Key sets: the default, other apps', then the user's own, each taken with a
## tap; the keys as they are kept as a new one.
func _presets(box: VBoxContainer) -> void:
	var builtin := {Settings.DEFAULT_PRESET: {}}
	builtin.merge(Settings.KEY_PRESETS)
	var own: Dictionary = settings.get_value("interface", "key_presets")
	var now := settings.current_key_preset()
	for name: String in builtin.keys() + own.keys():
		var mine := own.has(name) and not builtin.has(name)
		var row := host._row(box, name, "Yours" if mine else "")
		var use := host._value_button("In use" if name == now else "Use", "Keys_preset_" + name.replace(" ", "_"))
		use.icon = UiTheme.icon("check" if name == now else "keyboard")
		use.pressed.connect(func() -> void:
			settings.choose_key_preset(name)
			print("PENKEYS preset=%s" % name.replace(" ", "_"))
			host.rebuild.call_deferred())
		row.add_child(use)
		if mine:
			var del := host._value_button("", "Keys_preset_delete_" + name.replace(" ", "_"))
			del.icon = UiTheme.icon("trash-2")
			del.tooltip_text = "Delete this key set"
			del.custom_minimum_size.x = del.custom_minimum_size.y
			del.pressed.connect(func() -> void:
				var sets: Dictionary = settings.get_value("interface", "key_presets").duplicate(true)
				sets.erase(name)
				settings.set_value("interface", "key_presets", sets)
				host.rebuild.call_deferred())
			row.add_child(del)
	var field := LineEdit.new()
	field.placeholder_text = "Name for the keys as they are now"
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.custom_minimum_size.y = (32.0 if host._desktop else 44.0) * host.ui_scale
	field.set_meta("ui_name", "Keys_preset_name")
	var keep := host._value_button("Save", "Keys_preset_save")
	keep.icon = UiTheme.icon("save")
	keep.pressed.connect(func() -> void:
		var name := field.text.strip_edges()
		if name == "":
			field.placeholder_text = "Give the key set a name first"
			return
		var sets: Dictionary = settings.get_value("interface", "key_presets").duplicate(true)
		sets[name] = settings.key_bindings()
		settings.set_value("interface", "key_presets", sets)
		print("PENKEYS saved=%s" % name.replace(" ", "_"))
		host.rebuild.call_deferred())
	var holder := HBoxContainer.new()
	holder.add_theme_constant_override("separation", roundi(8 * host.ui_scale))
	holder.add_child(field)
	holder.add_child(keep)
	host._line(box, holder)


## An action's row: its name, its chord (tapped: the next keys), back to its default, and none.
func _key_row(box: VBoxContainer, action: String) -> void:
	var row := host._row(box, actions[action])
	row.add_theme_constant_override("separation", roundi(6 * host.ui_scale))
	var b := host._value_button("", "Key_" + action)
	b.custom_minimum_size.x = 120 * host.ui_scale
	b.pressed.connect(func() -> void:
		_refresh()
		_capturing = action
		_key_buttons[action].erase(b)
		_key_buttons[action].push_front(b)
		b.text = "Press keys...")
	row.add_child(b)
	for e in [["rotate-ccw", "Its default key", func() -> void: _bind(action, settings.default_chord_for(action))], ["x", "No key", func() -> void: _bind(action, "")]]:
		var small := host._value_button("", "")
		small.icon = UiTheme.icon(e[0])
		small.tooltip_text = e[1]
		small.custom_minimum_size.x = small.custom_minimum_size.y
		small.pressed.connect(e[2])
		row.add_child(small)
	if not _key_buttons.has(action):
		_key_buttons[action] = []
	_key_buttons[action].append(b)


## The chord given to the action. A chord other actions already have asks
## first: share it (each press runs the next of them) or take it for this one.
func _bind(action: String, chord: String) -> void:
	var others := settings.actions_for(chord) if chord != "" else PackedStringArray()
	if action in others:
		others.remove_at(others.find(action))
	if others.is_empty():
		settings.bind_key(action, chord)
		_note.text = "%s has no key" % _name(action) if chord == "" else "%s runs %s" % [chord, _name(action)]
		_refresh()
		return
	var names := Array(others).map(_name)
	names.append(_name(action))
	var ask := ChoicePanel.new()
	host.add_child(ask)
	ask.chosen.connect(func(answer: String) -> void:
		if answer == "accept":
			settings.bind_key(action, chord, true)
			_note.text = "%s goes through %s, one per press" % [chord, ", ".join(names)]
		_refresh())
	ask.open("%s is already in use" % chord, "This button will cycle on all assigned functions:\n\n• %s" % "\n• ".join(names),
			[["Accept", "accept", "Keys_share", "check"], ["Cancel", "cancel", "Keys_cancel", "x"]], host.ui_scale, "cancel")


func _name(action: String) -> String:
	return String(actions.get(action, action))


func _refresh() -> void:
	_capturing = ""
	_first = ""
	for action: String in _key_buttons:
		var chord := settings.chord_for(action)
		var n := settings.actions_for(chord).size()
		_key_buttons[action] = _key_buttons[action].filter(func(b: Button) -> bool: return is_instance_valid(b) and not b.is_queued_for_deletion())
		for b: Button in _key_buttons[action]:
			b.text = ("%s  ·%d" % [chord, n] if n > 1 else chord) if chord != "" else "-"
			b.tooltip_text = "Shared: each press runs the next of %s" % ", ".join(Array(settings.actions_for(chord)).map(_name)) if n > 1 else ""


## The commands that match, under the search: at most RESULTS of them.
const RESULTS := 30
func _filter(text: String) -> void:
	for c in _results.get_children():
		_results.remove_child(c)
		c.queue_free()
	var t := text.strip_edges().to_lower()
	if t == "":
		return
	var found := 0
	for action: String in actions:
		if found == RESULTS:
			break
		if _name(action).to_lower().contains(t) or action.contains(t) or settings.chord_for(action).to_lower().contains(t):
			_key_row(_results, action)
			found += 1
	if found == 0:
		var none := Label.new()
		none.text = "Nothing is called that"
		none.add_theme_color_override("font_color", UiTheme.DIM)
		_results.add_child(none)
	_refresh()


## While capturing: a key or pad button let go alone is the chord ("Ctrl+Z", "Pad 3"); a second
## one pressed while it is held makes a combo ("P+E"). Escape cancels.
func _input(e: InputEvent) -> void:
	if _capturing == "" or not (e is InputEventKey or e is InputEventJoypadButton or e is InputEventJoypadMotion) or (e is InputEventKey and e.echo):
		return
	get_viewport().set_input_as_handled()
	var action := _capturing
	var name := input_name(e)
	var pressed := e.is_pressed()
	if not e is InputEventKey:
		var pad := PadInput.press_of(e)
		if pad.is_empty():
			return
		name = pad[0]
		pressed = pad[1]
	if pressed and e is InputEventKey and e.keycode == KEY_ESCAPE:
		_refresh()
	elif pressed and (_first == "" or _first in MODIFIERS):
		_first = name  # a modifier held first: the key with it is one chord ("Ctrl+Z")
		_key_buttons[action][0].text = _first + " + ..."
	elif pressed:
		var combo := _first + "+" + name
		_capturing = ""
		_bind(action, combo)
	elif _first != "":
		var single := _first
		_capturing = ""
		_bind(action, single)


const MODIFIERS := ["Ctrl", "Shift", "Alt", "Meta"]


## A press as chords name it, the same on every system: "P", "Ctrl+Z", a bare "Ctrl", "Pad 3".
static func input_name(e: InputEvent) -> String:
	if not e is InputEventKey:
		return ""
	if e.keycode in [KEY_CTRL, KEY_SHIFT, KEY_ALT, KEY_META]:
		return OS.get_keycode_string(e.keycode)
	return e.as_text_keycode()


func _modifier(box: VBoxContainer, text: String, key: String) -> void:
	var ids := MODIFIER_ACTIONS.map(func(a: Array) -> String: return a[0])
	var names := MODIFIER_ACTIONS.map(func(a: Array) -> String: return a[1])
	_pick_row(box, text + " held", "Modifier_" + key, "modifiers", key, ids, names)


func _gesture(box: VBoxContainer, text: String, key: String) -> void:
	var names := GESTURE_ACTIONS.map(func(a: String) -> String: return actions.get(a, "Nothing") if a != "none" else "Nothing")
	_pick_row(box, text, "Gesture_" + key, "gestures", key, GESTURE_ACTIONS, names)


## A row whose button shows the value in use and lists the others.
func _pick_row(box: VBoxContainer, text: String, ui_name: String, section: String, key: String, ids: Array, names: Array) -> void:
	var b := host._value_button("", ui_name)
	b.icon = UiTheme.icon("chevron-down")
	b.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	b.custom_minimum_size.x = 200 * host.ui_scale
	b.clip_text = true
	var show := func() -> void:
		var k := ids.find(settings.get_value(section, key))
		b.text = names[k] if k >= 0 else "Nothing"
	show.call()
	Dropdown.mark(b)
	b.pressed.connect(func() -> void:
		PickPanel.of(host, text, ids, names, settings.get_value(section, key), func(v: String) -> void:
			settings.set_value(section, key, v)
			show.call()))
	host._row(box, text).add_child(b)
