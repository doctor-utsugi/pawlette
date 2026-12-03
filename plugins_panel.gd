class_name PluginsPanel
extends Control

## The Plugins page, laid out as Settings is: Browse and Installed down the left (across the
## top on a phone), a row per plugin with its button, Close at the bottom.

signal closed
signal changed  # a plugin installed or deleted

const PAGE_WIDTH := 600.0  # dp
const NARROW := 640.0  # dp, below it the tabs go across the top

var ui_scale := 1.0
var _store: PluginStore
var _tabs := {}
var _rows: VBoxContainer
var _bar: ProgressBar  # the download under way
var _note := ""  # what went wrong, or how the list stands
var _shown := "Installed"
var _unpacking: Thread  # a zip being installed


func open(scale: float) -> void:
	ui_scale = scale
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	_store = PluginStore.new()
	add_child(_store)
	_store.listed.connect(func(_entries: Array, error: String) -> void:
		_note = error
		_fill())
	_store.finished.connect(func(_id: String, error: String) -> void:
		_note = error
		changed.emit()
		_fill())
	var narrow := size.x / ui_scale < NARROW
	var panel := PanelContainer.new()
	add_child(panel)
	var outer := VBoxContainer.new()
	outer.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.add_child(outer)
	var title := Label.new()
	title.text = "Plugins"
	title.theme_type_variation = "Heading"
	outer.add_child(title)
	var split := BoxContainer.new()
	split.vertical = narrow
	split.add_theme_constant_override("separation", roundi(16 * ui_scale))
	outer.add_child(split)
	var side := BoxContainer.new()
	side.vertical = not narrow
	if not narrow:
		side.custom_minimum_size.x = 190 * ui_scale
	split.add_child(side)
	var group := ButtonGroup.new()
	for tab: Array in [["Browse", "import"], ["Installed", "check"]]:
		var b := _button(tab[0], "Plugins_" + tab[0], side)
		b.icon = UiTheme.icon(tab[1])
		b.toggle_mode = true
		b.button_group = group
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_show.bind(tab[0]))
		_tabs[tab[0]] = b
	var refresh := _button("Refresh" if narrow else "Refresh the list", "Plugins_refresh", side)
	refresh.icon = UiTheme.icon("refresh-cw")
	refresh.alignment = HORIZONTAL_ALIGNMENT_LEFT
	refresh.pressed.connect(_refresh)
	if not OS.has_feature("mobile") and DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		var folder := _button("From folder...", "Plugins_folder", side)
		folder.icon = UiTheme.icon("folder-open")
		folder.alignment = HORIZONTAL_ALIGNMENT_LEFT
		folder.tooltip_text = "Install a plugin from a folder on this computer, to try it"
		folder.pressed.connect(_from_folder)
	if DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		var zip := _button("From zip...", "Plugins_zip", side)
		zip.icon = UiTheme.icon("folder-open")
		zip.alignment = HORIZONTAL_ALIGNMENT_LEFT
		zip.tooltip_text = "Install a plugin from a zip file"
		zip.pressed.connect(_from_zip)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var width := minf(PAGE_WIDTH, size.x / ui_scale - (24 if narrow else 260))
	scroll.custom_minimum_size = Vector2(width, minf(560, size.y / ui_scale - (230 if narrow else 160))) * ui_scale
	scroll.set_meta("scroll_list", true)
	split.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", roundi(10 * ui_scale))
	scroll.add_child(_rows)
	var close_button := _button("Close", "Plugins_close", outer)
	close_button.pressed.connect(close)
	var url := PluginStore.catalog_url()
	if url != "":
		var source := Label.new()
		source.text = "From " + url.trim_prefix("https://").get_base_dir()
		source.theme_type_variation = "Caption"
		source.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		outer.add_child(source)
	_show("Installed")
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel, "page")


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
	b.custom_minimum_size.y = 38 * ui_scale
	b.set_meta("ui_name", ui_name)
	box.add_child(b)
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
	var caption := Label.new()
	caption.theme_type_variation = "Caption"
	_rows.add_child(caption)
	if _note != "":
		_words(_note)
	if _shown == "Installed":
		var total := 0
		for m: Dictionary in here:
			total += Plugins.size_of(m)
			_installed_row(m)
		caption.text = "ON THIS DEVICE · " + Plugins.readable_size(total)
		if here.is_empty():
			_words("No plugin installed. Browse to get one.")
		return
	caption.text = "TO DOWNLOAD"
	var have := {}
	for m: Dictionary in here:
		have[m["id"]] = int(m.get("version", 1))
	var offered := {}
	for e: Dictionary in _store.entries:
		offered[e["id"]] = true
		_offer_row(e, have.get(e["id"], 0))
	# Bundled ones deleted come back without the network.
	for m: Dictionary in Plugins.bundled():
		if not have.has(m["id"]) and not offered.has(m["id"]):
			_bundled_row(m)


