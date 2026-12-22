class_name GalleryPanel
extends Control

## The drawings, newest first, as cards: a tap on one opens it, its "..." duplicates,
## renames or deletes it. A window on a desktop, the work area on a tablet.
## Beside them the Places: the app's own drawings and the folders the user added
## (one a sync app carries to other devices, say), each with its subfolders and every
## file Pawlette opens.

signal open_requested(path: String)
signal open_path_requested(path: String)  # not a drawing: opened as a new one
signal new_requested
signal open_file_requested
signal rename_requested(path: String)
signal add_place_requested
signal closed
signal deleted(path: String)

const CARD := Vector2(210, 250)  # dp
const PICTURES := ["png", "jpg", "jpeg", "webp"]
const SHOWN := ["can", "dgc", "psd", "clip", "ora", "png", "jpg", "jpeg", "webp"]
const BIG_PICTURE := 60 * 1024 * 1024  # past this a picture's card shows no preview

var own := ""  # the app's own drawings
var folder := ""  # the folder showing
var current := ""  # the drawing open, marked
var ui_scale := 1.0
var settings: Settings
var _grid: GridContainer
var _scroll: ScrollContainer
var _search: LineEdit
var _count: Label
var _crumbs: HBoxContainer
var _places_box: VBoxContainer
var _note: VBoxContainer
var _synced_at := {}
var _thumb_queue: Array = []  # [face, path] waiting for a worker
var _thumb_jobs: Array[Dictionary] = []
var _card_queue: Array = []  # [path, n]: big folders build a few cards per frame


func open(drawings: String, open_now: String, scale: float, s: Settings) -> void:
	own = drawings
	current = open_now
	ui_scale = scale
	settings = s
	var last: String = settings.get_value("files", "gallery_at")
	folder = last if places_on() and last != "" and _root_of(last) != "" and DirAccess.dir_exists_absolute(last) else own
	DavSync.events().finished.connect(_on_dav_sync)
	DavSync.events().progress.connect(_on_dav_progress)
	_sync_if_server.call_deferred(_root_of(folder))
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
	_crumbs = HBoxContainer.new()
	_crumbs.add_theme_constant_override("separation", roundi(2 * ui_scale))
	top.add_child(_crumbs)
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
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", roundi(14 * ui_scale))
	box.add_child(body)
	if places_on():
		var side := PanelContainer.new()
		var skin := StyleBoxFlat.new()
		skin.bg_color = UiTheme.DOCK
		skin.border_color = UiTheme.EDGE
		skin.set_border_width_all(maxi(1, roundi(ui_scale)))
		skin.set_corner_radius_all(roundi(14 * ui_scale))
		skin.set_content_margin_all(roundi(10 * ui_scale))
		side.add_theme_stylebox_override("panel", skin)
		side.custom_minimum_size.x = minf(270.0 * ui_scale, size.x * 0.34)
		body.add_child(side)
		var side_scroll := ScrollContainer.new()
		side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		side.add_child(side_scroll)
		_places_box = VBoxContainer.new()
		_places_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_places_box.add_theme_constant_override("separation", roundi(6 * ui_scale))
		side_scroll.add_child(_places_box)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(column)
	_note = VBoxContainer.new()
	column.add_child(_note)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_scroll)
	_grid = GridContainer.new()
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", roundi(14 * ui_scale))
	_grid.add_theme_constant_override("v_separation", roundi(14 * ui_scale))
	_scroll.add_child(_grid)
	_scroll.resized.connect(_columns)
	UiTheme.place(self, panel, "page")
	go(folder)


## Places need the shared storage, which the Google Play version has none of.
static func places_on() -> bool:
	return not OS.has_feature("play")


## The app's own drawings first, then the folders added: [{"path", "name", "own"?}].
func places() -> Array:
	var out: Array = [{"path": own, "name": "In Pawlette", "own": true}]
	if places_on():
		for p: Dictionary in settings.get_value("files", "places"):
			out.append(p)
	return out


func _root_of(path: String) -> String:
	for p: Dictionary in places():
		if path == p["path"] or path.begins_with(String(p["path"]).trim_suffix("/") + "/"):
			return p["path"]
	return ""


