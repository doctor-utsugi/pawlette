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
const PREVIEW_SIZE := 320

var own := ""  # the app's own drawings
var folder := ""  # the folder showing
var current := ""  # the drawing open, marked
var ui_scale := 1.0
var settings: Settings
var _pane: Control  # the cards, placed by hand: only the rows in view exist
var _scroll: ScrollContainer
var _drag: Array[Vector2] = []  # the finger's last moves: (msec, y)
var _fling := 0.0  # px/s the list still glides at once the finger is up
var _fling_y := 0.0
var _caught_at := -1000  # msec a touch stopped a glide: that touch opens nothing
var _pressed_at := -1  # the list's scroll when a finger landed on it, -1 for no finger
var _search: LineEdit
var _count: Label
var _crumbs: HBoxContainer
var _places_box: VBoxContainer
var _note: VBoxContainer
var _synced_at := {}
var _items: Array[Dictionary] = []  # {path, dir, stamp, pending}: the folder, in order
var _index := {}  # path: its place in _items
var _shown := {}  # path: card, for the items in view
var _gen := 0  # the latest listing; older ones finishing late are dropped
var _lists: Array[Dictionary] = []  # the listing running on a worker
var _again := false  # asked again while it ran
var _spin: Spinner
var _thumb_queue: Array = []  # [face, path, key]: the last asked loads first
var _thumb_jobs: Array[Dictionary] = []  # "task" -1: its preview is still coming from the server
static var _old_thumbs_dropped := false
var _chores: Array[int] = []
var _textures := {}  # key: thumbnail, the last THUMBS_KEPT shown
var _texture_order: Array[String] = []
var _wanted: Array = []
var _pool: Array[Control] = []  # file cards out of view, hidden, for reuse
var _skins := {}  # marked: card skin, shared by every card
var _tags := {}  # drawing: badge skin

const THUMBS_KEPT := 240


func open(drawings: String, open_now: String, scale: float, s: Settings) -> void:
	own = drawings
	current = open_now
	ui_scale = scale
	settings = s
	var last: String = settings.get_value("files", "gallery_at")
	folder = last if places_on() and last != "" and _root_of(last) != "" and DirAccess.dir_exists_absolute(last) else own
	DavSync.events().finished.connect(_on_dav_sync)
	DavSync.events().progress.connect(_on_dav_progress)
	DavSync.events().arrived.connect(_on_dav_arrived)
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
	_spin = Spinner.new(ui_scale)
	_spin.visible = false
	_spin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_spin)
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
	_pane = Control.new()
	_pane.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pane.mouse_filter = Control.MOUSE_FILTER_PASS
	_scroll.add_child(_pane)
	_scroll.resized.connect(_layout)
	_scroll.get_v_scroll_bar().value_changed.connect(func(_v: float) -> void: _layout())
	UiTheme.place(self, panel, "page")
	if not _old_thumbs_dropped:
		_old_thumbs_dropped = true
		_chores.append(WorkerThreadPool.add_task(_drop_old_thumbs))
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
	_set_items([])
	_fling = 0.0
	_scroll.scroll_vertical = 0
	refresh()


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
	_busy()
	var p := _place_named(_root_of(folder))
	if DavSync.is_dav(p) and not DavSync.running(p["dav"]["id"]):
		refresh()


func _on_dav_progress(id: String) -> void:
	var p := _place_named(_root_of(folder))
	if is_inside_tree() and DavSync.is_dav(p) and p["dav"]["id"] == id:
		refresh()


## A file came down: its card turns from the server's into the real one.
func _on_dav_arrived(id: String, rel: String) -> void:
	var p := _place_named(_root_of(folder))
	if not is_inside_tree() or not DavSync.is_dav(p) or p["dav"]["id"] != id:
		return
	var path := String(p["path"]).path_join(rel)
	var touched := [path]
	if rel.get_extension().to_lower() == "png":  # a drawing's picture: its card shows it now
		touched.append_array([path.get_basename() + ".can", path.get_basename() + ".dgc"])
	for t: String in touched:
		if _index.has(t):
			_items[_index[t]]["pending"] = false
		_drop_card(t)
	_layout()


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


