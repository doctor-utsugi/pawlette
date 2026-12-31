class_name PluginsPanel
extends Control

## The Plugins window, laid out as Settings is: Browse and Installed down the left (across the
## top on a phone), a card per plugin. A window on a desktop, the whole screen on a tablet.

signal closed
signal changed  # a plugin installed or deleted
signal set_up(plugin: Dictionary)  # a cloud plugin's service, key and prompts asked for

const WINDOW := Vector2(1000, 740)  # dp, the desktop window at most
const NARROW := 640.0  # dp, below it the tabs go across the top

var ui_scale := 1.0
var _store: PluginStore
var _tabs := {}
var _rows: VBoxContainer
var _title: Label
var _line_under: Label  # under the title: what the list shown is
var _footer: Label
var _percent: Label
var _desktop := false
var _bar: ProgressBar  # the download under way
var _note := ""  # what went wrong, or how the list stands
var _shown := "Installed"
var _unpacking: Thread  # a zip being installed
var _search: LineEdit


func open(scale: float, desktop := false) -> void:
	ui_scale = scale
	_desktop = desktop
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_store = PluginStore.new()
	add_child(_store)
	_store.listed.connect(func(_entries: Array, error: String) -> void:
		_note = error
		_fill())
	_store.icons_ready.connect(func() -> void: _fill.call_deferred())
	_store.finished.connect(func(_id: String, error: String) -> void:
		_note = error
		changed.emit()
		_fill())
	_frame(get_viewport_rect().size)
	_show("Installed")


## The window and its two halves.
func _frame(view: Vector2) -> void:
	var narrow := view.x / ui_scale < NARROW
	var edge := maxi(1, roundi(ui_scale))
	var panel := PanelContainer.new()
	var skin := _flat(Color(UiTheme.PANEL, 1.0), 16 if _desktop else 0, 0)
	if _desktop:
		UiTheme.backdrop(self)
		var middle := CenterContainer.new()
		middle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(middle)
		panel.custom_minimum_size = (WINDOW * ui_scale).min(view - Vector2(32, 32))
		skin.border_color = UiTheme.EDGE
		skin.set_border_width_all(edge)
		skin.set_content_margin_all(edge)
		skin.shadow_color = Color(0, 0, 0, 0.3)
		skin.shadow_size = roundi(28 * ui_scale)
		middle.add_child(panel)
	else:
		panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(panel)
	panel.add_theme_stylebox_override("panel", skin)

	var split := BoxContainer.new()
	split.vertical = narrow
	split.add_theme_constant_override("separation", 0)
	panel.add_child(split)
	var side := PanelContainer.new()
	var side_skin := _flat(UiTheme.DOCK.darkened(0.025), 0, 14)
	side_skin.border_color = UiTheme.EDGE
	if narrow:
		side_skin.border_width_bottom = edge
	else:
		side.custom_minimum_size.x = 232 * ui_scale
		side_skin.border_width_right = edge
	if _desktop:
		side_skin.corner_radius_top_left = roundi(15 * ui_scale)
		side_skin.corner_radius_bottom_left = roundi(15 * ui_scale)
	side.add_theme_stylebox_override("panel", side_skin)
	split.add_child(side)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", roundi(6 * ui_scale))
	side.add_child(column)
	var name_of := Label.new()
	name_of.text = "Plugins"
	name_of.theme_type_variation = "Heading"
	name_of.custom_minimum_size.y = 44 * ui_scale
	column.add_child(name_of)
	var tabs := BoxContainer.new()
	tabs.vertical = not narrow
	tabs.add_theme_constant_override("separation", roundi(6 * ui_scale))
	column.add_child(tabs)
	var group := ButtonGroup.new()
	var kinds := [["Browse", "import"], ["Installed", "check"]]
	if Plugins.scripts_allowed():
		kinds.append(["Repositories", "folder"])
	for tab: Array in kinds:
		var b := _side_button(tab[0], "Plugins_" + tab[0], tab[1], tabs)
		b.toggle_mode = true
		b.button_group = group
		b.add_theme_stylebox_override("pressed", _flat(UiTheme.ACCENT, 9, 10))
		b.add_theme_stylebox_override("hover_pressed", _flat(UiTheme.ACCENT, 9, 10))
		b.pressed.connect(_show.bind(tab[0]))
		_tabs[tab[0]] = b
	if DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		var own := BoxContainer.new()
		own.vertical = not narrow
		own.add_theme_constant_override("separation", roundi(6 * ui_scale))
		if not narrow:
			var gap := Control.new()
			gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
			column.add_child(gap)
			_caption("ADD YOUR OWN", column)
		column.add_child(own)
		if not OS.has_feature("mobile"):
			var folder := _side_button("From folder...", "Plugins_folder", "folder-open", own)
			folder.tooltip_text = "Install a plugin from a folder on this computer, to try it"
			folder.pressed.connect(_from_folder)
		var zip := _side_button("From zip...", "Plugins_zip", "archive", own)
		zip.tooltip_text = "Install a plugin from a zip file"
		zip.pressed.connect(_from_zip)

	var body := MarginContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side_name in ["left", "right"]:
		body.add_theme_constant_override("margin_" + side_name, roundi((12 if narrow else 28) * ui_scale))
	for side_name in ["top", "bottom"]:
		body.add_theme_constant_override("margin_" + side_name, roundi(16 * ui_scale))
	split.add_child(body)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", roundi(12 * ui_scale))
	body.add_child(page)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", roundi(10 * ui_scale))
	page.add_child(header)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(titles)
	_title = Label.new()
	_title.theme_type_variation = "Heading"
	titles.add_child(_title)
	_line_under = _dim("", titles)
	var refresh := _button("Refresh", "Plugins_refresh", header)
	refresh.icon = UiTheme.icon("refresh-cw")
	refresh.theme_type_variation = "DialogButton"
	refresh.pressed.connect(_refresh)
	var shut := _button("", "Plugins_close", header)
	shut.icon = UiTheme.icon("x")
	shut.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shut.custom_minimum_size.x = 40 * ui_scale
	shut.tooltip_text = "Close"
	shut.pressed.connect(close)
	_search = LineEdit.new()
	_search.placeholder_text = "Search plugins"
	_search.clear_button_enabled = true
	_search.custom_minimum_size.y = 40 * ui_scale
	_search.set_meta("ui_name", "Plugins_search")
	_search.text_changed.connect(func(_text: String) -> void: _fill())
	page.add_child(_search)
	var scroll := ScrollContainer.new()
	scroll.scroll_hint_mode = ScrollContainer.SCROLL_HINT_MODE_ALL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.set_meta("scroll_list", true)
	page.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", roundi(12 * ui_scale))
	scroll.add_child(_rows)
	_footer = _dim("", page)
	_footer.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY


