class_name SettingsPanel
extends Control

## Preferences: sections down the left, the one picked as titled cards, written on change.
## A window over a dimmed screen on a desktop; the whole screen in two columns on a tablet.

signal closed
signal scale_changed  # a new interface scale picked: it takes a restart
signal theme_chosen(name: String)
signal workspace_chosen(name: String)
signal workspace_saved(name: String)
signal workspace_export(with_keys: bool)
signal workspace_import
signal arrange_compact  # Compact layout > Arrange on the screen: the settings close, the parts can be dragged

var settings: Settings
var ui_scale := 1.0
const WINDOW := Vector2(1000, 740)  # dp, the desktop window at most
const PAGE_WIDTH := 1100.0  # dp, the tablet's two columns at most
const COLUMNS_FROM := 780.0  # dp of room for a second column
const SEGMENTS := 5  # more values than this, or longer names than SEGMENT_CHARS, open a list
const SEGMENT_CHARS := 30
var option_sections: Array = []  # every tool option section there is, as "Tool/Section"
const SECTION_ICONS := {"View": "eye", "Pen": "pen-tool", "Interface": "layout-dashboard", "Canvas": "file-plus", "Files": "save", "Keys": "keyboard", "Toolbars": "layout-grid"}
## The bars that hold buttons the user picks: [setting, title, what it is]. Each is edited on a page of its own.
const BARS := [["compact_tools", "Compact toolbar", "What the pill on the left of the compact interface holds, top to bottom."],
		["compact_buttons", "Compact top buttons", "The round buttons at the top left of the compact interface."],
		["command_bar", "Command bar", "The buttons in the top bar after the pen's own; those it has no room for are left out from the end."],
		["quick_access", "Quick access", "The buttons under QUICK ACCESS in the layer dock."],
		["menu_quick", "Menu quick buttons", "The buttons at the top of the menu, above its sections. Six at most.", 6],
		["remote_buttons", "Phone buttons", "The buttons the phone remote shows, in this order."]]
var actions: Dictionary  # action -> name, from main.gd
var toolbar_items: Array  # [action, icon], from main.gd
var workspaces_builtin: Array = []
var workspace_notes: Dictionary = {}  # built-in preset -> what it is for
var panels: Panels  # where each panel is, for the Panels card
var remote_urls: Callable  # -> PackedStringArray, while the remote runs
var pressure: PressurePanel  # the pad on the Pen page, which the pen reaches through main.gd
var keys: KeysPage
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
var _back: Button  # on a page reached from a section, back to it
var _parent := {}  # page -> the section it was opened from
var _makers := {}  # page -> [its section, what fills it]
var _fillers := {}  # section -> [what fills it, its columns, their weights], until it is first shown
static var _shown := "Pen"  # the section or page picked last time, opened again


func open(s: Settings, scale: float, desktop := false) -> void:
	settings = s
	ui_scale = scale
	_desktop = desktop
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var view := get_viewport_rect().size
	var room := _frame(view)
	_columns = 2 if not desktop and room >= COLUMNS_FROM * ui_scale else 1

	_build()


## Every section, down the left in order; each page filled from the settings the first time it shows.
func _build() -> void:
	_later("Pen", _fill_pen)
	_later("Interface", _fill_interface)
	if not option_sections.is_empty():
		_later("View", _view_cards)
	_later("Canvas", _fill_canvas)
	_later("Files", _fill_files)
	_later("Keys", _fill_keys)
	_later("Toolbars", _fill_toolbars)
	_open_page(_shown)


func _later(section: String, fill: Callable) -> void:
	_section(section)
	_fillers[section] = [fill, _stacks, _weights]


func _fill(section: String) -> void:
	if not _fillers.has(section):
		return
	var job: Array = _fillers[section]
	_fillers.erase(section)
	var stacks := _stacks
	var weights := _weights
	_stacks = job[1]
	_weights = job[2]
	job[0].call()
	_stacks = stacks
	_weights = weights


