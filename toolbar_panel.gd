class_name ToolbarPanel
extends Control

## A row of buttons as the user wants it (the compact toolbar, or the quick
## access dock): every tool and command the app registers (main.gd's
## TOOLBAR_ITEMS), each shown or not, and the shown ones in order. A page,
## as settings are; written to the settings ("interface", `key`) at once.

signal closed

var settings: Settings
var items: Array  # [action, icon]
var labels: Dictionary  # action -> name
var ui_scale := 1.0
var _list: VBoxContainer  # what shows, in order
var _more: VBoxContainer  # what can be added, by section
var _search: LineEdit
var _columns_of_tiles := 3
var _short := {}  # action -> the name without its explanation, where no other shares it
var key := "compact_tools"  # the "interface" setting holding the list


func open(s: Settings, toolbar_items: Array, action_labels: Dictionary, scale: float, setting := "compact_tools",
		heading := "Compact toolbar", about := "What the pill on the left holds, top to bottom. Any tool or command can go in it.") -> void:
	settings = s
	key = setting
	items = toolbar_items
	labels = action_labels
	ui_scale = scale
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	add_child(panel)
	var outer := VBoxContainer.new()
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_theme_constant_override("separation", roundi(10 * ui_scale))
	panel.add_child(outer)
	var width := minf(980 * ui_scale, size.x - 48 * ui_scale)
	outer.custom_minimum_size.x = width
	var narrow := width < 720 * ui_scale
	var top := BoxContainer.new()
	top.vertical = narrow
	top.add_theme_constant_override("separation", roundi(14 * ui_scale))
	outer.add_child(top)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(words)
	var title := Label.new()
	title.text = heading
	title.theme_type_variation = "Heading"
	words.add_child(title)
	var note := Label.new()
	note.text = about
	note.theme_type_variation = "Caption"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(note)
	_search = LineEdit.new()
	_search.placeholder_text = "Search tools and commands"
	_search.clear_button_enabled = true
	_search.custom_minimum_size = Vector2(0 if narrow else 300, 40) * ui_scale
	_search.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_search.set_meta("ui_name", "Toolbar_search")
	_search.text_changed.connect(func(_t: String) -> void: _fill_more())
	top.add_child(_search)
	# What shows, in order, on one side; everything that can be added, by section, on the other.
	var columns := BoxContainer.new()
	columns.vertical = narrow
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", roundi(16 * ui_scale))
	outer.add_child(columns)
	var list_width := 0.0 if narrow else minf(320 * ui_scale, width * 0.36)
	_list = _column(columns, "Shown, in order", 1.0)
	var left: Control = _list.get_parent().get_parent()
	if not narrow:
		left.size_flags_horizontal = Control.SIZE_FILL
		left.custom_minimum_size.x = list_width
	_more = _column(columns, "Add (tap one)", 1.6) as VBoxContainer
	_columns_of_tiles = clampi(int((width - list_width) / (200 * ui_scale)), 1, 3)
	var seen := {}
	for item in items:
		var short := _cut(labels.get(item[0], item[0].capitalize()))
		seen[short] = seen.get(short, 0) + 1
	for item in items:
		var full: String = labels.get(item[0], item[0].capitalize())
		_short[item[0]] = _cut(full) if seen[_cut(full)] == 1 else full
	var bottom := HBoxContainer.new()
	outer.add_child(bottom)
	for pair in [["Reset", _reset, "Toolbar_reset"], ["Close", close, "Toolbar_close"]]:
		var b := Button.new()
		b.text = pair[0]
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.set_meta("ui_name", pair[2])
		b.pressed.connect(pair[1])
		bottom.add_child(b)
	_refresh()
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel, "page")


## A column of the page: a caption over a list that scrolls, taking `share` of the width.
func _column(parent: Control, caption: String, share: float) -> Container:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.size_flags_stretch_ratio = share
	parent.add_child(col)
	var cap := Label.new()
	cap.text = caption
	cap.theme_type_variation = "Caption"
	col.add_child(cap)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(scroll)
	var inner := VBoxContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(inner)
	return inner


static func _cut(label: String) -> String:
	return label.get_slice(":", 0).get_slice(" (", 0).strip_edges()


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(_e: InputEvent) -> void:
	accept_event()


func _shown() -> Array:
	return (settings.get_value("interface", key) as Array).duplicate()


## The shown ones, in their order; the rest under their sections.
func _refresh() -> void:
	_empty(_list)
	var icons := {}
	for item in items:
		icons[item[0]] = item[1]
	for action: String in _shown():
		if not icons.has(action):
			continue
		var row := HBoxContainer.new()
		_list.add_child(row)
		var ic := TextureRect.new()
		ic.texture = UiTheme.icon(icons[action])
		ic.custom_minimum_size = Vector2(22, 22) * ui_scale
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.modulate = UiTheme.TEXT
		row.add_child(ic)
		var l := Label.new()
		l.text = _short[action]
		l.tooltip_text = labels.get(action, action.capitalize())
		l.mouse_filter = Control.MOUSE_FILTER_PASS
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(l)
		row.add_child(_small("arrow-up", "Toolbar_up_" + action, _move.bind(action, -1)))
		row.add_child(_small("arrow-down", "Toolbar_down_" + action, _move.bind(action, 1)))
		row.add_child(_small("x", "Toolbar_" + action, _show.bind(action, false)))  # out of the row
	_fill_more()


func _empty(box: Container) -> void:
	for c in box.get_children():
		box.remove_child(c)  # out now, freed later: the button pressed may be among them, still in its signal
		c.queue_free()


## What can be added: by section, those matching the search; a section with none is left out.
func _fill_more() -> void:
	_empty(_more)
	var shown := _shown()
	var wanted := _search.text.strip_edges().to_lower()
	var by_section := {}
	for item in items:
		var action: String = item[0]
		var section := ToolbarSections.of(action)
		var text: String = (labels.get(action, action.capitalize()) + " " + section).to_lower()
		if action not in shown and (wanted == "" or text.contains(wanted)):
			if not by_section.has(section):
				by_section[section] = []
			by_section[section].append(item)
	for section: String in ToolbarSections.ORDER:
		if not by_section.has(section):
			continue
		var cap := Label.new()
		cap.text = section
		cap.theme_type_variation = "Caption"
		_more.add_child(cap)
		var grid := GridContainer.new()
		grid.columns = _columns_of_tiles
		_more.add_child(grid)
		for item: Array in by_section[section]:
			var chip := Button.new()
			chip.text = _short[item[0]]
			chip.tooltip_text = labels.get(item[0], item[0].capitalize())
			chip.icon = UiTheme.icon(item[1])
			chip.alignment = HORIZONTAL_ALIGNMENT_LEFT
			chip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			chip.focus_mode = Control.FOCUS_NONE
			chip.custom_minimum_size.y = 44 * ui_scale
			chip.set_meta("ui_name", "Toolbar_" + item[0])
			chip.pressed.connect(_show.bind(item[0], true))
			grid.add_child(chip)
	if by_section.is_empty():
		var none := Label.new()
		none.text = "Nothing is called that"
		none.theme_type_variation = "Caption"
		_more.add_child(none)


func _small(icon_name: String, ui_name: String, cb: Callable) -> Button:
	var b := Button.new()
	b.icon = UiTheme.icon(icon_name)
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(40, 40) * ui_scale
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.set_meta("ui_name", ui_name)
	b.pressed.connect(cb)
	return b


func _show(action: String, on: bool) -> void:
	var shown := _shown()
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
