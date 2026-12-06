class_name SettingsPanel
extends Control

## Preferences: sections down the left, the one picked as titled cards, written on change.
## A window over a dimmed screen on a desktop; the whole screen in two columns on a tablet.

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
const WINDOW := Vector2(1000, 740)  # dp, the desktop window at most
const PAGE_WIDTH := 1100.0  # dp, the tablet's two columns at most
const COLUMNS_FROM := 780.0  # dp of room for a second column
const SEGMENTS := 5  # more values than this, or longer names than SEGMENT_CHARS, open a list
const SEGMENT_CHARS := 30
var option_sections: Array = []  # every tool option section there is, as "Tool/Section"
const SECTION_ICONS := {"View": "eye", "Pen": "pen-tool", "Interface": "layout-dashboard", "Canvas": "file-plus", "Files": "save", "Keys and toolbar": "keyboard"}
var _desktop := false
var _columns := 1
var _sections: VBoxContainer
var _pages_box: VBoxContainer
var _pages := {}  # section -> its page
var _buttons := {}  # section -> its button down the left
var _stacks: Array[VBoxContainer] = []  # the columns of the page being filled
var _weights: Array[int] = []  # rows in each, so the next card goes to the shorter
var _group := ButtonGroup.new()
var _scroll: ScrollContainer
var _page_title: Label
static var _shown := "Pen"  # the section picked last time, opened again