func _fill_pen() -> void:
	_card("Pen", "Pressure")
	var box := _last
	pressure = PressurePanel.new()
	pressure.build(box, settings, ui_scale, self)
	_choice(box, "Least pressure that inks", "pen", "pressure_floor", [0.0, 0.03, 0.06, 0.1, 0.15], ["Off", "3%", "6%", "10%", "15%"])
	_choice(box, "Pressure smoothing", "pen", "pressure_smooth", [0.0, 0.3, 0.6, 0.85], ["Off", "Light", "Medium", "Strong"])
	var drivers := [""]
	for i in DisplayServer.tablet_get_driver_count():
		if DisplayServer.tablet_get_driver_name(i) in ["winink", "wintab"]:
			drivers.append(DisplayServer.tablet_get_driver_name(i))
	if drivers.size() > 2:
		_choice(box, "Tablet driver", "pen", "tablet_driver", drivers, drivers.map(func(d: String) -> String: return {"": "Automatic", "winink": "Windows Ink", "wintab": "Wintab"}[d]),
				"If the pen draws without pressure, try the other one")
	box = _card("Pen", "Lines")
	_toggle(box, "Prediction", "pen", "prediction")
	if OS.get_name() == "Android":
		_toggle(box, "Instant stroke preview", "pen", "front_ink", "Android draws the line under the pen before Pawlette does: less lag, but it is not the brush, and it changes when the pen lifts")
	_toggle(box, "Steady fast lines less", "pen", "speed_stab")
	_choice(box, "Smart smoothing", "pen", "smart_smoothing", [0, 1, 2, 3], ["Off", "Light", "Medium", "Strong"], "After the line, corners kept")
	_toggle(box, "Vector eraser goes past line ends", "pen", "eraser_pass_t", "Erasing up to a crossing, lines that only end on it don't stop it")
	box = _card("Pen", "Hands")
	_toggle(box, "Palm rejection while drawing", "pen", "palm_rejection")
	_toggle(box, "Two-finger pan, pinch and turn", "pen", "finger_gestures")
	box = _card("Pen", "Each layer remembers")
	_toggle(box, "Its colour and opacity", "pen", "layer_color")
	_toggle(box, "Its brush and size", "pen", "layer_brush")


func _fill_interface() -> void:
	var box := _card("Interface", "Appearance")
	_scale_row(box)
	_scale_row(box, "Text size", "text_scale", "Set_text_scale")
	_choice(box, "Size of buttons and rows", "interface", "control_size", ["compact", "standard", "large"],
			["Compact", "Standard", "Large"], "Applies after restart")
	box = _card("Interface", "Layout")
	_choice(box, "Layout", "interface", "layout", ["auto", "tablet", "desktop"], ["Automatic", "Tablet", "Desktop"], "Automatic picks desktop on a computer")
	_toggle(box, "Left-handed layout", "interface", "left_handed")
	_toggle(box, "Side panels slide in and out", "interface", "animations")
	_toggle(box, "Status line", "interface", "show_hud")
	_toggle(box, "Show the cycle of a shared key", "interface", "cycle_widget", "A key with several functions shows them, the one it ran marked")
	_theme_card(_card("Interface", "Theme"))
	box = _card("Interface", "Moodboard")
	_choice(box, "Switch effect", "interface", "moodboard_effect", ["grow", "cards", "flip"],
			["Grows from the button", "Cards crossing", "Flip over"], "How the canvas and the moodboard change places")
	_seconds_row(box, "Switch time", "moodboard_time", 0.0, 0.6, "Instant")
	_seconds_row(box, "Hold to peek", "moodboard_hold", 0.15, 1.0)
	_panels_card(_card("Interface", "Panels"))
	_page_action(_card("Interface", "Presets"), "Interface presets", "Interface presets", _presets_page,
			"Back to the defaults, ready-made layouts, yours saved and loaded")


