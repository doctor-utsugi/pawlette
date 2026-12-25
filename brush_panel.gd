class_name BrushPanel
extends Control

## The pen's settings in full, as CSP's sub tool detail: size and its
## pressure floor, opacity, hardness, flow, spacing, paper grain, the tapers
## at either end and the stabilizer, changed live on the pen; and the pen as
## it is saved as a brush of the user's own (or one of theirs deleted).

signal closed

## The tabs: each category's key (also in its button's ui_name), words and sign.
const TABS := [["Size and ink", "Ink", "brush"], ["Dynamics", "Dynamics", "audio-waveform"], ["Colour", "Colour", "palette"],
		["Tip", "Tip", "pen-tool"], ["Dual brush", "Dual brush", "merge"], ["Scatter", "Scatter", "sparkles"],
		["Texture", "Texture", "grid-3x3"], ["Import and save", "Save", "save"]]
const SLIDER_SIGNS := {"BS_size": "circle", "BS_opacity": "blend", "BS_hardness": "circle-dot", "BS_flow": "droplet",
		"BS_spacing": "unfold-horizontal", "BS_grain": "grid-3x3"}

static var open_section := "Size and ink"  # the category showing, kept between openings
var main: Node
var ui_scale := 1.0
var _name: LineEdit
var _panel: PanelContainer
var _scroll: ScrollContainer
var _preview: BrushPreview
var _previewed := 0
var _sections := {}  # tab key: its box
var _later := {}  # tab key: what builds it, the first time the tab opens
var _icons_due: Array = []  # [button, tip name]: icons whose picture a worker is still making


