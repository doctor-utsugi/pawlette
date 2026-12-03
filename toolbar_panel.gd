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
var _more: HFlowContainer  # what can be added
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
	panel.add_child(outer)
	var title := Label.new()
	title.text = heading
	title.theme_type_variation = "Heading"
	outer.add_child(title)
	var note := Label.new()
	note.text = about
	note.theme_type_variation = "Caption"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	outer.add_child(note)
	# The whole page: what shows, in order, on one side; everything that can
	# be added, flowing across the rest.
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", roundi(16 * ui_scale))
	outer.add_child(columns)
	_list = _column(columns, "Shown, in order", 1.0)
	_more = HFlowContainer.new()
	_more.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_column(columns, "Add (tap one)", 1.6, _more)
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


## A column of the page: a caption over a list that scrolls, taking `share`
## of the width; `content` if given, else a new list (returned either way
## as the list's own container).
func _column(parent: Control, caption: String, share: float, content: Control = null) -> Container:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
	var inner: Container = content if content else VBoxContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(inner)
	return inner


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(_e: InputEvent) -> void:
	accept_event()


func _shown() -> Array:
	return (settings.get_value("interface", key) as Array).duplicate()


## The shown ones first, in their order, then the rest as the registry lists them.
func _refresh() -> void:
	for c in _list.get_children():
		c.get_parent().remove_child(c)  # out now, freed later: the button pressed may be among them, still in its signal
		c.queue_free()
	var shown := _shown()
	var icons := {}
	for item in items:
		icons[item[0]] = item[1]
	var order: Array = shown.filter(func(a: String) -> bool: return icons.has(a))
	for item in items:
		if item[0] not in order:
			order.append(item[0])
	for c in _more.get_children():
		c.get_parent().remove_child(c)
		c.queue_free()
	for action: String in order:
		var on := action in shown
		if not on:
			# A chip to add it: its icon and name, flowing across the page.
			var chip := Button.new()
			chip.text = labels.get(action, action.capitalize())
			chip.icon = UiTheme.icon(icons[action])
			chip.focus_mode = Control.FOCUS_NONE
			chip.custom_minimum_size.y = 36 * ui_scale
			chip.set_meta("ui_name", "Toolbar_" + action)
			chip.pressed.connect(_show.bind(action, true))
			_more.add_child(chip)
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
		l.text = labels.get(action, action.capitalize())
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.clip_text = true
		row.add_child(l)
		row.add_child(_small("arrow-up", "Toolbar_up_" + action, _move.bind(action, -1)))
		row.add_child(_small("arrow-down", "Toolbar_down_" + action, _move.bind(action, 1)))
		row.add_child(_small("x", "Toolbar_" + action, _show.bind(action, false)))  # out of the row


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
