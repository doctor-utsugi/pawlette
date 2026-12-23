class_name ManualPanel
extends Control

## The manual window: chapters and search down the left (across the top when narrow), the chapter
## on the right, previous and next under it. A window on a desktop, the whole screen on a tablet.

signal closed

const WINDOW := Vector2(1000, 740)  # dp, the desktop window at most
const NARROW := 640.0  # dp, below it the chapters go across the top

static var _last := ""  # the chapter read last, opened again

var ui_scale := 1.0
var _desktop := false
var _chapter := 0
var _search: LineEdit
var _list: VBoxContainer  # the chapters, the open one with its sections
var _scroll: ScrollContainer
var _page: VBoxContainer
var _title: Label
var _prev: Button
var _next: Button
var _jump := 0  # counts the jumps: only the latest scrolls
var _room := 0.0  # px, how wide a picture may be
var _open_row: Button  # the chapter's own row in the list


## `anchor`: a chapter's or section's id; "" opens where it was left.
func open(anchor: String, scale: float, desktop := false) -> void:
	ui_scale = scale
	_desktop = desktop
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_frame(get_viewport_rect().size)
	go(anchor if anchor != "" else _last)


## Shows the chapter holding `anchor`, scrolled to it.
func go(anchor: String) -> void:
	var at := Manual.find(anchor)
	if at.is_empty():
		at = [0, 0]
	_chapter = at[0]
	var chapter: Dictionary = Manual.chapters()[_chapter]
	_last = chapter["id"]
	_search.text = ""
	_fill_list()
	_clear_page()
	_title.text = chapter["title"]
	var target: Control = null
	for k in chapter["sections"].size():
		var section: Dictionary = chapter["sections"][k]
		if k > 0:
			var head := _section_bar(section["title"])
			if k == at[1]:
				target = head
		for block: Array in section["blocks"]:
			_block(block)
	_turn_button(_prev, _chapter - 1)
	_turn_button(_next, _chapter + 1)
	_scroll_to(target)
	print("PENMANUAL chapter=%s anchor=%s" % [chapter["id"], anchor])


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(_e: InputEvent) -> void:
	accept_event()


## Once the page has taken its heights.
func _scroll_to(target: Control) -> void:
	_jump += 1
	var mine := _jump
	_scroll.scroll_vertical = 0
	for i in 2:
		await get_tree().process_frame
	if mine == _jump and is_instance_valid(_open_row):
		(_list.get_parent() as ScrollContainer).ensure_control_visible(_open_row)
	if mine == _jump and target and is_instance_valid(target):
		_scroll.scroll_vertical = roundi(target.position.y)


func _frame(view: Vector2) -> void:
	var narrow := view.x / ui_scale < NARROW
	var edge := maxi(1, roundi(ui_scale))
	var panel := PanelContainer.new()
	var skin := _flat(Color(UiTheme.PANEL, 1.0), 16 if _desktop else 0, 0)
	if _desktop:
		UiTheme.backdrop(self)
		panel.size = (WINDOW * ui_scale).min(view - Vector2(32, 32))
		panel.position = ((view - panel.size) * 0.5).round()
		skin.border_color = UiTheme.EDGE
		skin.set_border_width_all(edge)
		skin.set_content_margin_all(edge)
		skin.shadow_color = Color(0, 0, 0, 0.3)
		skin.shadow_size = roundi(28 * ui_scale)
	else:
		panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_theme_stylebox_override("panel", skin)
	add_child(panel)
	var across := panel.size.x if _desktop else view.x
	_room = across - ((40 if narrow else 312) * ui_scale)

	var split := BoxContainer.new()
	split.vertical = narrow
	split.add_theme_constant_override("separation", 0)
	panel.add_child(split)
	var side := PanelContainer.new()
	var side_skin := _flat(UiTheme.DOCK.darkened(0.025), 0, 14)
	side_skin.border_color = UiTheme.EDGE
	if narrow:
		side.custom_minimum_size.y = 230 * ui_scale
		side_skin.border_width_bottom = edge
	else:
		side.custom_minimum_size.x = 240 * ui_scale
		side_skin.border_width_right = edge
	if _desktop:
		side_skin.corner_radius_top_left = roundi(15 * ui_scale)
		side_skin.corner_radius_bottom_left = roundi(15 * ui_scale)
	side.add_theme_stylebox_override("panel", side_skin)
	split.add_child(side)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", roundi(8 * ui_scale))
	side.add_child(column)
	var name_of := Label.new()
	name_of.text = "Manual"
	name_of.theme_type_variation = "Heading"
	column.add_child(name_of)
	_search = LineEdit.new()
	_search.placeholder_text = "Search"
	_search.clear_button_enabled = true
	_search.custom_minimum_size.y = 40 * ui_scale
	_search.set_meta("ui_name", "Manual_search")
	_search.text_changed.connect(_find)
	column.add_child(_search)
	_list = _scrolled(column)[1]
	_list.add_theme_constant_override("separation", roundi(2 * ui_scale))

	var body := MarginContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side_name in ["left", "right"]:
		body.add_theme_constant_override("margin_" + side_name, roundi((12 if narrow else 28) * ui_scale))
	for side_name in ["top", "bottom"]:
		body.add_theme_constant_override("margin_" + side_name, roundi(14 * ui_scale))
	split.add_child(body)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", roundi(10 * ui_scale))
	body.add_child(right)
	var header := HBoxContainer.new()
	right.add_child(header)
	_title = Label.new()
	_title.theme_type_variation = "Heading"
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.clip_text = true
	header.add_child(_title)
	var shut := _button("", "x", "Manual_close", header)
	shut.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shut.custom_minimum_size.x = 40 * ui_scale
	shut.tooltip_text = "Close"
	shut.pressed.connect(close)
	var parts := _scrolled(right)
	_scroll = parts[0]
	_page = parts[1]
	_page.add_theme_constant_override("separation", roundi(10 * ui_scale))
	var foot := HBoxContainer.new()
	right.add_child(foot)
	_prev = _button("", "chevron-left", "Manual_prev", foot)
	_prev.tooltip_text = "Previous chapter"
	_prev.pressed.connect(func() -> void: go(Manual.chapters()[_chapter - 1]["id"]))
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(gap)
	_next = _button("", "chevron-right", "Manual_next", foot)
	_next.tooltip_text = "Next chapter"
	_next.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_next.pressed.connect(func() -> void: go(Manual.chapters()[_chapter + 1]["id"]))


