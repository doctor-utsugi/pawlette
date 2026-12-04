class_name GalleryPanel
extends Control

## The drawings, newest first, as cards with their thumbnails: open one,
## duplicate, rename or delete it (delete asks for a second tap), or start
## a new one.

signal open_requested(path: String)
signal new_requested
signal rename_requested(path: String)
signal closed
signal deleted(path: String)

var folder := ""
var current := ""  # the drawing open, marked
var ui_scale := 1.0
var _grid: GridContainer


func open(drawings: String, open_now: String, scale: float) -> void:
	folder = drawings
	current = open_now
	ui_scale = scale
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = UiTheme.PANEL
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var box := VBoxContainer.new()
	box.position = Vector2(20, 60) * ui_scale
	box.size = size - Vector2(40, 80) * ui_scale
	add_child(box)
	var top := HBoxContainer.new()
	box.add_child(top)
	var title := Label.new()
	title.text = "Drawings"
	title.theme_type_variation = "Heading"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	for pair in [["New", func() -> void: new_requested.emit(), "Gallery_new"], ["Close", close, "Gallery_close"]]:
		var b := _button(pair[0], pair[2])
		b.pressed.connect(pair[1])
		top.add_child(b)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_grid = GridContainer.new()
	_grid.columns = maxi(2, int(box.size.x / (230 * ui_scale)))
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_grid)
	refresh()


func refresh() -> void:
	for c in _grid.get_children():
		c.get_parent().remove_child(c)  # out now, freed later: the button pressed may be among them, still in its signal
		c.queue_free()
	var files: Array[String] = []
	for f in DirAccess.get_files_at(folder):
		if Document.is_drawing(f):
			files.append(folder + "/" + f)
	files.sort_custom(func(a: String, b: String) -> bool:
		return FileAccess.get_modified_time(a) > FileAccess.get_modified_time(b))
	for k in files.size():
		_card(files[k], k + 1)


func _card(path: String, n: int) -> void:
	var card := PanelContainer.new()
	_grid.add_child(card)
	var box := VBoxContainer.new()
	card.add_child(box)
	var thumb := TextureRect.new()
	thumb.custom_minimum_size = Vector2(200, 240) * ui_scale
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var png := path.get_basename() + ".png"
	if FileAccess.file_exists(png):
		thumb.texture = ImageTexture.create_from_image(Image.load_from_file(png))
	box.add_child(thumb)
	var name := Label.new()
	name.text = ("> " if path == current else "") + path.get_file().get_basename()
	name.clip_text = true
	name.custom_minimum_size.x = 200 * ui_scale
	box.add_child(name)
	var row := HBoxContainer.new()
	box.add_child(row)
	var open_b := _button("Open", "Gallery_open_%d" % n)
	print("PENCARD %d %s" % [n, path.get_file()])  # for e2e.py: which drawing each card is
	open_b.pressed.connect(func() -> void:
		open_requested.emit(path)
		close())
	row.add_child(open_b)
	var copy_b := _button("Copy", "Gallery_copy_%d" % n)
	copy_b.pressed.connect(func() -> void:
		_duplicate(path)
		refresh())
	row.add_child(copy_b)
	var rename_b := _button("Name", "Gallery_rename_%d" % n)
	rename_b.pressed.connect(func() -> void: rename_requested.emit(path))
	row.add_child(rename_b)
	var delete_b := _button("Del", "Gallery_delete_%d" % n)
	delete_b.disabled = path == current  # the drawing open is not deleted from under itself
	delete_b.pressed.connect(func() -> void:
		if delete_b.text != "Sure?":
			delete_b.text = "Sure?"
			return
		DirAccess.remove_absolute(path)
		Drafts.drop(path)
		DirAccess.remove_absolute(path.get_basename() + ".png")
		deleted.emit(path)
		refresh())
	row.add_child(delete_b)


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


func _button(text: String, ui_name: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.set_meta("ui_name", ui_name)
	return b


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(_e: InputEvent) -> void:
	accept_event()