func _place_named(root: String) -> Dictionary:
	for p: Dictionary in places():
		if p["path"] == root:
			return p
	return {}


## Shows `path`, a place or a folder inside one.
func go(path: String) -> void:
	folder = path if _root_of(path) != "" else own
	_sync_if_server(_root_of(folder))
	if places_on():
		settings.set_value("files", "gallery_at", "" if folder == own else folder)
		_fill_places()
	_search.text = ""
	_fill_crumbs()
	refresh()
	_scroll.scroll_vertical = 0


## Entering a WebDAV place syncs it, at most once a minute.
func _sync_if_server(root: String) -> void:
	var p := _place_named(root)
	if not DavSync.is_dav(p) or DavSync.running(p["dav"]["id"]):
		return
	if int(Time.get_unix_time_from_system()) - int(_synced_at.get(root, 0)) < 60:
		return
	_synced_at[root] = int(Time.get_unix_time_from_system())
	DavSync.run(p)


func _on_dav_sync(_id: String) -> void:
	if not is_inside_tree():
		return
	_fill_places()
	var p := _place_named(_root_of(folder))
	if DavSync.is_dav(p) and not DavSync.running(p["dav"]["id"]):
		refresh()


func _on_dav_progress(id: String) -> void:
	var p := _place_named(_root_of(folder))
	if is_inside_tree() and DavSync.is_dav(p) and p["dav"]["id"] == id and _grid.get_child_count() < 200:
		refresh()  # a big folder waits for the end of the sync


func _fill_places() -> void:
	for c in _places_box.get_children():
		_places_box.remove_child(c)
		c.queue_free()
	var head := Label.new()
	head.text = "PLACES"
	head.theme_type_variation = "Caption"
	_places_box.add_child(head)
	var root := _root_of(folder)
	for p: Dictionary in places():
		var path: String = p["path"]
		var is_own: bool = p.get("own", false)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", roundi(4 * ui_scale))
		_places_box.add_child(row)
		var b := Button.new()
		var is_dav := DavSync.is_dav(p)
		b.text = "%s\n%s" % [p["name"], "This device" if is_own else DavSync.status_line(p) if is_dav else _short(path)]
		b.icon = UiTheme.icon("smartphone" if is_own else "cloud" if is_dav else "folder")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.clip_text = true
		b.focus_mode = Control.FOCUS_NONE
		b.toggle_mode = true
		b.set_pressed_no_signal(path == root)
		b.theme_type_variation = "PrimaryButton" if path == root else "DialogButton"
		b.custom_minimum_size.y = 56 * ui_scale
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = path
		b.set_meta("ui_name", "Gallery_place_" + String(p["name"]).replace(" ", "_"))
		b.pressed.connect(go.bind(path))
		row.add_child(b)
		var more := _button("", "Gallery_place_more_" + String(p["name"]).replace(" ", "_"), row)
		more.icon = UiTheme.icon("ellipsis")
		more.theme_type_variation = "DialogButton"
		more.custom_minimum_size.y = 56 * ui_scale
		more.pressed.connect(_place_menu.bind(p))
	var add := _button("Add folder...", "Gallery_add_place", _places_box)
	add.icon = UiTheme.icon("folder-plus")
	add.alignment = HORIZONTAL_ALIGNMENT_LEFT
	add.theme_type_variation = "DialogButton"
	add.custom_minimum_size.y = 48 * ui_scale
	add.pressed.connect(func() -> void: add_place_requested.emit())


## The last two folders of a path: enough to tell places apart.
static func _short(path: String) -> String:
	var parts := path.trim_suffix("/").split("/", false)
	return "/" + "/".join(parts.slice(maxi(0, parts.size() - 2)))