func open(s: Settings, scale: float, desktop := false) -> void:
	settings = s
	ui_scale = scale
	_desktop = desktop
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var view := get_viewport_rect().size
	var room := _frame(view)
	_columns = 2 if not desktop and room >= COLUMNS_FROM * ui_scale else 1

	_card("Pen", "Pressure")
	var box := _last
	_action(box, "Adjust pen pressure", func() -> void: pressure_requested.emit(), "Open_pressure")
	_choice(box, "Least pressure that inks", "pen", "pressure_floor", [0.0, 0.03, 0.06, 0.1, 0.15], ["Off", "3%", "6%", "10%", "15%"])
	_choice(box, "Pressure smoothing", "pen", "pressure_smooth", [0.0, 0.3, 0.6, 0.85], ["Off", "Light", "Medium", "Strong"])
	box = _card("Pen", "Lines")
	_toggle(box, "Prediction", "pen", "prediction")
	if OS.get_name() == "Android":
		_toggle(box, "Front-buffer ink (test)", "pen", "front_ink")
	_toggle(box, "Steady fast lines less", "pen", "speed_stab")
	_choice(box, "Smart smoothing", "pen", "smart_smoothing", [0, 1, 2, 3], ["Off", "Light", "Medium", "Strong"], "After the line, corners kept")
	_toggle(box, "Vector eraser goes past line ends", "pen", "eraser_pass_t", "Erasing up to a crossing, lines that only end on it don't stop it")
	box = _card("Pen", "Hands")
	_toggle(box, "Palm rejection while drawing", "pen", "palm_rejection")
	_toggle(box, "Two-finger pan, pinch and turn", "pen", "finger_gestures")
	box = _card("Pen", "Each layer remembers")
	_toggle(box, "Its colour and opacity", "pen", "layer_color")
	_toggle(box, "Its brush and size", "pen", "layer_brush")

	box = _card("Interface", "Appearance")
	_action(box, "Theme", func() -> void: theme_requested.emit(), "Open_themes", str(settings.get_value("interface", "theme")))
	_scale_row(box)
	_scale_row(box, "Text size", "text_scale", "Set_text_scale")
	_choice(box, "Size of buttons and rows", "interface", "control_size", ["compact", "standard", "large"],
			["Compact", "Standard", "Large"], "Applies after restart")
	box = _card("Interface", "Layout")
	_choice(box, "Layout", "interface", "layout", ["auto", "tablet", "desktop"], ["Automatic", "Tablet", "Desktop"], "Automatic picks desktop on a computer")
	_toggle(box, "Left-handed layout", "interface", "left_handed")
	_toggle(box, "Side panels slide in and out", "interface", "animations")
	_toggle(box, "Status line", "interface", "show_hud")
	_view_cards()

	box = _card("Canvas", "Page")
	_choice(box, "New page size", "canvas", "page_width", [2480, 2894, 2079, 3000],
			["A4", "B4 manga", "B5", "Square"])
	_choice(box, "Onion skin colours", "canvas", "onion_colors", ["red_blue", "green_purple", "orange_teal", "grey"],
			["Red / blue", "Green / purple", "Orange / teal", "Grey"], "Before / after")
	_choice(box, "Onion skin opacity", "canvas", "onion_opacity", [0.15, 0.3, 0.5, 0.7], ["15%", "30%", "50%", "70%"])
	box = _card("Canvas", "View")
	_choice(box, "Brush cursor", "canvas", "cursor", ["outline_cross", "outline", "cross", "dot"],
			["Outline and cross", "Outline", "Cross", "Dot"])
	_choice(box, "Canvas background", "canvas", "desk_color", ["", "#2b2c31", "#808080", "#ffffff"],
			["Theme", "Dark", "Grey", "White"])
	_choice(box, "Mask area shown in", "canvas", "mask_color", ["#8c40e699", "#e6404099", "#40a0e699", "#40c06099", "#8c40e6cc"],
			["Purple", "Red", "Blue", "Green", "Purple, stronger"])
	_choice(box, "Zoom out at most to", "canvas", "zoom_min", [0.02, 0.05, 0.1, 0.25], ["2%", "5%", "10%", "25%"])
	_choice(box, "Zoom in at most to", "canvas", "zoom_max", [4.0, 8.0, 16.0, 32.0], ["400%", "800%", "1600%", "3200%"])
	_toggle(box, "Show pixels when zoomed in", "canvas", "pixel_zoom", "As CSP")
	box = _card("Canvas", "While drawing")
	_choice(box, "Control points", "canvas", "point_size", [5.0, 6.0, 8.0, 11.0], ["Small", "Normal", "Large", "Larger (finger)"])
	_choice(box, "Eyedropper magnifier above the pen", "canvas", "loupe_offset", [40.0, 60.0, 100.0, 160.0], ["Near (pen)", "Normal", "Far", "Farther (finger)"])
	_toggle(box, "Hold the pen still to pick a colour", "canvas", "eyedrop_hold")
	_toggle(box, "Scroll the page at the canvas edge", "canvas", "auto_scroll", "When drawing into it")

	box = _card("Files", "Saving")
	_choice(box, "Keep unsaved changes after", "files", "autosave_delay", [1.0, 2.0, 5.0, 10.0], ["1 s", "2 s", "5 s", "10 s"])
	_choice(box, "Recovery copy every", "files", "backup_every", [60.0, 120.0, 300.0, 600.0], ["1 min", "2 min", "5 min", "10 min"])
	box = _card("Files", "Export")
	_choice(box, "Timelapse length", "files", "timelapse_seconds", [10, 20, 30, 60, 120, 180, 300], ["10 s", "20 s", "30 s", "60 s", "120 s", "180 s", "300 s"])
	_toggle(box, "Smaller timelapse file", "files", "timelapse_small", "720 px, lower quality")
	_choice(box, "An exported GIF plays", "files", "gif_plays", [0, 1, 2, 3, 5], ["Forever", "Once", "Twice", "3 times", "5 times"])
	if not OS.has_feature("play"):  # the Google Play build cannot ask for the shared storage the sync walks
		_sync_rows(_card("Files", "Sync"))

	box = _card("Keys and toolbar", "Shortcuts")
	_preset_picker(box)
	_action(box, "Keys, pen button and finger taps", func() -> void: shortcuts_requested.emit(), "Open_shortcuts")
	_action(box, "Phone as remote", func() -> void: remote_requested.emit(), "Open_remote", "", "Shortcut buttons on a phone")
	box = _card("Keys and toolbar", "Compact interface")
	_action(box, "Toolbar", func() -> void: toolbar_requested.emit(), "Open_toolbar", "", "Which tools, in what order")
	_action(box, "Top buttons", func() -> void: compact_buttons_requested.emit(), "Open_compact_buttons", "", "Which commands, in what order")
	_show(_shown if _pages.has(_shown) else "Pen")