func open(canvas: Node, scale: float) -> void:
	main = canvas
	ui_scale = scale
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	_panel = panel
	add_child(panel)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", roundi(8 * scale))
	panel.add_child(outer)
	var scroll := ScrollContainer.new()
	scroll.scroll_hint_mode = ScrollContainer.SCROLL_HINT_MODE_ALL
	_scroll = scroll
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(minf(400.0, size.x / scale - 40.0), 140) * scale
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", roundi(8 * scale))
	scroll.add_child(box)
	# On a tall window what is above the categories stays put; on a short one
	# it scrolls with them, or they would have no room left.
	var room: float = UiTheme.sheet_rect.size.y if UiTheme.sheet_rect.size.y > 0.0 else size.y
	var top: VBoxContainer = outer
	if room / scale < 700.0:
		outer.add_child(scroll)
		top = box
	var b: Brush = main.current_brush
	_header(top, b)
	_starts(top)
	var sections := {}
	var heads := {}
	var tabs := GridContainer.new()
	tabs.columns = 4
	top.add_child(tabs)
	var group := ButtonGroup.new()
	for spec: Array in TABS:
		var head := Button.new()
		head.text = spec[1]
		head.icon = UiTheme.icon(spec[2])
		head.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		head.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		head.toggle_mode = true
		head.button_group = group
		head.focus_mode = Control.FOCUS_NONE
		head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.custom_minimum_size.y = 52 * scale
		head.add_theme_font_size_override("font_size", UiTheme.font_px(10, scale))
		_white_when_on(head)
		head.set_meta("ui_name", "BS_section_" + String(spec[0]).replace(" ", "_"))
		tabs.add_child(head)
		heads[spec[0]] = head
	if top == outer:
		outer.add_child(scroll)
	for spec: Array in TABS:
		var sec := VBoxContainer.new()
		sec.add_theme_constant_override("separation", roundi(6 * scale))
		box.add_child(sec)
		sections[spec[0]] = sec
	if not sections.has(open_section):
		open_section = "Size and ink"
	for key: String in sections:
		sections[key].visible = key == open_section
		heads[key].set_pressed_no_signal(key == open_section)
		heads[key].pressed.connect(func() -> void:
			open_section = key
			_build_section(key)
			for k: String in sections:
				sections[k].visible = k == open_section
			if top == outer:
				_scroll.scroll_vertical = 0
			main._report_buttons.call_deferred())
	var sec_ink: VBoxContainer = sections["Size and ink"]
	var sec_dyn: VBoxContainer = sections["Dynamics"]
	var sec_save: VBoxContainer = sections["Import and save"]
	var sec_colour: VBoxContainer = sections["Colour"]
	var p: Brush = main.pen_paint
	_ink_or_paint(sec_ink, p)
	# [label, ui_name, min, max, suffix, now, set]
	for row in [
			["Size", "BS_size", 1.0, 300.0, " px", main.pen_width, func(v: float) -> void:
				main.pen_width = v
				main._show_size(v)],
			["Size at no pressure", "BS_min", 0.0, 100.0, "%", main.pen_min * 100.0, func(v: float) -> void: main.pen_min = v / 100.0],
			["Opacity", "BS_opacity", 1.0, 100.0, "%", main.pen_opacity * 100.0, func(v: float) -> void:
				main.pen_opacity = v / 100.0
				main._show_alpha(v / 100.0)],
			["Hardness", "BS_hardness", 0.0, 100.0, "%", p.hardness * 100.0, func(v: float) -> void: p.hardness = v / 100.0],
			["Flow", "BS_flow", 1.0, 100.0, "%", p.flow * 100.0, func(v: float) -> void: p.flow = v / 100.0],
			["Spacing", "BS_spacing", 2.0, 200.0, "%", p.spacing * 100.0, func(v: float) -> void: p.spacing = v / 100.0],
			["Paper grain", "BS_grain", 0.0, 100.0, "%", p.grain * 100.0, func(v: float) -> void: p.grain = v / 100.0],
			["Taper at the start", "BS_taper_in", 0.0, 400.0, " px", main.pen_taper_in, func(v: float) -> void: main.pen_taper_in = v],
			["Taper at the end", "BS_taper_out", 0.0, 400.0, " px", main.pen_taper_out, func(v: float) -> void: main.pen_taper_out = v],
			["Stabilizer", "BS_stab", 0.0, 10.0, "", float(main.stabilizer.strength), func(v: float) -> void:
				main.stabilizer.strength = roundf(v * 10.0) / 10.0  # in tenths, as the stabilizer's own fine slider
				main._update_predict_button()],
			["Post correction", "BS_post", 0.0, 10.0, "", float(main.pen_post), func(v: float) -> void: main.pen_post = roundi(v)],
			["Tilt to size", "BS_tilt", 0.0, 100.0, "%", main.pen_tilt * 100.0, func(v: float) -> void: main.pen_tilt = v / 100.0],
			["Speed thins the line", "BS_speed", 0.0, 100.0, "%", main.pen_speed * 100.0, func(v: float) -> void: main.pen_speed = v / 100.0],
			["Speed fades the line", "BS_speed_opacity", 0.0, 100.0, "%", p.speed_opacity * 100.0, func(v: float) -> void: p.speed_opacity = v / 100.0]]:
		var s := ValueSlider.new()
		s.label = row[0]
		s.linear = true
		s.fine = row[1] == "BS_stab"  # in tenths, as the stabilizer's own slider
		s.min_value = row[2]
		s.max_value = row[3]
		s.suffix = row[4]
		s.value = row[5]
		s.custom_minimum_size.y = 42 * scale
		if SLIDER_SIGNS.has(row[1]):
			s.icon = UiTheme.icon(SLIDER_SIGNS[row[1]])
		s.set_meta("ui_name", row[1])
		s.value_changed.connect(row[6])
		(sec_dyn if row[1] in ["BS_stab", "BS_post", "BS_tilt", "BS_speed", "BS_speed_opacity", "BS_min", "BS_taper_in", "BS_taper_out"] else sec_ink).add_child(s)
	# Two to a row where they go together.
	_pair_up(sec_dyn, [["BS_taper_in", "BS_taper_out"], ["BS_stab", "BS_post"]])
	_more_rows(sec_ink, sec_dyn, b)
	# CSP 4.0's velocity graph: slow to fast across, how much of the speed effect up.
	var speed_cap := Label.new()
	speed_cap.text = "SPEED CURVE (slow to fast)"
	speed_cap.theme_type_variation = "Caption"
	sec_dyn.add_child(speed_cap)
	var sed := CurveEditor.new()
	sed.custom_minimum_size = Vector2(0, 44) * scale
	sed.handle = 11.0 * scale
	sed.set_meta("ui_name", "BS_speed_curve")
	sed.curve = CubicCurve.from_string(p.speed_curve if p.speed_curve != "" else "0,0;1,1;")
	sed.changed.connect(func(c: CubicCurve) -> void: p.speed_curve = c.to_string_krita())
	sec_dyn.add_child(sed)
	var affects := Button.new()
	affects.focus_mode = Control.FOCUS_NONE
	affects.set_meta("ui_name", "BS_taper_affects")
	var affects_label := func() -> void: affects.text = "Tapers ease: " + ["size", "opacity", "size and opacity"][p.taper_affects]
	affects_label.call()
	Dropdown.mark(affects)
	affects.pressed.connect(func() -> void:
		PickPanel.of(self, "Tapers ease", [0, 1, 2], ["Size", "Opacity", "Size and opacity"], p.taper_affects, func(v: int) -> void:
			p.taper_affects = v
			print("PENBRUSH taper_affects=%d" % v)
			affects_label.call()))
	sec_dyn.add_child(affects)
	var aa := Button.new()
	aa.focus_mode = Control.FOCUS_NONE
	aa.set_meta("ui_name", "BS_antialias")
	var aa_label := func() -> void: aa.text = "Anti-aliasing: " + ["none", "weak", "medium", "strong"][p.antialias]
	aa_label.call()
	Dropdown.mark(aa)
	aa.pressed.connect(func() -> void:
		PickPanel.of(self, "Anti-aliasing", [0, 1, 2, 3], ["None", "Weak", "Medium", "Strong"], p.antialias, func(v: int) -> void:
			p.antialias = v
			print("PENBRUSH antialias=%d" % v)
			aa_label.call()))
	sec_ink.add_child(aa)
	_switch(sec_ink, "Size on screen", "As wide at any zoom", "BS_screen_size", p.screen_size, func(on: bool) -> void:
		p.screen_size = on
		print("PENBRUSH screen_size=%s" % on))
	var mag := Button.new()
	mag.focus_mode = Control.FOCUS_NONE
	mag.set_meta("ui_name", "BS_magnet")
	var mag_label := func() -> void: mag.text = "Vector magnet: " + ["off", "weak", "medium", "strong"][p.magnet]
	mag_label.call()
	Dropdown.mark(mag)
	mag.pressed.connect(func() -> void:
		PickPanel.of(self, "Vector magnet", [0, 1, 2, 3], ["Off", "Weak", "Medium", "Strong"], p.magnet, func(v: int) -> void:
			p.magnet = v
			print("PENBRUSH magnet=%d" % v)
			mag_label.call()))
	sec_dyn.add_child(mag)
	_slider(sec_dyn, "Magnet reach (0: by strength)", "BS_magnet_range", 0.0, 200.0, " px", p.magnet_range, func(v: float) -> void: p.magnet_range = v)
	_switch(sec_dyn, "Keep spraying", "While the pen is held still", "BS_sprays", p.sprays, func(on: bool) -> void:
		p.sprays = on
		print("PENBRUSH sprays=%s" % on))
	var bl := Button.new()
	bl.focus_mode = Control.FOCUS_NONE
	bl.set_meta("ui_name", "BS_blend")
	var bl_label := func() -> void: bl.text = "Blending: " + p.blend.replace("_", " ")
	bl_label.call()
	Dropdown.mark(bl)
	bl.pressed.connect(func() -> void:
		var names := BakeDrawer.BLENDS.map(func(n: String) -> String: return n.capitalize())
		PickPanel.of(self, "Blending", BakeDrawer.BLENDS, names, p.blend, func(v: String) -> void:
			p.blend = v
			print("PENBRUSH blend=%s" % v)
			bl_label.call()))
	sec_colour.add_child(bl)
	var mix := Button.new()
	var mix_label := func() -> void: mix.text = "Colour mixing: " + {"": "off", "blend": "blend with the canvas", "running": "running colour", "smear": "smear"}[p.mix_mode]
	mix_label.call()
	mix.focus_mode = Control.FOCUS_NONE
	mix.set_meta("ui_name", "BS_mix_mode")
	Dropdown.mark(mix)
	mix.pressed.connect(func() -> void:
		PickPanel.of(self, "Colour mixing", ["", "blend", "running", "smear"], ["Off", "Blend with the canvas", "Running colour", "Smear"], p.mix_mode, func(v: String) -> void:
			p.mix_mode = v
			mix_label.call()))
	sec_colour.add_child(mix)
	_slider(sec_colour, "Amount of paint", "BS_mix_amount", 0.0, 100.0, "%", p.mix_amount * 100.0, func(v: float) -> void: p.mix_amount = v / 100.0)
	var amt_switch := HBoxContainer.new()
	sec_colour.add_child(amt_switch)
	var amt_curve := HBoxContainer.new()
	sec_colour.add_child(amt_curve)
	_pressure_curve_row(amt_switch, amt_curve, p, "Amount of paint by pressure", "BS_mix_amount_pressure", "mix_amount_curve", "BS_mix_amount_curve")
	_slider(sec_colour, "Density of paint", "BS_mix_density", 5.0, 100.0, "%", p.mix_density * 100.0, func(v: float) -> void: p.mix_density = v / 100.0)
	_switch(sec_colour, "Perceptual mixing", "As the eye sees halfway", "BS_mix_perceptual", p.mix_perceptual, func(on: bool) -> void: p.mix_perceptual = on)
	_slider(sec_colour, "Color stretch", "BS_mix_stretch", 0.0, 98.0, "%", p.mix_stretch * 100.0, func(v: float) -> void: p.mix_stretch = v / 100.0)
	# Pigment mixing: translucent strokes, the mixing brush and smudging mix
	# colours as paint does (blue and yellow make green) rather than as light.
	_switch(sec_colour, "Mix colours as paint", "Pigment: blue and yellow make green", "BS_pigment", p.pigment, func(on: bool) -> void: p.pigment = on)
	_switch(sec_colour, "Stay inside the area", "Raster: never crosses the lines", "BS_anti_overflow", p.anti_overflow, func(on: bool) -> void:
		p.anti_overflow = on
		print("PENBRUSH anti_overflow=%s" % on))
	_switch(sec_colour, "Colour inside the lines", "Raster: follows the pen, stops at lines", "BS_inside_lines", p.inside_lines, func(on: bool) -> void:
		p.inside_lines = on
		print("PENBRUSH inside_lines=%s" % on))
	_dynamics_extra(sec_dyn, sections["Colour"])
	_sections = sections
	_later = {"Tip": _tip_section, "Dual brush": _dual_section, "Scatter": _scatter_section, "Texture": _texture_section}
	_build_section(open_section)
	if b and b.custom:  # the user's own: its name and the group it is listed under (a built-in one stays where it came)
		_name_and_group(sec_save, b)
	var abr := Button.new()
	abr.text = "Import Photoshop brushes (.abr)..."
	abr.icon = UiTheme.icon("import")
	abr.focus_mode = Control.FOCUS_NONE
	abr.alignment = HORIZONTAL_ALIGNMENT_LEFT
	abr.set_meta("ui_name", "BS_abr")
	abr.pressed.connect(func() -> void:
		close()
		main._import_abr())
	sec_save.add_child(abr)
	var sut := Button.new()
	sut.text = "Import Clip Studio brushes (.sut)..."
	sut.icon = UiTheme.icon("import")
	sut.focus_mode = Control.FOCUS_NONE
	sut.alignment = HORIZONTAL_ALIGNMENT_LEFT
	sut.set_meta("ui_name", "BS_sut")
	sut.pressed.connect(func() -> void:
		close()
		main._import_sut())
	sec_save.add_child(sut)
	var cap := Label.new()
	cap.text = "SAVE AS A BRUSH OF YOUR OWN"
	cap.theme_type_variation = "Caption"
	sec_save.add_child(cap)
	_name = LineEdit.new()
	_name.placeholder_text = "Name"
	_name.text = (b.title + " copy") if b else "My brush"
	_name.set_meta("ui_name", "BS_name")
	sec_save.add_child(_name)
	var row2 := HBoxContainer.new()
	sec_save.add_child(row2)
	var save := Button.new()
	save.text = "Save brush"
	save.icon = UiTheme.icon("save")
	save.focus_mode = Control.FOCUS_NONE
	save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save.set_meta("ui_name", "BS_save")
	save.pressed.connect(func() -> void:
		if _name.text.strip_edges() != "":
			main._save_brush(_name.text.strip_edges())
			close())
	row2.add_child(save)
	if b and b.custom:
		var del := Button.new()
		del.text = "Delete " + b.title
		del.icon = UiTheme.icon("trash-2")
		del.focus_mode = Control.FOCUS_NONE
		del.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		del.set_meta("ui_name", "BS_delete")
		del.pressed.connect(func() -> void:
			main._delete_brush(b)
			close())
		row2.add_child(del)
	for key: String in sections:
		for c in sections[key].find_children("*", "Button", true, false):
			c.custom_minimum_size.y = maxf(c.custom_minimum_size.y, 40 * scale)
	var foot := HBoxContainer.new()
	outer.add_child(foot)  # under the list, always in sight
	var keep := _foot_button(foot, "Save as new brush", "BS_save_new")
	keep.pressed.connect(func() -> void:
		heads["Import and save"].set_pressed(true)
		heads["Import and save"].pressed.emit()
		_name.grab_focus()
		_scroll.ensure_control_visible.call_deferred(_name))
	var done := _foot_button(foot, "Done", "BS_done")
	done.theme_type_variation = "PrimaryButton"
	done.pressed.connect(close)
	_guard_scrolling(panel)
	var watch := Timer.new()
	watch.wait_time = 0.25
	watch.autostart = true
	watch.timeout.connect(_update_preview)
	add_child(watch)
	await get_tree().process_frame
	_panel.reset_size()
	_place()