func _place_menu(p: Dictionary) -> void:
	var path: String = p["path"]
	var is_own: bool = p.get("own", false)
	var is_dav := DavSync.is_dav(p)
	var choices := ["Save new drawings here"]
	if is_dav:
		choices.append("Sync now")
	if not is_own:
		choices.append_array(["Rename...", "Remove from Places"])
	PickPanel.ask(self, p["name"], choices, -1, func(k: int) -> void:
		if choices[k] == "Save new drawings here":
			settings.set_value("files", "save_place", "" if is_own else path)
			_fill_places()
		elif choices[k] == "Sync now":
			DavSync.run(p)
		elif choices[k] == "Rename...":
			var ask := RenamePanel.new()
			add_child(ask)
			ask.name_chosen.connect(func(title: String) -> void:
				_edit_places(func(list: Array) -> void:
					for q: Dictionary in list:
						if q["path"] == path:
							q["name"] = title.strip_edges())
				go(folder))
			ask.open(p["name"], ui_scale, "Name in Places")
		else:
			var words := "Take \"%s\" off Places?\nIts files stay where they are." % p["name"]
			PickPanel.ask(self, words, ["Remove"], -1, func(_k: int) -> void:
				_edit_places(func(list: Array) -> void:
					for i in range(list.size() - 1, -1, -1):
						if list[i]["path"] == path:
							list.remove_at(i))
				if is_dav:
					DavSync.drop_copy(p["dav"]["id"])
				if settings.get_value("files", "save_place") == path:
					settings.set_value("files", "save_place", "")
				go(folder if _root_of(folder) != "" else own), true), true)


func _edit_places(change: Callable) -> void:
	var list: Array = settings.get_value("files", "places").duplicate(true)
	change.call(list)
	settings.set_value("files", "places", list)


## The place's name, then each folder down to the one showing; all but the last go back up.
func _fill_crumbs() -> void:
	for c in _crumbs.get_children():
		_crumbs.remove_child(c)
		c.queue_free()
	var root := _root_of(folder)
	var steps := [[root, "Drawings" if not places_on() else _place_named(root).get("name", "")]]
	var at := root
	for part in folder.trim_prefix(root).split("/", false):
		at = at.path_join(part)
		steps.append([at, part])
	for k in steps.size():
		if k > 0:
			var sep := Label.new()
			sep.text = "›"
			sep.add_theme_color_override("font_color", UiTheme.DIM)
			_crumbs.add_child(sep)
		if k == steps.size() - 1:
			var title := Label.new()
			title.text = steps[k][1]
			title.theme_type_variation = "Heading"
			_crumbs.add_child(title)
		else:
			var b := _button(steps[k][1], "Gallery_up_%d" % k, _crumbs)
			b.flat = true
			b.pressed.connect(go.bind(steps[k][0]))


func _columns() -> void:
	var step := (CARD.x + 14.0) * ui_scale
	_grid.columns = maxi(2, int((_scroll.size.x - 10.0 * ui_scale) / step))


func refresh() -> void:
	_thumb_queue.clear()
	_card_queue.clear()
	for c in _grid.get_children():
		c.get_parent().remove_child(c)  # out now, freed later: the button pressed may be among them, still in its signal
		c.queue_free()
	for c in _note.get_children():
		_note.remove_child(c)
		c.queue_free()
	var wanted := _search.text.strip_edges().to_lower()
	var mine := folder == own
	if not mine and DirAccess.open(folder) == null:
		_unreadable()
		_count.text = ""
		return
	var dirs: Array[String] = []
	if not mine:
		for d in DirAccess.get_directories_at(folder):
			if not d.begins_with(".") and (wanted == "" or wanted in d.to_lower()):
				dirs.append(folder.path_join(d))
		dirs.sort_custom(func(a: String, b: String) -> bool: return a.get_file().naturalnocasecmp_to(b.get_file()) < 0)
	var names := DirAccess.get_files_at(folder)
	var stems := {}  # a drawing's picture beside it is not a card of its own
	for f in names:
		if Document.is_drawing(f):
			stems[f.get_basename()] = true
	var files: Array[String] = []
	for f in names:
		var ext := f.get_extension().to_lower()
		var shown := Document.is_drawing(f) if mine else (ext in SHOWN and not f.begins_with(".") and not (ext == "png" and stems.has(f.get_basename())))
		if shown and (wanted == "" or wanted in f.get_basename().to_lower()):
			files.append(folder.path_join(f))
	var stamps := {}  # read once: Android's get_modified_time is slow, and the sort asks n·log n times
	for f in files:
		stamps[f] = FileAccess.get_modified_time(f)
	files.sort_custom(func(a: String, b: String) -> bool: return stamps[a] > stamps[b])
	_count.text = str(files.size()) if dirs.is_empty() else "%d folder%s · %d file%s" % [dirs.size(), "" if dirs.size() == 1 else "s", files.size(), "" if files.size() == 1 else "s"]
	_columns()
	for d in dirs:
		_folder_card(d)
	for k in files.size():
		_card_queue.append([files[k], k + 1])
	if dirs.is_empty() and files.is_empty() and wanted == "" and not mine:
		var none := Label.new()
		var p := _place_named(_root_of(folder))
		none.text = "Syncing" if DavSync.is_dav(p) and DavSync.running(p["dav"]["id"]) else "No drawings"
		none.add_theme_color_override("font_color", UiTheme.DIM)
		_note.add_child(none)