func refresh() -> void:
	var wanted := _search.text.strip_edges().to_lower()
	var mine := folder == own
	var p := _place_named(_root_of(folder))
	if DavSync.is_dav(p):
		DirAccess.make_dir_recursive_absolute(folder)  # a server folder not come down yet
	if not mine and DirAccess.open(folder) == null:
		_set_items([])
		_unreadable()
		_count.text = ""
		return
	_gen += 1
	if not _lists.is_empty():
		_again = true  # one listing at a time: the newest asked runs when this one ends
		_busy()
		return
	var a := {"folder": folder, "mine": mine, "wanted": wanted, "rel": "", "remote": {}, "remote_dirs": {}}
	if DavSync.is_dav(p):
		a["rel"] = folder.trim_prefix(String(p["path"])).trim_prefix("/")
		a["remote"] = DavSync.remote_of(p["dav"]["id"]).duplicate()
		a["remote_dirs"] = DavSync.remote_dirs_of(p["dav"]["id"]).duplicate()
	var job := {"gen": _gen, "out": []}
	job["task"] = WorkerThreadPool.add_task(func() -> void: job["out"] = _list(a))
	_lists.append(job)
	_busy()


## The folder's cards in order, on a worker: listing and dating a thousand files
## takes seconds on Android. A WebDAV place adds the server's files not down yet.
static func _list(a: Dictionary) -> Array[Dictionary]:
	var folder: String = a["folder"]
	var mine: bool = a["mine"]
	var wanted: String = a["wanted"]
	var rel: String = a["rel"]
	var remote: Dictionary = a["remote"]
	var items: Array[Dictionary] = []
	if not mine:
		var dirs := {}
		for d in DirAccess.get_directories_at(folder):
			dirs[d] = true
		for r: String in a["remote_dirs"]:
			if r.get_base_dir() == rel:
				dirs[r.get_file()] = true
		var names: Array = dirs.keys().filter(func(d: String) -> bool:
			return not d.begins_with(".") and (wanted == "" or wanted in d.to_lower()))
		names.sort_custom(func(x: String, y: String) -> bool: return x.naturalnocasecmp_to(y) < 0)
		for d: String in names:
			var inside := {}
			if DirAccess.dir_exists_absolute(folder.path_join(d)):  # a server folder may not be down yet
				for f in DirAccess.get_files_at(folder.path_join(d)) + DirAccess.get_directories_at(folder.path_join(d)):
					inside[f] = true
			var sub := d if rel == "" else rel.path_join(d)
			for r: String in remote:
				if r.get_base_dir() == sub:
					inside[r.get_file()] = true
			for r: String in a["remote_dirs"]:
				if r.get_base_dir() == sub:
					inside[r.get_file()] = true
			items.append({"path": folder.path_join(d), "dir": true, "stamp": 0, "pending": false, "count": inside.size()})
	var names := Array(DirAccess.get_files_at(folder))
	var here := {}
	for f: String in names:
		here[f] = true
	for r: String in remote:
		if r.get_base_dir() == rel and not here.has(r.get_file()):
			names.append(r.get_file())
	var stems := {}  # a drawing's picture beside it is not a card of its own
	for f: String in names:
		if Document.is_drawing(f):
			stems[f.get_basename()] = true
	var files: Array[Dictionary] = []
	for f: String in names:
		var ext := f.get_extension().to_lower()
		var shown := Document.is_drawing(f) if mine else (ext in SHOWN and not f.begins_with(".") and not (ext == "png" and stems.has(f.get_basename())))
		if not shown or (wanted != "" and not wanted in f.get_basename().to_lower()):
			continue
		var key := f if rel == "" else rel.path_join(f)
		var stamp: int = remote[key].get("mtime", 0) if remote.has(key) else 0
		if stamp == 0 and here.has(f):
			stamp = FileAccess.get_modified_time(folder.path_join(f))
		files.append({"path": folder.path_join(f), "dir": false, "stamp": stamp, "pending": not here.has(f)})
	files.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x["stamp"] > y["stamp"])
	items.append_array(files)
	return items


func _set_items(items: Array[Dictionary]) -> void:
	_items = items
	_index.clear()
	for k in _items.size():
		_index[_items[k]["path"]] = k
	for path: String in _shown.keys():
		var k: int = _index.get(path, -1)
		if k < 0 or _items[k]["pending"] != _shown[path].get_meta("pending", false):
			_drop_card(path)
	var dirs := 0
	for it in _items:
		if it["dir"]:
			dirs += 1
	var files := _items.size() - dirs
	_count.text = str(files) if dirs == 0 else "%d folder%s · %d file%s" % [dirs, "" if dirs == 1 else "s", files, "" if files == 1 else "s"]
	for c in _note.get_children():
		_note.remove_child(c)
		c.queue_free()
	_layout()
	_busy()