func _preset_picker(box: VBoxContainer) -> void:
	var b := _value_button(settings.current_key_preset(), "Set_key_preset")
	b.icon = UiTheme.icon("chevron-down")
	b.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	b.custom_minimum_size.x = 170 * ui_scale
	Dropdown.mark(b)
	b.pressed.connect(func() -> void:
		var names: Array = settings.all_key_presets().keys()
		PickPanel.of(self, "Key preset", names, [], settings.current_key_preset(), func(v: String) -> void:
			settings.choose_key_preset(v)
			b.text = settings.current_key_preset()
			print("PENKEYS preset=%s" % v.replace(" ", "_"))))
	_row(box, "Key preset", "Default follows Clip Studio Paint").add_child(b)


func _sync_rows(box: VBoxContainer) -> void:
	_toggle(box, "Sync drawings with a folder", "files", "sync")
	var folder := _row(box, "")
	var where: Label = folder.get_meta("title")
	where.text = Settings.sync_folder(settings)
	where.add_theme_color_override("font_color", UiTheme.DIM)
	where.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	if DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE) and not OS.has_feature("mobile"):
		var choose := _value_button("Choose...", "Choose_sync_folder")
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
		var pick := _value_button("Choose...", "Choose_sync_folder")
		pick.icon = UiTheme.icon("folder")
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


## A card per tool with a switch for each section of its options.
func _view_cards() -> void:
	var cards := {}
	for key: String in option_sections:
		var tool := key.get_slice("/", 0)
		if not cards.has(tool):
			cards[tool] = _card("View", tool)
		var b := SwitchButton.of(not key in settings.get_value("interface", "hidden_sections"), (Vector2(42, 24) if _desktop else Vector2(54, 32)) * ui_scale)
		b.set_meta("ui_name", "Set_section_" + key.replace("/", "_").replace(" ", "_"))
		b.toggled.connect(func(on: bool) -> void:
			var hidden: Array = (settings.get_value("interface", "hidden_sections") as Array).duplicate()
			hidden.erase(key)
			if not on:
				hidden.append(key)
			settings.set_value("interface", "hidden_sections", hidden))
		_row(cards[tool], key.get_slice("/", 1)).add_child(b)


