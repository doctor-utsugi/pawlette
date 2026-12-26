class_name NewPagePanel
extends Control

## A new drawing: the usual sizes at 300 dpi as cards, or any size and dpi, beside the page as picked.
## The whole screen on Android, a window of its own size elsewhere.

signal chosen(size: Vector2, comic: bool, options: Dictionary)
signal closed

const WINDOW := Vector2(1000, 700)  # dp, room allowing

const GROUPS := [
	["Paper", [["A4", Vector2(2480, 3508)], ["B4 (manga)", Vector2(2953, 4169)], ["B5", Vector2(2150, 3035)], ["A5", Vector2(1748, 2480)]]],
	["Screen", [["Square", Vector2(3000, 3000)], ["Screen 16:9", Vector2(3840, 2160)],
			["Webtoon strip", Vector2(800, 8000)], ["Custom", Vector2.ZERO]]],  # 8000: within the 8192 px textures every tablet takes
]

var _scale := 1.0
var _touch := 48.0
var _cards := {}  # name -> Button
var _picked := "A4"
var _preview: Control
var _name: Label
var _measure: Label
var _w: SpinBox
var _h: SpinBox
var _dpi: SpinBox
var _bleed: SpinBox
var _safe: SpinBox
var _orient := []  # portrait, landscape
var _modes := {}
var _comic: SwitchButton
var _comic_rows: Control
var _binding_right: Button
var _cmyk: SwitchButton


func open(ui_scale: float, desktop := false, drawing_open := true, page_width := 2480.0) -> void:
	_scale = ui_scale
	_touch = (38.0 if desktop else 50.0) * ui_scale
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var full := OS.get_name() == "Android"
	var area := size if full else (WINDOW * ui_scale).min(size - Vector2(48, 48) * ui_scale)
	var wide := area.x / ui_scale
	var tall := area.y > area.x or wide < 760.0

	var screen := PanelContainer.new()
	add_child(screen)
	if full:
		var skin := StyleBoxFlat.new()
		skin.bg_color = Color(UiTheme.DOCK, 1.0)
		screen.add_theme_stylebox_override("panel", skin)
		screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	else:
		UiTheme.backdrop(self)
		screen.theme_type_variation = "Dialog"
		var frame := screen.get_theme_stylebox("panel", "Dialog").duplicate() as StyleBox
		frame.set_content_margin_all(2.0 * ui_scale)  # its parts bring their own margins
		screen.add_theme_stylebox_override("panel", frame)
		screen.size = area
		screen.position = ((size - area) * 0.5).round()
	var all := _column(0)
	screen.add_child(all)

	var head := HBoxContainer.new()
	all.add_child(_padded(head))
	var titles := _column(0)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(titles)
	titles.add_child(_label("New page", "Heading"))
	if drawing_open:  # with none open there is nothing to stay anywhere
		titles.add_child(_dim("The drawing open stays in the gallery."))
	var shut := _button("", "x", "Page_close")
	shut.tooltip_text = "Close"
	shut.custom_minimum_size = Vector2(_touch, _touch)
	shut.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	shut.pressed.connect(close)
	head.add_child(shut)
	all.add_child(HSeparator.new())

	var side := _column(6)
	var look := _column(6)  # the page as picked: its picture and measures
	var set_up := _column(6)  # what else it is: colour, comic, proof
	_build_look(look, 220.0 if tall else 48.0)
	_build_set_up(set_up)
	var cards := _build_cards(1 if wide < 480.0 else 2)

	if tall:
		var page := _column(12)
		page.add_child(cards)
		page.add_child(HSeparator.new())
		var halves: BoxContainer = HBoxContainer.new() if wide >= 600.0 else VBoxContainer.new()
		halves.add_theme_constant_override("separation", roundi(14 * ui_scale))
		for half: Control in [look, set_up]:
			half.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			halves.add_child(half)
		page.add_child(halves)
		all.add_child(_scroller(_padded(page)))
		side.queue_free()
	else:
		var middle := HBoxContainer.new()
		middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
		all.add_child(middle)
		var left := _scroller(_padded(cards))
		middle.add_child(left)
		middle.add_child(VSeparator.new())
		look.size_flags_vertical = Control.SIZE_EXPAND_FILL
		side.size_flags_vertical = Control.SIZE_EXPAND_FILL
		side.add_child(look)
		side.add_child(set_up)
		var inside := _padded(side)
		inside.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var right := _scroller(inside)  # scrolls only once Comic page's rows take the preview's room
		right.size_flags_horizontal = Control.SIZE_FILL
		right.custom_minimum_size.x = (370.0 if desktop else 390.0) * ui_scale
		middle.add_child(right)

	all.add_child(HSeparator.new())
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.add_theme_constant_override("separation", roundi(8 * ui_scale))
	all.add_child(_padded(foot))
	var cancel := _button("", "", "Page_cancel")
	_face(cancel, "x", "Cancel")
	cancel.custom_minimum_size = Vector2(130 * ui_scale, _touch)
	cancel.pressed.connect(close)
	foot.add_child(cancel)
	var make := _button("", "", "Page_create")
	make.theme_type_variation = "PrimaryButton"
	_face(make, "file-plus", "Create page", true)
	make.custom_minimum_size = Vector2(240 * ui_scale, _touch)
	if tall:
		make.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	make.pressed.connect(_create)
	foot.add_child(make)
	_pick(_card_of_width(page_width))


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(_e: InputEvent) -> void:
	accept_event()


