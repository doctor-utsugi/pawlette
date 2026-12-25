class_name BarPage
extends Node

## A settings page for one bar of picked buttons: the shown ones in order, everything else that can
## go there by section. Written to ("interface", `key`) at once.

var host: SettingsPanel
var settings: Settings
var key := ""
var most := 0  # how many it can show; 0: no limit
var _list: VBoxContainer  # the shown card's rows
var _more: VBoxContainer  # what can be added, by section, under the search
var _search: LineEdit
var _short := {}  # action -> the name without its explanation, where no other shares it
var _icons := {}
var _fills := 0  # each fill of the chips counted: one still adding them stops when a newer starts


func build(h: SettingsPanel, page: String, setting: String, about: String) -> void:
	host = h
	settings = h.settings
	key = setting
	var seen := {}
	for item: Array in host.toolbar_items:
		_icons[item[0]] = item[1]
		var short := _cut(host.actions.get(item[0], item[0].capitalize()))
		seen[short] = seen.get(short, 0) + 1
	for item: Array in host.toolbar_items:
		var full: String = host.actions.get(item[0], item[0].capitalize())
		_short[item[0]] = _cut(full) if seen[_cut(full)] == 1 else full
	_list = host._card(page, "Shown, in order")
	var add := host._card(page, "Add")
	_search = LineEdit.new()
	_search.placeholder_text = "Search tools and commands"
	_search.clear_button_enabled = true
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.custom_minimum_size.y = (32.0 if host._desktop else 44.0) * host.ui_scale
	_search.set_meta("ui_name", "Toolbar_search")
	_search.text_changed.connect(func(_t: String) -> void: _fill_more())
	var top := HBoxContainer.new()
	top.add_child(_search)
	host._line(add, top)
	_more = VBoxContainer.new()
	_more.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_more.add_theme_constant_override("separation", roundi(12 * host.ui_scale))
	var holder := HBoxContainer.new()
	holder.add_child(_more)
	host._line(add, holder)
	_refresh(about, true)


static func _cut(label: String) -> String:
	return label.get_slice(":", 0).get_slice(" (", 0).strip_edges()


func _shown() -> Array:
	return (settings.get_value("interface", key) as Array).duplicate()


func _empty(box: Container) -> void:
	for c in box.get_children():
		box.remove_child(c)  # out now, freed later: the button pressed may be among them, still in its signal
		c.queue_free()


## The shown ones, in their order, each with up, down and out.
func _refresh(about := "", gradual := false) -> void:
	if about != "":
		_list.set_meta("about", about)
	_empty(_list)
	var words: VBoxContainer = host._words(_list.get_meta("about", ""), "")
	words.get_child(0).add_theme_color_override("font_color", UiTheme.DIM)
	host._line(_list, words)
	for action: String in _shown():
		if not _icons.has(action):
			continue
		var row := host._row(_list, _short[action])
		row.add_theme_constant_override("separation", roundi(6 * host.ui_scale))
		var ic := TextureRect.new()
		ic.texture = UiTheme.icon(_icons[action])
		ic.custom_minimum_size = Vector2(22, 22) * host.ui_scale
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.modulate = UiTheme.TEXT
		row.add_child(ic)
		row.move_child(ic, 0)
		for e in [["arrow-up", "Toolbar_up_", _move.bind(action, -1)], ["arrow-down", "Toolbar_down_", _move.bind(action, 1)], ["x", "Toolbar_", _show.bind(action, false)]]:
			var b := host._value_button("", e[1] + action)
			b.icon = UiTheme.icon(e[0])
			b.custom_minimum_size.x = b.custom_minimum_size.y
			b.pressed.connect(e[2])
			row.add_child(b)
	host._action(_list, "Back to the defaults", _reset, "Toolbar_reset")
	_fill_more(gradual)


## What can be added: by section, those matching the search; a section with none is left out.
## `gradual` (the page's first showing): a section's chips a frame, so the page shows at once.
func _fill_more(gradual := false) -> void:
	_fills += 1
	var fill := _fills
	_empty(_more)
	var shown := _shown()
	var full := most > 0 and shown.size() >= most
	if full:
		var note := Label.new()
		note.text = "%d shown, the most there is room for: take one out to add another." % most
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.add_theme_color_override("font_color", UiTheme.DIM)
		_more.add_child(note)
	var wanted := _search.text.strip_edges().to_lower()
	var by_section := {}
	for item: Array in host.toolbar_items:
		var action: String = item[0]
		var section := ToolbarSections.of(action)
		var text: String = (host.actions.get(action, action.capitalize()) + " " + section).to_lower()
		if action not in shown and (wanted == "" or text.contains(wanted)):
			if not by_section.has(section):
				by_section[section] = []
			by_section[section].append(item)
	var made := 0
	for section: String in ToolbarSections.ORDER:
		if not by_section.has(section):
			continue
		if gradual and made > 0:
			await get_tree().process_frame
			if fill != _fills or not is_instance_valid(_more):
				return
		made += 1
		var group := VBoxContainer.new()
		group.add_theme_constant_override("separation", roundi(6 * host.ui_scale))
		var cap := Label.new()
		cap.text = section
		cap.theme_type_variation = "Caption"
		group.add_child(cap)
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", roundi(6 * host.ui_scale))
		grid.add_theme_constant_override("v_separation", roundi(6 * host.ui_scale))
		group.add_child(grid)
		for item: Array in by_section[section]:
			var chip := host._value_button(_short[item[0]], "Toolbar_" + item[0])
			chip.tooltip_text = host.actions.get(item[0], item[0].capitalize())
			chip.icon = UiTheme.icon(item[1])
			chip.alignment = HORIZONTAL_ALIGNMENT_LEFT
			chip.clip_text = true
			chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			chip.custom_minimum_size.x = 0
			chip.disabled = full
			chip.pressed.connect(_show.bind(item[0], true))
			grid.add_child(chip)
		_more.add_child(group)
	if by_section.is_empty():
		var none := Label.new()
		none.text = "Nothing is called that"
		none.add_theme_color_override("font_color", UiTheme.DIM)
		_more.add_child(none)


func _show(action: String, on: bool) -> void:
	var shown := _shown()
	if on and most > 0 and shown.size() >= most:
		return
	if on and action not in shown:
		shown.append(action)
	elif not on:
		shown.erase(action)
	settings.set_value("interface", key, shown)
	_refresh()


func _move(action: String, by: int) -> void:
	var shown := _shown()
	var k := shown.find(action)
	var to := k + by
	if k < 0 or to < 0 or to >= shown.size():
		return
	shown[k] = shown[to]
	shown[to] = action
	settings.set_value("interface", key, shown)
	_refresh()


func _reset() -> void:
	settings.set_value("interface", key, Settings.DEFAULTS["interface"][key].duplicate())
	_refresh()