## The window and its two halves; returns the width left for the cards, in px.
func _frame(view: Vector2) -> float:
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
		skin.set_border_width_all(maxi(1, roundi(ui_scale)))
		skin.set_content_margin_all(maxi(1, roundi(ui_scale)))
		skin.shadow_color = Color(0, 0, 0, 0.3)
		skin.shadow_size = roundi(28 * ui_scale)
		middle.add_child(panel)
	else:
		panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(panel)
	panel.add_theme_stylebox_override("panel", skin)

	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 0)
	panel.add_child(split)
	var wide := (panel.custom_minimum_size.x if _desktop else view.x) / ui_scale
	var side_width := (240.0 if wide >= 760.0 else 180.0) * ui_scale
	var side := PanelContainer.new()
	side.custom_minimum_size.x = side_width
	var side_skin := _flat(UiTheme.DOCK.darkened(0.025), 0, 14)
	side_skin.border_color = UiTheme.EDGE
	side_skin.border_width_right = maxi(1, roundi(ui_scale))
	if _desktop:
		side_skin.corner_radius_top_left = roundi(15 * ui_scale)
		side_skin.corner_radius_bottom_left = roundi(15 * ui_scale)
	side.add_theme_stylebox_override("panel", side_skin)
	split.add_child(side)
	_sections = VBoxContainer.new()
	_sections.add_theme_constant_override("separation", roundi(4 * ui_scale))
	side.add_child(_sections)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", roundi(10 * ui_scale))
	top.custom_minimum_size.y = 56 * ui_scale
	_sections.add_child(top)
	if not _desktop:
		top.add_child(_close_button("chevron-left"))
	var name_of := Label.new()
	name_of.text = "Settings"
	name_of.theme_type_variation = "Heading"
	top.add_child(name_of)

	var main := MarginContainer.new()
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for edge in ["left", "right"]:
		main.add_theme_constant_override("margin_" + edge, roundi(24 * ui_scale))
	main.add_theme_constant_override("margin_top", roundi(14 * ui_scale))
	main.add_theme_constant_override("margin_bottom", roundi(8 * ui_scale))
	split.add_child(main)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", roundi(10 * ui_scale))
	main.add_child(column)
	var header := HBoxContainer.new()
	header.custom_minimum_size.y = 44 * ui_scale
	column.add_child(header)
	_page_title = Label.new()
	_page_title.theme_type_variation = "Heading"
	_page_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_page_title)
	if _desktop:
		header.add_child(_close_button("x"))
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS  # a bar in sight: more is there below
	_scroll.scroll_hint_mode = ScrollContainer.SCROLL_HINT_MODE_ALL  # a shade at the edge: more lies past
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.set_meta("scroll_list", true)  # a list that scrolls: what is below is there to scroll to
	column.add_child(_scroll)
	_pages_box = VBoxContainer.new()
	_pages_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_pages_box)
	var room := wide * ui_scale - side_width - 48 * ui_scale
	if not _desktop and room > PAGE_WIDTH * ui_scale:
		room = PAGE_WIDTH * ui_scale
		column.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		column.custom_minimum_size.x = room
	return room


func _close_button(icon_name: String) -> Button:
	var b := Button.new()
	b.icon = UiTheme.icon(icon_name)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2.ONE * (36.0 if _desktop else 46.0) * ui_scale
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.tooltip_text = "Close"
	b.set_meta("ui_name", "Close_settings")
	b.pressed.connect(close)
	return b


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(e: InputEvent) -> void:
	accept_event()  # modal: nothing reaches the page while it is open


var _last: VBoxContainer  # the rows of the card made last


func _flat(color: Color, radius: float, pad: float) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.set_corner_radius_all(roundi(radius * ui_scale))
	b.set_content_margin_all(pad * ui_scale)
	return b


## A section: its button down the left and its page, whose cards share the columns.
func _section(text: String) -> void:
	var b := Button.new()
	b.text = text
	b.icon = UiTheme.icon(SECTION_ICONS.get(text, "settings"))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.toggle_mode = true
	b.button_group = _group
	b.focus_mode = Control.FOCUS_NONE
	b.clip_text = true
	b.custom_minimum_size.y = (40.0 if _desktop else 52.0) * ui_scale
	b.add_theme_stylebox_override("normal", _flat(Color(0, 0, 0, 0), 9, 10))
	b.add_theme_stylebox_override("hover", _flat(UiTheme.HOVER, 9, 10))
	b.add_theme_stylebox_override("pressed", _flat(UiTheme.ACCENT, 9, 10))
	b.add_theme_stylebox_override("hover_pressed", _flat(UiTheme.ACCENT, 9, 10))
	b.set_meta("ui_name", "Settings_section_" + text.replace(" ", "_"))
	b.pressed.connect(_show.bind(text))
	_sections.add_child(b)
	_buttons[text] = b
	var page := HBoxContainer.new()
	page.add_theme_constant_override("separation", roundi(20 * ui_scale))
	_pages_box.add_child(page)
	_pages[text] = page
	_stacks = []
	_weights = []
	for k in _columns:
		var stack := VBoxContainer.new()
		stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stack.add_theme_constant_override("separation", roundi(8 * ui_scale))
		page.add_child(stack)
		_stacks.append(stack)
		_weights.append(0)