func close() -> void:
	if _unpacking:
		return  # it ends first
	_store.cancel()  # a download goes with the page
	PickPanel.close_all(get_tree())
	closed.emit()
	queue_free()


func _gui_input(e: InputEvent) -> void:
	accept_event()


func _button(text: String, ui_name: String, box: Control) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = 40 * ui_scale
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.set_meta("ui_name", ui_name)
	box.add_child(b)
	return b


func _side_button(text: String, ui_name: String, icon_name: String, box: Control) -> Button:
	var b := _button(text, ui_name, box)
	b.icon = UiTheme.icon(icon_name)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_stylebox_override("normal", _flat(Color(0, 0, 0, 0), 9, 10))
	b.add_theme_stylebox_override("hover", _flat(UiTheme.HOVER, 9, 10))
	return b


func _flat(color: Color, radius: float, pad: float) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.set_corner_radius_all(roundi(radius * ui_scale))
	b.set_content_margin_all(pad * ui_scale)
	return b


func _show(tab: String) -> void:
	_shown = tab
	_note = ""
	for k: String in _tabs:
		_tabs[k].set_pressed_no_signal(k == tab)
	if tab == "Browse" and _store.entries.is_empty():
		_refresh()
	else:
		_fill()


func _refresh() -> void:
	if _store.downloading != "":
		return
	_note = "Reading the list..."
	_fill()
	_store.fetch()