## The spinner beside the count while the folder is listed or its server synced;
## in an empty folder, in the middle instead of "No drawings".
func _busy() -> void:
	var p := _place_named(_root_of(folder))
	var syncing := DavSync.is_dav(p) and DavSync.running(p["dav"]["id"])
	var working := syncing or not _lists.is_empty()
	var empty := _items.is_empty() and folder != own and _search.text.strip_edges() == ""
	_spin.visible = working and not empty
	var says := "" if not empty else ("busy" if working else "none")
	var now := ""
	if _note.get_child_count() > 0:
		now = _note.get_child(0).get_meta("says", "other")
	if now == "other" or now == says:
		return  # "other": a note of its own, like a folder it cannot read
	for c in _note.get_children():
		_note.remove_child(c)
		c.queue_free()
	if says == "busy":
		var spin := Spinner.new(ui_scale, "Syncing" if syncing else "Loading")
		spin.set_meta("says", "busy")
		_note.add_child(spin)
	elif says == "none":
		var none := Label.new()
		none.text = "No drawings"
		none.add_theme_color_override("font_color", UiTheme.DIM)
		none.set_meta("says", "none")
		_note.add_child(none)


## Places the cards of the rows in view (and one more above and below) and
## drops the rest: scrolling a thousand pictures builds a screenful at a time.
func _layout() -> void:
	if _pane == null:
		return
	var sep := 14.0 * ui_scale
	var width := _scroll.size.x - 10.0 * ui_scale
	var cols := maxi(2, int(width / ((CARD.x + 14.0) * ui_scale)))
	var card_w := (width - sep * (cols - 1)) / cols
	var card_h := CARD.y * ui_scale
	var row_h := card_h + sep
	var rows := ceili(_items.size() / float(cols))
	_pane.custom_minimum_size = Vector2(0, maxf(0.0, rows * row_h - sep))
	var top := float(_scroll.scroll_vertical)
	var first := maxi(0, int(top / row_h) - 1) * cols
	var last := mini(_items.size(), (int((top + _scroll.size.y) / row_h) + 2) * cols)
	var keep := {}
	var seen: Array = []
	var p := _place_named(_root_of(folder))
	for k in range(first, last):
		var it: Dictionary = _items[k]
		var path: String = it["path"]
		keep[path] = true
		var card: Control = _shown.get(path)
		if card == null:
			card = _folder_card(path, it["count"]) if it["dir"] else _card(it, k + 1, p)
			if card.get_parent() == null:
				_pane.add_child(card)
			_shown[path] = card
		card.position = Vector2((k % cols) * (card_w + sep), (k / cols) * row_h)
		card.size = Vector2(card_w, card_h)
		if it["pending"] and DavSync.is_dav(p):
			seen.append(path.trim_prefix(String(p["path"])).trim_prefix("/"))
	for path: String in _shown.keys():
		if not keep.has(path):
			_drop_card(path)
	if DavSync.is_dav(p) and seen != _wanted:
		_wanted = seen
		DavSync.want(p["dav"]["id"], seen)


func _drop_card(path: String) -> void:
	var card: Control = _shown.get(path)
	_shown.erase(path)
	if card == null:
		return
	if card.has_meta("file"):
		card.visible = false  # kept for the next row scrolled to
		(card.get_meta("face") as Button).set_meta("key", "")
		_pool.append(card)
	else:
		card.get_parent().remove_child(card)  # out now, freed later: the button pressed may be among them, still in its signal
		card.queue_free()


## A folder that cannot be listed: on Android, Pawlette without access to all files.
func _unreadable() -> void:
	for c in _note.get_children():
		_note.remove_child(c)
		c.queue_free()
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


