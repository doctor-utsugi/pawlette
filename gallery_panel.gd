class_name GalleryPanel
extends Control

## The drawings, newest first, as cards: a tap on one opens it, its "..." duplicates,
## renames or deletes it. A window on a desktop, the work area on a tablet.

signal open_requested(path: String)
signal new_requested
signal open_file_requested
signal rename_requested(path: String)
signal closed
signal deleted(path: String)

const CARD := Vector2(210, 250)  # dp

var folder := ""
var current := ""  # the drawing open, marked
var ui_scale := 1.0
var _grid: GridContainer
var _scroll: ScrollContainer
var _search: LineEdit
var _count: Label


func open(drawings: String, open_now: String, scale: float) -> void:
	folder = drawings
	current = open_now
	ui_scale = scale
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", roundi(14 * ui_scale))
	panel.add_child(box)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", roundi(10 * ui_scale))
	box.add_child(top)
	var title := Label.new()
	title.text = "Drawings"
	title.theme_type_variation = "Heading"
	top.add_child(title)
	_count = Label.new()
	_count.add_theme_color_override("font_color", UiTheme.DIM)
	top.add_child(_count)
	_search = LineEdit.new()
	_search.placeholder_text = "Search"
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.set_meta("ui_name", "Gallery_search")
	_search.text_changed.connect(func(_text: String) -> void: refresh())
	top.add_child(_search)
	var open_b := _button("Open file...", "Gallery_open_file", top)
	open_b.theme_type_variation = "DialogButton"
	open_b.pressed.connect(func() -> void: open_file_requested.emit())
	var new_b := _button("New drawing", "Gallery_new", top)
	new_b.theme_type_variation = "PrimaryButton"
	new_b.pressed.connect(func() -> void: new_requested.emit())
	var cross := _button("", "Gallery_close", top)
	cross.icon = UiTheme.icon("x")
	cross.theme_type_variation = "DialogButton"
	cross.pressed.connect(close)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(_scroll)
	_grid = GridContainer.new()
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", roundi(14 * ui_scale))
	_grid.add_theme_constant_override("v_separation", roundi(14 * ui_scale))
	_scroll.add_child(_grid)
	_scroll.resized.connect(_columns)
	UiTheme.place(self, panel, "page")
	refresh()


func _columns() -> void:
	var step := (CARD.x + 14.0) * ui_scale
	_grid.columns = maxi(2, int((_scroll.size.x - 10.0 * ui_scale) / step))


func refresh() -> void:
	for c in _grid.get_children():
		c.get_parent().remove_child(c)  # out now, freed later: the button pressed may be among them, still in its signal
		c.queue_free()
	var files: Array[String] = []
	var wanted := _search.text.strip_edges().to_lower()
	for f in DirAccess.get_files_at(folder):
		if Document.is_drawing(f) and (wanted == "" or wanted in f.get_basename().to_lower()):
			files.append(folder + "/" + f)
	files.sort_custom(func(a: String, b: String) -> bool:
		return FileAccess.get_modified_time(a) > FileAccess.get_modified_time(b))
	_count.text = str(files.size())
	_columns()
	for k in files.size():
		_card(files[k], k + 1)


