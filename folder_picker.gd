class_name FolderPicker
extends Control

## Picks a folder on this device or a WebDAV server. Android walks storage in-app: the
## system picker returns content:// trees plain file access cannot read.

signal chosen(path: String)
signal chosen_dav(place: Dictionary)
signal closed

var root := ""
var at := ""
var servers: Array = []
var place_name: String:
	get:
		return _place_name.text.strip_edges() if _place_name and _place_name.text.strip_edges() != "" else _default_name()
var make_default: bool:
	get:
		return _default != null and _default.button_pressed

var _scale := 1.0
var _for_place := false
var _on_dav := false
var _body: VBoxContainer
var _place_name: LineEdit
var _tabs: Array[Button] = []
var _place_rows: Array[Control] = []
var _default: SwitchButton
var _use: Button
var _note: Label
var _width := 0.0
var _picked := ""
var _server := {}
var _dav_at := ""
var _url: LineEdit
var _user: LineEdit
var _password: LineEdit
var _busy := false


func open(start: String, ui_scale: float, heading := "Sync folder", for_place := false) -> void:
	_scale = ui_scale
	_for_place = for_place
	root = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).get_base_dir()  # /storage/emulated/0 on a phone
	at = start if start.begins_with(root) and DirAccess.dir_exists_absolute(start) else root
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
	var view := size
	_width = minf(800.0 * _scale, view.x - 32.0 * _scale)
	var tall := minf(view.y - 48.0 * _scale, 820.0 * _scale)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(_width - 32.0 * _scale, tall - 32.0 * _scale)
	box.add_theme_constant_override("separation", roundi(12 * _scale))
	panel.add_child(box)

	var head := HBoxContainer.new()
	box.add_child(head)
	var title := Label.new()
	title.text = heading
	title.theme_type_variation = "Heading"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var shut := _icon_button("x", "Close", "Folder_close")
	shut.pressed.connect(close)
	head.add_child(shut)

	if for_place:
		var strip := VBoxContainer.new()
		strip.add_theme_constant_override("separation", 0)
		box.add_child(strip)
		var tabs := HBoxContainer.new()
		tabs.add_theme_constant_override("separation", roundi(24 * _scale))
		strip.add_child(tabs)
		for t in [["This device", false, "Folder_tab_device"], ["WebDAV server", true, "Folder_tab_dav"]]:
			var b := Button.new()
			b.text = t[0]
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size.y = 44 * _scale
			b.set_meta("ui_name", t[2])
			var to_dav: bool = t[1]
			b.pressed.connect(func() -> void:
				_on_dav = to_dav
				_style_tabs()
				_show_body())
			tabs.add_child(b)
			_tabs.append(b)
		var rule := ColorRect.new()
		rule.color = UiTheme.EDGE
		rule.custom_minimum_size.y = maxf(1.0, _scale)
		strip.add_child(rule)
		_style_tabs()

	_body = VBoxContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", roundi(8 * _scale))
	box.add_child(_body)

	_note = Label.new()
	_note.theme_type_variation = "Caption"
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.visible = false
	box.add_child(_note)

	var foot := VBoxContainer.new()
	foot.add_theme_constant_override("separation", roundi(10 * _scale))
	box.add_child(foot)
	if for_place:
		var name_row := HBoxContainer.new()
		name_row.add_theme_constant_override("separation", roundi(12 * _scale))
		foot.add_child(name_row)
		var name_label := Label.new()
		name_label.text = "Name in Places"
		name_row.add_child(name_label)
		_place_name = LineEdit.new()
		_place_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_place_name.custom_minimum_size.y = 44 * _scale
		_place_name.set_meta("ui_name", "Folder_place_name")
		_place_name.text_changed.connect(func(_t: String) -> void: _sync_use())
		name_row.add_child(_place_name)
		_place_rows.append(name_row)
		var default_row := HBoxContainer.new()
		foot.add_child(default_row)
		var default_label := Label.new()
		default_label.text = "Save new drawings here"
		default_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		default_row.add_child(default_label)
		_default = SwitchButton.of(false, Vector2(44, 26) * _scale)
		_default.set_meta("ui_name", "Folder_place_default")
		default_row.add_child(_default)
		_place_rows.append(default_row)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(10 * _scale))
	row.alignment = BoxContainer.ALIGNMENT_END
	foot.add_child(row)
	var cancel := Button.new()
	cancel.text = "Cancel"
	cancel.focus_mode = Control.FOCUS_NONE
	cancel.custom_minimum_size = Vector2(120, 48) * _scale
	cancel.theme_type_variation = "DialogButton"
	cancel.set_meta("ui_name", "Folder_cancel")
	cancel.pressed.connect(close)
	row.add_child(cancel)
	_use = Button.new()
	_use.focus_mode = Control.FOCUS_NONE
	_use.custom_minimum_size = Vector2(160, 48) * _scale
	_use.theme_type_variation = "PrimaryButton"
	_use.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_use.set_meta("ui_name", "Folder_use")
	_use.pressed.connect(_on_use)
	row.add_child(_use)

	_show_body()
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel, "dialog")