## A list that scrolls, filling `box`: [the ScrollContainer, its column].
func _scrolled(box: Control) -> Array:
	var scroll := ScrollContainer.new()
	scroll.scroll_hint_mode = ScrollContainer.SCROLL_HINT_MODE_ALL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.set_meta("scroll_list", true)
	box.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(column)
	return [scroll, column]


func _fill_list() -> void:
	for c in _list.get_children():
		_list.remove_child(c)  # the pressed one may be among them, still in its signal
		c.queue_free()
	var all := Manual.chapters()
	for k in all.size():
		var chapter: Dictionary = all[k]
		var b := _row(chapter["title"], chapter["icon"], "Manual_ch_" + chapter["id"], _list)
		if k == _chapter:
			_open_row = b
			for state: String in ["normal", "hover", "pressed"]:
				b.add_theme_stylebox_override(state, _flat(UiTheme.ACCENT, 9, 10))
			for state: String in ["font_color", "font_hover_color", "font_pressed_color", "icon_normal_color", "icon_hover_color", "icon_pressed_color"]:
				b.add_theme_color_override(state, Color.WHITE)
		b.pressed.connect(go.bind(chapter["id"]))
		if k != _chapter:
			continue
		for section: Dictionary in chapter["sections"].slice(1):
			var sub := _row(section["title"], "", "Manual_sec_" + section["id"], _list)
			sub.add_theme_color_override("font_color", UiTheme.DIM)
			for state: String in ["normal", "hover", "pressed"]:
				var pad := _flat(UiTheme.HOVER if state != "normal" else Color(0, 0, 0, 0), 9, 6)
				pad.content_margin_left = 36 * ui_scale
				sub.add_theme_stylebox_override(state, pad)
			sub.pressed.connect(go.bind(section["id"]))


## Sections holding every word typed, in place of the chapter; emptied, the chapter again.
func _find(query: String) -> void:
	var terms := query.to_lower().split(" ", false)
	if terms.is_empty():
		go(_last)
		_search.grab_focus()
		return
	_jump += 1
	_clear_page()
	_title.text = "Search results"
	_prev.visible = false
	_next.visible = false
	var found := 0
	for chapter: Dictionary in Manual.chapters():
		for section: Dictionary in chapter["sections"]:
			var text := Manual.words(section).to_lower()
			if not Array(terms).all(func(t: String) -> bool: return text.contains(t)):
				continue
			var label: String = section["title"] if section["id"] == chapter["id"] else "%s  ·  %s" % [section["title"], chapter["title"]]
			_row(label, chapter["icon"], "Manual_hit_" + section["id"], _page).pressed.connect(go.bind(section["id"]))
			found += 1
	if found == 0:
		var none := Label.new()
		none.text = "Nothing found"
		none.add_theme_color_override("font_color", UiTheme.DIM)
		_page.add_child(none)
	_scroll.scroll_vertical = 0