## A titled card in `section`, returned for its rows to go in.
func _card(section: String, title: String) -> VBoxContainer:
	if not _pages.has(section):
		_section(section)
	var k := 0
	for n in _weights.size():
		if _weights[n] < _weights[k]:
			k = n
	var caption := Label.new()
	caption.text = title
	caption.theme_type_variation = "Caption"
	_stacks[k].add_child(caption)
	var card := PanelContainer.new()
	var skin := _flat(UiTheme.DOCK.lightened(0.07 if UiTheme.dark else 0.7), 12, 0)
	skin.border_color = Color(UiTheme.EDGE, 0.7)
	skin.set_border_width_all(maxi(1, roundi(ui_scale)))
	skin.content_margin_left = 16 * ui_scale
	skin.content_margin_right = 16 * ui_scale
	card.add_theme_stylebox_override("panel", skin)
	_stacks[k].add_child(card)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 0)
	rows.set_meta("column", k)
	card.add_child(rows)
	_weights[k] += 1
	_last = rows
	return rows


func _show(section: String) -> void:
	_shown = section
	_page_title.text = section
	for k: String in _pages:
		_pages[k].visible = k == section
		_buttons[k].set_pressed_no_signal(k == section)
	_scroll.scroll_vertical = 0


## A new line in a card: a hairline above all but the first, then a box for it.
func _line(box: VBoxContainer, holder: BoxContainer) -> void:
	if box.get_child_count() > 0:
		var rule := HSeparator.new()
		var line := StyleBoxLine.new()
		line.color = Color(UiTheme.EDGE, 0.6)
		line.thickness = maxi(1, roundi(ui_scale))
		rule.add_theme_stylebox_override("separator", line)
		rule.add_theme_constant_override("separation", line.thickness)
		box.add_child(rule)
	var pad := MarginContainer.new()
	for edge in ["top", "bottom"]:
		pad.add_theme_constant_override("margin_" + edge, roundi((7.0 if _desktop else 10.0) * ui_scale))
	pad.add_child(holder)
	box.add_child(pad)
	_weights[box.get_meta("column")] += 1


## A row's words: its name, and under it what it means.
func _words(text: String, hint: String) -> VBoxContainer:
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.add_theme_constant_override("separation", roundi(2 * ui_scale))
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(l)
	if hint != "":
		var small := Label.new()
		small.text = hint
		small.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		small.add_theme_color_override("font_color", UiTheme.DIM)
		small.add_theme_font_size_override("font_size", UiTheme.font_px(10.5, ui_scale))
		words.add_child(small)
	return words


## A row with its words on the left; the control is added to what is returned.
func _row(box: VBoxContainer, text: String, hint := "") -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(14 * ui_scale))
	row.custom_minimum_size.y = (34.0 if _desktop else 44.0) * ui_scale
	var words := _words(text, hint)
	row.add_child(words)
	row.set_meta("title", words.get_child(0))
	_line(box, row)
	return row


func _toggle(box: VBoxContainer, text: String, section: String, key: String, hint := "") -> void:
	var b := SwitchButton.of(settings.get_value(section, key), (Vector2(42, 24) if _desktop else Vector2(54, 32)) * ui_scale)
	b.set_meta("ui_name", "Set_" + key)
	b.toggled.connect(func(on: bool) -> void: settings.set_value(section, key, on))
	_row(box, text, hint).add_child(b)


## The whole interface's size on a slider, applied when it is let go (the
## interface is built again, so not at every step of the drag).
func _scale_row(box: VBoxContainer, label := "Interface scale", key := "ui_scale", ui_name := "Set_ui_scale") -> void:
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
	var holder := HBoxContainer.new()
	holder.add_child(slider)
	_line(box, holder)