func _folder_card(path: String, n: int) -> Control:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _skin(false))
	var box := VBoxContainer.new()
	card.add_child(box)
	var face := _face()
	face.icon = UiTheme.icon("folder")
	face.add_theme_constant_override("icon_max_width", roundi(72 * ui_scale))
	for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color"]:
		face.add_theme_color_override(state, UiTheme.DIM)
	face.set_meta("ui_name", "Gallery_folder_" + path.get_file().replace(" ", "_"))
	face.pressed.connect(func() -> void:
		if _tap_ok():
			go(path))
	box.add_child(face)
	var name := Label.new()
	name.text = path.get_file()
	name.clip_text = true
	name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	box.add_child(name)
	var under := Label.new()
	under.theme_type_variation = "Caption"
	under.text = "Folder · %d item%s" % [n, "" if n == 1 else "s"]
	box.add_child(under)
	return card


## A file's card, from the pool when one is free: scrolling refills cards instead of
## building them, so a fling stays at the screen's rate.
func _card(it: Dictionary, n: int, place: Dictionary) -> Control:
	var card: PanelContainer = _pool.pop_back() if not _pool.is_empty() else _new_card()
	var path: String = it["path"]
	var pending: bool = it["pending"]
	var drawing := Document.is_drawing(path.get_file())
	card.visible = true
	card.set_meta("path", path)
	card.set_meta("pending", pending)
	card.set_meta("drawing", drawing)
	card.add_theme_stylebox_override("panel", _skins[path == current])
	var face: Button = card.get_meta("face")
	var key := "%s@%d" % [path, it["stamp"]]
	face.set_meta("key", key)
	face.set_meta("ui_name", "Gallery_open_%d" % n)
	if _textures.has(key):
		_show_thumb(face, _textures[key])
	else:
		face.icon = UiTheme.icon("cloud" if pending else "file-image")
		face.add_theme_constant_override("icon_max_width", roundi(64 * ui_scale))
		for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color"]:
			face.add_theme_color_override(state, UiTheme.DIM)
		var dav: Dictionary = place.get("dav", {}) if DavSync.is_dav(place) else {}
		if not dav.is_empty() and not (path.get_extension().to_lower() in PICTURES and Seafile.may_try(dav)):
			dav = {}
		if not pending or not dav.is_empty():
			var rel := path.trim_prefix(String(place.get("path", ""))).trim_prefix("/")
			_thumb_queue.append([face, path, key, dav, rel, it["stamp"]])
	print("PENCARD %d %s" % [n, path.get_file()])  # for e2e.py: which drawing each card is
	var badge: Label = card.get_meta("badge")
	badge.visible = folder != own
	badge.text = path.get_extension().to_upper()
	badge.add_theme_stylebox_override("normal", _tags[drawing])
	(card.get_meta("name") as Label).text = path.get_file().get_basename()
	var said := "Open now" if path == current else _when(it["stamp"])
	(card.get_meta("under") as Label).text = said + (" · unsaved changes" if Drafts.has(path) else "")
	var more: Button = card.get_meta("more")
	more.disabled = pending
	more.set_meta("ui_name", "Gallery_more_%d" % n)
	return card


func _new_card() -> PanelContainer:
	if _skins.is_empty():
		_skins = {false: _skin(false), true: _skin(true)}
		for drawing in [false, true]:
			var tag := StyleBoxFlat.new()
			tag.bg_color = UiTheme.ACCENT if drawing else Color("#1d2030")
			tag.set_corner_radius_all(roundi(6 * ui_scale))
			tag.content_margin_left = 7 * ui_scale
			tag.content_margin_right = 7 * ui_scale
			tag.content_margin_top = 2 * ui_scale
			tag.content_margin_bottom = 2 * ui_scale
			_tags[drawing] = tag
	var card := PanelContainer.new()
	card.set_meta("file", true)
	var box := VBoxContainer.new()
	card.add_child(box)
	var face := _face()  # the picture is the way in
	face.pressed.connect(func() -> void: _open_card(card))
	box.add_child(face)
	card.set_meta("face", face)
	var badge := Label.new()
	badge.add_theme_color_override("font_color", Color.WHITE)
	badge.add_theme_font_size_override("font_size", roundi(11 * ui_scale))
	badge.position = Vector2(8, 8) * ui_scale
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.add_child(badge)
	card.set_meta("badge", badge)
	var row := HBoxContainer.new()
	box.add_child(row)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 0)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	var name := Label.new()
	name.clip_text = true
	name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.add_child(name)
	card.set_meta("name", name)
	var under := Label.new()
	under.theme_type_variation = "Caption"
	under.clip_text = true
	words.add_child(under)
	card.set_meta("under", under)
	var more := _button("", "Gallery_more", row)
	more.icon = UiTheme.icon("ellipsis")
	more.theme_type_variation = "DialogButton"
	more.pressed.connect(func() -> void: _more(card.get_meta("path")))
	card.set_meta("more", more)
	return card