func _fill_canvas() -> void:
	var box := _card("Canvas", "Page")
	_choice(box, "New page size", "canvas", "page_width", [2480, 2953, 2150, 3000],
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


func _fill_files() -> void:
	var box := _card("Files", "Saving")
	_choice(box, "Keep unsaved changes after", "files", "autosave_delay", [1.0, 2.0, 5.0, 10.0], ["1 s", "2 s", "5 s", "10 s"])
	_choice(box, "Recovery copy every", "files", "backup_every", [60.0, 120.0, 300.0, 600.0], ["1 min", "2 min", "5 min", "10 min"])
	box = _card("Files", "Export")
	_choice(box, "Timelapse length", "files", "timelapse_seconds", [10, 20, 30, 60, 120, 180, 300], ["10 s", "20 s", "30 s", "60 s", "120 s", "180 s", "300 s"])
	_toggle(box, "Smaller timelapse file", "files", "timelapse_small", "720 px, lower quality")
	_choice(box, "An exported GIF plays", "files", "gif_plays", [0, 1, 2, 3, 5], ["Forever", "Once", "Twice", "3 times", "5 times"])
	if not OS.has_feature("play"):  # the Google Play build cannot ask for the shared storage the sync walks
		_sync_rows(_card("Files", "Sync"))
	if not OS.has_feature("mobile") and not UpdateCheck.from_store():  # nightlies are desktop builds
		_choice(_card("Files", "Updates"), "Tell me about", "updates", "channel", ["stable", "nightly"], ["Stable versions", "Nightlies too"],
				"A nightly is a build of the latest changes, on the days there are any: it can have faults, so keep copies of your drawings")


func _fill_keys() -> void:
	keys = KeysPage.new()
	add_child(keys)
	keys.build(self)


func _fill_toolbars() -> void:
	var box := _card("Toolbars", "Compact interface")
	_page_action(box, "Compact layout", "Compact layout", _compact_page, "Which parts show and where they go")
	box = _card("Toolbars", "Bars")
	for bar: Array in BARS.slice(0, 5):
		_bar_page(box, bar)
	_remote_card(_card("Toolbars", "Phone as remote"))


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
	_back = Button.new()
	_back.icon = UiTheme.icon("chevron-left")
	_back.focus_mode = Control.FOCUS_NONE
	_back.custom_minimum_size = Vector2.ONE * (36.0 if _desktop else 46.0) * ui_scale
	_back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_back.tooltip_text = "Back"
	_back.set_meta("ui_name", "Settings_back")
	_back.visible = false
	_back.pressed.connect(func() -> void: _show(_parent.get(_shown, "Pen")))
	header.add_child(_back)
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
## A page opened from a section (`from`) has no button: a back arrow leads to it.
func _section(text: String, from := "") -> void:
	if from == "":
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
	else:
		_parent[text] = from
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


## A row that opens a page of its own, made the first time it shows by `fill` (given the page's name).
func _page_action(box: VBoxContainer, text: String, page: String, fill: Callable, hint := "") -> void:
	_makers[page] = [_shown_section_of(box), fill]
	_action(box, text, _open_page.bind(page), "Open_" + page.replace(" ", "_"), "", hint)


func _open_page(page: String) -> void:
	if not _pages.has(page) and not _makers.has(page):  # a page of a section not filled yet
		for section: String in _fillers.keys():
			_fill(section)
	if not _pages.has(page) and _makers.has(page):
		var stacks := _stacks
		var weights := _weights
		_section(page, _makers[page][0])
		_makers[page][1].call(page)
		_stacks = stacks
		_weights = weights
	_show(page if _pages.has(page) else "Pen")


## The section whose page holds this card's rows.
func _shown_section_of(box: Control) -> String:
	for k: String in _pages:
		if _pages[k].is_ancestor_of(box):
			return k
	return _shown


## Everything made again from the settings (a key set or workspace kept, the remote switched).
func rebuild() -> void:
	var at := _scroll.scroll_vertical
	var shown := _shown
	for k: String in _pages:
		_pages[k].queue_free()
	for b: Button in _buttons.values():
		b.queue_free()
	for c in get_children():
		if c is KeysPage or c is BarPage:
			c.queue_free()
	_pages = {}
	_buttons = {}
	_parent = {}
	_makers = {}
	_fillers = {}
	_group = ButtonGroup.new()
	_shown = shown
	_build()
	await get_tree().process_frame
	_scroll.scroll_vertical = at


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
	_fill(section)
	_shown = section
	_page_title.text = section
	var lit: String = _parent.get(section, section)
	for k: String in _pages:
		_pages[k].visible = k == section
	for k: String in _buttons:
		_buttons[k].set_pressed_no_signal(k == lit)
	_back.visible = _parent.has(section)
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


## A time on a slider, from `least` to `most` seconds; `none` is what 0 reads as.
func _seconds_row(box: VBoxContainer, label: String, key: String, least: float, most: float, none := "") -> void:
	var slider := ValueSlider.new()
	slider.label = label
	slider.linear = true
	slider.in_scroll = true
	slider.min_value = least
	slider.max_value = most
	slider.snap_of = func(v: float) -> float: return snappedf(v, 0.05)
	slider.shown = func(v: float) -> String: return none if none != "" and v <= 0.0 else "%.2f s" % v
	slider.default_value = Settings.DEFAULTS["interface"][key]
	slider.set_value_quietly(float(settings.get_value("interface", key)))
	slider.custom_minimum_size.y = 40 * ui_scale
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.set_meta("ui_name", "Set_" + key)
	slider.released.connect(func(v: float) -> void: settings.set_value("interface", key, v))
	var holder := HBoxContainer.new()
	holder.add_child(slider)
	_line(box, holder)


## A setting with fixed values: all of them in sight as segments when they are
## few and short, else a button with the one in use, which lists them.
func _choice(box: VBoxContainer, text: String, section: String, key: String, values: Array, names: Array, hint := "") -> void:
	var picked := func(v: Variant) -> void:
		settings.set_value(section, key, v)
		if section == "canvas" and key == "page_width":  # sizes come in pairs
			settings.set_value("canvas", "page_height", [3508, 4169, 3035, 3000][values.find(v)])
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


## The app's colours, each theme shown by its own surfaces and accent; a tap
## builds the interface again in it, and the settings open again after.
func _theme_card(box: VBoxContainer) -> void:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", roundi(8 * ui_scale))
	grid.add_theme_constant_override("v_separation", roundi(8 * ui_scale))
	var now: String = settings.get_value("interface", "theme")
	for t: Array in UiTheme.THEMES:
		var c := UiTheme.theme_colors(t[0])
		var b := Button.new()
		b.toggle_mode = true
		b.button_pressed = t[0] == now
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 72) * ui_scale
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = t[0] + (" (dark)" if c["dark"] else "")
		b.set_meta("ui_name", "Theme_" + t[0])
		b.pressed.connect(func() -> void:
			if t[0] != now:
				theme_chosen.emit(t[0]))
		var swatch := _Swatch.new()
		swatch.colors = c
		swatch.label = t[0]
		swatch.ui_scale = ui_scale
		swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		swatch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, roundi(5 * ui_scale))
		b.add_child(swatch)
		grid.add_child(b)
	var holder := HBoxContainer.new()
	holder.add_child(grid)
	_line(box, holder)


