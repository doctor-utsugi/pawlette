class_name BrushPanel
extends Control

## The pen's settings in full, as CSP's sub tool detail: size and its
## pressure floor, opacity, hardness, flow, spacing, paper grain, the tapers
## at either end and the stabilizer, changed live on the pen; and the pen as
## it is saved as a brush of the user's own (or one of theirs deleted).

signal closed

static var open_section := "Size and ink"  # the category showing, kept between openings
var main: Node
var ui_scale := 1.0
var _name: LineEdit
var _panel: PanelContainer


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
	panel.add_child(outer)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(340, minf(700, size.y / scale - 110)) * scale
	outer.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", roundi(4 * scale))  # eight section headers, one open, all in sight
	scroll.add_child(box)
	var title := Label.new()
	title.text = "Brush settings"
	title.theme_type_variation = "Heading"
	box.add_child(title)
	var b: Brush = main.current_brush
	var sub := Label.new()
	sub.text = (b.title if b else "The pen") + " — changes apply to the pen at once"
	sub.theme_type_variation = "Caption"
	box.add_child(sub)
	if b and b.custom:  # the user's own: its name and the group it is listed under (a built-in one stays where it came)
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
		tab.pressed.connect(func() -> void:
			var now: String = b.category if b.category in main.BRUSH_TABS else "Mine"
			PickPanel.of(self, "Brush group", tabs, [], now, func(v: String) -> void:
				main._list_brush_under(b, v)
				tab_label.call()))
		name_row.add_child(tab)
	# Ways of drawing to start from, as the popular pens draw, and the brush
	# back to its defaults: each laid over the pen, and the panel shown again.
	_caption(box, "START FROM")
	var feels := HFlowContainer.new()
	box.add_child(feels)
	for key: String in Brush.FEELS:
		var feel: Dictionary = Brush.FEELS[key]
		var fb := Button.new()
		fb.text = feel["title"]
		fb.icon = UiTheme.icon(feel["icon"])
		fb.focus_mode = Control.FOCUS_NONE
		fb.set_meta("ui_name", "BS_feel_" + key)
		fb.pressed.connect(func() -> void:
			main._apply_feel(key)
			_reopen.call_deferred())
		feels.add_child(fb)
	var reset := Button.new()
	reset.text = "Back to its defaults"
	reset.icon = UiTheme.icon("rotate-ccw")
	reset.focus_mode = Control.FOCUS_NONE
	reset.set_meta("ui_name", "BS_reset")
	reset.pressed.connect(func() -> void:
		main._reset_brush()
		_reopen.call_deferred())
	feels.add_child(reset)
	# CSP's sub tool detail: categories, one open at a time, so the whole of
	# it fits (all of it in one list ran 30 controls past the screen's edge).
	var sections := {}
	var heads := {}
	for name in ["Size and ink", "Dynamics", "Colour", "Tip", "Dual brush", "Scatter", "Texture", "Import and save"]:
		var head := Button.new()
		head.text = name.to_upper()
		head.flat = true
		head.theme_type_variation = "Caption"
		head.alignment = HORIZONTAL_ALIGNMENT_LEFT
		head.focus_mode = Control.FOCUS_NONE
		head.set_meta("ui_name", "BS_section_" + name.replace(" ", "_"))
		box.add_child(head)
		var sec := VBoxContainer.new()
		sec.add_theme_constant_override("separation", roundi(8 * scale))
		box.add_child(sec)
		sections[name] = sec
		heads[name] = head
	for name in sections:
		heads[name].pressed.connect(func() -> void:
			open_section = name
			for k in sections:
				sections[k].visible = k == open_section
				heads[k].icon = UiTheme.icon("chevron-down" if k == open_section else "chevron-right")
			_fit.call_deferred())
		sections[name].visible = name == open_section
		heads[name].icon = UiTheme.icon("chevron-down" if name == open_section else "chevron-right")
	var sec_ink: VBoxContainer = sections["Size and ink"]
	var sec_dyn: VBoxContainer = sections["Dynamics"]
	var sec_save: VBoxContainer = sections["Import and save"]
	# [label, ui_name, min, max, suffix, now, set]
	var p: Brush = main.pen_paint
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
		s.custom_minimum_size.y = 34 * scale
		s.set_meta("ui_name", row[1])
		s.value_changed.connect(row[6])
		(sec_dyn if row[1] in ["BS_stab", "BS_post", "BS_tilt", "BS_speed", "BS_speed_opacity", "BS_min", "BS_taper_in", "BS_taper_out"] else sec_ink).add_child(s)
	# Two to a row where they go together: the section fits beside its
	# neighbours' headers with the opacity curve open.
	_pair_up(sec_dyn, [["BS_taper_in", "BS_taper_out"], ["BS_stab", "BS_post"], ["BS_tilt", "BS_speed"]])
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
	affects.pressed.connect(func() -> void:
		PickPanel.of(self, "Tapers ease", [0, 1, 2], ["Size", "Opacity", "Size and opacity"], p.taper_affects, func(v: int) -> void:
			p.taper_affects = v
			print("PENBRUSH taper_affects=%d" % v)
			affects_label.call()))
	sec_dyn.add_child(affects)
	# Paint brushes (soft, grainy) need the paint path; ink stays crisp.
	var paint := Button.new()
	paint.text = "Paint brush (soft edges, flow builds up)"
	paint.toggle_mode = true
	paint.button_pressed = p.paint
	paint.focus_mode = Control.FOCUS_NONE
	paint.set_meta("ui_name", "BS_paint")
	paint.toggled.connect(func(on: bool) -> void:
		p.paint = on
		p.pressure_flow = on)
	sec_ink.add_child(paint)
	var aa := Button.new()
	aa.focus_mode = Control.FOCUS_NONE
	aa.set_meta("ui_name", "BS_antialias")
	var aa_label := func() -> void: aa.text = "Anti-aliasing: " + ["none", "weak", "medium", "strong"][p.antialias]
	aa_label.call()
	aa.pressed.connect(func() -> void:
		PickPanel.of(self, "Anti-aliasing", [0, 1, 2, 3], ["None", "Weak", "Medium", "Strong"], p.antialias, func(v: int) -> void:
			p.antialias = v
			print("PENBRUSH antialias=%d" % v)
			aa_label.call()))
	sec_ink.add_child(aa)
	var mag := Button.new()
	mag.focus_mode = Control.FOCUS_NONE
	mag.set_meta("ui_name", "BS_magnet")
	var mag_label := func() -> void: mag.text = "Vector magnet: " + ["off", "weak", "medium", "strong"][p.magnet]
	mag_label.call()
	mag.pressed.connect(func() -> void:
		PickPanel.of(self, "Vector magnet", [0, 1, 2, 3], ["Off", "Weak", "Medium", "Strong"], p.magnet, func(v: int) -> void:
			p.magnet = v
			print("PENBRUSH magnet=%d" % v)
			mag_label.call()))
	sec_ink.add_child(mag)
	_slider(sec_ink, "Magnet reach (0: by strength)", "BS_magnet_range", 0.0, 200.0, " px", p.magnet_range, func(v: float) -> void: p.magnet_range = v)
	var bl := Button.new()
	bl.focus_mode = Control.FOCUS_NONE
	bl.set_meta("ui_name", "BS_blend")
	var bl_label := func() -> void: bl.text = "Blending: " + p.blend.replace("_", " ")
	bl_label.call()
	bl.pressed.connect(func() -> void:
		var names := BakeDrawer.BLENDS.map(func(n: String) -> String: return n.capitalize())
		PickPanel.of(self, "Blending", BakeDrawer.BLENDS, names, p.blend, func(v: String) -> void:
			p.blend = v
			print("PENBRUSH blend=%s" % v)
			bl_label.call()))
	sec_ink.add_child(bl)
	var tp := Button.new()
	tp.text = "Texture fades as the pen presses"
	tp.toggle_mode = true
	tp.button_pressed = p.texture_pressure
	tp.focus_mode = Control.FOCUS_NONE
	tp.set_meta("ui_name", "BS_texture_pressure")
	tp.toggled.connect(func(on: bool) -> void:
		p.texture_pressure = on
		print("PENBRUSH texture_pressure=%s" % on))
	sec_ink.add_child(tp)
	var sp := Button.new()
	sp.text = "Keeps spraying while the pen is held still"
	sp.toggle_mode = true
	sp.button_pressed = p.sprays
	sp.focus_mode = Control.FOCUS_NONE
	sp.set_meta("ui_name", "BS_sprays")
	sp.toggled.connect(func(on: bool) -> void:
		p.sprays = on
		print("PENBRUSH sprays=%s" % on))
	sec_ink.add_child(sp)
	var ss := Button.new()
	ss.text = "Size on screen (as wide at any zoom)"
	ss.toggle_mode = true
	ss.button_pressed = p.screen_size
	ss.focus_mode = Control.FOCUS_NONE
	ss.set_meta("ui_name", "BS_screen_size")
	ss.toggled.connect(func(on: bool) -> void:
		p.screen_size = on
		print("PENBRUSH screen_size=%s" % on))
	sec_ink.add_child(ss)
	var ao := Button.new()
	ao.text = "Do not cross the lines (raster: stays in the area begun in)"
	ao.toggle_mode = true
	ao.button_pressed = p.anti_overflow
	ao.focus_mode = Control.FOCUS_NONE
	ao.set_meta("ui_name", "BS_anti_overflow")
	ao.toggled.connect(func(on: bool) -> void:
		p.anti_overflow = on
		print("PENBRUSH anti_overflow=%s" % on))
	sec_ink.add_child(ao)
	var il := Button.new()
	il.text = "Colour inside the lines (raster): colour follows the pen and stops at lines"
	il.toggle_mode = true
	il.button_pressed = p.inside_lines
	il.focus_mode = Control.FOCUS_NONE
	il.set_meta("ui_name", "BS_inside_lines")
	il.toggled.connect(func(on: bool) -> void:
		p.inside_lines = on
		print("PENBRUSH inside_lines=%s" % on))
	sec_ink.add_child(il)
	var mix := Button.new()
	var mix_label := func() -> void: mix.text = "Colour mixing: " + {"": "off", "blend": "blend with the canvas", "running": "running colour", "smear": "smear"}[p.mix_mode]
	mix_label.call()
	mix.focus_mode = Control.FOCUS_NONE
	mix.set_meta("ui_name", "BS_mix_mode")
	mix.pressed.connect(func() -> void:
		PickPanel.of(self, "Colour mixing", ["", "blend", "running", "smear"], ["Off", "Blend with the canvas", "Running colour", "Smear"], p.mix_mode, func(v: String) -> void:
			p.mix_mode = v
			mix_label.call()))
	sec_ink.add_child(mix)
	_slider(sec_ink, "Amount of paint", "BS_mix_amount", 0.0, 100.0, "%", p.mix_amount * 100.0, func(v: float) -> void: p.mix_amount = v / 100.0)
	var amt_switch := HBoxContainer.new()
	sec_ink.add_child(amt_switch)
	var amt_curve := HBoxContainer.new()
	sec_ink.add_child(amt_curve)
	_pressure_curve_row(amt_switch, amt_curve, p, "Amount of paint by pressure", "BS_mix_amount_pressure", "mix_amount_curve", "BS_mix_amount_curve")
	_slider(sec_ink, "Density of paint", "BS_mix_density", 5.0, 100.0, "%", p.mix_density * 100.0, func(v: float) -> void: p.mix_density = v / 100.0)
	var perc := CheckButton.new()
	perc.text = "Perceptual mixing (as the eye sees halfway)"
	perc.button_pressed = p.mix_perceptual
	perc.focus_mode = Control.FOCUS_NONE
	perc.set_meta("ui_name", "BS_mix_perceptual")
	perc.toggled.connect(func(on: bool) -> void: p.mix_perceptual = on)
	sec_ink.add_child(perc)
	_slider(sec_ink, "Color stretch", "BS_mix_stretch", 0.0, 98.0, "%", p.mix_stretch * 100.0, func(v: float) -> void: p.mix_stretch = v / 100.0)
	# Pigment mixing: translucent strokes, the mixing brush and smudging mix
	# colours as paint does (blue and yellow make green) rather than as light.
	var pig := Button.new()
	pig.text = "Mix colours as paint (pigment)"
	pig.toggle_mode = true
	pig.button_pressed = p.pigment
	pig.focus_mode = Control.FOCUS_NONE
	pig.set_meta("ui_name", "BS_pigment")
	pig.toggled.connect(func(on: bool) -> void: p.pigment = on)
	sections["Colour"].add_child(pig)
	_dynamics_extra(sec_dyn, sections["Colour"])
	_watercolor_rows(sections["Texture"])
	_tip_section(sections["Tip"])
	_dual_section(sections["Dual brush"])
	_scatter_section(sections["Scatter"])
	_paper_section(sections["Texture"])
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
	var done := Button.new()
	done.text = "Done"
	done.focus_mode = Control.FOCUS_NONE
	done.set_meta("ui_name", "BS_done")
	done.pressed.connect(close)
	outer.add_child(done)  # under the list, always in sight
	_guard_scrolling(panel)
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel)