func _open_card(card: Control) -> void:
	if not _tap_ok():
		return
	if card.get_meta("pending"):
		return  # on its way: the files in view come down first
	var path: String = card.get_meta("path")
	if card.get_meta("drawing"):
		open_requested.emit(path)
		close()
	else:
		close()  # first: opening it closes what is open
		open_path_requested.emit(path)


## Godot's own glide samples the speed once a frame and stops dead when the finger lifts in a
## frame without motion, so the glide is measured here from the touch events, read in _input
## before the cards take them.
func _input(e: InputEvent) -> void:
	var now := Time.get_ticks_msec()
	if e is InputEventScreenDrag and e.index == 0:
		_drag.append(Vector2(now, e.position.y))
		while _drag.size() > 2 and now - _drag[0].x > 100:
			_drag.pop_front()
	elif e is InputEventScreenTouch and e.pressed:
		if absf(_fling) > 100.0 and _scroll.get_global_rect().has_point(e.position):
			_caught_at = now
		_fling = 0.0
		_pressed_at = _scroll.scroll_vertical if _scroll.get_global_rect().has_point(e.position) else -1
		_drag.clear()
	elif e is InputEventScreenTouch:
		if _pressed_at >= 0 and _scroll.scroll_vertical != _pressed_at:  # it moved the list
			_fling = _lift_speed(now)
			_fling_y = _scroll.scroll_vertical
		_pressed_at = -1
		_drag.clear()


func _lift_speed(now: int) -> float:
	if _drag.size() < 2 or now - _drag[-1].x > 60:
		return 0.0  # the finger had stopped before lifting
	var span := _drag[-1].x - _drag[0].x
	if span < 10.0:
		return 0.0
	var speed := (_drag[0].y - _drag[-1].y) / span * 1000.0
	if absf(speed) < 150.0:
		return 0.0
	return clampf(speed, -9000.0 * ui_scale, 9000.0 * ui_scale)


func _glide(delta: float) -> void:
	var bar := _scroll.get_v_scroll_bar()
	var end := maxf(bar.max_value - bar.page, 0.0)
	_fling_y = clampf(_fling_y + _fling * delta, 0.0, end)
	_scroll.scroll_vertical = roundi(_fling_y)  # also cancels Godot's own glide
	_fling *= exp(-delta / 0.45)
	if absf(_fling) < 20.0 or _fling_y <= 0.0 or _fling_y >= end:
		_fling = 0.0


func _tap_ok() -> bool:
	return Time.get_ticks_msec() - _caught_at > 500


func _show_thumb(face: Button, tex: Texture2D) -> void:
	face.icon = tex
	face.add_theme_constant_override("icon_max_width", 0)
	for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color"]:
		face.add_theme_color_override(state, Color.WHITE)  # the picture's own colours


## Listings and thumbnails finish on worker threads; their results land here.
## Thumbnails decode a few at a time, the last asked first: the rows just scrolled to.
func _process(_delta: float) -> void:
	if _fling != 0.0:
		_glide(_delta)
	for k in range(_lists.size() - 1, -1, -1):
		var job: Dictionary = _lists[k]
		if not WorkerThreadPool.is_task_completed(job["task"]):
			continue
		WorkerThreadPool.wait_for_task_completion(job["task"])
		_lists.remove_at(k)
		if job["gen"] == _gen:
			_set_items(job["out"])
		if _again:
			_again = false
			refresh()
		else:
			_busy()
	for k in range(_thumb_jobs.size() - 1, -1, -1):
		var job: Dictionary = _thumb_jobs[k]
		if job["task"] >= 0 and not WorkerThreadPool.is_task_completed(job["task"]):
			continue
		if job["task"] < 0:
			continue
		WorkerThreadPool.wait_for_task_completion(job["task"])
		_thumb_jobs.remove_at(k)
		var img: Image = job.get("img")
		if (img == null or img.is_empty()) and job.has("dav") and not job.has("fetched"):
			job["fetched"] = true
			job["task"] = -1
			_thumb_jobs.append(job)
			_fetch_preview(job)
			continue
		if img == null or img.is_empty():
			continue
		var tex := ImageTexture.create_from_image(img)
		_keep_texture(job["key"], tex)
		var face: Object = job["face"]
		if is_instance_valid(face) and face.get_meta("key", "") == job["key"]:  # not refilled meanwhile
			_show_thumb(face, tex)
	while _thumb_jobs.size() < 4 and not _thumb_queue.is_empty():
		var next: Array = _thumb_queue.pop_back()
		var face: Object = next[0]
		if not is_instance_valid(face) or face.get_meta("key", "") != next[2]:
			continue  # scrolled past before its turn
		if _textures.has(next[2]):
			_show_thumb(face, _textures[next[2]])
			continue
		var job := {"face": face, "key": next[2]}
		var path: String = next[1]
		var dav: Dictionary = next[3]
		if dav.is_empty():
			job["task"] = WorkerThreadPool.add_task(func() -> void: job["img"] = _thumbnail(path))
		else:
			var kept := OS.get_cache_dir().path_join("gallery/dav-%s/%08x-%d" % [dav["id"], String(next[4]).hash(), next[5]])
			job.merge({"dav": dav, "rel": next[4], "path": path, "kept": kept})
			job["task"] = WorkerThreadPool.add_task(func() -> void:
				job["img"] = _load_picture(kept) if FileAccess.file_exists(kept) else null)
		_thumb_jobs.append(job)