## The panels as they are, kept by name and brought back in one tap; the user's own can go.
## The whole interface kept by name (panels, bars, buttons): back to the defaults, the built-in ones,
## the user's own saved, and files to take them to another device.
func _presets_page(page: String) -> void:
	var own: Array = (settings.get_value("interface", "workspaces") as Dictionary).keys()
	own.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	var now: String = settings.get_value("interface", "workspace")
	var built := _card(page, "Ready-made")
	var yours := _card(page, "Yours")
	if own.is_empty():
		_line(yours, _words("None saved yet: name the interface as it is now and save it.", ""))
	var box: VBoxContainer
	for name: String in workspaces_builtin + own:
		var mine := name in own and not name in workspaces_builtin
		box = yours if mine else built
		var row := _row(box, "Back to the defaults" if name == "Default" else name, "" if mine else workspace_notes.get(name, ""))
		var use := _value_button("In use" if name == now else ("Reset" if name == "Default" else "Use"), "Workspace_" + name.replace(" ", "_"))
		use.icon = UiTheme.icon("check" if name == now else "layout-dashboard")
		use.pressed.connect(func() -> void:
			workspace_chosen.emit(name)
			rebuild.call_deferred())
		row.add_child(use)
		if mine:
			var del := _value_button("", "Workspace_delete_" + name.replace(" ", "_"))
			del.icon = UiTheme.icon("trash-2")
			del.tooltip_text = "Delete this workspace"
			del.custom_minimum_size.x = del.custom_minimum_size.y
			del.pressed.connect(func() -> void:
				var all: Dictionary = settings.get_value("interface", "workspaces").duplicate(true)
				all.erase(name)
				settings.set_value("interface", "workspaces", all)
				rebuild.call_deferred())
			row.add_child(del)
	box = yours
	var field := LineEdit.new()
	field.placeholder_text = "Name for the interface as it is now"
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.custom_minimum_size.y = (32.0 if _desktop else 44.0) * ui_scale
	field.set_meta("ui_name", "Workspace_name")
	var keep := _value_button("Save", "Workspace_save")
	keep.icon = UiTheme.icon("save")
	var save := func() -> void:
		var name := field.text.strip_edges()
		if name == "":
			field.placeholder_text = "Give it a name first"
			return
		workspace_saved.emit(name)
		rebuild.call_deferred()
	keep.pressed.connect(save)
	field.text_submitted.connect(func(_t: String) -> void: save.call())
	var holder := HBoxContainer.new()
	holder.add_theme_constant_override("separation", roundi(8 * ui_scale))
	holder.add_child(field)
	holder.add_child(keep)
	_line(box, holder)
	box = _card(page, "Files")
	var files := HBoxContainer.new()
	files.add_theme_constant_override("separation", roundi(8 * ui_scale))
	var with_keys := CheckBox.new()
	with_keys.text = "Include keys and shortcuts"
	with_keys.focus_mode = Control.FOCUS_NONE
	with_keys.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	with_keys.set_meta("ui_name", "Workspace_with_keys")
	files.add_child(with_keys)
	var out := _value_button("Save to file...", "Workspace_export")
	out.icon = UiTheme.icon("share")
	out.pressed.connect(func() -> void: workspace_export.emit(with_keys.button_pressed))
	files.add_child(out)
	var into := _value_button("Load...", "Workspace_import")
	into.icon = UiTheme.icon("import")
	into.pressed.connect(func() -> void: workspace_import.emit())
	files.add_child(into)
	_line(box, files)