## A folder that cannot be listed: on Android, Pawlette without access to all files.
func _unreadable() -> void:
	var says := Label.new()
	says.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	says.text = "Pawlette cannot read this folder." + (" It needs access to all files." if OS.get_name() == "Android" else " It may have been moved or deleted.")
	_note.add_child(says)
	if OS.get_name() == "Android":
		var allow := _button("Allow access", "Gallery_allow", _note)
		allow.theme_type_variation = "PrimaryButton"
		allow.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		allow.pressed.connect(func() -> void: OS.request_permission("android.permission.MANAGE_EXTERNAL_STORAGE"))


func _skin(marked: bool) -> StyleBoxFlat:
	var skin := StyleBoxFlat.new()
	skin.bg_color = UiTheme.DOCK.lightened(0.07 if UiTheme.dark else 0.7)
	skin.set_corner_radius_all(roundi(14 * ui_scale))
	skin.border_color = UiTheme.ACCENT if marked else UiTheme.EDGE
	skin.set_border_width_all(maxi(1, roundi((3 if marked else 1) * ui_scale)))
	skin.set_content_margin_all(roundi(8 * ui_scale))
	return skin


## The big button a card opens with, on the inset tint.
func _face() -> Button:
	var thumb := Button.new()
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
	thumb.add_theme_constant_override("icon_max_width", 0)
	return thumb


func _folder_card(path: String) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _skin(false))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_child(card)
	var box := VBoxContainer.new()
	card.add_child(box)
	var face := _face()
	face.icon = UiTheme.icon("folder")
	face.add_theme_constant_override("icon_max_width", roundi(72 * ui_scale))
	for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color"]:
		face.add_theme_color_override(state, UiTheme.DIM)
	face.set_meta("ui_name", "Gallery_folder_" + path.get_file().replace(" ", "_"))
	face.pressed.connect(go.bind(path))
	box.add_child(face)
	var name := Label.new()
	name.text = path.get_file()
	name.clip_text = true
	name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	box.add_child(name)
	var under := Label.new()
	under.theme_type_variation = "Caption"
	var n := DirAccess.get_files_at(path).size() + DirAccess.get_directories_at(path).size()
	under.text = "Folder · %d item%s" % [n, "" if n == 1 else "s"]
	box.add_child(under)


func _card(path: String, n: int) -> void:
	var drawing := Document.is_drawing(path.get_file())
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _skin(path == current))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_child(card)
	var box := VBoxContainer.new()
	card.add_child(box)
	var thumb := _face()  # the picture is the way in
	thumb.icon = UiTheme.icon("file-image")
	thumb.add_theme_constant_override("icon_max_width", roundi(64 * ui_scale))
	for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color"]:
		thumb.add_theme_color_override(state, UiTheme.DIM)
	_thumb_queue.append([thumb, path])
	thumb.set_meta("ui_name", "Gallery_open_%d" % n)
	print("PENCARD %d %s" % [n, path.get_file()])  # for e2e.py: which drawing each card is
	thumb.pressed.connect(func() -> void:
		if drawing:
			open_requested.emit(path)
			close()
		else:
			close()  # first: opening it closes what is open
			open_path_requested.emit(path))
	box.add_child(thumb)
	if folder != own:
		var badge := Label.new()
		badge.text = path.get_extension().to_upper()
		var tag := StyleBoxFlat.new()
		tag.bg_color = UiTheme.ACCENT if drawing else Color("#1d2030")
		tag.set_corner_radius_all(roundi(6 * ui_scale))
		tag.content_margin_left = 7 * ui_scale
		tag.content_margin_right = 7 * ui_scale
		tag.content_margin_top = 2 * ui_scale
		tag.content_margin_bottom = 2 * ui_scale
		badge.add_theme_stylebox_override("normal", tag)
		badge.add_theme_color_override("font_color", Color.WHITE)
		badge.add_theme_font_size_override("font_size", roundi(11 * ui_scale))
		badge.position = Vector2(8, 8) * ui_scale
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		thumb.add_child(badge)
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


