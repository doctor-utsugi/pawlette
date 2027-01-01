class_name AboutPanel
extends Control

## About Pawlette: the logo over a night of brush strokes, the contributors going by,
## and the links. Answers like a ChoicePanel: "art", "github", "donate", "site", "licences", "close".

signal chosen(answer: String)

var _taps := 0
var tapped := Vector2(-1, -1)  # where the last tap on the version was, on screen

const SKY := Vector2(360, 480)  # dp, the picture on the left
const WORDS := 480.0  # dp, the column on the right
const NIGHT := Color("#231a3d")
const DABS: Array[Color] = [Color("#ffa8c9"), Color("#ffe08a"), Color("#9ee6d2"), Color("#c9b8ff")]  # the logo's toes


## The night sky: brush ribbons that sway, stars that come and go, the logo floating.
class NightSky:
	extends Control

	var logo: Texture2D
	var unit := 1.0
	var _time := 0.0

	func _process(delta: float) -> void:
		_time += delta
		queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), AboutPanel.NIGHT)
		var low := size.y - AboutPanel.SKY.y * unit  # the strokes keep to the foot of a taller panel
		draw_set_transform(Vector2(0, low))
		_ribbon(392, [310, 460, 386, 278, 328], Color("#ff6fa8", 0.55), 26, 0.0)
		_ribbon(418, [356, 466, 412, 338, 374], Color("#c9b8ff", 0.6), 12, 1.7)
		_ribbon(366, [240, 418, 350, 230, 278], Color("#9ee6d2", 0.7), 4, 3.1)
		draw_set_transform(Vector2.ZERO)
		for star: Array in [[58, 70, 15, 0.0], [300, 52, 19, 1.0], [306, 268, 11, 2.2], [46, 292, 11, 4.0]]:
			_star(Vector2(star[0], star[1]) * unit, star[2] * unit, 0.25 + 0.75 * absf(sin(_time * 1.1 + star[3])))
		for dot: Array in [[34, 160, 3], [130, 30, 2], [238, 38, 2.5], [330, 150, 2], [318, 452, 3], [50, 440, 2]]:
			draw_circle(Vector2(dot[0], dot[1]) * unit, dot[2] * unit, Color(1, 1, 1, 0.8), true, -1.0, true)
		for k in 3:
			var at: Vector2 = [Vector2(34, 36), Vector2(322, 100), Vector2(262, 118)][k]
			draw_circle((at + Vector2(0, sin(_time * 0.9 + k * 2.0) * 3.0)) * unit, [7.0, 5.0, 4.0][k] * unit, AboutPanel.DABS[[0, 2, 3][k]], true, -1.0, true)
		var side := 150.0 * unit
		var mid := Vector2(size.x * 0.5, (86.0 + sin(_time * 1.25) * 4.0) * unit + side * 0.5)
		for k in 6:  # a soft glow behind it
			draw_circle(mid, side * (0.52 + k * 0.07), Color(1.0, 0.55, 0.67, 0.07), true, -1.0, true)
		draw_texture_rect(logo, Rect2(mid - Vector2(side, side) * 0.5, Vector2(side, side)), false)

	## Two curves from the left edge to the right one; `y` are heights in dp.
	func _ribbon(from: float, y: Array, color: Color, width: float, phase: float) -> void:
		var sway := sin(_time * 0.6 + phase) * 8.0
		var points := PackedVector2Array()
		var legs := [[Vector2(-30, from), Vector2(50, y[0] + sway), Vector2(100, y[1] - sway), Vector2(180, y[2])],
				[Vector2(180, y[2]), Vector2(260, 2.0 * y[2] - y[1] + sway), Vector2(310, y[3] - sway), Vector2(390, y[4])]]
		for leg: Array in legs:
			for i in 25:
				points.append(leg[0].bezier_interpolate(leg[1], leg[2], leg[3], i / 24.0) * unit)
		draw_polyline(points, color, width * unit, true)

	func _star(at: Vector2, radius: float, alpha: float) -> void:
		var points := PackedVector2Array()
		for i in 8:
			points.append(at + Vector2.from_angle(i * PI / 4.0 - PI / 2.0) * (radius if i % 2 == 0 else radius * 0.28))
		draw_colored_polygon(points, Color(Color("#ffe08a"), alpha))


