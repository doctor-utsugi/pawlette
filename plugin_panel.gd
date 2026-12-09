class_name PluginPanel
extends VBoxContainer

## The body of a plugin's panel, built from its manifest: buttons for its actions, widgets
## whose values live in "plugin_settings"/<plugin id>, and rows of colours an action returned.
## See docs/plugin-system.md.

var main: Node
var plugin_id := ""
var ui_scale := 1.0
var _manifest := {}
var _values := {}
var _rows := {}  # colour row -> the action it shows
var _dragging := false


func setup(m: Node, manifest: Dictionary, id: String, panel: Dictionary, scale: float) -> void:
	main = m
	_manifest = manifest
	plugin_id = id
	ui_scale = scale
	_values = Plugins.widget_values(main.settings, plugin_id, manifest)
	add_theme_constant_override("separation", roundi(6 * scale))
	for item: Dictionary in panel.get("items", []):
		match item["kind"]:
			"action": _add_action(item)
			"slider": _add_slider(item)
			"toggle": _add_toggle(item)
			"choice": _add_choice(item)
			"colors": _add_colors(item)


func _touch() -> float:
	return maxf(40.0, main.TOUCH) * ui_scale


func _ui_name(item: String) -> String:
	return "PluginPanel_%s_%s" % [plugin_id, item]


func _action_of(id: String) -> Dictionary:
	for a: Dictionary in _manifest.get("actions", []):
		if a["id"] == id:
			return a
	return {}


func _add_action(item: Dictionary) -> void:
	var key := "plugin:%s/%s" % [plugin_id, item["action"]]
	var b := Button.new()
	b.text = str(item.get("label", _action_of(item["action"]).get("name", item["action"])))
	b.icon = UiTheme.icon(main._plugin_icon(key))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.clip_text = true
	b.custom_minimum_size.y = _touch()
	b.set_meta("ui_name", _ui_name(item["action"]))
	b.pressed.connect(main._run_action.bind(key))
	add_child(b)


func _caption(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", UiTheme.font_px(11, ui_scale))
	l.add_theme_color_override("font_color", UiTheme.DIM)
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _add_slider(item: Dictionary) -> void:
	var head := HBoxContainer.new()
	add_child(head)
	head.add_child(_caption(item["label"]))
	var shown := _caption("")
	shown.size_flags_horizontal = Control.SIZE_SHRINK_END
	shown.add_theme_color_override("font_color", UiTheme.TEXT)
	head.add_child(shown)
	var s := HSlider.new()
	s.min_value = float(item["min"])
	s.max_value = float(item["max"])
	s.step = float(item["step"])
	s.value = float(_values[item["key"]])
	s.focus_mode = Control.FOCUS_NONE
	s.custom_minimum_size.y = _touch()
	s.set_meta("ui_name", _ui_name(item["key"]))
	shown.text = _number(item, s.value)
	s.value_changed.connect(func(v: float) -> void:
		shown.text = _number(item, v)
		if not _dragging:
			_store(v, item))
	s.drag_started.connect(func() -> void: _dragging = true)
	s.drag_ended.connect(func(_changed: bool) -> void:
		_dragging = false
		_store(s.value, item))
	add_child(s)


func _number(item: Dictionary, v: float) -> String:
	var value: Variant = Plugins.widget_value(item, v)
	return str(value) if value is int else String.num(value, 2)


func _add_toggle(item: Dictionary) -> void:
	var c := CheckButton.new()
	c.text = item["label"]
	c.button_pressed = _values[item["key"]]
	c.focus_mode = Control.FOCUS_NONE
	c.custom_minimum_size.y = _touch()
	c.set_meta("ui_name", _ui_name(item["key"]))
	c.toggled.connect(_store.bind(item))
	add_child(c)


func _add_choice(item: Dictionary) -> void:
	add_child(_caption(item["label"]))
	var o := OptionButton.new()
	for option: String in item["options"]:
		o.add_item(option)
	o.select(item["options"].find(_values[item["key"]]))
	o.focus_mode = Control.FOCUS_NONE
	o.fit_to_longest_item = false
	o.clip_text = true
	o.custom_minimum_size.y = _touch()
	o.set_meta("ui_name", _ui_name(item["key"]))
	o.item_selected.connect(func(i: int) -> void: _store(item["options"][i], item))
	add_child(o)


func _store(v: Variant, item: Dictionary) -> void:
	_values[item["key"]] = Plugins.widget_value(item, v)
	main.settings.set_value("plugin_settings", plugin_id, _values.duplicate())


func _add_colors(item: Dictionary) -> void:
	if item.has("label"):
		add_child(_caption(item["label"]))
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", roundi(4 * ui_scale))
	row.add_theme_constant_override("v_separation", roundi(4 * ui_scale))
	_rows[row] = item["from"]
	add_child(row)
	row.add_child(_caption("Nothing yet: run %s" % _action_of(item["from"]).get("name", item["from"])))


## The colours an action returned, in the rows showing it (every row when `from` is "").
func show_colors(colors: Array, from := "") -> void:
	for row: HFlowContainer in _rows:
		if from != "" and _rows[row] != from:
			continue
		for c in row.get_children():
			row.remove_child(c)
			c.queue_free()  # the pressed swatch may still be inside its own signal
		for i in colors.size():
			if colors[i] is Color:
				row.add_child(_swatch(colors[i], "%s_swatch_%d" % [_rows[row], i]))


func _swatch(c: Color, item: String) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2.ONE * _touch()
	b.tooltip_text = "#" + c.to_html(false)
	b.set_meta("ui_name", _ui_name(item))
	for state: String in ["normal", "hover", "pressed"]:
		var box := StyleBoxFlat.new()
		box.bg_color = c
		box.set_corner_radius_all(roundi(6 * ui_scale))
		box.set_border_width_all(roundi((2.0 if state == "hover" else 1.0) * ui_scale))
		box.border_color = UiTheme.ACCENT if state != "normal" else UiTheme.EDGE
		b.add_theme_stylebox_override(state, box)
	b.pressed.connect(main._pick_color.bind(c))
	return b