func _card(path: String, n: int) -> void:
	var card := PanelContainer.new()
	var skin := StyleBoxFlat.new()
	skin.bg_color = UiTheme.DOCK.lightened(0.07 if UiTheme.dark else 0.7)
	skin.set_corner_radius_all(roundi(14 * ui_scale))
	skin.border_color = UiTheme.ACCENT if path == current else UiTheme.EDGE
	skin.set_border_width_all(maxi(1, roundi((3 if path == current else 1) * ui_scale)))
	skin.set_content_margin_all(roundi(8 * ui_scale))
	card.add_theme_stylebox_override("panel", skin)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_child(card)
	var box := VBoxContainer.new()
	card.add_child(box)
	var thumb := Button.new()  # the picture is the way in
	thumb.custom_minimum_size = Vector2(CARD.x - 16, CARD.y - 70) * ui_scale
	thumb.focus_mode = Control.FOCUS_NONE
	thumb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	thumb.expand_icon = true
	thumb.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	thumb.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	var back := StyleBoxFlat.new()
	back.bg_color = UiTheme.INSET
	back.set_corner_radius_all(roundi(8 * ui_scale))
	back.set_content_margin_all(roundi(8 * ui_scale))
	for state in ["normal", "hover", "pressed"]:
		thumb.add_theme_stylebox_override(state, back)
	for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color"]:
		thumb.add_theme_color_override(state, Color.WHITE)  # the picture's own colours
	thumb.add_theme_constant_override("icon_max_width", 0)
	var png := Document.thumbnail_of(path)
	if FileAccess.file_exists(png):
		thumb.icon = ImageTexture.create_from_image(Image.load_from_file(png))
	thumb.set_meta("ui_name", "Gallery_open_%d" % n)
	print("PENCARD %d %s" % [n, path.get_file()])  # for e2e.py: which drawing each card is
	thumb.pressed.connect(func() -> void:
		open_requested.emit(path)
		close())
	box.add_child(thumb)
	var row := HBoxContainer.new()
	box.add_child(row)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 0)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	var name := Label.new()
	name.text = path.get_file().get_basename()
	name.clip_text = true
	name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.add_child(name)
	var under := Label.new()
	under.theme_type_variation = "Caption"
	under.clip_text = true
	var said := "Open now" if path == current else _when(FileAccess.get_modified_time(path))
	under.text = said + (" · unsaved changes" if Drafts.has(path) else "")
	words.add_child(under)
	var more := _button("", "Gallery_more_%d" % n, row)
	more.icon = UiTheme.icon("ellipsis")
	more.theme_type_variation = "DialogButton"
	more.pressed.connect(func() -> void: _more(path))


func _more(path: String) -> void:
	var choices := ["Duplicate", "Rename..."]
	if path != current:  # the drawing open is not deleted from under itself
		choices.append("Delete...")
	PickPanel.ask(self, path.get_file().get_basename(), choices, -1, func(k: int) -> void:
		if choices[k] == "Duplicate":
			_duplicate(path)
			refresh()
		elif choices[k] == "Rename...":
			rename_requested.emit(path)
		else:
			_delete.call_deferred(path), true)


func _delete(path: String) -> void:
	PickPanel.ask(self, "Delete \"%s\"?\nIt cannot be undone." % path.get_file().get_basename(), ["Delete"], -1, func(_k: int) -> void:
		DirAccess.remove_absolute(path)
		Drafts.drop(path)
		DirAccess.remove_absolute(path.get_basename() + ".png")
		deleted.emit(path)
		refresh())


## "Today, 11:04", "Yesterday" or the date, in local time.
static func _when(unix: int) -> String:
	var shift := int(Time.get_time_zone_from_system()["bias"]) * 60
	@warning_ignore("integer_division")
	var days := (int(Time.get_unix_time_from_system()) + shift) / 86400 - (unix + shift) / 86400
	var at := Time.get_datetime_dict_from_unix_time(unix + shift)
	if days == 0:
		return "Today, %02d:%02d" % [at["hour"], at["minute"]]
	if days == 1:
		return "Yesterday"
	var months := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	var year := " %d" % at["year"] if at["year"] != Time.get_date_dict_from_system()["year"] else ""
	return "%d %s%s" % [at["day"], months[at["month"] - 1], year]


static func _duplicate(path: String) -> void:
	var base := path.get_basename() + " copy"
	var ext := path.get_extension()
	var to := base + "." + ext
	var k := 2
	while FileAccess.file_exists(to):
		to = "%s %d.%s" % [base, k, ext]
		k += 1
	DirAccess.copy_absolute(path, to)
	if FileAccess.file_exists(path.get_basename() + ".png"):
		DirAccess.copy_absolute(path.get_basename() + ".png", to.get_basename() + ".png")


func _button(text: String, ui_name: String, box: Control) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(40, 40) * ui_scale
	b.set_meta("ui_name", ui_name)
	box.add_child(b)
	return b


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(_e: InputEvent) -> void:
	accept_event()