## Every panel and where it is: beside the tools, on the other side, floating over the canvas, or hidden.
func _panels_card(box: VBoxContainer) -> void:
	if panels == null:
		return
	var ids := ["beside", "other", "floating", "hidden"]
	var names := ["Beside the tools", "Other side", "Floating", "Hidden"]
	for id: String in panels.all_ids():
		if not panels.frames.has(id):
			continue
		var now: String = "hidden" if panels.hidden(id) else {"strip": "beside", "other": "other", "floating": "floating"}.get(panels.where(id), "hidden")
		var pick := _value_button(names[ids.find(now)], "Panel_place_" + id.replace("/", "_"))
		pick.icon = UiTheme.icon("chevron-down")
		pick.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		pick.custom_minimum_size.x = 170 * ui_scale
		Dropdown.mark(pick)
		pick.pressed.connect(func() -> void:
			var at: String = "hidden" if panels.hidden(id) else {"strip": "beside", "other": "other", "floating": "floating"}.get(panels.where(id), "hidden")
			PickPanel.of(self, panels.title_of(id), ids, names, at, func(to: String) -> void:
				if to == "hidden":
					panels.hide_module(id)
				elif panels.hidden(id) and {"beside": "strip", "other": "other"}.get(to, "floating") == panels.where(id):
					panels.show_module(id)  # back where it was, not at the end
				else:
					panels.move(id, {"beside": "strip", "other": "other"}.get(to, "floating"), -1, Vector2(120, 120) * ui_scale)
				pick.text = names[ids.find(to)]))
		_row(box, panels.title_of(id)).add_child(pick)
	var reset := _value_button("Put every panel back", "Panels_reset")
	reset.icon = UiTheme.icon("rotate-ccw")
	reset.pressed.connect(func() -> void:
		panels.reset()
		rebuild.call_deferred())
	_row(box, "Drag a panel by its grip to move it", "Drop it on a side to dock it there, or on the canvas to float it").add_child(reset)


## The phone remote: on or off, where the phone opens it, and its buttons.
func _remote_card(box: VBoxContainer) -> void:
	var on: bool = settings.get_value("interface", "remote")
	var b := SwitchButton.of(on, (Vector2(42, 24) if _desktop else Vector2(54, 32)) * ui_scale)
	b.set_meta("ui_name", "Remote_power")
	b.toggled.connect(func(v: bool) -> void:
		settings.set_value("interface", "remote", v)
		rebuild.call_deferred())  # again, now with the address
	_row(box, "Phone as remote", "A phone on the same Wi-Fi opens a page of shortcut buttons; each tap acts here. Nothing leaves your network.").add_child(b)
	if on:
		var urls: PackedStringArray = remote_urls.call() if remote_urls.is_valid() else PackedStringArray()
		if urls.is_empty():
			_row(box, "No local network found", "Join a Wi-Fi network first")
		else:
			var row := _row(box, "On the phone, open", "\n".join(urls))
			var qr := TextureRect.new()
			qr.texture = _qr(urls[0])
			qr.custom_minimum_size = Vector2(120, 120) * ui_scale
			qr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			qr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			qr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			qr.set_meta("ui_name", "Remote_url")
			row.add_child(qr)
	_bar_page(box, BARS[5])


