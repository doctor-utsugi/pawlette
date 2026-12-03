class_name SettingsPanel
extends Control

## Preferences, as a modal panel over a dimmed screen: the sections down
## the left (as the keys panel has them), the one picked on the right, one
## row per setting, written as soon as they change.

signal closed
signal toolbar_requested
signal shortcuts_requested
signal pressure_requested
signal theme_requested
signal compact_buttons_requested
signal remote_requested
signal scale_changed  # a new interface scale picked: it takes a restart

var settings: Settings
var ui_scale := 1.0
const PAGE_WIDTH := 600.0  # dp, the rows' column: the same in every section, long words wrap
const CHOICE_WIDTH := 180.0  # dp, a value's button: room for the longest name
const SECTION_ICONS := {"Pen": "pen-tool", "Interface": "layout-dashboard", "Canvas": "file-plus", "Files": "save", "Keys and toolbar": "keyboard"}
var _sections: VBoxContainer
var _pages_box: VBoxContainer
var _pages := {}  # section -> its rows
var _buttons := {}  # section -> its button down the left
var _group := ButtonGroup.new()
var _scroll: ScrollContainer
static var _shown := "Pen"  # the section picked last time, opened again


func open(s: Settings, scale: float) -> void:
	settings = s
	ui_scale = scale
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
	var outer := VBoxContainer.new()
	outer.size_flags_horizontal = Control.SIZE_SHRINK_CENTER  # a readable column in the middle of the page
	panel.add_child(outer)
	_title(outer, "Settings")
	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", roundi(16 * ui_scale))
	outer.add_child(split)
	_sections = VBoxContainer.new()
	_sections.custom_minimum_size.x = 190 * ui_scale
	split.add_child(_sections)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS  # a bar in sight: more is there below
	_scroll.custom_minimum_size = Vector2(minf(PAGE_WIDTH, size.x / ui_scale - 260), minf(560, size.y / ui_scale - 140)) * ui_scale
	_scroll.set_meta("scroll_list", true)  # a list that scrolls: what is below is there to scroll to
	split.add_child(_scroll)
	_pages_box = VBoxContainer.new()
	_pages_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_pages_box)
	var box: VBoxContainer = _heading(null, "Pen")
	_toggle(box, "Prediction", "pen", "prediction")
	if OS.get_name() == "Android":
		_toggle(box, "Front-buffer ink (test)", "pen", "front_ink")
	_toggle(box, "Palm rejection while drawing", "pen", "palm_rejection")
	_toggle(box, "Two-finger pan, pinch and turn", "pen", "finger_gestures")
	_toggle(box, "Each layer keeps its own colour and opacity", "pen", "layer_color")
	_toggle(box, "Each layer keeps its own brush and size", "pen", "layer_brush")
	_choice(box, "Least pressure that inks", "pen", "pressure_floor", [0.0, 0.03, 0.06, 0.1, 0.15], ["Off", "3%", "6%", "10%", "15%"])
	_choice(box, "Pressure smoothing", "pen", "pressure_smooth", [0.0, 0.3, 0.6, 0.85], ["Off", "Light", "Medium", "Strong"])
	_toggle(box, "Steady fast lines less", "pen", "speed_stab")
	_choice(box, "Smart smoothing (after the line, corners kept)", "pen", "smart_smoothing", [0, 1, 2, 3], ["Off", "Light", "Medium", "Strong"])
	_toggle(box, "Vector eraser up to crossing: go past lines that only end on it", "pen", "eraser_pass_t")
	_action(box, "Adjust pen pressure...", func() -> void: pressure_requested.emit(), "Open_pressure")
	box = _heading(null, "Interface")
	_action(box, "Theme: " + str(settings.get_value("interface", "theme")) + "...", func() -> void: theme_requested.emit(), "Open_themes")
	_choice(box, "Layout", "interface", "layout", ["auto", "tablet", "desktop"], ["Automatic", "Tablet", "Desktop"])
	_toggle(box, "Left-handed layout", "interface", "left_handed")
	_toggle(box, "Side panels slide in and out", "interface", "animations")
	_toggle(box, "Show status line", "interface", "show_hud")
	_scale_row(box)
	_scale_row(box, "Text size", "text_scale", "Set_text_scale")
	_choice(box, "Controls: size of buttons and rows (after restart)", "interface", "control_size", ["compact", "standard", "large"],
			["Compact", "Standard", "Large"])
	box = _heading(null, "Canvas")
	_choice(box, "New page size", "canvas", "page_width", [2480, 2894, 2079, 3000],
			["A4", "B4 manga", "B5", "Square"])
	_choice(box, "Onion skin colours (before / after)", "canvas", "onion_colors", ["red_blue", "green_purple", "orange_teal", "grey"],
			["Red / blue", "Green / purple", "Orange / teal", "Grey"])
	_choice(box, "Onion skin opacity", "canvas", "onion_opacity", [0.15, 0.3, 0.5, 0.7], ["15%", "30%", "50%", "70%"])
	_choice(box, "Brush cursor", "canvas", "cursor", ["outline_cross", "outline", "cross", "dot"],
			["Outline and cross", "Outline", "Cross", "Dot"])
	_choice(box, "Canvas background", "canvas", "desk_color", ["", "#2b2c31", "#808080", "#ffffff"],
			["Theme", "Dark", "Grey", "White"])
	_choice(box, "Mask area shown in", "canvas", "mask_color", ["#8c40e699", "#e6404099", "#40a0e699", "#40c06099", "#8c40e6cc"],
			["Purple", "Red", "Blue", "Green", "Purple, stronger"])
	_choice(box, "Zoom out at most to", "canvas", "zoom_min", [0.02, 0.05, 0.1, 0.25], ["2%", "5%", "10%", "25%"])
	_choice(box, "Zoom in at most to", "canvas", "zoom_max", [4.0, 8.0, 16.0, 32.0], ["400%", "800%", "1600%", "3200%"])
	_choice(box, "Control points", "canvas", "point_size", [5.0, 6.0, 8.0, 11.0], ["Small", "Normal", "Large", "Larger (finger)"])
	_choice(box, "Eyedropper magnifier above the pen", "canvas", "loupe_offset", [40.0, 60.0, 100.0, 160.0], ["Near (pen)", "Normal", "Far", "Farther (finger)"])
	_toggle(box, "Hold the pen still while drawing to pick a colour", "canvas", "eyedrop_hold")
	_toggle(box, "Scroll the page when drawing into the canvas edge", "canvas", "auto_scroll")
	_toggle(box, "Show pixels when zoomed in (as CSP)", "canvas", "pixel_zoom")
	box = _heading(null, "Files")
	_choice(box, "Autosave after a change (s)", "files", "autosave_delay", [1.0, 2.0, 5.0, 10.0])
	_choice(box, "Recovery copy every", "files", "backup_every", [60.0, 120.0, 300.0, 600.0], ["1 min", "2 min", "5 min", "10 min"])
	_choice(box, "Timelapse length (s)", "files", "timelapse_seconds", [10, 20, 30, 60, 120, 180, 300])
	_toggle(box, "Timelapse: smaller file (720 px, lower quality)", "files", "timelapse_small")
	_choice(box, "An exported GIF plays", "files", "gif_plays", [0, 1, 2, 3, 5], ["Forever", "Once", "Twice", "3 times", "5 times"])
	if not OS.has_feature("play"):  # the Google Play build cannot ask for the shared storage the sync walks
		_toggle(box, "Sync drawings with a folder", "files", "sync")
		var folder := _row(box, "")
		var where: Label = folder.get_child(0)
		where.text = Settings.sync_folder(settings)
		where.add_theme_color_override("font_color", UiTheme.DIM)
		where.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		if DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE) and not OS.has_feature("mobile"):
			var choose := Button.new()
			choose.text = "Choose..."
			choose.focus_mode = Control.FOCUS_NONE
			choose.set_meta("ui_name", "Choose_sync_folder")
			choose.pressed.connect(func() -> void:
				DisplayServer.file_dialog_show("Sync folder", Settings.sync_folder(settings), "", false,
						DisplayServer.FILE_DIALOG_MODE_OPEN_DIR, PackedStringArray(),
						func(ok: bool, paths: PackedStringArray, _f: int) -> void:
							if ok and not paths.is_empty():
								settings.set_value("files", "sync_folder", paths[0])
								where.text = paths[0]))
			folder.add_child(choose)
		elif OS.get_name() == "Android":
			# The system's picker hands over a content:// tree the sync cannot
			# walk: the storage's folders are picked in the app instead.
			var pick := Button.new()
			pick.text = "Choose..."
			pick.icon = UiTheme.icon("folder")
			pick.focus_mode = Control.FOCUS_NONE
			pick.set_meta("ui_name", "Choose_sync_folder")
			pick.pressed.connect(func() -> void:
				if not "android.permission.MANAGE_EXTERNAL_STORAGE" in OS.get_granted_permissions():
					OS.request_permission("android.permission.MANAGE_EXTERNAL_STORAGE")  # the system's page, once
				var picker := FolderPicker.new()
				get_parent().add_child(picker)
				picker.chosen.connect(func(path: String) -> void:
					settings.set_value("files", "sync_folder", path)
					where.text = path
					print("PENSYNC folder=%s" % path))
				picker.open(Settings.sync_folder(settings), ui_scale))
			folder.add_child(pick)
	box = _heading(null, "Keys and toolbar")
	_action(box, "Keys, pen button and finger taps", func() -> void: shortcuts_requested.emit(), "Open_shortcuts")
	_action(box, "Compact toolbar: which tools, in what order", func() -> void: toolbar_requested.emit(), "Open_toolbar")
	_action(box, "Compact top buttons: which commands, in what order", func() -> void: compact_buttons_requested.emit(), "Open_compact_buttons")
	_action(box, "Phone as remote (shortcut buttons on a phone)...", func() -> void: remote_requested.emit(), "Open_remote")
	_action(outer, "Close", close, "Close_settings")  # under the list, always in sight
	_show(_shown if _pages.has(_shown) else "Pen")

	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel, "page")


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(e: InputEvent) -> void:
	accept_event()  # modal: nothing reaches the page while it is open