func _fill() -> void:
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	_bar = null
	var here := Plugins.installed()
	_title.text = _shown
	_tabs["Installed"].text = "Installed  %d" % here.size()
	_tabs["Browse"].text = "Browse" if _store.entries.is_empty() else "Browse  %d" % _store.entries.size()
	if _note != "":
		_words(_note)
	_search.visible = _shown != "Repositories"
	if _shown == "Repositories":
		_fill_sources()
		return
	if _shown == "Installed":
		var total := 0
		for m: Dictionary in here:
			total += Plugins.size_of(m)
			if _wanted(m):
				_installed_card(m)
		_line_under.text = "%d on this device, %s." % [here.size(), Plugins.readable_size(total)]
		_footer.visible = false
		_line_under.visible = true
		if here.is_empty():
			_words("No plugin installed. Browse to get one.")
		elif _rows.get_child_count() == 0:
			_words("No plugin matches \"%s\"." % _search.text.strip_edges())
		return
	_line_under.visible = false
	var url := PluginStore.catalog_url()
	_footer.text = "From " + url.trim_prefix("https://").get_base_dir() if url != "" else ""
	_footer.visible = url != ""
	var have := {}
	for m: Dictionary in here:
		have[m["id"]] = int(m.get("version", 1))
	var offered := {}
	for e: Dictionary in _store.entries:
		offered[e["id"]] = true
		if _wanted(e):
			_offer_card(e, have.get(e["id"], 0))
	# Bundled ones deleted come back without the network.
	for m: Dictionary in Plugins.bundled():
		if not have.has(m["id"]) and not offered.has(m["id"]) and _wanted(m):
			_bundled_card(m)
	if _rows.get_child_count() == 0 and _search.text.strip_edges() != "":
		_words("No plugin matches \"%s\"." % _search.text.strip_edges())


func _fill_sources() -> void:
	_footer.visible = false
	_line_under.visible = true
	_line_under.text = "More places to get plugins from. Theirs are listed in Browse."
	for source: Dictionary in PluginSources.all():
		var url: String = source["url"]
		var parts := _card("folder", url.get_file(), url.trim_prefix("https://").get_base_dir() + (" · with an access token" if source["token"] != "" else ""))
		var drop := _button("Remove", "Plugins_source_remove", parts[1])
		drop.theme_type_variation = "DangerButton"
		drop.pressed.connect(func() -> void:
			PickPanel.ask(self, "Remove \"%s\"?\nThe plugins you got from it stay installed." % url.get_file(), ["Remove"], -1, func(_k: int) -> void:
				PluginSources.remove(url)
				_store.entries = []
				_fill()))
	_caption("ADD A REPOSITORY", _rows)
	var where := _field("Address, such as https://github.com/name/repository", "Plugins_source_url")
	var token := _field("Access token, only for a private repository", "Plugins_source_token")
	token.secret = true
	var add := _button("Add", "Plugins_source_add", _rows)
	add.theme_type_variation = "PrimaryButton"
	add.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add.custom_minimum_size.x = 96 * ui_scale
	add.pressed.connect(func() -> void: _add_source(where.text, token.text.strip_edges()))


func _field(hint: String, ui_name: String) -> LineEdit:
	var f := LineEdit.new()
	f.placeholder_text = hint
	f.custom_minimum_size.y = 40 * ui_scale
	f.set_meta("ui_name", ui_name)
	_rows.add_child(f)
	return f


func _add_source(typed: String, token: String) -> void:
	var url := PluginSources.address(typed)
	if url == "":
		PickPanel.ask(self, "That is not a repository's address.\nIt looks like https://github.com/name/repository", ["OK"], -1, func(_k: int) -> void: pass)
		return
	PickPanel.ask(self, "Add \"%s\"?\nIts plugins are not checked by Pawlette and can run their own code, with access to your files. Add it only if you trust who runs it." % url.trim_prefix("https://"),
			["Add"], -1, func(_k: int) -> void:
				PluginSources.add(url, token)
				_store.entries = []
				_show("Browse"))


## Whether a plugin matches every word typed in the search.
func _wanted(m: Dictionary) -> bool:
	var text := " ".join([str(m.get("id", "")), str(m.get("name", "")), str(m.get("summary", "")), str(m.get("engine", ""))]).to_lower()
	for word in _search.text.to_lower().split(" ", false):
		if not text.contains(word):
			return false
	return true