## Enter creates the page as picked, also while a number is being typed.
func _input(e: InputEvent) -> void:
	var key := e as InputEventKey
	if key and key.pressed and not key.echo and key.keycode in [KEY_ENTER, KEY_KP_ENTER] and not is_queued_for_deletion():
		get_viewport().set_input_as_handled()
		_create()


func _create() -> void:
	for s: SpinBox in [_w, _h, _dpi, _bleed, _safe]:
		s.apply()  # a number still being typed counts
	var mode := "color"
	for k: String in _modes:
		if _modes[k].button_pressed:
			mode = k
	var comic := _comic.button_pressed
	chosen.emit(Vector2(_w.value, _h.value), comic, {"dpi": _dpi.value, "bleed_mm": _bleed.value, "safe_mm": _safe.value,
			"binding": "right" if comic and _binding_right.button_pressed else "left", "color_mode": mode, "cmyk": _cmyk.button_pressed})
	close()


## The size cards, in their two groups.
func _build_cards(columns: int) -> Control:
	var box := _column(6)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var group := ButtonGroup.new()
	for g: Array in GROUPS:
		box.add_child(_dim(g[0]))
		var grid := GridContainer.new()
		grid.columns = columns
		grid.add_theme_constant_override("h_separation", roundi(8 * _scale))
		grid.add_theme_constant_override("v_separation", roundi(8 * _scale))
		box.add_child(grid)
		for entry: Array in g[1]:
			var key: String = entry[0]
			var b := _button("", "", "Page_custom" if key == "Custom" else "Page_" + key.get_slice(" ", 0))
			b.toggle_mode = true
			b.button_group = group
			b.custom_minimum_size.y = _touch * 1.9
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.draw.connect(_draw_card.bind(b, key, entry[1]))
			b.pressed.connect(_pick.bind(key))
			b.gui_input.connect(func(e: InputEvent) -> void:
				if e is InputEventMouseButton and e.double_click and e.button_index == MOUSE_BUTTON_LEFT and key != "Custom":
					_pick(key)
					_create())
			grid.add_child(b)
			_cards[key] = b
	return box