func _show_body() -> void:
	_say("")
	_clear(_body)
	if _on_dav:
		if _server.is_empty():
			_dav_form()
		else:
			_dav_browse(_dav_at)
	elif OS.get_name() == "Android":
		_device_browse(at)
	else:
		_desktop_choose()
	_sync_use()


func _desktop_choose() -> void:
	var where := Label.new()
	where.text = _picked
	where.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	where.size_flags_vertical = Control.SIZE_EXPAND_FILL
	where.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	where.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.add_child(where)
	var choose := Button.new()
	choose.text = "Choose a folder..."
	choose.icon = UiTheme.icon("folder-open")
	choose.focus_mode = Control.FOCUS_NONE
	choose.custom_minimum_size.y = 48 * _scale
	choose.theme_type_variation = "DialogButton"
	choose.set_meta("ui_name", "Folder_choose")
	choose.pressed.connect(func() -> void:
		DisplayServer.file_dialog_show("Add a folder to the gallery", _picked if _picked != "" else OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS),
				"", false, DisplayServer.FILE_DIALOG_MODE_OPEN_DIR, PackedStringArray(),
				func(ok: bool, paths: PackedStringArray, _f: int) -> void:
					if ok and not paths.is_empty():
						_picked = paths[0]
						_show_body()))
	_body.add_child(choose)


func _device_browse(path: String) -> void:
	at = path
	var crumbs: Array = [["Storage", root]]
	var walked := root
	for part in path.trim_prefix(root).split("/", false):
		walked = walked.path_join(part)
		crumbs.append([part, walked])
	_path_bar(crumbs, func(to: String) -> void: _show_device(to), path != root)
	var dirs := Array(DirAccess.get_directories_at(path)).filter(func(d: String) -> bool: return not d.begins_with("."))
	dirs.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	var rows: Array = []
	for d: String in dirs:
		rows.append([d, _count_in(path.path_join(d)), path.path_join(d)])
	var empty := "No folders" if DirAccess.dir_exists_absolute(path) else "Pawlette cannot read this folder"
	_folder_list(rows, empty, func(to: String) -> void: _show_device(to), func(name: String) -> void:
		var made := at.path_join(name)
		if DirAccess.make_dir_recursive_absolute(made) == OK:
			_show_device(made)
		else:
			_say("Could not make the folder", UiTheme.DANGER))


func _show_device(path: String) -> void:
	at = path
	_show_body()


static func _count_in(path: String) -> String:
	var dirs := Array(DirAccess.get_directories_at(path)).filter(func(d: String) -> bool: return not d.begins_with(".")).size()
	var files := Array(DirAccess.get_files_at(path)).filter(func(f: String) -> bool: return Document.is_drawing(f)).size()
	var parts: Array[String] = []
	if files > 0:
		parts.append("%d drawing%s" % [files, "" if files == 1 else "s"])
	if dirs > 0:
		parts.append("%d folder%s" % [dirs, "" if dirs == 1 else "s"])
	return " · ".join(parts)