func _foot_button(row: HBoxContainer, text: String, ui_name: String) -> Button:
	var out := Button.new()
	out.text = text
	out.focus_mode = Control.FOCUS_NONE
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out.custom_minimum_size.y = 46 * ui_scale
	out.set_meta("ui_name", ui_name)
	row.add_child(out)
	return out


## The brush's name, the way back to its defaults, and a stroke as it draws now.
func _header(box: Control, b: Brush) -> void:
	var row := HBoxContainer.new()
	box.add_child(row)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 0)
	row.add_child(words)
	var title := Label.new()
	title.text = b.title if b else "The pen"
	title.theme_type_variation = "Heading"
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.add_child(title)
	var sub := Label.new()
	sub.text = "Brush settings · changes apply at once"
	sub.theme_type_variation = "Caption"
	sub.clip_text = true
	words.add_child(sub)
	var reset := Button.new()
	reset.text = "Reset"
	reset.tooltip_text = "Back to its defaults"
	reset.icon = UiTheme.icon("rotate-ccw")
	reset.focus_mode = Control.FOCUS_NONE
	reset.custom_minimum_size.y = 40 * ui_scale
	reset.set_meta("ui_name", "BS_reset")
	reset.pressed.connect(func() -> void:
		main._reset_brush()
		_reopen.call_deferred())
	row.add_child(reset)
	var paper := PanelContainer.new()
	var skin := StyleBoxFlat.new()
	skin.bg_color = UiTheme.BUTTON
	paper.add_theme_stylebox_override("panel", skin)
	box.add_child(paper)
	var middle := CenterContainer.new()
	paper.add_child(middle)
	_preview = BrushPreview.new()
	_preview.custom_minimum_size = Vector2(60.0 * BrushPreview.ASPECT, 60.0) * ui_scale
	middle.add_child(_preview)
	_update_preview()


## The stroke drawn again once the pen has changed and the finger is up (each look is rendered once).
func _update_preview() -> void:
	if _preview == null or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return
	var now: Brush = main._brush_from_pen("Preview")
	var look := hash(now.to_dict())
	if look != _previewed:
		_previewed = look
		_preview.brush = now
		_preview.queue_redraw()