## A card's face: the sheet in its real shape, then its name and pixels.
func _draw_card(b: Button, key: String, page: Vector2) -> void:
	var ink := Color.WHITE if b.button_pressed else UiTheme.TEXT
	var side := b.size.y - 20.0 * _scale
	var middle := Vector2(14.0 * _scale + side * 0.5, b.size.y * 0.5)
	if key == "Custom":
		var r := Rect2(middle - Vector2(side * 0.32, side * 0.42), Vector2(side * 0.64, side * 0.84))
		var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
		for i in 4:
			b.draw_dashed_line(corners[i], corners[(i + 1) % 4], ink, maxf(1.0, 1.5 * _scale), 5.0 * _scale)
		var arm := side * 0.14
		b.draw_line(middle - Vector2(arm, 0), middle + Vector2(arm, 0), ink, maxf(1.0, 1.8 * _scale), true)
		b.draw_line(middle - Vector2(0, arm), middle + Vector2(0, arm), ink, maxf(1.0, 1.8 * _scale), true)
	else:
		var sheet := page * (side / maxf(page.x, page.y))
		sheet.x = maxf(sheet.x, 8.0 * _scale)
		var r := Rect2(middle - sheet * 0.5, sheet)
		b.draw_rect(r, Color.WHITE)
		b.draw_rect(r, UiTheme.DIM, false, maxf(1.0, _scale))
	var font := b.get_theme_font("font")
	var px := b.get_theme_font_size("font_size")
	var small := roundi(px * 0.88)
	var left := 28.0 * _scale + side
	var room := b.size.x - left - 6.0 * _scale
	var top := (b.size.y - font.get_height(px) - font.get_height(small)) * 0.5
	b.draw_string(font, Vector2(left, top + font.get_ascent(px)), key, HORIZONTAL_ALIGNMENT_LEFT, room, px, ink)
	var says := "Type your own" if key == "Custom" else "%d × %d" % [page.x, page.y]
	b.draw_string(font, Vector2(left, top + font.get_height(px) + font.get_ascent(small)), says, HORIZONTAL_ALIGNMENT_LEFT, room, small, Color(ink, 0.8))


func _build_look(box: VBoxContainer, height: float) -> void:
	_preview = Control.new()
	_preview.custom_minimum_size.y = height * _scale
	if height < 100.0:  # beside the cards: it takes whatever height the settings leave
		_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview.draw.connect(_draw_preview)
	_preview.resized.connect(_preview.queue_redraw)
	box.add_child(_preview)
	var says := HBoxContainer.new()
	says.add_theme_constant_override("separation", roundi(10 * _scale))
	box.add_child(says)
	_name = _label("", "Heading")
	says.add_child(_name)
	_measure = _dim("")
	_measure.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_measure.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	says.add_child(_measure)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(6 * _scale))
	box.add_child(row)
	_w = _number(row, "Width (px)", 2480.0, 16.0, 8192.0, 1.0, "Page_width")
	_h = _number(row, "Height (px)", 3508.0, 16.0, 8192.0, 1.0, "Page_height")
	_dpi = _number(row, "dpi", 300.0, 72.0, 1200.0, 1.0, "Page_dpi")
	for s: SpinBox in [_w, _h]:
		s.value_changed.connect(func(_v: float) -> void:
			_picked = "Custom"
			(_cards["Custom"] as Button).button_pressed = true
			_refresh())
	_dpi.value_changed.connect(func(_v: float) -> void: _refresh())
	_orient = _choice(box, [["Portrait", "smartphone", "Page_portrait"], ["Landscape", "monitor", "Page_landscape"]])
	for i in 2:
		(_orient[i] as Button).pressed.connect(_turn.bind(i == 1))


func _build_set_up(box: VBoxContainer) -> void:
	box.add_child(_label("Colour"))
	var picks := _choice(box, [["Colour", "palette", "Page_mode_color"], ["Grey", "blend", "Page_mode_grey"], ["Mono", "contrast", "Page_mode_mono"]])
	_modes = {"color": picks[0], "grey": picks[1], "mono": picks[2]}
	picks[0].button_pressed = true
	for b: Button in picks:
		b.toggled.connect(func(_on: bool) -> void: _preview.queue_redraw())
	_comic = _switch(box, "book-open", "Comic page", "Adds a bleed round it and a safe area inside", "Page_comic")
	var rows := _column(8)
	_comic_rows = rows
	rows.visible = false
	box.add_child(rows)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(6 * _scale))
	rows.add_child(row)
	_bleed = _number(row, "Bleed (mm)", 3.0, 0.0, 20.0, 0.5, "Page_bleed")
	_safe = _number(row, "Safe area (mm)", 10.0, 0.0, 40.0, 0.5, "Page_safe")
	for s: SpinBox in [_bleed, _safe]:
		s.value_changed.connect(func(_v: float) -> void: _preview.queue_redraw())
	rows.add_child(_dim("Bound on the"))
	var sides := _choice(rows, [["Left", "chevron-left", "Page_binding_left"], ["Right (manga)", "chevron-right", "Page_binding_right"]])
	sides[0].button_pressed = true
	_binding_right = sides[1]
	_binding_right.toggled.connect(func(_on: bool) -> void: _preview.queue_redraw())
	_comic.toggled.connect(func(on: bool) -> void:
		_comic_rows.visible = on
		_preview.queue_redraw())
	_cmyk = _switch(box, "printer", "CMYK proof", "Shows the colours as they will print", "Page_cmyk")