func _dav_form() -> void:
	var scroll := ScrollContainer.new()
	scroll.scroll_hint_mode = ScrollContainer.SCROLL_HINT_MODE_ALL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.set_meta("scroll_list", true)
	_body.add_child(scroll)
	var form := VBoxContainer.new()
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_theme_constant_override("separation", roundi(10 * _scale))
	scroll.add_child(form)
	if not servers.is_empty():
		var chips := HFlowContainer.new()
		chips.add_theme_constant_override("h_separation", roundi(8 * _scale))
		chips.add_theme_constant_override("v_separation", roundi(8 * _scale))
		form.add_child(chips)
		for s: Dictionary in servers:
			var chip := Button.new()
			chip.text = "%s · %s" % [Dav.host_of(s["url"]), s["user"]]
			chip.icon = UiTheme.icon("cloud")
			chip.focus_mode = Control.FOCUS_NONE
			chip.custom_minimum_size.y = 44 * _scale
			chip.theme_type_variation = "DialogButton"
			chip.set_meta("ui_name", "Folder_server_" + Dav.host_of(s["url"]).replace(".", "_"))
			chip.pressed.connect(func() -> void:
				var known := Dav.password_of(s)
				if known != "":
					_connect({"url": s["url"], "user": s["user"], "id": s.get("id", ""), "password": known})
					return
				_url.text = s["url"]
				_user.text = s["user"]
				_password.grab_focus())
			chips.add_child(chip)
	form.add_child(_caption("Address"))
	_url = _field("https://", "Folder_dav_url")
	_url.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_URL
	form.add_child(_url)
	var pair := GridContainer.new()
	pair.columns = 2 if _width >= 560.0 * _scale else 1
	pair.add_theme_constant_override("h_separation", roundi(14 * _scale))
	pair.add_theme_constant_override("v_separation", roundi(10 * _scale))
	form.add_child(pair)
	var user_box := VBoxContainer.new()
	user_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	user_box.add_child(_caption("User name"))
	_user = _field("", "Folder_dav_user")
	user_box.add_child(_user)
	pair.add_child(user_box)
	var pass_box := VBoxContainer.new()
	pass_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pass_box.add_child(_caption("Password"))
	_password = _field("", "Folder_dav_password")
	_password.secret = true
	_password.text_submitted.connect(func(_t: String) -> void: _on_use())
	pass_box.add_child(_password)
	pair.add_child(pass_box)
	if servers.size() == 1 and Dav.password_of(servers[0]) == "":
		_url.text = servers[0]["url"]
		_user.text = servers[0]["user"]


func _connect(server: Dictionary) -> void:
	if _busy:
		return
	server["url"] = Dav.tidy_url(server["url"])
	if server["url"] == "/":
		_say("Type the server's address", UiTheme.DANGER)
		return
	if not server["url"].begins_with("https://") and not _local_address(server["url"]):
		_say("Use https://", UiTheme.DANGER)
		return
	_busy = true
	_sync_use()
	var r: Dictionary = await Dav.run("check", server, [""])
	var bare: String = server["url"]
	if not r["ok"] and r["status"] != 401 and bare.trim_suffix("/").count("/") == 2:  # only a host: where Seafile and Nextcloud keep theirs
		for tail in ["seafdav", "remote.php/webdav"]:
			var tried := server.duplicate()
			tried["url"] = Dav.tidy_url(bare.trim_suffix("/") + "/" + tail)
			var again: Dictionary = await Dav.run("check", tried, [""])
			if again["ok"] and is_inside_tree():
				server["url"] = tried["url"]
				_url.text = server["url"]
				r = again
				break
	_busy = false
	if not is_inside_tree():
		return
	if not r["ok"]:
		_say(Dav.say(r), UiTheme.DANGER)
		_sync_use()
		return
	_server = server
	_dav_at = ""
	_show_body()


static func _local_address(url: String) -> bool:
	var host := Dav.host_of(url).get_slice(":", 0)
	return host.begins_with("192.168.") or host.begins_with("10.") or host.begins_with("172.") or host.ends_with(".local") \
			or host.ends_with(".lan") or host == "localhost" or host.begins_with("127.")