## Ways of drawing to start from, as the popular pens draw: each laid over the pen, the panel shown again.
func _starts(box: Control) -> void:
	_caption(box, "Start from")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(4 * ui_scale))
	box.add_child(row)
	var looks := {"ink": [4.0, 1.0], "liner": [1.5, 1.0], "brushpen": [6.5, 1.0], "sketch": [2.5, 0.5], "marker": [9.0, 0.55]}
	for key: String in Brush.FEELS:
		var title: String = Brush.FEELS[key]["title"]
		var tile := Button.new()
		tile.tooltip_text = title
		tile.focus_mode = Control.FOCUS_NONE
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.custom_minimum_size.y = 54 * ui_scale
		tile.set_meta("ui_name", "BS_feel_" + key)
		var look: Array = looks.get(key, [3.0, 1.0])
		tile.draw.connect(func() -> void:
			var points := PackedVector2Array()
			for i in 25:
				var t := i / 24.0
				points.append(Vector2(lerpf(0.18, 0.82, t) * tile.size.x, tile.size.y * 0.32 - sin(t * TAU) * tile.size.y * 0.13))
			tile.draw_polyline(points, Color(UiTheme.TEXT, look[1]), look[0] * ui_scale, true))
		var word := Label.new()
		word.text = title
		word.mouse_filter = Control.MOUSE_FILTER_IGNORE
		word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		word.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		word.clip_text = true
		word.add_theme_font_size_override("font_size", UiTheme.font_px(9, ui_scale))
		word.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, roundi(3 * ui_scale))
		tile.add_child(word)
		tile.pressed.connect(func() -> void:
			main._apply_feel(key)
			_reopen.call_deferred())
		row.add_child(tile)


## Crisp ink or soft paint: paint brushes (soft, grainy) need the paint path.
func _ink_or_paint(box: Control, p: Brush) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(4 * ui_scale))
	box.add_child(row)
	var group := ButtonGroup.new()
	for spec: Array in [["Ink\ncrisp edges", "BS_ink", false], ["Paint\nsoft, flow builds up", "BS_paint", true]]:
		var way := Button.new()
		way.text = spec[0]
		way.toggle_mode = true
		way.button_group = group
		way.button_pressed = p.paint == spec[2]
		way.focus_mode = Control.FOCUS_NONE
		way.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		way.custom_minimum_size.y = 46 * ui_scale
		way.set_meta("ui_name", spec[1])
		_white_when_on(way)
		if spec[2]:
			way.toggled.connect(func(on: bool) -> void:
				p.paint = on
				p.pressure_flow = on)
		row.add_child(way)


func _white_when_on(b: Button) -> void:
	for state: String in ["font_pressed_color", "font_hover_pressed_color", "icon_pressed_color", "icon_hover_pressed_color"]:
		b.add_theme_color_override(state, Color.WHITE)


## A switch under its name, with a line saying what it does; the whole row is it.
func _switch(box: Control, title: String, says: String, ui_name: String, now: bool, set: Callable) -> CheckButton:
	var t := CheckButton.new()
	t.button_pressed = now
	t.focus_mode = Control.FOCUS_NONE
	t.custom_minimum_size.y = 46 * ui_scale
	t.set_meta("ui_name", ui_name)
	t.toggled.connect(set)
	box.add_child(t)
	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", 0)
	words.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	words.offset_left = 6.0 * ui_scale
	words.offset_right = -56.0 * ui_scale
	t.add_child(words)
	for line: Array in [[title, ""], [says, "Caption"]]:
		var l := Label.new()
		l.text = line[0]
		l.theme_type_variation = line[1]
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		words.add_child(l)
	return t


func _name_and_group(box: Control, b: Brush) -> void:
	_caption(box, "NAME AND GROUP")
	var name_row := HBoxContainer.new()
	box.add_child(name_row)
	var title_edit := LineEdit.new()
	title_edit.text = b.title
	title_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_edit.set_meta("ui_name", "BS_title")
	var rename := func(_t: String = "") -> void:
		if not main._rename_brush(b, title_edit.text):
			title_edit.text = b.title
	title_edit.text_submitted.connect(rename)
	title_edit.focus_exited.connect(rename)
	name_row.add_child(title_edit)
	var tab := Button.new()
	tab.focus_mode = Control.FOCUS_NONE
	tab.set_meta("ui_name", "BS_group")
	var tabs: Array = main.BRUSH_TABS + ["Mine"]
	var tab_label := func() -> void: tab.text = "In: " + (b.category if b.category in main.BRUSH_TABS else "Mine")
	tab_label.call()
	Dropdown.mark(tab)
	tab.pressed.connect(func() -> void:
		var now: String = b.category if b.category in main.BRUSH_TABS else "Mine"
		PickPanel.of(self, "Brush group", tabs, [], now, func(v: String) -> void:
			main._list_brush_under(b, v)
			tab_label.call()))
	name_row.add_child(tab)


## A finger scrolling the panel moves nothing in it: a button is pressed only if the finger
## lifts where it went down, a slider and a curve take only a drag across or a tap.
func _guard_scrolling(root: Node) -> void:
	for c in root.find_children("*", "", true, false):
		if c is ValueSlider or c is CurveEditor:
			c.in_scroll = true
		elif c is BaseButton and not c.has_meta("scroll_guard"):  # main guards those it saw enter a list
			c.set_meta("scroll_guard", true)
			c.gui_input.connect(main._scroll_guard.bind(c))


## As tall as a sheet, but beside the tool panel it was asked for from (on its left in a
## left-handed layout); with that panel away, where sheets go.
func _place() -> void:
	UiTheme.place(self, _panel)
	var from: Control = main.rail
	if from == null or not from.is_visible_in_tree():
		return
	var bar := from.get_global_rect()
	var wide := _panel.size.x
	var x := bar.end.x if bar.get_center().x < size.x * 0.5 else bar.position.x - wide
	_panel.position.x = clampf(x, 0.0, maxf(0.0, size.x - wide))


## Placed again for the section open now.
func _fit() -> void:
	_panel.reset_size()
	_place()
	if main:
		main._report_buttons.call_deferred()


func close() -> void:
	if main:
		main._keep_brush_edits(true)  # some settings are set on the brush itself, not the pen
	closed.emit()
	queue_free()


func _gui_input(_e: InputEvent) -> void:
	accept_event()



## Built again on the pen as it is now (its sliders read the pen once).
func _reopen() -> void:
	close()
	main._open_brush_settings()


func _caption(box: Control, text: String) -> void:
	var cap := Label.new()
	cap.text = text
	cap.theme_type_variation = "Caption"
	box.add_child(cap)


func _slider(box: Control, title: String, ui_name: String, lo: float, hi: float, suffix: String, now: float, set: Callable) -> void:
	var s := ValueSlider.new()
	s.label = title
	s.linear = true
	s.min_value = lo
	s.max_value = hi
	s.suffix = suffix
	s.value = now
	s.custom_minimum_size.y = 34 * ui_scale
	s.set_meta("ui_name", ui_name)
	s.value_changed.connect(set)
	box.add_child(s)


## A tab's rows made the first time it opens (the tip tabs' pictures take a while on a tablet).
func _build_section(key: String) -> void:
	if not _later.has(key):
		return
	var box: VBoxContainer = _sections[key]
	_later[key].call(box)
	_later.erase(key)
	for c in box.find_children("*", "Button", true, false):
		c.custom_minimum_size.y = maxf(c.custom_minimum_size.y, 40 * ui_scale)
	_guard_scrolling(box)