func _clear_page() -> void:
	for c in _page.get_children():
		_page.remove_child(c)
		c.queue_free()


func _turn_button(b: Button, to: int) -> void:
	var all := Manual.chapters()
	b.visible = to >= 0 and to < all.size()
	if b.visible:
		b.text = all[to]["title"]


func _section_bar(title: String) -> Control:
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", _flat(UiTheme.bar_color(), 6, 8))
	bar.mouse_filter = Control.MOUSE_FILTER_PASS
	var label := Label.new()
	label.text = title
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("font", get_theme_font("font", "Heading"))
	bar.add_child(label)
	_page.add_child(bar)
	return bar


func _block(block: Array) -> void:
	match block[0]:
		"p":
			_text(Manual.bbcode(block[1], UiTheme.ACCENT), _page)
		"code":
			var box := PanelContainer.new()
			box.add_theme_stylebox_override("panel", _flat(UiTheme.INSET, 8, 10))
			box.mouse_filter = Control.MOUSE_FILTER_PASS
			var code := Label.new()
			code.text = block[1]
			code.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
			var mono := SystemFont.new()
			mono.font_names = PackedStringArray(["monospace"])
			code.add_theme_font_override("font", mono)
			code.add_theme_font_size_override("font_size", UiTheme.font_px(11.0, ui_scale))
			box.add_child(code)
			_page.add_child(box)
		"ul", "ol":
			for k in block[1].size():
				var line := HBoxContainer.new()
				line.add_theme_constant_override("separation", roundi(8 * ui_scale))
				_page.add_child(line)
				var mark := Label.new()
				mark.text = "•" if block[0] == "ul" else "%d." % (k + 1)
				mark.custom_minimum_size.x = 20 * ui_scale
				mark.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
				line.add_child(mark)
				_text(Manual.bbcode(block[1][k], UiTheme.ACCENT), line)
		"img":
			if not ResourceLoader.exists(block[1][0]):
				return
			var picture := TextureRect.new()
			picture.texture = load(block[1][0])
			picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
			picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			var size := picture.texture.get_size()
			picture.custom_minimum_size = size * minf(ui_scale, _room / size.x)
			picture.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			picture.mouse_filter = Control.MOUSE_FILTER_PASS
			_page.add_child(picture)
		"table":
			var grid := GridContainer.new()
			grid.columns = block[1][0].size()
			grid.add_theme_constant_override("h_separation", roundi(28 * ui_scale))
			grid.add_theme_constant_override("v_separation", roundi(6 * ui_scale))
			_page.add_child(grid)
			for r in block[1].size():
				for k in block[1][r].size():
					var label := Label.new()
					label.text = Manual.plain(block[1][r][k])
					if k > 0:  # or one long row widens the whole window
						label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
						label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					if r == 0:
						label.add_theme_color_override("font_color", UiTheme.DIM)
					grid.add_child(label)


func _text(bbcode: String, box: Control) -> void:
	var words := RichTextLabel.new()
	words.bbcode_enabled = true
	words.fit_content = true
	words.scroll_active = false
	words.mouse_filter = Control.MOUSE_FILTER_PASS
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_color_override("default_color", UiTheme.TEXT)
	words.add_theme_font_override("normal_font", get_theme_default_font())
	words.add_theme_font_override("bold_font", get_theme_font("font", "Heading"))
	for size_name: String in ["normal_font_size", "bold_font_size"]:
		words.add_theme_font_size_override(size_name, UiTheme.font_px(12.5, ui_scale))
	words.text = bbcode
	words.meta_clicked.connect(func(meta: Variant) -> void: go.call_deferred(str(meta)))  # not from inside its own signal
	box.add_child(words)


func _button(text: String, icon_name: String, ui_name: String, box: Control) -> Button:
	var b := Button.new()
	b.text = text
	if icon_name != "":
		b.icon = UiTheme.icon(icon_name)
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = 40 * ui_scale
	b.add_theme_constant_override("icon_max_width", roundi(20 * ui_scale))
	b.set_meta("ui_name", ui_name)
	box.add_child(b)
	return b


## A full-width entry of a list: icon and words, flat until pressed.
func _row(text: String, icon_name: String, ui_name: String, box: Control) -> Button:
	var b := _button(text, icon_name, ui_name, box)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.y = (34 if _desktop else 42) * ui_scale
	b.add_theme_stylebox_override("normal", _flat(Color(0, 0, 0, 0), 9, 10))
	b.add_theme_stylebox_override("hover", _flat(UiTheme.HOVER, 9, 10))
	return b


func _flat(color: Color, radius: int, pad: float) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(roundi(radius * ui_scale))
	s.set_content_margin_all(pad * ui_scale)
	return s