func _title(box: Control, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "Heading"
	box.add_child(l)


## A section: its button down the left and its page of rows, returned for
## the rows to go in.
func _heading(_box: Control, text: String) -> VBoxContainer:
	var b := Button.new()
	b.text = text
	b.icon = UiTheme.icon(SECTION_ICONS.get(text, "settings"))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.toggle_mode = true
	b.button_group = _group
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = 38 * ui_scale
	b.set_meta("ui_name", "Settings_section_" + text.replace(" ", "_"))
	b.pressed.connect(_show.bind(text))
	_sections.add_child(b)
	_buttons[text] = b
	var page := VBoxContainer.new()
	var l := Label.new()
	l.text = text.to_upper()
	l.theme_type_variation = "Caption"
	page.add_child(l)
	_pages_box.add_child(page)
	_pages[text] = page
	return page


func _show(section: String) -> void:
	_shown = section
	for k: String in _pages:
		_pages[k].visible = k == section
		_buttons[k].set_pressed_no_signal(k == section)
	_scroll.scroll_vertical = 0


func _row(box: Control, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	box.add_child(row)
	var l := Label.new()
	l.text = text
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(l)
	return row


func _toggle(box: Control, text: String, section: String, key: String) -> void:
	var b := Button.new()
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.button_pressed = settings.get_value(section, key)
	b.text = "On" if b.button_pressed else "Off"
	b.custom_minimum_size.x = 80 * ui_scale
	b.set_meta("ui_name", "Set_" + key)
	b.toggled.connect(func(on: bool) -> void:
		b.text = "On" if on else "Off"
		settings.set_value(section, key, on))
	_row(box, text).add_child(b)


## The whole interface's size on a slider, applied when it is let go (the
## interface is built again, so not at every step of the drag).
func _scale_row(box: Control, label := "Interface scale", key := "ui_scale", ui_name := "Set_ui_scale") -> void:
	var slider := ValueSlider.new()
	slider.label = label
	slider.suffix = "%"
	slider.linear = true
	slider.in_scroll = true
	slider.min_value = 60.0
	slider.max_value = 180.0
	slider.snap_of = func(v: float) -> float: return snappedf(v, 5.0)
	slider.default_value = 100.0
	slider.set_value_quietly(float(settings.get_value("interface", key)) * 100.0)
	slider.custom_minimum_size.y = 40 * ui_scale
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.set_meta("ui_name", ui_name)
	slider.released.connect(func(v: float) -> void:
		if is_equal_approx(v / 100.0, float(settings.get_value("interface", key))):
			return
		settings.set_value("interface", key, v / 100.0)
		scale_changed.emit())
	box.add_child(slider)


## A button that lists `values`, shown as `names` when given.
func _choice(box: Control, text: String, section: String, key: String, values: Array, names: Array = []) -> void:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.x = CHOICE_WIDTH * ui_scale
	b.clip_text = true  # a longer value picked must not widen the page
	b.set_meta("ui_name", "Set_" + key)
	var show := func() -> void:
		var k := values.find(settings.get_value(section, key))
		b.text = str(names[k] if not names.is_empty() and k >= 0 else settings.get_value(section, key))
	show.call()
	b.pressed.connect(func() -> void:
		PickPanel.of(self, text, values, names, settings.get_value(section, key), func(v: Variant) -> void:
			settings.set_value(section, key, v)
			if section == "canvas" and key == "page_width":  # sizes come in pairs
				settings.set_value("canvas", "page_height", [3508, 4096, 2953, 3000][values.find(v)])
			show.call()))
	_row(box, text).add_child(b)


func _action(box: Control, text: String, cb: Callable, ui_name: String) -> void:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.set_meta("ui_name", ui_name)
	b.pressed.connect(cb)
	box.add_child(b)