func _dav_browse(path: String) -> void:
	_dav_at = path
	var crumbs: Array = [[Dav.host_of(_server["url"]), ""]]
	var walked := ""
	for part in path.split("/", false):
		walked = part if walked == "" else walked + "/" + part
		crumbs.append([part, walked])
	_path_bar(crumbs, func(to: String) -> void: _show_dav(to), path != "", true)
	var wait := Label.new()
	wait.text = "..."
	wait.add_theme_color_override("font_color", UiTheme.DIM)
	wait.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(wait)
	var listed: Dictionary = await Dav.run("list", _server, [path])
	if not is_inside_tree() or _dav_at != path or not _on_dav:
		return
	wait.queue_free()
	if not listed["ok"]:
		_say(Dav.say(listed), UiTheme.DANGER)
		return
	var rows: Array = []
	var files := 0
	for e: Dictionary in listed["entries"]:
		var name := String(e["path"]).get_file()
		if name.begins_with("."):
			continue
		if e["dir"]:
			rows.append([name, "", e["path"]])
		elif Document.is_drawing(name):
			files += 1
	rows.sort_custom(func(a: Array, b: Array) -> bool: return String(a[0]).naturalnocasecmp_to(b[0]) < 0)
	_folder_list(rows, "No folders",
			func(to: String) -> void: _show_dav(to), func(name: String) -> void:
				var made := name if _dav_at == "" else _dav_at + "/" + name
				var r: Dictionary = await Dav.run("mkcol", _server, [made])
				if r["ok"]:
					_show_dav(made)
				else:
					_say(Dav.say(r), UiTheme.DANGER))
	_sync_use()


func _show_dav(path: String) -> void:
	_dav_at = path
	_show_body()


func _path_bar(crumbs: Array, go: Callable, can_go_up: bool, cloud := false) -> void:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", roundi(4 * _scale))
	_body.add_child(bar)
	var up := _icon_button("arrow-up", "The folder above", "Folder_up")
	up.visible = can_go_up
	up.pressed.connect(func() -> void: go.call(crumbs[crumbs.size() - 2][1]))
	bar.add_child(up)
	var steps := HBoxContainer.new()
	steps.add_theme_constant_override("separation", 0)
	var steps_scroll := ScrollContainer.new()
	steps_scroll.scroll_hint_mode = ScrollContainer.SCROLL_HINT_MODE_ALL
	steps_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	steps_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	steps_scroll.add_child(steps)
	bar.add_child(steps_scroll)
	for k in crumbs.size():
		if k > 0:
			var sep := Label.new()
			sep.text = "›"
			sep.add_theme_color_override("font_color", UiTheme.DIM)
			steps.add_child(sep)
		var step := Button.new()
		step.text = crumbs[k][0]
		step.flat = true
		step.focus_mode = Control.FOCUS_NONE
		step.custom_minimum_size.y = 40 * _scale
		step.set_meta("ui_name", "Folder_crumb_%d" % k)
		if k == 0 and cloud:
			step.icon = UiTheme.icon("cloud")
			step.tooltip_text = "Another server"
			step.pressed.connect(func() -> void:
				_server = {}
				_show_body())
		elif k == crumbs.size() - 1:
			step.add_theme_color_override("font_color", UiTheme.TEXT)
			step.disabled = false
		else:
			var to: String = crumbs[k][1]
			step.add_theme_color_override("font_color", UiTheme.DIM)
			step.pressed.connect(func() -> void: go.call(to))
		steps.add_child(step)
	await get_tree().process_frame
	if is_instance_valid(steps_scroll):
		steps_scroll.scroll_horizontal = int(steps.size.x)


func _folder_list(rows: Array, empty: String, go: Callable, make: Callable) -> void:
	var scroll := ScrollContainer.new()
	scroll.scroll_hint_mode = ScrollContainer.SCROLL_HINT_MODE_ALL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.set_meta("scroll_list", true)
	_body.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 2 if _width >= 640.0 * _scale else 1
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", roundi(8 * _scale))
	grid.add_theme_constant_override("v_separation", roundi(8 * _scale))
	scroll.add_child(grid)
	if rows.is_empty():
		var none := Label.new()
		none.text = empty
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		none.add_theme_color_override("font_color", UiTheme.DIM)
		none.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(none)
		if grid.columns == 2:
			grid.add_child(Control.new())
	for r: Array in rows:
		var b := Button.new()
		b.text = r[0] if r[1] == "" else "%s\n%s" % [r[0], r[1]]
		b.icon = UiTheme.icon("folder")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.clip_text = true
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 64 * _scale
		b.theme_type_variation = "DialogButton"
		b.set_meta("ui_name", "Folder_" + String(r[0]).replace(" ", "_"))
		var to: String = r[2]
		b.pressed.connect(func() -> void: go.call(to))
		grid.add_child(b)
	var add := Button.new()
	add.text = "New folder here..."
	add.icon = UiTheme.icon("folder-plus")
	add.alignment = HORIZONTAL_ALIGNMENT_LEFT
	add.focus_mode = Control.FOCUS_NONE
	add.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add.custom_minimum_size.y = 64 * _scale
	add.flat = true
	add.add_theme_color_override("font_color", UiTheme.ACCENT)
	add.set_meta("ui_name", "Folder_make")
	add.pressed.connect(func() -> void:
		var ask := RenamePanel.new()
		add_child(ask)
		ask.name_chosen.connect(func(title: String) -> void:
			var name := title.strip_edges().validate_filename()
			if name != "":
				make.call(name))
		ask.open("", _scale, "New folder", "Folder name"))
	grid.add_child(add)


