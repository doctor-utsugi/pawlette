class_name FontPanel
extends Control

## CSP's font list: every face there is (the system's too), each shown in itself, searched by
## name; a star keeps a face among the favourites, listed first, and the faces used last come
## before them (CSP 4.0's recently used fonts).

signal chosen(id: String)
signal closed

var _list: VBoxContainer
var _search: LineEdit
var _current := ""
var _favourites: Array = []
var _settings: Settings
var _scale := 1.0
var _sample := ""  # the text being written, shown in each face beside its name
var _fills := 0  # each fill's number: an older one still adding rows stops


## `same`: a first row that chooses "same" (the Latin face of a mixing font: none of its own).
func open(current: String, settings: Settings, ui_scale: float, sample := "", heading := "Font", same := "") -> void:
	_current = current
	_sample = sample.strip_edges().get_slice("\n", 0).left(24)
	_settings = settings
	_scale = ui_scale
	_favourites = (settings.get_value("text", "favourite_fonts") as Array).duplicate()
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", roundi(8 * ui_scale))
	panel.add_child(box)
	var title := Label.new()
	title.text = heading
	title.theme_type_variation = "Heading"
	box.add_child(title)
	_search = LineEdit.new()
	_search.placeholder_text = "Find a font..."
	_search.custom_minimum_size = Vector2(420, 44) * ui_scale
	_search.set_meta("ui_name", "Font_search")
	_search.text_changed.connect(func(_t: String) -> void: _fill())
	box.add_child(_search)
	var scroll := ScrollContainer.new()
	scroll.scroll_hint_mode = ScrollContainer.SCROLL_HINT_MODE_ALL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(420, 460) * ui_scale
	box.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	if same != "":
		var s := Button.new()
		s.text = same
		s.icon = UiTheme.icon("x")
		s.alignment = HORIZONTAL_ALIGNMENT_LEFT
		s.focus_mode = Control.FOCUS_NONE
		s.custom_minimum_size.y = 44 * ui_scale
		s.set_meta("ui_name", "Font_same")
		s.pressed.connect(func() -> void:
			chosen.emit("same")
			close())
		box.add_child(s)
		box.move_child(s, scroll.get_index())
	var done := Button.new()
	done.text = "Close"
	done.icon = UiTheme.icon("x")
	done.focus_mode = Control.FOCUS_NONE
	done.set_meta("ui_name", "Font_close")
	done.pressed.connect(close)
	box.add_child(done)
	_fill()
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel, "dialog")


## Rows go in a few per frame (each loads its face); the system's faces join once a worker has listed them.
func _fill() -> void:
	_fills += 1
	var fill := _fills
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	if not Fonts.system_ready():
		var wait := Label.new()
		wait.text = "Loading the system's fonts..."
		wait.custom_minimum_size.y = 44 * _scale
		wait.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_list.add_child(wait)
		_fill_when_listed(fill)
	var find := _search.text.strip_edges().to_lower()
	var faces := Fonts.all().filter(func(f: Array) -> bool: return find == "" or String(f[1]).to_lower().contains(find))
	var recent: Array = _settings.get_value("text", "recent_fonts")
	var rank := func(id: String) -> int:  # recent first (newest first), then favourites, then the rest
		var r := recent.find(id)
		return r if r >= 0 else (100 if _favourites.has(id) else 1000)
	faces.sort_custom(func(a: Array, b: Array) -> bool: return rank.call(a[0]) < rank.call(b[0]))
	var made := 0
	for f: Array in faces.slice(0, 200):  # a long system list: the search narrows it
		made += 1
		if made % 16 == 0:
			await get_tree().process_frame
			if fill != _fills or not is_inside_tree():
				return
		var row := HBoxContainer.new()
		_list.add_child(row)
		var star := Button.new()
		star.icon = UiTheme.icon("star")
		star.toggle_mode = true
		star.button_pressed = _favourites.has(f[0])
		star.focus_mode = Control.FOCUS_NONE
		star.tooltip_text = "Favourite"
		star.custom_minimum_size = Vector2(44, 44) * _scale
		star.set_meta("ui_name", "Font_star_" + String(f[1]).replace(" ", "_"))
		star.toggled.connect(func(on: bool) -> void:
			if on and not _favourites.has(f[0]):
				_favourites.append(f[0])
			elif not on:
				_favourites.erase(f[0])
			_settings.set_value("text", "favourite_fonts", _favourites))
		row.add_child(star)
		var b := Button.new()
		b.text = f[1] if _sample == "" else "%s  —  %s" % [f[1], _sample]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode = true
		b.button_pressed = f[0] == _current
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 44 * _scale
		b.clip_text = true
		b.add_theme_font_override("font", Fonts.font(f[0]))
		b.set_meta("ui_name", "Font_" + String(f[1]).replace(" ", "_"))
		if recent.has(f[0]):
			b.icon = UiTheme.icon("history")
			b.tooltip_text = "Used recently"
		b.pressed.connect(func() -> void:
			var now: Array = _settings.get_value("text", "recent_fonts").duplicate()
			now.erase(f[0])
			now.push_front(f[0])
			_settings.set_value("text", "recent_fonts", now.slice(0, 5))
			chosen.emit(f[0])
			close())
		row.add_child(b)


func _fill_when_listed(fill: int) -> void:
	while not Fonts.system_ready():
		await get_tree().process_frame
		if fill != _fills or not is_inside_tree():
			return
	_fill()


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		close()  # a tap outside the sheet
	accept_event()