## A size card taken: its pixels go to the fields. Custom keeps what is there.
## The card the "New page size" setting names, by its width.
func _card_of_width(width: float) -> String:
	for g: Array in GROUPS:
		for entry: Array in g[1]:
			if entry[0] != "Custom" and is_equal_approx(entry[1].x, width):
				return entry[0]
	return "A4"


func _pick(key: String) -> void:
	_picked = key
	(_cards[key] as Button).set_pressed_no_signal(true)
	for k: String in _cards:
		(_cards[k] as Button).set_pressed_no_signal(k == key)
		(_cards[k] as Button).queue_redraw()
	for g: Array in GROUPS:
		for entry: Array in g[1]:
			if entry[0] == key and key != "Custom":
				_w.set_value_no_signal(entry[1].x)
				_h.set_value_no_signal(entry[1].y)
	_refresh()


func _turn(landscape: bool) -> void:
	if (_w.value > _h.value) != landscape and _w.value != _h.value:
		var w := _w.value
		_w.set_value_no_signal(_h.value)
		_h.set_value_no_signal(w)
	_refresh()


func _refresh() -> void:
	_name.text = _picked
	_measure.text = "%d × %d mm at %d dpi" % [roundi(_w.value / _dpi.value * 25.4), roundi(_h.value / _dpi.value * 25.4), _dpi.value]
	(_orient[0] as Button).set_pressed_no_signal(_w.value <= _h.value)
	(_orient[1] as Button).set_pressed_no_signal(_w.value > _h.value)
	_preview.queue_redraw()


## The page on its desk; a comic one with its bleed, trim, safe area and spine.
func _draw_preview() -> void:
	_preview.draw_rect(Rect2(Vector2.ZERO, _preview.size), UiTheme.DESK)
	var page := Vector2(_w.value, _h.value)
	var comic := _comic != null and _comic.button_pressed
	var bleed: float = _bleed.value / 25.4 * _dpi.value if comic else 0.0
	var whole := page + Vector2.ONE * bleed * 2.0
	var room := _preview.size - Vector2.ONE * 24.0 * _scale
	var k := minf(room.x / whole.x, room.y / whole.y)
	var sheet := Rect2((_preview.size - whole * k) * 0.5, whole * k)
	var grey: bool = _modes.has("color") and not _modes["color"].button_pressed
	_preview.draw_rect(Rect2(sheet.position + Vector2(0, 2) * _scale, sheet.size), Color(0, 0, 0, 0.15))
	_preview.draw_rect(sheet, Color("#ececec") if grey else Color.WHITE)
	if not comic:
		return
	var line := maxf(1.0, _scale)
	var trim := sheet.grow(-bleed * k)
	_preview.draw_rect(trim, Color("#e0455e"), false, line)
	var safe := trim.grow(-_safe.value / 25.4 * _dpi.value * k)
	if safe.size.x > 0.0 and safe.size.y > 0.0:
		var corners := [safe.position, Vector2(safe.end.x, safe.position.y), safe.end, Vector2(safe.position.x, safe.end.y)]
		for i in 4:
			_preview.draw_dashed_line(corners[i], corners[(i + 1) % 4], UiTheme.ACCENT, line, 4.0 * _scale)
	var x := trim.end.x if _binding_right.button_pressed else trim.position.x
	_preview.draw_line(Vector2(x, trim.position.y), Vector2(x, trim.end.y), Color("#1d2030"), 3.0 * _scale)