## A finger scrolling the panel moves nothing in it: a button is pressed only if the finger
## lifts where it went down, a slider and a curve take only a drag across or a tap.
func _guard_scrolling(root: Node) -> void:
	for c in root.find_children("*", "", true, false):
		if c is ValueSlider or c is CurveEditor:
			c.in_scroll = true
		elif c is BaseButton:
			c.gui_input.connect(main._scroll_guard.bind(c))


## Placed again for the section open now.
func _fit() -> void:
	_panel.reset_size()
	UiTheme.place(self, _panel)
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


## The tip: round (by hardness), a shape, or a picture; and whether it turns with the stroke.
func _tip_section(box: Control) -> void:
	var p: Brush = main.pen_paint
	_caption(box, "TIP")
	var grid := GridContainer.new()
	grid.columns = 5
	box.add_child(grid)
	var group := ButtonGroup.new()
	for name in [""] + TipShapes.names():
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = p.tip == name
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(44, 44) * ui_scale
		b.icon = TipShapes.texture(name) if name != "" else BrushTip.texture(1.0)
		b.expand_icon = true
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
		own.icon = TipShapes.texture(p.tip)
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
	var follow := Button.new()
	follow.text = "Tip turns with the stroke"
	follow.toggle_mode = true
	follow.button_pressed = p.tip_follow
	follow.focus_mode = Control.FOCUS_NONE
	follow.set_meta("ui_name", "BS_tip_follow")
	follow.toggled.connect(func(on: bool) -> void: p.tip_follow = on)
	box.add_child(follow)
	# CSP's tip direction by pressure or by where the pen leans, besides the line.
	var turn := Button.new()
	turn.focus_mode = Control.FOCUS_NONE
	turn.set_meta("ui_name", "BS_tip_angle")
	var label := func() -> void:
		turn.text = {"": "Tip turns with: nothing more", "pressure": "Tip turns with: pressure", "tilt": "Tip turns with: the pen's lean"}[p.tip_angle]
	label.call()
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
	var row := HBoxContainer.new()
	box.add_child(row)
	var flip := Button.new()
	var flip_label := func() -> void: flip.text = {"": "No flip", "x": "Flip across", "y": "Flip up-down", "random": "Flip at random"}[p.tip_opts.get("flip", "")]
	flip_label.call()
	flip.icon = UiTheme.icon("flip-horizontal")
	flip.focus_mode = Control.FOCUS_NONE
	flip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flip.set_meta("ui_name", "BS_tip_flip")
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
	var on := Button.new()
	on.text = "Pressure sets opacity"
	on.toggle_mode = true
	on.button_pressed = p.pressure_flow
	on.focus_mode = Control.FOCUS_NONE
	on.set_meta("ui_name", "BS_pressure_flow")
	box.add_child(on)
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
	var wc := Button.new()
	wc.text = "Watercolour edges"
	wc.toggle_mode = true
	wc.button_pressed = p.watercolor
	wc.focus_mode = Control.FOCUS_NONE
	wc.set_meta("ui_name", "BS_watercolor")
	wc.toggled.connect(func(v: bool) -> void: p.watercolor = v)
	box.add_child(wc)
	_slider(box, "Edge", "BS_wc_edge", 0.0, 100.0, "%", p.watercolor_edge * 100.0, func(v: float) -> void: p.watercolor_edge = v / 100.0)
	var vivid := CheckButton.new()
	vivid.text = "Vivid edge (brighter, not darker)"
	vivid.button_pressed = p.watercolor_vivid
	vivid.focus_mode = Control.FOCUS_NONE
	vivid.set_meta("ui_name", "BS_wc_vivid")
	vivid.toggled.connect(func(on: bool) -> void: p.watercolor_vivid = on)
	box.add_child(vivid)
	_caption(box, "WASH")
	_toggle(box, "Flat wash (going over it again leaves it as it was)", "BS_flat_wash", p.flat_wash, func(on: bool) -> void: p.flat_wash = on)
	_toggle(box, "Crisp wash (cut off sharp where the water reached)", "BS_crisp_wash", p.crisp_wash, func(on: bool) -> void: p.crisp_wash = on)
	_toggle(box, "Holds its darker paint where the line lightens", "BS_wash_hold", p.texture_opts.get("hold", false), func(on: bool) -> void:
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
	for name in ["off", ""] + TipShapes.names():
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = (p.dual.is_empty() and name == "off") or (not p.dual.is_empty() and p.dual.get("tip", "") == name)
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(44, 44) * ui_scale
		if name == "off":
			b.icon = UiTheme.icon("x")
		else:
			b.icon = TipShapes.texture(name) if name != "" else BrushTip.texture(0.3)
			b.expand_icon = true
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
	mode.pressed.connect(func() -> void:
		var modes := RunPainter.TEXTURE_MODES
		var names := Array(modes).map(func(n: String) -> String: return n.capitalize())
		PickPanel.of(self, "How the texture acts", Array(modes), names, p.texture_opts.get("mode", "multiply"), func(v: String) -> void:
			p.texture_opts["mode"] = v
			mode_label.call()))
	row.add_child(mode)


func _toggle(box: Control, text: String, ui_name: String, now: bool, set: Callable) -> void:
	var t := CheckButton.new()
	t.text = text
	t.button_pressed = now
	t.focus_mode = Control.FOCUS_NONE
	t.set_meta("ui_name", ui_name)
	t.toggled.connect(set)
	box.add_child(t)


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
	_toggle(dyn, "Tapers as a share of the stroke, not px", "BS_taper_percent", main.pen_taper_percent, func(on: bool) -> void:
		if on != main.pen_taper_percent:
			main._toggle_taper_unit()  # its values carried over, as the dock's button does
			_reopen.call_deferred())
	_toggle(ink, "Even spacing (as close as the size there)", "BS_even_spacing", p.even_spacing, func(on: bool) -> void: p.even_spacing = on)
	_toggle(ink, "Covers its own colour (no deeper than one stroke)", "BS_replaces", p.replaces, func(on: bool) -> void: p.replaces = on)
	var rib := Button.new()
	rib.focus_mode = Control.FOCUS_NONE
	rib.set_meta("ui_name", "BS_ribbon")
	var rib_label := func() -> void: rib.text = "Ribbon along the line: " + (p.ribbon.capitalize() if p.ribbon != "" else "none")
	rib_label.call()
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
	_toggle(ink, "Erases (lays transparency)", "BS_erases", b.erases, func(on: bool) -> void: b.erases = on)
	_slider(dyn, "Pressure follows late", "BS_pressure_ease", 0.0, 90.0, "%", b.pressure_ease * 100.0, func(v: float) -> void: b.pressure_ease = v / 100.0)
	_slider(dyn, "Line end trails the lift", "BS_lift_lag", 0.0, 60.0, " ms", b.lift_lag, func(v: float) -> void: b.lift_lag = v)
	_toggle(dyn, "First touch at its pressure (as CSP's brush tool, not its pen)", "BS_brush_tool", b.brush_tool, func(on: bool) -> void: b.brush_tool = on)