## A setting with fixed values: all of them in sight as segments when they are
## few and short, else a button with the one in use, which lists them.
func _choice(box: VBoxContainer, text: String, section: String, key: String, values: Array, names: Array, hint := "") -> void:
	var picked := func(v: Variant) -> void:
		settings.set_value(section, key, v)
		if section == "canvas" and key == "page_width":  # sizes come in pairs
			settings.set_value("canvas", "page_height", [3508, 4096, 2953, 3000][values.find(v)])
	if values.size() <= SEGMENTS and "".join(PackedStringArray(names)).length() <= SEGMENT_CHARS:
		_segments(box, text, hint, key, values, names, settings.get_value(section, key), picked)
		return
	var b := _value_button("", "Set_" + key)
	b.icon = UiTheme.icon("chevron-down")
	b.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	b.custom_minimum_size.x = 170 * ui_scale
	var show := func() -> void:
		var k := values.find(settings.get_value(section, key))
		b.text = str(names[k] if k >= 0 else settings.get_value(section, key))
	show.call()
	Dropdown.mark(b)
	b.pressed.connect(func() -> void:
		PickPanel.of(self, text, values, names, settings.get_value(section, key), func(v: Variant) -> void:
			picked.call(v)
			show.call()))
	_row(box, text, hint).add_child(b)


## Beside the words in a desktop window; under them, full width, on a tablet.
func _segments(box: VBoxContainer, text: String, hint: String, key: String, values: Array, names: Array, now: Variant, picked: Callable) -> void:
	var track := PanelContainer.new()
	track.add_theme_stylebox_override("panel", _flat(UiTheme.BUTTON, 10, 3))
	track.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(2 * ui_scale))
	track.add_child(row)
	var group := ButtonGroup.new()
	var chosen := _flat(UiTheme.DOCK.lightened(0.22 if UiTheme.dark else 1.0), 8, 0)
	chosen.shadow_color = Color(0.08, 0.09, 0.16, 0.2)
	chosen.shadow_size = roundi(3 * ui_scale)
	for k in values.size():
		var b := Button.new()
		b.text = names[k]
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = values[k] == now
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 30.0 if _desktop else 40.0) * ui_scale
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var plain := _flat(Color(0, 0, 0, 0), 8, 0)
		var hover := _flat(UiTheme.HOVER, 8, 0)
		for style in [["normal", plain], ["hover", hover], ["pressed", chosen], ["hover_pressed", chosen]]:
			var skin: StyleBoxFlat = style[1].duplicate()
			skin.content_margin_left = 11 * ui_scale
			skin.content_margin_right = 11 * ui_scale
			b.add_theme_stylebox_override(style[0], skin)
		var ink := UiTheme.ACCENT if UiTheme.dark == false else UiTheme.TEXT
		b.add_theme_color_override("font_pressed_color", ink)
		b.add_theme_color_override("font_hover_pressed_color", ink)
		b.set_meta("ui_name", "Set_%s_%d" % [key, k])
		b.pressed.connect(picked.bind(values[k]))
		row.add_child(b)
	if _desktop:
		_row(box, text, hint).add_child(track)
		return
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", roundi(8 * ui_scale))
	stack.add_child(_words(text, hint))
	stack.add_child(track)
	_line(box, stack)


func _value_button(text: String, ui_name: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = (32.0 if _desktop else 44.0) * ui_scale
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.set_meta("ui_name", ui_name)
	return b


## A row that opens something else: the whole of it is the button.
func _action(box: VBoxContainer, text: String, cb: Callable, ui_name: String, value := "", hint := "") -> void:
	var row := _row(box, text, hint)
	var go := _value_button(value, ui_name)
	go.icon = UiTheme.icon("chevron-right")
	go.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT if value != "" else HORIZONTAL_ALIGNMENT_CENTER
	go.custom_minimum_size.x = go.custom_minimum_size.y
	go.pressed.connect(cb)
	row.add_child(go)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	var down := [Vector2.INF]  # where the press was: a drag that scrolls must not open it
	row.gui_input.connect(func(e: InputEvent) -> void:
		if not (e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT):
			return
		if e.pressed:
			down[0] = e.global_position
		elif down[0].distance_to(e.global_position) < 8.0 * ui_scale:
			cb.call())