func _column(gap: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", roundi(gap * _scale))
	return box


func _padded(inside: Control) -> MarginContainer:
	var pad := MarginContainer.new()
	for edge: String in ["left", "right"]:
		pad.add_theme_constant_override("margin_" + edge, roundi(16 * _scale))
	for edge: String in ["top", "bottom"]:
		pad.add_theme_constant_override("margin_" + edge, roundi(10 * _scale))
	pad.add_child(inside)
	return pad


func _scroller(inside: Control) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.scroll_hint_mode = ScrollContainer.SCROLL_HINT_MODE_ALL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inside.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(inside)
	return scroll


func _label(text: String, variation := "") -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = variation
	return label


func _dim(text: String) -> Label:
	var label := _label(text)
	label.add_theme_color_override("font_color", UiTheme.DIM)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _button(text: String, icon: String, ui_name: String) -> Button:
	var b := Button.new()
	b.text = text
	if icon != "":
		b.icon = UiTheme.icon(icon)
	if text == "":
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.focus_mode = Control.FOCUS_NONE
	b.set_meta("ui_name", ui_name)
	b.set_meta("keep_words", true)
	return b


## A button's sign and words, drawn together in its middle and white on the accent
## (a Button keeps its icon at one edge and tints no icon).
func _face(b: Button, sign: String, words: String, on_accent := false) -> void:
	var texture := UiTheme.icon(sign)
	b.draw.connect(func() -> void:
		var ink := Color.WHITE if on_accent or b.button_pressed else UiTheme.TEXT
		var font := b.get_theme_font("font")
		var px := b.get_theme_font_size("font_size")
		var side := 18.0 * _scale
		var gap := 8.0 * _scale
		var wide := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var x := maxf(4.0 * _scale, (b.size.x - side - gap - wide) * 0.5)
		if texture:
			b.draw_texture_rect(texture, Rect2(x, (b.size.y - side) * 0.5, side, side), false, ink)
		var baseline := (b.size.y - font.get_height(px)) * 0.5 + font.get_ascent(px)
		b.draw_string(font, Vector2(x + side + gap, baseline), words, HORIZONTAL_ALIGNMENT_LEFT, b.size.x - x - side - gap, px, ink))


## Buttons side by side of which one is on. Each is [text, icon, ui name].
func _choice(into: Control, items: Array) -> Array:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(4 * _scale))
	into.add_child(row)
	var group := ButtonGroup.new()
	var out := []
	for item: Array in items:
		var b := _button("", "", item[2])
		_face(b, item[1], item[0])
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size.y = _touch
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
		out.append(b)
	return out


func _number(into: Control, says: String, value: float, lo: float, hi: float, step: float, ui_name: String) -> SpinBox:
	var box := _column(2)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	into.add_child(box)
	box.add_child(_dim(says))
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.select_all_on_focus = true
	s.custom_minimum_size.y = _touch
	s.set_meta("ui_name", ui_name)
	box.add_child(s)
	return s


## A switch with its sign, name and a line on what it does.
func _switch(into: Control, icon: String, title: String, says: String, ui_name: String) -> SwitchButton:
	var card := PanelContainer.new()
	var skin := StyleBoxFlat.new()
	skin.bg_color = UiTheme.BUTTON
	skin.set_content_margin_all(8.0 * _scale)
	skin.content_margin_top = 5.0 * _scale
	skin.content_margin_bottom = 6.0 * _scale
	card.add_theme_stylebox_override("panel", skin)
	into.add_child(card)
	var words := _column(0)
	card.add_child(words)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(10 * _scale))
	words.add_child(row)
	var sign := TextureRect.new()
	sign.texture = UiTheme.tinted(icon, UiTheme.TEXT, roundi(18 * _scale))
	sign.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	row.add_child(sign)
	var name := _label(title)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name)
	var b := SwitchButton.of(false, Vector2(46, 26) * _scale)
	b.set_meta("ui_name", ui_name)
	row.add_child(b)
	words.add_child(_dim(says))  # under the whole row: one line where it would wrap beside the switch
	return b