## A card's picture: a drawing's beside it (or inside its .can), a picture made small
## once and kept in the app's data, an .ora's own; none for PSD and Clip Studio files.
## Thumbnails decode on worker threads, a few at a time: a folder of a thousand
## pictures would otherwise freeze the gallery while it opens.
func _process(_delta: float) -> void:
	var start := Time.get_ticks_msec()
	while not _card_queue.is_empty() and Time.get_ticks_msec() - start < 8:
		var next: Array = _card_queue.pop_front()
		_card(next[0], next[1])
	for k in range(_thumb_jobs.size() - 1, -1, -1):
		var job: Dictionary = _thumb_jobs[k]
		if not WorkerThreadPool.is_task_completed(job["task"]):
			continue
		WorkerThreadPool.wait_for_task_completion(job["task"])
		_thumb_jobs.remove_at(k)
		var img: Image = job.get("img")
		var face: Button = job["face"]
		if is_instance_valid(face) and img and not img.is_empty():
			face.icon = ImageTexture.create_from_image(img)
			face.add_theme_constant_override("icon_max_width", 0)
			for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color"]:
				face.add_theme_color_override(state, Color.WHITE)  # the picture's own colours
	while _thumb_jobs.size() < 3 and not _thumb_queue.is_empty():
		var next: Array = _thumb_queue.pop_front()
		if not is_instance_valid(next[0]):
			continue
		var job := {"face": next[0]}
		var path: String = next[1]
		job["task"] = WorkerThreadPool.add_task(func() -> void: job["img"] = _thumbnail(path))
		_thumb_jobs.append(job)


func _exit_tree() -> void:
	for job: Dictionary in _thumb_jobs:
		WorkerThreadPool.wait_for_task_completion(job["task"])
	_thumb_jobs.clear()


static func _thumbnail(path: String) -> Image:
	var ext := path.get_extension().to_lower()
	var img: Image = null
	if Document.is_drawing(path.get_file()):
		var png := Document.thumbnail_of(path)
		if FileAccess.file_exists(png):
			img = Image.load_from_file(png)
		elif ext == "can":
			img = Document.embedded_thumbnail(path)
	elif ext == "ora":
		img = Document.embedded_thumbnail(path)
	elif ext in PICTURES:
		var kept := "user://thumbs/pic-%08x-%d.png" % [path.hash(), FileAccess.get_modified_time(path)]
		if FileAccess.file_exists(kept):
			img = Image.load_from_file(kept)
		elif FileAccess.get_size(path) < BIG_PICTURE:
			img = Image.load_from_file(path)
			if img and not img.is_empty():
				var h := mini(300, img.get_height())
				img.resize(maxi(1, int(img.get_width() * h / float(img.get_height()))), h, Image.INTERPOLATE_BILINEAR)
				DirAccess.make_dir_recursive_absolute(kept.get_base_dir())
				img.save_png(kept)
	return img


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
	PickPanel.ask(self, "Delete \"%s\"?\nIt cannot be undone." % path.get_file(), ["Delete"], -1, func(_k: int) -> void:
		DirAccess.remove_absolute(path)
		Drafts.drop(path)
		if Document.is_drawing(path.get_file()):  # its picture goes with it; a PNG beside a PSD is a file of its own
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
	if Document.is_drawing(path.get_file()) and FileAccess.file_exists(path.get_basename() + ".png"):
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
