class_name FolderPicker
extends Control

## A folder chosen inside the app, for Android: the system's picker hands
## over a content:// tree that the sync's plain file access cannot walk, and
## with all-files access granted (the sync asks for it) the storage's own
## folders can be used as they are. Walks down from the storage's root,
## back up, makes a new folder, and takes the one showing.

signal chosen(path: String)
signal closed

var root := ""
var at := ""
var _path_label: Label
var _list: VBoxContainer
var _new_name: LineEdit
var _scale := 1.0
var _place_name: LineEdit  # adding a gallery place: what it is called
var _default: CheckBox  # and whether new drawings go there
var place_name: String:
	get:
		return _place_name.text.strip_edges() if _place_name and _place_name.text.strip_edges() != "" else at.get_file()
var make_default: bool:
	get:
		return _default != null and _default.button_pressed


## `for_place`: the gallery's Add folder, which also asks for its name in Places.
func open(start: String, ui_scale: float, heading := "Sync folder", for_place := false) -> void:
	_scale = ui_scale
	root = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).get_base_dir()  # /storage/emulated/0 on a phone
	at = start if start.begins_with(root) and DirAccess.dir_exists_absolute(start) else root
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 520 * ui_scale
	panel.add_child(box)
	var title := Label.new()
	title.text = heading
	title.theme_type_variation = "Heading"
	box.add_child(title)
	var head := HBoxContainer.new()
	box.add_child(head)
	var up := Button.new()
	up.icon = UiTheme.icon("arrow-up")
	up.tooltip_text = "The folder above"
	up.focus_mode = Control.FOCUS_NONE
	up.custom_minimum_size = Vector2(44, 44) * ui_scale
	up.set_meta("ui_name", "Folder_up")
	up.pressed.connect(func() -> void:
		if at != root:
			_show(at.get_base_dir()))
	head.add_child(up)
	_path_label = Label.new()
	_path_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_path_label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_path_label.theme_type_variation = "Caption"
	head.add_child(_path_label)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = minf(460.0 * ui_scale, size.y - 300.0 * ui_scale)
	scroll.set_meta("scroll_list", true)
	box.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	var make := HBoxContainer.new()
	box.add_child(make)
	_new_name = LineEdit.new()
	_new_name.placeholder_text = "New folder here"
	_new_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_new_name.set_meta("ui_name", "Folder_new_name")
	make.add_child(_new_name)
	var make_b := Button.new()
	make_b.icon = UiTheme.icon("folder-plus")
	make_b.text = "Make"
	make_b.focus_mode = Control.FOCUS_NONE
	make_b.set_meta("ui_name", "Folder_make")
	make_b.pressed.connect(func() -> void:
		var name := _new_name.text.strip_edges().validate_filename()
		if name == "":
			return
		var made := at.path_join(name)
		if DirAccess.make_dir_recursive_absolute(made) == OK:
			_new_name.text = ""
			_show(made))
	make.add_child(make_b)
	if for_place:
		var name_row := HBoxContainer.new()
		box.add_child(name_row)
		var name_label := Label.new()
		name_label.text = "Name in Places"
		name_row.add_child(name_label)
		_place_name = LineEdit.new()
		_place_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_place_name.set_meta("ui_name", "Folder_place_name")
		name_row.add_child(_place_name)
		_default = CheckBox.new()
		_default.text = "Save new drawings here"
		_default.focus_mode = Control.FOCUS_NONE
		_default.set_meta("ui_name", "Folder_place_default")
		box.add_child(_default)
	var row := HBoxContainer.new()
	box.add_child(row)
	var use := Button.new()
	use.text = "Add this folder" if for_place else "Use this folder"
	use.icon = UiTheme.icon("check")
	use.focus_mode = Control.FOCUS_NONE
	use.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	use.set_meta("ui_name", "Folder_use")
	use.pressed.connect(func() -> void:
		chosen.emit(at)
		close())
	row.add_child(use)
	var cancel := Button.new()
	cancel.text = "Cancel"
	cancel.icon = UiTheme.icon("x")
	cancel.focus_mode = Control.FOCUS_NONE
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.set_meta("ui_name", "Folder_cancel")
	cancel.pressed.connect(close)
	row.add_child(cancel)
	_show(at)
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel, "page")


func _show(path: String) -> void:
	at = path
	if _place_name:
		_place_name.placeholder_text = path.get_file() if path != root else "Storage"
	_path_label.text = path.replace(root, "Storage") if path != root else "Storage"
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	var dirs := Array(DirAccess.get_directories_at(path))
	dirs = dirs.filter(func(d: String) -> bool: return not d.begins_with("."))
	dirs.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	if dirs.is_empty():
		var none := Label.new()
		none.text = "No folders in here" if DirAccess.dir_exists_absolute(path) else "This folder cannot be read: allow Pawlette access to all files"
		none.theme_type_variation = "Caption"
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_list.add_child(none)
	for d: String in dirs:
		var b := Button.new()
		b.text = d
		b.icon = UiTheme.icon("folder")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size.y = 40 * _scale
		b.set_meta("ui_name", "Folder_" + d.replace(" ", "_"))
		b.pressed.connect(_show.bind(path.path_join(d)))
		_list.add_child(b)


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(_e: InputEvent) -> void:
	accept_event()