## A row of chips: centred when they fit, else going round without an end.
class Marquee:
	extends Control

	var row := HBoxContainer.new()
	var speed := 30.0
	var _loop := 0.0  # how far until it repeats; 0: it fits and stays
	var _gone := 0.0

	func _init() -> void:
		clip_contents = true
		add_child(row)

	func fill(chips: Callable, gap: int) -> void:
		for old in row.get_children():
			old.free()
		row.add_theme_constant_override("separation", gap)
		for chip: Control in chips.call():
			row.add_child(chip)
		_loop = 0.0
		await get_tree().process_frame
		row.size = row.get_combined_minimum_size()
		custom_minimum_size.y = row.size.y
		if row.size.x <= size.x:
			row.position.x = roundf((size.x - row.size.x) * 0.5)
			return
		_loop = row.size.x + gap
		for chip: Control in chips.call():
			row.add_child(chip)
		row.size = row.get_combined_minimum_size()

	func _process(delta: float) -> void:
		if _loop > 0.0:
			_gone = fmod(_gone + speed * delta, _loop)
			row.position.x = -roundf(_gone)


var _unit := 1.0
var _marquee := Marquee.new()
var _artists: PackedStringArray = []


## `art` is the week's picture's credit ("" for none to link to).
func open(version: String, art: String, ui_scale: float) -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	UiTheme.backdrop(self)
	_unit = minf(ui_scale, minf(size.x * 0.96 / (SKY.x + WORDS), size.y * 0.96 / SKY.y))
	var credited := String(Banners.current().get("artist", ""))
	if credited != "":
		_artists.append(credited)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _flat(UiTheme.DOCK, 20, 0, 0))
	panel.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW  # the sky keeps to the rounded corners
	add_child(panel)
	var whole := HBoxContainer.new()
	whole.add_theme_constant_override("separation", 0)
	panel.add_child(whole)

	var sky := NightSky.new()
	sky.unit = _unit
	var logo: Image = (load("res://icons/pawlette.svg") as Texture2D).get_image()
	logo.generate_mipmaps()  # shown far smaller than it is
	sky.logo = ImageTexture.create_from_image(logo)
	sky.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sky.custom_minimum_size = SKY * _unit
	sky.clip_contents = true
	whole.add_child(sky)
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", roundi(2 * _unit))
	names.position = Vector2(0, 262) * _unit
	names.size = Vector2(SKY.x, 80) * _unit
	sky.add_child(names)
	_label("Pawlette", 30, Color.WHITE, names, "Heading")
	var told := _label("Version %s\nA drawing app for pen tablets" % version, 10, Color("#d9d2f2"), names)
	told.mouse_filter = Control.MOUSE_FILTER_STOP  # seven taps: the tester code (main's _ask_tester_code)
	told.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			told.accept_event()
			_taps += 1
			tapped = told.get_global_transform() * (e as InputEventMouseButton).position
			if _taps >= 7:
				_answer("tester"))
	
	var pad := MarginContainer.new()
	for side: String in ["left", "right"]:
		pad.add_theme_constant_override("margin_" + side, roundi(28 * _unit))
	pad.custom_minimum_size.x = WORDS * _unit
	pad.add_theme_constant_override("margin_top", roundi(14 * _unit))
	pad.add_theme_constant_override("margin_bottom", roundi(14 * _unit))
	whole.add_child(pad)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", roundi(12 * _unit))
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	pad.add_child(box)
	var top := HBoxContainer.new()
	top.alignment = BoxContainer.ALIGNMENT_END
	box.add_child(top)
	var cross := _button("", "About_x", "close", Color(0, 0, 0, 0), UiTheme.TEXT, top)
	cross.icon = UiTheme.icon("x")
	cross.custom_minimum_size = Vector2(40, 40) * _unit
	_label("Thank you to everyone who has bought Pawlette or donated: Pawlette is made by a very small team, and your support is what keeps it going.",
			10.5, UiTheme.DIM, box).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label("CONTRIBUTORS", 8.5, UiTheme.DIM, box, "Caption")
	box.add_child(_marquee)
	if art != "":
		_button("Art of the week: " + art, "About_art", "art", UiTheme.BUTTON, UiTheme.TEXT, box).icon = UiTheme.icon("image-plus")
	_button("github.com/doctor-utsugi/pawlette", "About_github", "github", NIGHT, Color.WHITE, box).icon = UiTheme.icon("link")
	var links := HBoxContainer.new()
	links.add_theme_constant_override("separation", roundi(10 * _unit))
	box.add_child(links)
	var ways := [["Visit pawlette.art", "About_site", "site", "globe"]]
	if not OS.has_feature("play"):  # Google Play takes no links to other ways of paying
		ways.push_front(["Donate on Ko-fi", "About_donate", "donate", "heart"])
	for link: Array in ways:
		var b := _button(link[0], link[1], link[2], UiTheme.BUTTON, UiTheme.TEXT, links)
		b.icon = UiTheme.icon(link[3])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var foot := HBoxContainer.new()
	box.add_child(foot)
	var rights := _label("(c) 2026 Doctor Utsugi. GPL version 3.", 9, UiTheme.DIM, foot)
	rights.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rights.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_button("Third-party licences", "About_licences", "licences", Color(0, 0, 0, 0), UiTheme.ACCENT, foot)

	await get_tree().process_frame
	panel.reset_size()
	panel.position = ((size - panel.size) * 0.5).max(Vector2.ZERO).round()
	_fill_contributors()
	var known := Contributors.known()
	await Contributors.refresh(self)
	if is_inside_tree() and Contributors.known() != known:
		_fill_contributors()