func _texture_section(box: Control) -> void:
	var p: Brush = main.pen_paint
	_watercolor_rows(box)
	_paper_section(box)
	_switch(box, "Texture fades", "As the pen presses harder", "BS_texture_pressure", p.texture_pressure, func(on: bool) -> void:
		p.texture_pressure = on
		print("PENBRUSH texture_pressure=%s" % on))


## A tip's icon, at once if its picture is made, else once a worker has made it.
func _tip_icon(b: Button, name: String) -> void:
	TipShapes.warm([name])
	if TipShapes.is_ready(name):
		b.icon = TipShapes.texture(name)
		return
	_icons_due.append([b, name])
	if _icons_due.size() == 1:
		_icons_when_ready.call_deferred()


func _icons_when_ready() -> void:
	while not _icons_due.is_empty() and is_inside_tree():
		for due: Array in _icons_due.duplicate():
			if TipShapes.is_ready(due[1]):
				if is_instance_valid(due[0]):
					due[0].icon = TipShapes.texture(due[1])
				_icons_due.erase(due)
		await get_tree().process_frame


## The tip: round (by hardness), a shape, or a picture; and whether it turns with the stroke.
func _tip_section(box: Control) -> void:
	var p: Brush = main.pen_paint
	_caption(box, "TIP")
	var grid := GridContainer.new()
	grid.columns = 5
	box.add_child(grid)
	var group := ButtonGroup.new()
	TipShapes.warm(TipShapes.names())
	for name in [""] + TipShapes.names():
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = p.tip == name
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(44, 44) * ui_scale
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if name != "":
			_tip_icon(b, name)
		else:
			b.icon = BrushTip.texture(1.0)
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.tooltip_text = name.capitalize() if name != "" else "Round"
		b.add_theme_color_override("icon_normal_color", UiTheme.TEXT)
		b.set_meta("ui_name", "BS_tip_" + (name if name != "" else "round"))
		b.pressed.connect(func() -> void: p.tip = name)
		grid.add_child(b)
	if p.tip.begins_with("file:"):
		var own := Button.new()
		own.toggle_mode = true
		own.button_group = group
		own.button_pressed = true
		own.custom_minimum_size = Vector2(44, 44) * ui_scale
		_tip_icon(own, p.tip)
		own.expand_icon = true
		own.add_theme_color_override("icon_normal_color", UiTheme.TEXT)
		own.focus_mode = Control.FOCUS_NONE
		grid.add_child(own)
	var pic := Button.new()
	pic.text = "Tip from a picture..."
	pic.icon = UiTheme.icon("images")
	pic.focus_mode = Control.FOCUS_NONE
	pic.alignment = HORIZONTAL_ALIGNMENT_LEFT
	pic.set_meta("ui_name", "BS_tip_picture")
	pic.pressed.connect(func() -> void:
		close()
		main._import_tip(main._open_brush_settings))
	box.add_child(pic)
	_switch(box, "Tip turns with the stroke", "Follows the line's direction", "BS_tip_follow", p.tip_follow, func(on: bool) -> void: p.tip_follow = on)
	# CSP's tip direction by pressure or by where the pen leans, besides the line.
	var turn := Button.new()
	turn.focus_mode = Control.FOCUS_NONE
	turn.set_meta("ui_name", "BS_tip_angle")
	var label := func() -> void:
		turn.text = {"": "Tip turns with: nothing more", "pressure": "Tip turns with: pressure", "tilt": "Tip turns with: the pen's lean"}[p.tip_angle]
	label.call()
	Dropdown.mark(turn)
	turn.pressed.connect(func() -> void:
		var order := ["", "pressure", "tilt"]
		PickPanel.of(self, "Tip turns with", order, ["Nothing more", "Pressure", "The pen's lean"], p.tip_angle, func(v: String) -> void:
			p.tip_angle = v
			print("PENBRUSH tip_angle=%s" % v)
			label.call()))
	box.add_child(turn)
	# CSP's tip thickness and direction, several tips laid in turn, and flipping.
	_slider(box, "Tip thickness", "BS_tip_thickness", 5.0, 100.0, "%", float(p.tip_opts.get("thickness", 1.0)) * 100.0, func(v: float) -> void:
		_tip_opt(p, "thickness", v / 100.0, 1.0))
	_slider(box, "Tip direction", "BS_tip_direction", 0.0, 360.0, "°", float(p.tip_opts.get("direction", 0.0)), func(v: float) -> void:
		_tip_opt(p, "direction", v, 0.0))
	_slider(box, "Paint runs out (widths, 0 never)", "BS_dry_out", 0.0, 40.0, "", float(p.tip_opts.get("dry_out", 0.0)), func(v: float) -> void:
		_tip_opt(p, "dry_out", v, 0.0))
	_slider(box, "Starts streaky for (widths)", "BS_dry_in", 0.0, 10.0, "", float(p.tip_opts.get("dry_in", 0.0)), func(v: float) -> void:
		_tip_opt(p, "dry_in", v, 0.0))
	var row := HBoxContainer.new()
	box.add_child(row)
	var flip := Button.new()
	var flip_label := func() -> void: flip.text = {"": "No flip", "x": "Flip across", "y": "Flip up-down", "random": "Flip at random"}[p.tip_opts.get("flip", "")]
	flip_label.call()
	flip.icon = UiTheme.icon("flip-horizontal")
	flip.focus_mode = Control.FOCUS_NONE
	flip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flip.set_meta("ui_name", "BS_tip_flip")
	Dropdown.mark(flip)
	flip.pressed.connect(func() -> void:
		var order := ["", "x", "y", "random"]
		PickPanel.of(self, "Flip the tip", order, ["No flip", "Flip across", "Flip up-down", "Flip at random"], p.tip_opts.get("flip", ""), func(v: String) -> void:
			_tip_opt(p, "flip", v, "")
			flip_label.call()))
	row.add_child(flip)
	var more := Button.new()
	var more_label := func() -> void:
		var n: int = (p.tip_opts.get("tips", []) as Array).size()
		more.text = "Lay tips in turn" if n == 0 else "Add tip (%d in turn)" % n
	more_label.call()
	more.icon = UiTheme.icon("plus")
	more.tooltip_text = "The tip picked above joins the tips laid one after another (pick one, add it, pick the next); with the round tip picked, clears them"
	more.focus_mode = Control.FOCUS_NONE
	more.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	more.set_meta("ui_name", "BS_tip_more")
	more.pressed.connect(func() -> void:
		var tips: Array = (p.tip_opts.get("tips", []) as Array).duplicate()
		if p.tip == "":
			tips.clear()
		else:
			tips.append(p.tip)
		_tip_opt(p, "tips", tips, [])
		more_label.call())
	row.add_child(more)


