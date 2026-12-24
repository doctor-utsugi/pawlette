class_name SaveInPanel
extends Control

## Save in...: the drawing's name and the gallery place (or a folder just inside one)
## it is written to, as a .can; the drawing open goes on from there. Export uses it too
## (`ext` its format, `anywhere`: a folder outside the gallery may be picked).

signal chosen(dir: String, title: String)
signal add_place_requested
signal other_requested
signal closed

var current := ""  # the drawing's file now: saving over it is no clash
var ext := Document.EXT
var heading := "Save in..."
var action := "Save"
var anywhere := false
var _field: LineEdit
var _note: Label
var _dir := ""
var _names := {}  # folder -> the name its row shows


## places: [{"path", "name"}], the gallery's; `at`: the folder picked to begin with.
func open(title: String, places: Array, at: String, ui_scale: float, can_add: bool) -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var panel := PanelContainer.new()
	add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 460 * ui_scale
	box.add_theme_constant_override("separation", roundi(10 * ui_scale))
	panel.add_child(box)
	var head := Label.new()
	head.text = heading
	head.theme_type_variation = "Heading"
	box.add_child(head)
	var name_label := Label.new()
	name_label.text = "Name"
	box.add_child(name_label)
	_field = LineEdit.new()
	_field.text = title
	_field.set_meta("ui_name", "Save_in_name")
	_field.text_submitted.connect(func(_t: String) -> void: _ok())
	_field.text_changed.connect(func(_t: String) -> void: _say(""))
	box.add_child(_field)
	var place_label := Label.new()
	place_label.text = "Place"
	box.add_child(place_label)
	var scroll := ScrollContainer.new()
	scroll.scroll_hint_mode = ScrollContainer.SCROLL_HINT_MODE_ALL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = minf(320.0 * ui_scale, size.y - 380.0 * ui_scale)
	scroll.set_meta("scroll_list", true)
	box.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var group := ButtonGroup.new()
	var rows: Array = []  # [path, label, depth]
	for p: Dictionary in places:
		rows.append([p["path"], p["name"], 0])
		if not p.get("own", false):
			var subs := Array(DirAccess.get_directories_at(p["path"])).filter(func(d: String) -> bool: return not d.begins_with("."))
			subs.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
			for d: String in subs:
				rows.append([String(p["path"]).path_join(d), d, 1])
	var known := rows.any(func(r: Array) -> bool: return r[0] == at)
	if not known and anywhere and at != "" and DirAccess.dir_exists_absolute(at):
		rows.push_front([at, at.get_file(), 0])  # a folder picked outside the gallery
		known = true
	_dir = at if known else String(places[0]["path"])
	for r: Array in rows:
		_names[r[0]] = r[1]
		var b := Button.new()
		b.text = ("      " if r[2] == 1 else "") + String(r[1])
		b.icon = UiTheme.icon("smartphone" if r[0] == places[0]["path"] else "folder")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size.y = 44 * ui_scale
		b.tooltip_text = r[0]
		b.set_meta("ui_name", "Save_in_" + String(r[1]).replace(" ", "_"))
		b.set_pressed_no_signal(r[0] == _dir)
		b.pressed.connect(func() -> void:
			_dir = r[0]
			_say(""))
		list.add_child(b)
	if anywhere:
		var other := Button.new()
		other.text = "Other folder..."
		other.icon = UiTheme.icon("folder-open")
		other.alignment = HORIZONTAL_ALIGNMENT_LEFT
		other.focus_mode = Control.FOCUS_NONE
		other.theme_type_variation = "DialogButton"
		other.set_meta("ui_name", "Save_in_other")
		other.pressed.connect(func() -> void: other_requested.emit())
		box.add_child(other)
	elif can_add:
		var add := Button.new()
		add.text = "Add folder..."
		add.icon = UiTheme.icon("folder-plus")
		add.alignment = HORIZONTAL_ALIGNMENT_LEFT
		add.focus_mode = Control.FOCUS_NONE
		add.theme_type_variation = "DialogButton"
		add.set_meta("ui_name", "Save_in_add_place")
		add.pressed.connect(func() -> void: add_place_requested.emit())
		box.add_child(add)
	_note = Label.new()
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.theme_type_variation = "Caption"
	box.add_child(_note)
	_say("")
	var row := HBoxContainer.new()
	box.add_child(row)
	for pair in [["Cancel", close, "Save_in_cancel", "x"], [action, _ok, "Save_in_ok", "save" if ext == Document.EXT else "share"]]:
		var b := Button.new()
		b.text = pair[0]
		b.icon = UiTheme.icon(pair[3])
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.set_meta("ui_name", pair[2])
		if pair[0] == action:
			b.theme_type_variation = "PrimaryButton"
			_ok_button = b
		b.pressed.connect(pair[1])
		row.add_child(b)
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel, "dialog")
	_field.grab_focus()
	_field.select_all()


var _ok_button: Button
var _replace := ""  # an export's file already there that the user was asked about: pressed again, it is written over


func _target() -> String:
	return _dir.path_join(_field.text.strip_edges().validate_filename() + "." + ext)


func _ok() -> void:
	var title := _field.text.strip_edges()
	if title == "":
		return
	var to := _target()
	if to != current and FileAccess.file_exists(to) and ext != Document.EXT and _replace != to:
		_replace = to
		_say("There is already a file called \"%s\" there. Replace it?" % to.get_file(), UiTheme.DANGER)
		_ok_button.text = "Replace"
		return
	if to != current and FileAccess.file_exists(to) and ext == Document.EXT:
		_say("There is already a %s called \"%s\" there." % ["drawing" if ext == Document.EXT else "file", _target().get_file()], UiTheme.DANGER)
		return
	chosen.emit(_dir, title)
	close()


## Says what will be written, or why it cannot be.
func _say(words: String, color := Color.TRANSPARENT) -> void:
	if words == "" and _ok_button and _replace != "":
		_replace = ""  # the name or the folder changed: asked again if that one is there too
		_ok_button.text = action
	if words == "" and _field and ext != Document.EXT:
		words = "Exported as %s, in %s." % [_target().get_file(), _names.get(_dir, _dir)]
	elif words == "" and _field:
		words = "Saved as %s, Pawlette's own file, with its picture beside it. To hand it to another app, use Export." % _target().get_file()
	_note.text = words
	if color.a > 0.0:
		_note.add_theme_color_override("font_color", color)
	else:
		_note.remove_theme_color_override("font_color")


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(_e: InputEvent) -> void:
	accept_event()