## A row opening the page where one bar's buttons are picked and put in order.
## Compact layout: each part of the compact interface shown or put away, and where it goes,
## with the screen in small on top showing where the choices put each part.
func _compact_page(page: String) -> void:
	var box := _card(page, "Preview")
	var preview := _LayoutPreview.new()
	preview.settings = settings
	preview.ui_scale = ui_scale
	var holder := HBoxContainer.new()
	holder.add_child(preview)
	_line(box, holder)
	box = _card(page, "Parts")
	for part: Array in [["layers", "Layers", "Put away: the layer menu still opens them"], ["size", "Size slider", ""],
			["opacity", "Opacity slider", ""], ["options", "Tool options", "The tool in use's own buttons: move, eyedropper, close…"],
			["fast", "Fast palette", "The colours collected off the picture, after the main buttons when it fits"]]:
		var b := SwitchButton.of(not part[0] in settings.get_value("interface", "compact_hide"),
				(Vector2(42, 24) if _desktop else Vector2(54, 32)) * ui_scale)
		b.set_meta("ui_name", "Set_compact_show_" + part[0])
		b.toggled.connect(func(on: bool) -> void:
			var hide: Array = (settings.get_value("interface", "compact_hide") as Array).duplicate()
			hide.erase(part[0])
			if not on:
				hide.append(part[0])
			settings.set_value("interface", "compact_hide", hide))
		_row(box, part[1], part[2]).add_child(b)
	box = _card(page, "Main buttons")
	_choice(box, "Where", "interface", "compact_main_at", ["top_left", "top_right", "bottom_left"],
			["Top left", "Top right", "Bottom left"], "Undo, redo, paste and your round buttons")
	_toggle(box, "Undo and redo in their own pill", "interface", "compact_undo_apart",
			"At the bottom left, where the hand that is not drawing finds them")
	box = _card(page, "Tool options and sliders")
	_choice(box, "Tool options", "interface", "compact_options_at", ["beside", "top_centre", "under_tools"],
			["Beside the main buttons", "Top centre", "Under the tools"])
	_choice(box, "Size and opacity", "interface", "compact_sliders_at", ["bottom", "top", "beside_tools"],
			["Bottom", "Top", "Beside the tools"])
	box = _card(page, "Layers")
	_choice(box, "Side", "interface", "compact_layers_side", ["left", "right"], ["Left", "Right"],
			"The tools take the other side")
	_choice(box, "Thumbnails", "interface", "compact_layers_thumbs", ["small", "medium", "large"], ["Small", "Medium", "Large"])
	_toggle(box, "Drawer", "interface", "compact_layers_drawer", "Opens wide when you pull the tab. Off: the column only, with its thumbnails")
	box = _card(page, "Buttons")
	_bar_page(box, BARS[0])
	_bar_page(box, BARS[1])
	box = _card(page, "On the screen")
	_action(box, "Arrange on the screen", func() -> void: arrange_compact.emit(), "Compact_arrange", "",
			"Drag the parts where you want them, over your drawing")
	_action(box, "Back to the defaults", func() -> void:
		for key in ["compact_hide", "compact_main_at", "compact_undo_apart", "compact_options_at", "compact_sliders_at",
				"compact_layers_side", "compact_layers_thumbs", "compact_layers_drawer", "compact_spots"]:
			settings.set_value("interface", key, (Settings.DEFAULTS["interface"][key] as Variant).duplicate() \
					if Settings.DEFAULTS["interface"][key] is Array or Settings.DEFAULTS["interface"][key] is Dictionary \
					else Settings.DEFAULTS["interface"][key])
		rebuild(), "Compact_defaults")


func _bar_page(box: VBoxContainer, bar: Array) -> void:
	_page_action(box, bar[1], bar[1], func(page: String) -> void:
		var editor := BarPage.new()
		editor.most = bar[3] if bar.size() > 3 else 0
		add_child(editor)
		editor.build(self, page, bar[0], bar[2]))


## The address as a QR code, a white margin round it so phones read it.
static func _qr(text: String) -> Texture2D:
	var code: Dictionary = Formats.qr(text)
	if code.is_empty():
		return null
	var n: int = code["size"]
	var dark: PackedByteArray = code["dark"]
	var img := Image.create(n + 8, n + 8, false, Image.FORMAT_L8)
	img.fill(Color.WHITE)
	for y in n:
		for x in n:
			if dark[y * n + x]:
				img.set_pixel(x + 4, y + 4, Color.BLACK)
	return ImageTexture.create_from_image(img)