## A tip setting kept only while it differs from its default, so a brush left as it was stays
## on the quick round path.
func _tip_opt(p: Brush, key: String, value: Variant, default: Variant) -> void:
	if value == default:
		p.tip_opts.erase(key)
	else:
		p.tip_opts[key] = value


## CSP's pressure curves per effector (opacity apart from size) and its
## colour jitter per stroke.
func _dynamics_extra(box: Control, colour: Control) -> void:
	var p: Brush = main.pen_paint
	_caption(box, "OPACITY BY PRESSURE")
	var on := _switch(box, "Pressure sets opacity", "By the curve below", "BS_pressure_flow", p.pressure_flow, func(_v: bool) -> void: pass)
	var ed := CurveEditor.new()
	ed.custom_minimum_size = Vector2(0, 44) * ui_scale  # 60 ran the section past its neighbours' headers
	ed.handle = 11.0 * ui_scale
	ed.set_meta("ui_name", "BS_flow_curve")
	var start: String = p.flow_curve if p.flow_curve != "" else (main.pen_curve if main.pen_curve != "" else "0,0;1,1;")
	ed.curve = CubicCurve.from_string(start)
	ed.visible = p.pressure_flow
	ed.changed.connect(func(c: CubicCurve) -> void: p.flow_curve = c.to_string_krita())
	box.add_child(ed)
	on.toggled.connect(func(v: bool) -> void:
		p.pressure_flow = v
		ed.visible = v
		_fit())
	_slider(colour, "Sub colour at a light touch", "BS_sub_mix", 0.0, 100.0, "%", p.sub_mix * 100.0, func(v: float) -> void: p.sub_mix = v / 100.0)
	# CSP's colour jitter of the tip: every dab of any brush, not only scatter brushes.
	_caption(colour, "COLOUR PER DAB")
	_slider(colour, "Hue varies", "BS_hue_jitter", 0.0, 50.0, "%", p.hue_jitter * 100.0, func(v: float) -> void: p.hue_jitter = v / 100.0)
	_slider(colour, "Saturation varies", "BS_sat_jitter", 0.0, 100.0, "%", p.sat_jitter * 100.0, func(v: float) -> void: p.sat_jitter = v / 100.0)
	_slider(colour, "Brightness varies", "BS_val_jitter", 0.0, 100.0, "%", p.val_jitter * 100.0, func(v: float) -> void: p.val_jitter = v / 100.0)
	_caption(colour, "COLOUR PER STROKE")
	var target := Button.new()
	var target_label := func() -> void: target.text = "Varies: " + {"main": "the main colour", "sub": "the sub colour", "both": "both colours"}[p.jitter_target]
	target_label.call()
	target.focus_mode = Control.FOCUS_NONE
	target.set_meta("ui_name", "BS_jitter_target")
	Dropdown.mark(target)
	target.pressed.connect(func() -> void:
		PickPanel.of(self, "Varies", ["main", "sub", "both"], ["The main colour", "The sub colour", "Both colours"], p.jitter_target, func(v: String) -> void:
			p.jitter_target = v
			target_label.call()))
	colour.add_child(target)
	_slider(colour, "Hue varies", "BS_stroke_hue", 0.0, 50.0, "%", p.stroke_hue * 100.0, func(v: float) -> void: p.stroke_hue = v / 100.0)
	_slider(colour, "Saturation varies", "BS_stroke_sat", 0.0, 100.0, "%", p.stroke_sat * 100.0, func(v: float) -> void: p.stroke_sat = v / 100.0)
	_slider(colour, "Value varies", "BS_stroke_val", 0.0, 100.0, "%", p.stroke_val * 100.0, func(v: float) -> void: p.stroke_val = v / 100.0)


## Watercolour: the stroke pools, darker at its edge, by how much.
func _watercolor_rows(box: Control) -> void:
	var p: Brush = main.pen_paint
	_switch(box, "Watercolour edges", "Paint pools, darker at the rim", "BS_watercolor", p.watercolor, func(v: bool) -> void: p.watercolor = v)
	_slider(box, "Edge", "BS_wc_edge", 0.0, 100.0, "%", p.watercolor_edge * 100.0, func(v: float) -> void: p.watercolor_edge = v / 100.0)
	_switch(box, "Vivid edge", "Brighter, not darker", "BS_wc_vivid", p.watercolor_vivid, func(on: bool) -> void: p.watercolor_vivid = on)
	_caption(box, "WASH")
	_switch(box, "Flat wash", "Going over it again leaves it as it was", "BS_flat_wash", p.flat_wash, func(on: bool) -> void: p.flat_wash = on)
	_switch(box, "Crisp wash", "Cut off sharp where the water reached", "BS_crisp_wash", p.crisp_wash, func(on: bool) -> void: p.crisp_wash = on)
	_switch(box, "Hold darker paint", "Where the line lightens", "BS_wash_hold", p.texture_opts.get("hold", false), func(on: bool) -> void:
		_tip_opt_in(p.texture_opts, "hold", on, false))
	_slider(box, "Edge spreads out", "BS_edge_reach", 0.0, 150.0, "%", float(p.texture_opts.get("edge_reach", 0.0)) * 100.0, func(v: float) -> void:
		_tip_opt_in(p.texture_opts, "edge_reach", v / 100.0, 0.0))
	_slider(box, "Edge bleeds", "BS_bleed", 0.0, 100.0, "%", float(p.texture_opts.get("bleed", 0.0)) * 100.0, func(v: float) -> void:
		_tip_opt_in(p.texture_opts, "bleed", v / 100.0, 0.0))
	_slider(box, "Paper mottle in the wash", "BS_wash_grain", 0.0, 300.0, "%", float(p.texture_opts.get("wash_grain", 1.0)) * 100.0, func(v: float) -> void:
		_tip_opt_in(p.texture_opts, "wash_grain", v / 100.0, 1.0))
	var tooth := Button.new()
	tooth.focus_mode = Control.FOCUS_NONE
	tooth.set_meta("ui_name", "BS_tooth")
	var tooth_name := func(t: Variant) -> String: return "a fine speckle" if t is String and t == "noise" else ("watercolour cells" if t is bool and t else "none")
	var tooth_label := func() -> void: tooth.text = "Paper tooth in the wash: " + tooth_name.call(p.texture_opts.get("tooth", false))
	tooth_label.call()
	tooth.pressed.connect(func() -> void:
		var t: Variant = p.texture_opts.get("tooth", false)
		var next: Variant = true if t is bool and not t else ("noise" if t is bool else false)
		_tip_opt_in(p.texture_opts, "tooth", next, false)
		tooth_label.call())
	box.add_child(tooth)