func _words(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rows.add_child(l)


func _dim(text: String, box: Control) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", UiTheme.DIM)
	box.add_child(l)
	return l


func _caption(text: String, box: Control) -> void:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "Caption"
	box.add_child(l)


## A card: the plugin's icon, its name and what it is, and room for a button on the right.
## Returns [the card's column, the head row, the words].
func _card(icon_name: String, title_text: String, detail: String, own: Texture2D = null, engine := "") -> Array:
	var card := PanelContainer.new()
	var skin := _flat(UiTheme.DOCK.lightened(0.07 if UiTheme.dark else 0.7), 14, 16)
	skin.border_color = Color(UiTheme.EDGE, 0.8)
	skin.set_border_width_all(maxi(1, roundi(ui_scale)))
	card.add_theme_stylebox_override("panel", skin)
	_rows.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", roundi(8 * ui_scale))
	card.add_child(column)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", roundi(16 * ui_scale))
	column.add_child(head)
	var tile := PanelContainer.new()
	tile.add_theme_stylebox_override("panel", _flat(Color(0, 0, 0, 0), 0, 0) if own else _flat(UiTheme.ACCENT_SOFT, 12, 13))
	tile.custom_minimum_size = Vector2.ONE * 54 * ui_scale
	tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(tile)
	var picture := TextureRect.new()
	picture.texture = own if own else UiTheme.icon(icon_name)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.modulate = Color.WHITE if own else UiTheme.ACCENT
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	tile.add_child(picture)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.add_theme_constant_override("separation", roundi(4 * ui_scale))
	head.add_child(words)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", roundi(8 * ui_scale))
	words.add_child(title_row)
	var badge := Plugins.ai_badge(engine)
	if badge != "":  # people should know before they install it that a model does the work
		var tag := Label.new()
		tag.text = badge
		tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tag.add_theme_font_size_override("font_size", UiTheme.font_px(10.0, ui_scale))
		tag.add_theme_color_override("font_color", Color.WHITE)
		var pill := _flat(UiTheme.ACCENT, 99, 2)
		pill.content_margin_left = 8 * ui_scale
		pill.content_margin_right = 8 * ui_scale
		tag.add_theme_stylebox_override("normal", pill)
		tag.tooltip_text = "Runs on an online AI service you choose" if engine == "cloud_image" else "Uses an AI model"
		tag.mouse_filter = Control.MOUSE_FILTER_PASS
		title_row.add_child(tag)
	var title := Label.new()
	title.text = title_text
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(title)
	if detail != "":
		_dim(detail, words)
	return [column, head, words]


func _chips(words: VBoxContainer, texts: Array) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(6 * ui_scale))
	words.add_child(row)
	for text: String in texts:
		if text == "":
			continue
		var l := Label.new()
		l.text = text
		l.add_theme_font_size_override("font_size", UiTheme.font_px(10.0, ui_scale))
		var chip := _flat(UiTheme.INSET, 99, 3)
		chip.content_margin_left = 9 * ui_scale
		chip.content_margin_right = 9 * ui_scale
		l.add_theme_stylebox_override("normal", chip)
		row.add_child(l)


## The plugin's own picture, else the catalog's for a copy installed before it had one.
func _own_icon(m: Dictionary) -> Texture2D:
	var own := Plugins.icon_at(str(m["dir"]).path_join(str(m.get("icon", "")))) if m.has("icon") else null
	return own if own else _store.icon_of(m["id"])


func _installed_card(m: Dictionary) -> void:
	var size_text := Plugins.readable_size(Plugins.size_of(m))
	var actions: Array = m.get("actions", [])
	var icon_name := str(actions[0].get("icon", "sparkles")) if not actions.is_empty() else "box"
	var on: bool = not m["id"] in Plugins.disabled_ids() and Plugins.may_run(m)
	var parts := _card(icon_name if UiTheme.icon(icon_name) else "sparkles", m["name"],
			"Version %d · %s%s%s" % [int(m.get("version", 1)), size_text, " · came with the app" if m["bundled"] else "", "" if on else " · off"], _own_icon(m), m["engine"])
	if not on:
		parts[2].modulate.a = 0.55
	var toggle := SwitchButton.of(on, (Vector2(42, 24) if _desktop else Vector2(54, 32)) * ui_scale)
	toggle.tooltip_text = "Use this plugin"
	toggle.set_meta("ui_name", "Plugin_on_" + m["id"])
	toggle.toggled.connect(func(now: bool) -> void:
		if now and not Plugins.may_run(m):
			PickPanel.ask(self, "Let \"%s\" run its own code?\nIt has access to your files. Do it only if you trust where it came from." % m["name"], ["Let it run"], -1, func(_k: int) -> void:
				Plugins.trust(m)
				_switch(m, true))
			_fill.call_deferred()
			return
		_switch(m, now))
	parts[1].add_child(toggle)
	if m["engine"] == "cloud_image":
		var setup := _button("Settings", "Plugin_setup_" + m["id"], parts[1])
		setup.pressed.connect(func() -> void: set_up.emit(m))
	var delete := _button("Delete", "Plugin_delete_" + m["id"], parts[1])
	delete.theme_type_variation = "DangerButton"
	delete.pressed.connect(func() -> void:
		PickPanel.ask(self, "Delete \"%s\"?\nFrees %s. Its menu entries and buttons go with it; your drawings are not touched." % [m["name"], size_text],
				["Delete"], -1, func(_k: int) -> void:
					Plugins.remove(m["id"])
					changed.emit()
					_fill()))
	var details := _button("Details", "Plugin_details_" + m["id"], parts[1])
	details.theme_type_variation = "DialogButton"
	parts[1].move_child(details, toggle.get_index())  # read first, then the switch and Delete
	details.pressed.connect(func() -> void:
		var e: Dictionary = _store.entry_of(m["id"]).merged(m, true)  # the catalog's words and pictures, this copy's facts
		var sheet := PluginSheet.new()
		add_child(sheet)
		sheet.open(e, _own_icon(m), _store.preview_of(m["id"]), size_text, ui_scale, true))