func _words(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rows.add_child(l)


## A row: the name and what it is on the left, room for buttons on the right.
func _row(title_text: String, detail: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	_rows.add_child(row)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	var title := Label.new()
	title.text = title_text
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(title)
	var sub := Label.new()
	sub.text = detail
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.add_theme_color_override("font_color", UiTheme.DIM)
	words.add_child(sub)
	return row


func _installed_row(m: Dictionary) -> void:
	var size_text := Plugins.readable_size(Plugins.size_of(m))
	var row := _row(m["name"], "Version %d · %s%s" % [int(m.get("version", 1)), size_text, " · came with the app" if m["bundled"] else ""])
	var delete := _button("Delete", "Plugin_delete_" + m["id"], row)
	delete.pressed.connect(func() -> void:
		PickPanel.ask(self, "Delete \"%s\"? Frees %s. Its menu entries and buttons go with it; your drawings are not touched." % [m["name"], size_text],
				["Delete"], -1, func(_k: int) -> void:
					Plugins.remove(m["id"])
					changed.emit()
					_fill()))


func _bundled_row(m: Dictionary) -> void:
	var row := _row(m["name"], "%s · %s · came with the app" % [m.get("summary", ""), Plugins.readable_size(Plugins.size_of(m))])
	var back := _button("Get", "Plugin_get_" + m["id"], row)
	back.pressed.connect(func() -> void:
		Plugins.restore(m["id"])
		changed.emit()
		_fill())


func _offer_row(e: Dictionary, have: int) -> void:
	var id: String = e["id"]
	var size_text := Plugins.readable_size(PluginStore.size_of(e))
	var row := _row(str(e.get("name", id)), "%s · %s · %s" % [e.get("summary", ""), size_text, e.get("licence", "")])
	if _store.downloading == id:
		var stop := _button("Cancel", "Plugin_cancel_" + id, row)
		stop.pressed.connect(_store.cancel)
		_bar = ProgressBar.new()
		_bar.max_value = 1.0
		_bar.step = 0.001
		_rows.add_child(_bar)
		return
	var version := int(e.get("version", 1))
	var get_button := _button("Installed" if have >= version else "Update" if have > 0 else "Get", "Plugin_get_" + id, row)
	get_button.disabled = have >= version or _store.downloading != ""
	get_button.pressed.connect(func() -> void:
		PickPanel.ask(self, "%s\n%s\n%s · %s. Works offline once installed." % [e.get("name", id), e.get("summary", ""), size_text, e.get("licence", "")],
				["Download"], -1, func(_k: int) -> void:
					_store.install(e)
					_fill()))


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


func _from_folder() -> void:
	DisplayServer.file_dialog_show("Plugin folder", "", "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_DIR, PackedStringArray(),
			func(ok: bool, paths: PackedStringArray, _f: int) -> void:
				if ok and not paths.is_empty():
					_show("Installed")
					_note = Plugins.install_folder(paths[0])
					changed.emit()
					_fill())