## CSP's dual brush: a second tip along the same line, the stroke showing
## only where both cover (chalk, charcoal, dry brush).
func _dual_section(box: Control) -> void:
	var p: Brush = main.pen_paint
	_caption(box, "SECOND TIP")
	var grid := GridContainer.new()
	grid.columns = 5
	box.add_child(grid)
	var group := ButtonGroup.new()
	TipShapes.warm(TipShapes.names())
	for name in ["off", ""] + TipShapes.names():
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = (p.dual.is_empty() and name == "off") or (not p.dual.is_empty() and p.dual.get("tip", "") == name)
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(44, 44) * ui_scale
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if name == "off":
			b.icon = UiTheme.icon("x")
		else:
			if name != "":
				_tip_icon(b, name)
			else:
				b.icon = BrushTip.texture(0.3)
			b.expand_icon = true
			b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			b.add_theme_color_override("icon_normal_color", UiTheme.TEXT)
		b.tooltip_text = "No second tip" if name == "off" else (name.capitalize() if name != "" else "Soft round")
		b.set_meta("ui_name", "BS_dual_" + (name if name != "" else "round"))
		b.pressed.connect(func() -> void:
			if name == "off":
				p.dual = {}
			else:
				var was := p.dual
				p.dual = {"tip": name, "size": was.get("size", 0.6), "scatter": was.get("scatter", 0.8), "tumble": was.get("tumble", 0.0), "mode": was.get("mode", "multiply")})
		grid.add_child(b)
	_slider(box, "Second tip size", "BS_dual_size", 10.0, 200.0, "%", float(p.dual.get("size", 0.6)) * 100.0, func(v: float) -> void:
		if not p.dual.is_empty():
			p.dual["size"] = v / 100.0)
	_slider(box, "Second tip scatter", "BS_dual_scatter", 0.0, 200.0, "%", float(p.dual.get("scatter", 0.8)) * 100.0, func(v: float) -> void:
		if not p.dual.is_empty():
			p.dual["scatter"] = v / 100.0)
	var dmode := Button.new()
	var dmode_label := func() -> void: dmode.text = "Second tip: " + ("takes paint away (subtract)" if p.dual.get("mode", "multiply") == "subtract" else "only where both cover (multiply)")
	dmode_label.call()
	dmode.focus_mode = Control.FOCUS_NONE
	dmode.set_meta("ui_name", "BS_dual_mode")
	dmode.pressed.connect(func() -> void:
		if p.dual.is_empty():
			return
		p.dual["mode"] = "subtract" if p.dual.get("mode", "multiply") == "multiply" else "multiply"
		dmode_label.call())
	box.add_child(dmode)
	_slider(box, "Second tip turns at random", "BS_dual_tumble", 0.0, 100.0, "%", float(p.dual.get("tumble", 1.0 if not p.dual.is_empty() else 0.0)) * 100.0, func(v: float) -> void:
		if not p.dual.is_empty():
			p.dual["tumble"] = v / 100.0)


func _scatter_section(box: Control) -> void:
	var p: Brush = main.pen_paint
	_caption(box, "SCATTER")
	_slider(box, "Scatter", "BS_scatter", 0.0, 200.0, "%", p.scatter * 100.0, func(v: float) -> void: p.scatter = v / 100.0)
	_slider(box, "Dabs per stamp", "BS_density", 1.0, 24.0, "", float(p.density), func(v: float) -> void: p.density = roundi(v))
	_slider(box, "Dab size", "BS_particle", 3.0, 100.0, "%", p.particle * 100.0, func(v: float) -> void: p.particle = v / 100.0)
	_slider(box, "Size varies", "BS_size_jitter", 0.0, 100.0, "%", p.size_jitter * 100.0, func(v: float) -> void: p.size_jitter = v / 100.0)
	_slider(box, "Angle varies", "BS_angle_jitter", 0.0, 100.0, "%", p.angle_jitter * 100.0, func(v: float) -> void: p.angle_jitter = v / 100.0)
	_slider(box, "Opacity varies", "BS_opacity_jitter", 0.0, 100.0, "%", p.opacity_jitter * 100.0, func(v: float) -> void: p.opacity_jitter = v / 100.0)
	_pair_up(box, [["BS_scatter", "BS_density"], ["BS_size_jitter", "BS_angle_jitter"]])
	# CSP's pressure on scatter and on how many dabs, each with its curve
	# (as the opacity's): a switch, and the curve while it is on.
	# The two switches side by side, and their curves side by side under them.
	var switches := HBoxContainer.new()
	box.add_child(switches)
	var curves := HBoxContainer.new()
	box.add_child(curves)
	for spec in [["Pressure: spread", "BS_scatter_pressure", "scatter_curve", "BS_scatter_curve"],
			["Pressure: dabs", "BS_density_pressure", "density_curve", "BS_density_curve"]]:
		_pressure_curve_row(switches, curves, p, spec[0], spec[1], spec[2], spec[3])


## A switch for a pressure effector and its curve editor, shown while it is
## on; the curve kept in the brush's `field` (CubicCurve text, "" off).
func _pressure_curve_row(box: Control, curve_box: Control, p: Brush, text: String, ui_name: String, field: String, curve_name: String) -> void:
	var t := Button.new()
	t.text = text
	t.toggle_mode = true
	t.button_pressed = p.get(field) != ""
	t.focus_mode = Control.FOCUS_NONE
	t.set_meta("ui_name", ui_name)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(t)
	var ed := CurveEditor.new()
	ed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ed.custom_minimum_size = Vector2(0, 44) * ui_scale
	ed.handle = 11.0 * ui_scale
	ed.set_meta("ui_name", curve_name)
	ed.curve = CubicCurve.from_string(p.get(field) if p.get(field) != "" else "0,0;1,1;")
	ed.visible = p.get(field) != ""
	ed.changed.connect(func(c: CubicCurve) -> void: p.set(field, c.to_string_krita()))
	curve_box.add_child(ed)
	t.toggled.connect(func(on: bool) -> void:
		p.set(field, ed.curve.to_string_krita() if on else "")
		ed.visible = on
		_fit())


## The named controls of `box` set side by side in pairs, each pair a row
## where the first was.
func _pair_up(box: Control, pairs: Array) -> void:
	for pair in pairs:
		var first: Control = null
		var second: Control = null
		for c in box.get_children():
			if c.get_meta("ui_name", "") == pair[0]:
				first = c
			elif c.get_meta("ui_name", "") == pair[1]:
				second = c
		if first and second:
			var row := HBoxContainer.new()
			box.add_child(row)
			box.move_child(row, first.get_index())
			for c in [first, second]:
				c.reparent(row)
				c.size_flags_horizontal = Control.SIZE_EXPAND_FILL