class _Swatch:
	extends Control

	var colors := {}
	var label := ""
	var ui_scale := 1.0

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, colors["dock"])
		draw_rect(r, colors["edge"], false, 1.0)
		var s := ui_scale
		draw_rect(Rect2(Vector2(6, 6) * s, Vector2(size.x - 12 * s, 14 * s)), colors["button"])
		draw_rect(Rect2(Vector2(6, 6) * s, Vector2(size.x * 0.45, 14 * s)), colors["accent"])
		draw_rect(Rect2(Vector2(6 * s, 24 * s), Vector2(size.x - 12 * s, 8 * s)), colors["inset"])
		draw_string(get_theme_default_font(), Vector2(6 * s, size.y - 8 * s), label, HORIZONTAL_ALIGNMENT_LEFT, size.x - 12 * s, roundi(13 * s), colors["text"])


## Compact layout's preview: the window in small, each part where the settings put it (laid out
## as CompactShell does, in rough sizes); a part put away shows faint.
class _LayoutPreview:
	extends Control

	var settings: Settings
	var ui_scale := 1.0
	var _k := 1.0  # preview px per dp
	var _at := Vector2.ZERO

	func _ready() -> void:
		custom_minimum_size.y = 210 * ui_scale
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		settings.changed.connect(_on_changed)
		resized.connect(queue_redraw)

	func _on_changed(section: String, _key: String) -> void:
		if section == "interface":
			queue_redraw()

	func _v(key: String) -> Variant:
		return settings.get_value("interface", key)

	func _draw() -> void:
		var screen := get_viewport_rect().size / ui_scale  # dp
		var room := size - Vector2(8, 8) * ui_scale
		_k = minf(room.x / screen.x, room.y / screen.y)
		_at = ((size - screen * _k) * 0.5).round()
		var whole := Rect2(_at, screen * _k)
		var back := StyleBoxFlat.new()
		back.bg_color = Color(UiTheme.TEXT, 0.16)
		back.set_corner_radius_all(roundi(8 * ui_scale))
		draw_style_box(back, whole)
		var W := screen.x
		var H := screen.y
		var m := 12.0
		var hide: Array = _v("compact_hide")
		var tools_right: bool = _v("compact_layers_side") == "left"
		var apart: bool = _v("compact_undo_apart")
		var opts_at: String = _v("compact_options_at")
		var sl_at: String = _v("compact_sliders_at")
		var main_at: String = _v("compact_main_at")
		var parts := {}  # name -> Rect2 in dp
		var menu := Rect2(W - 56 - m, m, 56, 56)
		var mode := Rect2(m, H - 48 - m, 48, 48)
		var foot_from := mode.end.x + m
		var foot_x := foot_from
		var foot_y := H - m
		if apart:
			parts["undo"] = Rect2(foot_x, H - 56 - m, 100, 56)
			foot_x = parts["undo"].end.x + m
			foot_y = parts["undo"].position.y
		var opts_w := 120.0
		var main_w := 8.0 + (52.0 if apart else 148.0) + (opts_w if opts_at == "beside" else 0.0) \
				+ 52.0 * (_v("compact_buttons") as Array).size()
		match main_at:
			"top_right":
				parts["main"] = Rect2(menu.position.x - main_w - m, m, main_w, 56)
			"bottom_left":
				parts["main"] = Rect2(foot_x, H - 56 - m, main_w, 56)
				foot_x = parts["main"].end.x + m
				foot_y = minf(foot_y, H - 56 - m)
			_:
				parts["main"] = Rect2(m, m, main_w, 56)
		var top := m + 56 + m
		var foot := H - m if tools_right else mode.position.y - m
		var under := opts_at == "under_tools"
		var under_h := 56.0 + m if under else 0.0
		var tools_h := minf((_v("compact_tools") as Array).size() * 48.0 + 150.0, foot - top - under_h)
		var tools := Rect2(W - 64 - m if tools_right else m, 0, 64, tools_h)
		tools.position.y = clampf((H - tools_h - under_h) * 0.5 - m * 2.0, top, foot - under_h - tools_h)
		parts["tools"] = tools
		if opts_at == "top_centre":
			parts["options"] = Rect2((W - opts_w) * 0.5, m, opts_w, 56)
		elif under:
			parts["options"] = Rect2(W - opts_w - m if tools_right else m, tools.end.y + m, opts_w, 56)
		var inner := tools.position.x - m if tools_right else tools.end.x + m
		var thumb: float = {"small": 44.0, "medium": 56.0, "large": 72.0}.get(_v("compact_layers_thumbs"), 56.0)
		var col := Rect2(0, top, thumb + 24.0, minf(H - top - 48 - m * 3.0, 760.0))
		col.position.x = m if tools_right else W - col.size.x - m
		parts["layers"] = col
		var col_room := col.size.x + m + 14.0 if not "layers" in hide else m
		var size_r := Rect2()
		var opacity_r := Rect2()
		if sl_at == "beside_tools":
			var low_end := foot if tools_right else minf(H - m, foot_y - m)
			var long := minf(340.0, low_end - top)
			var x := inner - 104.0 if tools_right else inner
			var y := clampf(tools.get_center().y - long * 0.5, top, low_end - long)
			size_r = Rect2(x, y, 48, long)
			opacity_r = Rect2(x + 56, y, 48, long)
			inner = x - m if tools_right else x + 104.0 + m
		var lo := col_room if tools_right else inner
		var hi := inner if tools_right else W - col_room
		var low := H - m
		if foot_x > foot_from:
			low = foot_y - m
		if sl_at == "top":
			var x0 := lo + (hi - lo - 704.0) * 0.5
			size_r = Rect2(x0, top, 340, 48)
			opacity_r = Rect2(x0 + 364, top, 340, 48)
			top += 48 + m
		elif sl_at != "beside_tools":
			var from := maxf(lo, foot_x) if foot_x > foot_from else lo
			var x0 := from + (hi - from - 704.0) * 0.5
			size_r = Rect2(x0, H - 48 - m, 340, 48)
			opacity_r = Rect2(x0 + 364, H - 48 - m, 340, 48)
			low = minf(low, H - 48 - m * 2.0)
		var spots: Dictionary = _v("compact_spots")
		for part: String in spots:
			if not (spots[part] is Array) or spots[part].size() < 2:
				continue
			var to := Vector2(float(spots[part][0]) * W, float(spots[part][1]) * H)
			if part == "sliders":
				var both := size_r.merge(opacity_r)
				to = to.clamp(Vector2.ZERO, (screen - both.size).max(Vector2.ZERO))
				size_r.position += to - both.position
				opacity_r.position += to - both.position
			elif parts.has(part):
				parts[part].position = to.clamp(Vector2.ZERO, (screen - parts[part].size).max(Vector2.ZERO))
		var paper := Rect2(lo, top, hi - lo, low - top).grow(-8)
		var page_h := paper.size.y
		var page_w := minf(page_h * 0.72, paper.size.x)
		page_h = page_w / 0.72
		draw_rect(_map(Rect2(paper.get_center() - Vector2(page_w, page_h) * 0.5, Vector2(page_w, page_h))), Color(0.96, 0.95, 0.92))
		var fast_end: float = parts["main"].position.x if main_at == "top_right" else menu.position.x
		parts["fast"] = Rect2(fast_end - 150 - 8, m, 150, 48)
		_part(menu, false)
		_part(mode, false, 24.0)
		for part: String in parts:
			_part(parts[part], part in hide)
		_part(size_r, "size" in hide, 24.0)
		_part(opacity_r, "opacity" in hide, 24.0)
		if not "layers" in hide and _v("compact_layers_drawer"):  # the drawer's tab on the column's page side
			var tab := Rect2(col.end.x if tools_right else col.position.x - 14, col.get_center().y - 32, 14, 64)
			_part(tab, false, 4.0)

	func _map(r: Rect2) -> Rect2:
		return Rect2(_at + r.position * _k, r.size * _k)

	func _part(r: Rect2, faint: bool, round := 10.0) -> void:
		if not r.has_area():
			return
		var on := _map(r)
		var box := StyleBoxFlat.new()
		box.bg_color = Color(UiTheme.PANEL, 0.28 if faint else 1.0)
		box.border_color = Color(UiTheme.EDGE, 0.28 if faint else 0.9)
		box.set_border_width_all(1)
		box.set_corner_radius_all(roundi(minf(round * _k, minf(on.size.x, on.size.y) * 0.5)))
		draw_style_box(box, on)