func _switch(m: Dictionary, on: bool) -> void:
	Plugins.set_enabled(m["id"], on)
	changed.emit()
	_fill.call_deferred()  # the switch is one of the rows rebuilt


func _bundled_card(m: Dictionary) -> void:
	var parts := _card("sparkles", m["name"], str(m.get("summary", "")), _own_icon(m), m["engine"])
	_chips(parts[2], [Plugins.readable_size(Plugins.size_of(m)), "came with the app"])
	var back := _button("Get", "Plugin_get_" + m["id"], parts[1])
	back.theme_type_variation = "PrimaryButton"
	back.pressed.connect(func() -> void:
		Plugins.restore(m["id"])
		changed.emit()
		_fill())


func _offer_card(e: Dictionary, have: int) -> void:
	var id: String = e["id"]
	var bytes := PluginStore.size_of(e)
	var size_text := Plugins.readable_size(bytes) if bytes > 0 else ""
	var parts := _card("box" if e["engine"] == "model_pack" else "brush" if e["engine"] == "brush_pack" else "scaling" if id.contains("upscale") else "sparkles", str(e.get("name", id)), str(e.get("summary", "")), _store.icon_of(id), str(e.get("engine", "")))
	if _store.downloading == id:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", roundi(10 * ui_scale))
		parts[2].add_child(line)
		_bar = ProgressBar.new()
		_bar.show_percentage = false
		_bar.max_value = 1.0
		_bar.step = 0.001
		_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_bar.custom_minimum_size.y = 6 * ui_scale
		line.add_child(_bar)
		_percent = Label.new()
		line.add_child(_percent)
		var stop := _button("Cancel", "Plugin_cancel_" + id, parts[1])
		stop.theme_type_variation = "DialogButton"
		stop.pressed.connect(_store.cancel)
		return
	_chips(parts[2], [size_text, str(e.get("licence", "")), "from " + str(e["source"]["url"]).trim_prefix("https://") if e.has("source") else ""])
	var version := int(e.get("version", 1))
	var get_button := _button("Installed" if have >= version else "Update" if have > 0 else "Get", "Plugin_get_" + id, parts[1])
	get_button.theme_type_variation = "DialogButton" if have >= version else "PrimaryButton"
	get_button.custom_minimum_size.x = 96 * ui_scale
	get_button.disabled = have >= version or _store.downloading != ""
	get_button.pressed.connect(func() -> void:
		var sheet := PluginSheet.new()
		add_child(sheet)
		sheet.chosen.connect(func(download: bool) -> void:
			if download:
				_store.install(e)
				_fill())
		sheet.open(e, _store.icon_of(id), _store.preview_of(id), size_text, ui_scale))


func _from_zip() -> void:
	DisplayServer.file_dialog_show("Plugin zip", "", "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_FILE, PackedStringArray(["*.zip"]),
			func(ok: bool, paths: PackedStringArray, _f: int) -> void:
				if ok and not paths.is_empty() and _unpacking == null:
					_show("Installed")
					_note = "Installing... a large plugin takes a while."
					_fill()
					_unpacking = Thread.new()
					_unpacking.start(Plugins.install_zip.bind(paths[0])))


func _exit_tree() -> void:
	if _unpacking:
		_unpacking.wait_to_finish()
		_unpacking = null


func _process(_delta: float) -> void:
	if _unpacking and not _unpacking.is_alive():
		_note = _unpacking.wait_to_finish()
		_unpacking = null
		changed.emit()
		_fill()
	if _bar and is_instance_valid(_bar):
		_bar.value = _store.progress()
		_percent.text = "%d%%" % roundi(_bar.value * 100)


func _from_folder() -> void:
	DisplayServer.file_dialog_show("Plugin folder", "", "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_DIR, PackedStringArray(),
			func(ok: bool, paths: PackedStringArray, _f: int) -> void:
				if ok and not paths.is_empty():
					_show("Installed")
					_note = Plugins.install_folder(paths[0])
					changed.emit()
					_fill())