## The paper texture the brush paints through: built in, or a picture.
func _paper_section(box: Control) -> void:
	var p: Brush = main.pen_paint
	_caption(box, "PAPER TEXTURE")
	var grid := GridContainer.new()
	grid.columns = 3
	box.add_child(grid)
	var group := ButtonGroup.new()
	for name in ["none"] + PaperTextures.names():
		var b := Button.new()
		b.text = name.capitalize()
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = (name == "none" and p.grain <= 0.02) or (p.grain > 0.02 and (p.paper == name or (p.paper == "" and name == "paper")))
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.set_meta("ui_name", "BS_paper_" + name)
		b.pressed.connect(func() -> void:
			if name == "none":
				p.grain = 0.0
			else:
				p.paper = name
				p.paint = true
				p.pressure_flow = true
				if p.grain <= 0.02:
					p.grain = 0.5)
		grid.add_child(b)
	var pic := Button.new()
	pic.text = "Texture from a picture..."
	pic.icon = UiTheme.icon("images")
	pic.focus_mode = Control.FOCUS_NONE
	pic.alignment = HORIZONTAL_ALIGNMENT_LEFT
	pic.set_meta("ui_name", "BS_paper_picture")
	pic.pressed.connect(func() -> void:
		close()
		main._import_paper(main._open_brush_settings))
	box.add_child(pic)
	_slider(box, "Texture scale", "BS_paper_scale", 20.0, 400.0, "%", p.paper_scale * 100.0, func(v: float) -> void: p.paper_scale = v / 100.0)
	# CSP's texture settings: contrast, angle, invert and how it acts on the paint.
	_slider(box, "Texture contrast", "BS_texture_contrast", 20.0, 400.0, "%", float(p.texture_opts.get("contrast", 1.0)) * 100.0,
			func(v: float) -> void: p.texture_opts["contrast"] = v / 100.0)
	_slider(box, "Texture angle", "BS_texture_angle", 0.0, 360.0, "°", float(p.texture_opts.get("angle", 0.0)),
			func(v: float) -> void: p.texture_opts["angle"] = v)
	_slider(box, "Texture brightness", "BS_texture_brightness", -100.0, 100.0, "", float(p.texture_opts.get("brightness", 0.0)) * 100.0,
			func(v: float) -> void: p.texture_opts["brightness"] = v / 100.0)
	var row := HBoxContainer.new()
	box.add_child(row)
	var inv := Button.new()
	inv.text = "Invert"
	inv.icon = UiTheme.icon("refresh-cw")
	inv.toggle_mode = true
	inv.button_pressed = p.texture_opts.get("invert", false)
	inv.focus_mode = Control.FOCUS_NONE
	inv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inv.set_meta("ui_name", "BS_texture_invert")
	inv.toggled.connect(func(on: bool) -> void: p.texture_opts["invert"] = on)
	row.add_child(inv)
	var mode := Button.new()
	var mode_label := func() -> void: mode.text = String(p.texture_opts.get("mode", "multiply")).capitalize().replace("_", " ")
	mode_label.call()
	mode.icon = UiTheme.icon("blend")
	mode.tooltip_text = "How the texture acts: multiply (thins the paint), subtract (takes it away), compare (all or nothing), overlay, dodge, burn, hard mix, height (the paint climbs the grain as you press)"
	mode.focus_mode = Control.FOCUS_NONE
	mode.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode.set_meta("ui_name", "BS_texture_mode")
	Dropdown.mark(mode)
	mode.pressed.connect(func() -> void:
		var modes := RunPainter.TEXTURE_MODES
		var names := Array(modes).map(func(n: String) -> String: return n.capitalize())
		PickPanel.of(self, "How the texture acts", Array(modes), names, p.texture_opts.get("mode", "multiply"), func(v: String) -> void:
			p.texture_opts["mode"] = v
			mode_label.call()))
	row.add_child(mode)


## A setting of a dictionary (texture_opts) kept only while it differs from its default.
func _tip_opt_in(opts: Dictionary, key: String, value: Variant, default: Variant) -> void:
	if typeof(value) == typeof(default) and value == default:
		opts.erase(key)
	else:
		opts[key] = value


## The rest of a brush: its size curve, how it lays and lifts, what it does to what is under it.
## Size laid, pressure lag, lift lag, first touch and erasing are the brush's own: set on it, not the pen.
func _more_rows(ink: Control, dyn: Control, b: Brush) -> void:
	var p: Brush = main.pen_paint
	var cap := Label.new()
	cap.text = "SIZE BY PRESSURE"
	cap.theme_type_variation = "Caption"
	dyn.add_child(cap)
	var sed := CurveEditor.new()
	sed.custom_minimum_size = Vector2(0, 44) * ui_scale
	sed.handle = 11.0 * ui_scale
	sed.set_meta("ui_name", "BS_size_curve")
	sed.curve = CubicCurve.from_string(main.pen_curve if main.pen_curve != "" else "0,0;1,1;")
	sed.changed.connect(func(c: CubicCurve) -> void:
		main.pen_curve = c.to_string_krita()
		main.curve_editor.curve = CubicCurve.from_string(main.pen_curve)  # the dock's curve as well
		main.curve_editor.queue_redraw())
	dyn.add_child(sed)
	dyn.move_child(sed, 0)
	dyn.move_child(cap, 0)
	_switch(dyn, "Tapers as a share", "Of the stroke's length, not px", "BS_taper_percent", main.pen_taper_percent, func(on: bool) -> void:
		if on != main.pen_taper_percent:
			main._toggle_taper_unit()  # its values carried over, as the dock's button does
			_reopen.call_deferred())
	_switch(ink, "Even spacing", "Dabs as close as the size there", "BS_even_spacing", p.even_spacing, func(on: bool) -> void: p.even_spacing = on)
	_switch(ink, "One layer of colour", "A stroke never darkens itself", "BS_replaces", p.replaces, func(on: bool) -> void: p.replaces = on)
	if b:
		_switch(ink, "Erase", "The brush lays transparency", "BS_erases", b.erases, func(on: bool) -> void: b.erases = on)
	var rib := Button.new()
	rib.focus_mode = Control.FOCUS_NONE
	rib.set_meta("ui_name", "BS_ribbon")
	var rib_label := func() -> void: rib.text = "Ribbon along the line: " + (p.ribbon.capitalize() if p.ribbon != "" else "none")
	rib_label.call()
	Dropdown.mark(rib)
	rib.pressed.connect(func() -> void:
		var order: Array = [""] + Ribbons.NAMES
		var names := order.map(func(n: String) -> String: return n.capitalize() if n != "" else "None")
		PickPanel.of(self, "Ribbon along the line", order, names, p.ribbon, func(v: String) -> void:
			p.ribbon = v
			rib_label.call()))
	ink.add_child(rib)
	if b == null:
		return
	_slider(ink, "Width laid for each px of size", "BS_size_scale", 25.0, 500.0, "%", b.size_scale * 100.0, func(v: float) -> void: b.size_scale = v / 100.0)
	_slider(dyn, "Pressure follows late", "BS_pressure_ease", 0.0, 90.0, "%", b.pressure_ease * 100.0, func(v: float) -> void: b.pressure_ease = v / 100.0)
	_slider(dyn, "Line end trails the lift", "BS_lift_lag", 0.0, 60.0, " ms", b.lift_lag, func(v: float) -> void: b.lift_lag = v)
	_switch(dyn, "First touch at its pressure", "As a brush tool, not a pen", "BS_brush_tool", b.brush_tool, func(on: bool) -> void: b.brush_tool = on)
