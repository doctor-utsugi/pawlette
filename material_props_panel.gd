class_name MaterialPropsPanel
extends Control

## CSP's Material Property dialog: a material's name, favourite, tags and folder, and for a picture
## how it pastes (sizing, tiling, toning), or its use as a brush tip or paper texture. Done keeps
## the changes (renaming or moving the file with Materials.relocate).

signal done(entry: Dictionary)  # the material as it is after the changes ({} if deleted)
signal use_as(entry: Dictionary, what: String)  # "tip" or "paper"
signal picture_requested(entry: Dictionary, shown: TextureRect)  # a thumbnail from a file
signal closed

var entry: Dictionary
var category := ""
var _info: Dictionary
var _name: LineEdit
var _folder := ""
var _tags_box: HFlowContainer
var _scale := 1.0


func open(of: Dictionary, cat: String, ui_scale: float) -> void:
	entry = of
	category = cat
	_scale = ui_scale
	_info = Materials.info(entry).duplicate(true)
	_folder = Materials.folder_of(entry) if entry["path"] != "" else cat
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
	var scroll := ScrollContainer.new()
	scroll.scroll_hint_mode = ScrollContainer.SCROLL_HINT_MODE_ALL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(minf(560 * ui_scale, size.x - 32), minf(size.y - 64, 760 * ui_scale))
	panel.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	var title := Label.new()
	title.text = "Material properties"
	title.theme_type_variation = "Heading"
	box.add_child(title)
	var top := HBoxContainer.new()
	box.add_child(top)
	var pic := TextureRect.new()
	pic.texture = Materials.thumbnail(entry, cat)
	pic.custom_minimum_size = Vector2(96, 96) * ui_scale
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	top.add_child(pic)
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(side)
	_name = LineEdit.new()
	_name.text = entry["name"]
	_name.editable = entry["path"] != ""
	_name.visible = _name.editable  # a built-in one keeps its name: shown as a heading instead
	_name.set_meta("ui_name", "MatProp_name")
	side.add_child(_name)
	if not _name.editable:
		var fixed := Label.new()
		fixed.text = entry["name"]
		side.add_child(fixed)
	var kind := Label.new()
	kind.text = (Materials.kind_tag(entry["path"]) if entry["path"] != "" else "Built in") + (", in " + _folder.capitalize())
	kind.theme_type_variation = "Caption"
	side.add_child(kind)
	if entry["path"] != "":
		var from_file := _chip("Picture from a file", "image-plus", side, "MatProp_picture")
		from_file.toggle_mode = false
		from_file.pressed.connect(func() -> void: picture_requested.emit(entry, pic))
	var fav := _chip("Favourite", "heart", side, "MatProp_fav")
	fav.button_pressed = _info["fav"]
	fav.toggled.connect(func(on: bool) -> void: _info["fav"] = on)

	_caption("TAGS", box)
	_tags_box = HFlowContainer.new()
	box.add_child(_tags_box)
	_fill_tags()
	var add_row := HBoxContainer.new()
	box.add_child(add_row)
	var new_tag := LineEdit.new()
	new_tag.placeholder_text = "New tag..."
	new_tag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	new_tag.set_meta("ui_name", "MatProp_new_tag")
	add_row.add_child(new_tag)
	var add := func() -> void:
		var t := new_tag.text.strip_edges()
		if t != "" and t not in _info["tags"]:
			_info["tags"].append(t)
		new_tag.text = ""
		_fill_tags()
	new_tag.text_submitted.connect(func(_t: String) -> void: add.call())
	var plus := _chip("Add", "plus", add_row, "MatProp_add_tag")
	plus.toggle_mode = false
	plus.pressed.connect(add)

	if entry["path"] != "":
		_caption("FOLDER", box)
		var folders := HFlowContainer.new()
		box.add_child(folders)
		var group := ButtonGroup.new()
		var places: Array = ["3d"] if cat == "3d" else ["brushes"] if cat == "brushes" else ["images", "patterns"] + Materials.folders()
		for f: String in places:
			var b := _chip(f.capitalize(), "folder", folders, "MatProp_folder_" + f.replace(" ", "_"))
			b.button_group = group
			b.button_pressed = f == _folder
			b.pressed.connect(func() -> void: _folder = f)

	if cat in ["images", "patterns"] or cat not in Materials.CATEGORIES:  # pictures (a folder of the user's own holds pictures)
		_caption("WHEN PASTED", box)
		var sizes := HFlowContainer.new()
		box.add_child(sizes)
		var sg := ButtonGroup.new()
		for m in [["adjust", "Adjust after pasting", "move"], ["cover", "Cover the area", "expand"], ["fit", "Fit inside", "shrink"], ["as_is", "As it is", "square"]]:
			var b := _chip(m[1], m[2], sizes, "MatProp_paste_" + m[0])
			b.button_group = sg
			b.button_pressed = _info["paste"] == m[0]
			b.pressed.connect(func() -> void: _info["paste"] = m[0])
		var flags := HFlowContainer.new()
		box.add_child(flags)
		var tile := _chip("Tile it (repeat over the area)", "grid-3x3", flags, "MatProp_tile")
		tile.button_pressed = _info["tile"] or cat == "patterns"
		tile.disabled = cat == "patterns"  # a pattern always tiles
		tile.toggled.connect(func(on: bool) -> void: _info["tile"] = on)
		var tone := _chip("As tone (halftone dots)", "blend", flags, "MatProp_tone")
		tone.button_pressed = _info["tone"]
		tone.toggled.connect(func(on: bool) -> void: _info["tone"] = on)
		_caption("USE FOR BRUSHES", box)
		var uses := HFlowContainer.new()
		box.add_child(uses)
		for u in [["tip", "Add as a brush tip", "brush"], ["paper", "Add as a paper texture", "layers"]]:
			var b := _chip(u[1], u[2], uses, "MatProp_use_" + u[0])
			b.toggle_mode = false
			b.pressed.connect(func() -> void: use_as.emit(entry, u[0]))

	var row := HBoxContainer.new()
	box.add_child(row)
	if entry["path"] != "":
		var del := _chip("Delete", "trash-2", row, "MatProp_delete")
		del.toggle_mode = false
		del.pressed.connect(func() -> void:
			Materials.remove(entry)
			done.emit({})
			close())
	var cancel := _chip("Cancel", "x", row, "MatProp_cancel")
	cancel.toggle_mode = false
	cancel.pressed.connect(close)
	var ok := _chip("Done", "check", row, "MatProp_ok")
	ok.toggle_mode = false
	ok.pressed.connect(_ok)
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel)