func _fill_contributors() -> void:
	var who := Contributors.known()
	for artist in _artists:
		if not artist in who:
			who.append(artist)
	_marquee.fill(func() -> Array:
		var chips := []
		for k in who.size():
			chips.append(_chip(who[k], DABS[k % DABS.size()]))
		return chips, roundi(10 * _unit))


func _chip(who: String, dab: Color) -> Control:
	var chip := PanelContainer.new()
	var skin := _flat(UiTheme.DOCK.lightened(0.07 if UiTheme.dark else 0.7), 20, 14, 4)
	skin.content_margin_left = 4 * _unit
	skin.border_color = UiTheme.EDGE
	skin.set_border_width_all(maxi(1, roundi(_unit)))
	chip.add_theme_stylebox_override("panel", skin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(8 * _unit))
	chip.add_child(row)
	var round_one := PanelContainer.new()
	round_one.add_theme_stylebox_override("panel", _flat(dab, 14, 0, 0))
	round_one.custom_minimum_size = Vector2(28, 28) * _unit
	row.add_child(round_one)
	_label(who.left(1).to_upper(), 10, NIGHT, round_one)
	_label(who, 10, UiTheme.TEXT, row)
	return chip


func _label(text: String, points: float, color: Color, box: Control, variation := "") -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", UiTheme.font_px(points, _unit))
	l.add_theme_color_override("font_color", color)
	box.add_child(l)
	return l


func _button(text: String, ui_name: String, answer: String, fill: Color, ink: Color, box: Control) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = 40 * _unit
	b.add_theme_font_size_override("font_size", UiTheme.font_px(10.5, _unit))
	b.add_theme_constant_override("icon_max_width", roundi(18 * _unit))
	b.add_theme_constant_override("h_separation", roundi(8 * _unit))
	for state: String in ["normal", "hover", "pressed"]:
		var shade := fill if state == "normal" else fill.lerp(Color(ink, maxf(fill.a, 0.12)), 0.1)
		b.add_theme_stylebox_override(state, _flat(shade, 12, 10, 4))
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "icon_normal_color", "icon_hover_color", "icon_pressed_color"]:
		b.add_theme_color_override(state, ink)
	b.set_meta("ui_name", ui_name)
	b.pressed.connect(_answer.bind(answer))
	box.add_child(b)
	return b


func _flat(color: Color, radius: float, pad_x: float, pad_y: float) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.set_corner_radius_all(roundi(radius * _unit))
	b.content_margin_left = pad_x * _unit
	b.content_margin_right = pad_x * _unit
	b.content_margin_top = pad_y * _unit
	b.content_margin_bottom = pad_y * _unit
	return b


func _answer(what: String) -> void:
	chosen.emit(what)
	queue_free()


func close() -> void:
	_answer("close")


func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()


func _gui_input(e: InputEvent) -> void:
	accept_event()
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		close()