func _style_tabs() -> void:
	for k in _tabs.size():
		var b := _tabs[k]
		var chosen := (k == 1) == _on_dav
		var look := StyleBoxFlat.new()
		look.bg_color = Color(0, 0, 0, 0)
		look.content_margin_left = 2 * _scale
		look.content_margin_right = 2 * _scale
		if chosen:
			look.border_color = UiTheme.ACCENT
			look.border_width_bottom = roundi(2 * _scale)
		for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			b.add_theme_stylebox_override(state, look)
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(state, UiTheme.TEXT if chosen else UiTheme.DIM)


func _icon_button(icon_name: String, tip: String, ui_name: String) -> Button:
	var b := Button.new()
	b.icon = UiTheme.icon(icon_name)
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(44, 44) * _scale
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.theme_type_variation = "DialogButton"
	b.set_meta("ui_name", ui_name)
	return b


func _caption(words: String) -> Label:
	var l := Label.new()
	l.text = words
	l.theme_type_variation = "Caption"
	return l


func _field(placeholder: String, ui_name: String) -> LineEdit:
	var f := LineEdit.new()
	f.placeholder_text = placeholder
	f.custom_minimum_size.y = 48 * _scale
	f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f.set_meta("ui_name", ui_name)
	return f


func _say(words: String, color := Color.TRANSPARENT) -> void:
	_note.text = words
	_note.visible = words != ""
	if color.a > 0.0:
		_note.add_theme_color_override("font_color", color)
	else:
		_note.remove_theme_color_override("font_color")


static func _clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


func _default_name() -> String:
	if _on_dav:
		return _dav_at.get_file() if _dav_at != "" else Dav.host_of(_server.get("url", ""))
	if OS.get_name() != "Android":
		return _picked.get_file()
	return at.get_file() if at != root else "Storage"


func _sync_use() -> void:
	if _use == null:
		return
	if _place_name:
		_place_name.placeholder_text = _default_name()
	_use.disabled = _busy
	for r in _place_rows:
		r.visible = not (_on_dav and _server.is_empty())
	if _on_dav and _server.is_empty():
		_use.text = "Connecting..." if _busy else "Connect"
		return
	if not _for_place:
		_use.text = "Use this folder"
		return
	if not _on_dav and OS.get_name() != "Android" and _picked == "":
		_use.text = "Add folder"
		_use.disabled = true
		return
	_use.text = "Add “%s”" % place_name


func _on_use() -> void:
	if _busy:
		return
	if _on_dav:
		if _server.is_empty():
			var typed := {"url": Dav.tidy_url(_url.text), "user": _user.text.strip_edges(), "password": _password.text}
			for known: Dictionary in servers:
				if known["url"] == typed["url"] and known["user"] == typed["user"]:
					typed["id"] = known.get("id", "")
			_connect(typed)
			return
		chosen_dav.emit({"name": place_name, "default": make_default, "password": _server.get("password", ""),
				"dav": {"url": _server["url"], "user": _server["user"], "root": _dav_at, "id": _server.get("id", "")}})
		close()
		return
	var path := at if OS.get_name() == "Android" or not _for_place else _picked
	if path == "":
		return
	at = path
	chosen.emit(path)
	close()


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(_e: InputEvent) -> void:
	accept_event()