func _fill_tags() -> void:
	for c in _tags_box.get_children():
		_tags_box.remove_child(c)
		c.queue_free()
	var all: Array = Materials.all_tags()
	for t in _info["tags"]:
		if t not in all:
			all.append(t)
	if all.is_empty():
		var none := Label.new()
		none.text = "No tags yet: type one below"
		none.theme_type_variation = "Caption"
		_tags_box.add_child(none)
	for t: String in all:
		var b := _chip(t, "tag", _tags_box, "MatProp_tag_" + t.replace(" ", "_"))
		b.button_pressed = t in _info["tags"]
		b.toggled.connect(func(on: bool) -> void:
			if on and t not in _info["tags"]:
				_info["tags"].append(t)
			elif not on:
				_info["tags"].erase(t))


func _ok() -> void:
	var now := entry
	if entry["path"] != "" and (_name.text.strip_edges() != entry["name"] or _folder != Materials.folder_of(entry)):
		var moved := Materials.relocate(entry, _folder, _name.text)
		if not moved.is_empty():
			now = moved
	Materials.set_info(now, _info)
	done.emit(now)
	close()


func _chip(text: String, icon_name: String, parent: Control, ui_name: String) -> Button:
	var b := Button.new()
	b.text = text
	b.icon = UiTheme.icon(icon_name)
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = 40 * _scale
	b.set_meta("ui_name", ui_name)
	parent.add_child(b)
	return b


func _caption(text: String, parent: Control) -> void:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "Caption"
	parent.add_child(l)


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(_e: InputEvent) -> void:
	accept_event()