func _keep_texture(key: String, tex: Texture2D) -> void:
	if not _textures.has(key):
		_texture_order.append(key)
	_textures[key] = tex
	while _texture_order.size() > THUMBS_KEPT:
		_textures.erase(_texture_order.pop_front())


## A picture's small preview from the server, or else the picture on disk made small.
static func _fetch_preview(job: Dictionary) -> void:
	var got: bool = await Seafile.preview(job["dav"], job["rel"], PREVIEW_SIZE, job["kept"])
	if job.has("dead"):
		return
	var kept: String = job["kept"]
	var path: String = job["path"]
	job["task"] = WorkerThreadPool.add_task(func() -> void:
		job["img"] = _load_picture(kept) if got else (_thumbnail(path) if FileAccess.file_exists(path) else null))


static func _load_picture(file: String) -> Image:
	var bytes := FileAccess.get_file_as_bytes(file)
	var img := Image.new()
	var err := ERR_FILE_UNRECOGNIZED
	if bytes.size() > 12 and bytes[0] == 0x89:
		err = img.load_png_from_buffer(bytes)
	elif bytes.size() > 12 and bytes[0] == 0xFF:
		err = img.load_jpg_from_buffer(bytes)
	elif bytes.size() > 12 and bytes.slice(8, 12).get_string_from_ascii() == "WEBP":
		err = img.load_webp_from_buffer(bytes)
	return img if err == OK else null


## Picture thumbnails used to live in the app's data, where clearing its cache cannot reach.
static func _drop_old_thumbs() -> void:
	if not DirAccess.dir_exists_absolute("user://thumbs"):
		return
	for file in DirAccess.get_files_at("user://thumbs"):
		if file.begins_with("pic-"):
			DirAccess.remove_absolute("user://thumbs".path_join(file))


func _exit_tree() -> void:
	for job: Dictionary in _thumb_jobs + _lists:
		if job["task"] >= 0:
			WorkerThreadPool.wait_for_task_completion(job["task"])
		job["dead"] = true
	for task in _chores:
		WorkerThreadPool.wait_for_task_completion(task)
	_chores.clear()
	_thumb_jobs.clear()
	_lists.clear()


## A card's picture: a drawing's beside it (or inside its .can), a picture made small
## once and kept in the app's data, an .ora's own; none for PSD and Clip Studio files.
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
		var kept := OS.get_cache_dir().path_join("gallery/pic-%08x-%d.webp" % [path.hash(), FileAccess.get_modified_time(path)])
		if FileAccess.file_exists(kept):
			img = Image.load_from_file(kept)
		elif FileAccess.get_size(path) < BIG_PICTURE:
			img = Image.load_from_file(path)
			if img and not img.is_empty():
				var h := mini(300, img.get_height())
				img.resize(maxi(1, int(img.get_width() * h / float(img.get_height()))), h, Image.INTERPOLATE_BILINEAR)
				DirAccess.make_dir_recursive_absolute(kept.get_base_dir())
				img.save_webp(kept, true, 0.85)  # far quicker to write and read than PNG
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
