extends SceneTree

## A brush keeps what it was changed to, and its reset takes it back (CSP's sub tools).
## Needs a renderer, as render.gd: run it with fresh settings (XDG_DATA_HOME/XDG_CONFIG_HOME):
##   godot --path . --resolution 1600x1000 --script tests/brushes/keep.gd
## Prints one line a case and BRUSH_KEEP passed=N failed=M; exits 1 on a failure.

var failed := 0
var passed := 0
var m: Node


func check(what: String, ok: bool) -> void:
	print("%s %s" % ["PASS" if ok else "FAIL", what])
	if ok:
		passed += 1
	else:
		failed += 1


func brush(title: String) -> Brush:
	for b: Brush in m.brushes:
		if b.title == title:
			return b
	return null


func _initialize() -> void:
	m = load("res://main.tscn").instantiate()
	root.add_child(m)
	for i in 30:
		await process_frame

	# Picking every built-in brush in turn changes none: what the pen takes from a brush, it gives back.
	m.brush_edits.clear()
	for b: Brush in m.brushes.duplicate():
		if not b.custom:
			m._pick_brush(b)
	m._keep_brush_edits()
	check("picking every built-in brush in turn leaves them all as they came (%s)" % ", ".join(m.brush_edits.keys().slice(0, 5)), m.brush_edits.is_empty())

	# A built-in brush keeps what was changed, and only that.
	var g := brush("G-pen")
	m._pick_brush(g)
	m.pen_width = 23.0
	m.pen_opacity = 0.5
	m._pick_brush(brush("Real G-pen"))
	var e: Dictionary = m.brush_edits.get("G-pen", {})
	check("a built-in brush keeps the size and opacity it was changed to, and nothing else", e.size() == 2
			and is_equal_approx(float(e.get("width", 0.0)), 23.0) and is_equal_approx(float(e.get("opacity", 0.0)), 0.5))
	check("they are in the settings", (m.settings.get_value("brushes", "edits") as Dictionary).has("G-pen"))
	check("it is marked as changed, and the brush left alone is not", m._brush_edited(g) and not m._brush_edited(brush("Real G-pen")))
	m._pick_brush(g)
	check("picked again, the pen has them back", is_equal_approx(m.pen_width, 23.0) and is_equal_approx(m.pen_opacity, 0.5))

	# Loaded again (as the next time the app starts): the changes are there, laid over the preset.
	m._load_brushes()
	g = brush("G-pen")
	check("loaded again, the brush still has them", is_equal_approx(g.width, 23.0) and is_equal_approx(g.opacity, 0.5))
	check("and the rest as the preset has it", g.curve == m._pristine["G-pen"]["curve"] and g.category == "Pen")

	# Reset: as it came, nothing kept.
	m._pick_brush(g)
	m._reset_brush()
	check("reset, it is as it came", is_equal_approx(g.width, float(m._pristine["G-pen"]["width"])) and is_equal_approx(m.pen_width, g.width)
			and is_equal_approx(g.opacity, float(m._pristine["G-pen"]["opacity"])))
	check("and nothing of it is kept any more", not m.brush_edits.has("G-pen") and not (m.settings.get_value("brushes", "edits") as Dictionary).has("G-pen"))
	m._pick_brush(brush("Real G-pen"))
	check("picking another brush after a reset keeps nothing either", not m.brush_edits.has("G-pen"))

	# Reset from a sub tool's menu, on a brush not in use: it is picked and taken back.
	m._pick_brush(g)
	m.pen_width = 31.0
	m._pick_brush(brush("Real G-pen"))
	m._reset_subtool(g)
	check("a reset from the menu of a brush not in use takes that one back", m.current_brush == g and not m.brush_edits.has("G-pen")
			and is_equal_approx(m.pen_width, float(m._pristine["G-pen"]["width"])))

	# A stabilizer moved on a brush without one of its own is not its to keep; one moved is.
	var free: Array = m.brushes.filter(func(b: Brush) -> bool: return not b.custom and b.stab < 0.0)
	if not free.is_empty():
		var f: Brush = free[0]
		m.stabilizer.strength = 2.0
		m._pick_brush(f)
		m._pick_brush(g)
		check("a brush without a stabilizer of its own keeps none just for having been picked", not m.brush_edits.has(f.title))

	# The user's own: kept as they change, reset to how they were made.
	m._pick_brush(g)
	m._duplicate_subtool(g)
	var mine: Brush = m.current_brush
	check("a duplicate is the user's own and starts unchanged", mine.custom and not m._brush_edited(mine))
	m.pen_opacity = 0.3
	m._pick_brush(g)
	check("the user's own brush keeps what it was changed to", is_equal_approx(mine.opacity, 0.3) and m._brush_edited(mine))
	var stored: Array = m.settings.get_value("brushes", "custom")
	var entry: Dictionary = stored.filter(func(d: Dictionary) -> bool: return d["title"] == mine.title)[0]
	check("in the settings, with how it was made beside it", is_equal_approx(float(entry["opacity"]), 0.3) and entry.has("initial"))
	m._pick_brush(mine)
	m._reset_brush()
	check("its reset takes it back to how it was made", is_equal_approx(mine.opacity, float(entry["initial"]["opacity"])) and not m._brush_edited(mine))

	# What is set on the brush itself (the settings panel) is kept as well, and the size's curve.
	m._pick_brush(g)
	g.size_scale = 2.0
	m._keep_brush_edits(true)
	check("a setting of the brush itself is kept when the panel closes", is_equal_approx(float(m.brush_edits.get("G-pen", {}).get("size_scale", 0.0)), 2.0))
	m.pen_curve = "0,0;0.5,0.2;1,1;"
	m._pick_brush(brush("Real G-pen"))
	check("the size's pressure curve is kept", m.brush_edits.get("G-pen", {}).get("curve", "") == "0,0;0.5,0.2;1,1;")
	m._reset_subtool(g)
	check("and both go with a reset", not m.brush_edits.has("G-pen") and is_equal_approx(g.size_scale, 1.0))

	# The user's own: renamed, listed under another group, saved from the pen in its group, moved.
	m._pick_brush(brush("Thick oil"))
	m._save_brush("Saved oil")
	var saved: Brush = brush("Saved oil")
	check("a brush saved from the pen stays in its group", saved != null and saved.category == "Paint")
	check("a name another sub tool has is refused", not m._rename_brush(mine, "G-pen") and mine.title != "G-pen")
	check("the user's own brush takes a new name", m._rename_brush(mine, "My ink") and mine.title == "My ink")
	m._list_brush_under(mine, "Sketch")
	m._load_brushes()
	var back := brush("My ink")
	check("renamed and listed under Sketch, it loads so", back != null and back.category == "Sketch" and back.custom)
	var own: Array = m.brushes.filter(func(b: Brush) -> bool: return b.custom)
	var rows := VBoxContainer.new()
	for k in range(own.size() - 1, -1, -1):  # the rows dragged into the reverse order
		var r := Button.new()
		r.set_meta("brush", own[k])
		rows.add_child(r)
	m._order_from_rows(rows)
	var after: Array = m.brushes.filter(func(b: Brush) -> bool: return b.custom)
	var stored_order: Array = (m.settings.get_value("brushes", "custom") as Array).map(func(d: Dictionary) -> String: return d["title"])
	check("dragged into another order, the user's own keep it", after.size() == own.size() and after[0] == own[-1]
			and stored_order == after.map(func(b: Brush) -> String: return b.title))
	rows.free()

	# Erasers: their size kept as it is changed, and their reset.
	var e0: Brush = m.erasers[0]
	m._pick_eraser(e0)
	m.eraser_width = 77.0
	m._pick_eraser(m.erasers[1])
	var tw: Dictionary = m.settings.get_value("brushes", "eraser_tweaks")
	check("a built-in eraser keeps the size it was changed to", is_equal_approx(float(tw.get(e0.title, {}).get("width", 0.0)), 77.0) and m._brush_edited(e0))
	m._reset_subtool(e0)
	tw = m.settings.get_value("brushes", "eraser_tweaks")
	check("its reset takes it back and keeps nothing", not tw.has(e0.title) and is_equal_approx(e0.width, float(m._pristine_erasers[e0.title]["width"]))
			and is_equal_approx(m.eraser_width, e0.width))

	# The settings panel builds with everything in it: a built-in brush, then one of the user's own.
	for which: Brush in [brush("Wet wash"), brush("My ink")]:
		m._set_tool(m.Tool.PEN)
		m._pick_brush(which)
		m._open_brush_settings()
		for i in 5:
			await process_frame
		var names := {}
		for c in m.modal.find_children("*", "Control", true, false):
			names[c.get_meta("ui_name", "")] = true
		var want := ["BS_size_curve", "BS_taper_percent", "BS_even_spacing", "BS_replaces", "BS_ribbon", "BS_size_scale", "BS_erases",
				"BS_pressure_ease", "BS_lift_lag", "BS_brush_tool", "BS_flat_wash", "BS_crisp_wash", "BS_edge_reach", "BS_bleed",
				"BS_wash_grain", "BS_tooth", "BS_wash_hold", "BS_mix_amount_curve"]
		if which.custom:
			want += ["BS_title", "BS_group"]
		var missing := want.filter(func(n: String) -> bool: return not names.has(n))
		check("the settings panel of %s shows every setting (%s missing)" % [which.title, ", ".join(missing)], missing.is_empty()
				and (names.has("BS_title") == which.custom))
		m.modal.close()
		for i in 2:
			await process_frame

	# A finger scrolling the panel moves nothing in it (now that what it moves is kept).
	var s := ValueSlider.new()
	s.in_scroll = true
	s.linear = true
	s.min_value = 0.0
	s.max_value = 100.0
	s.size = Vector2(300, 34)
	root.add_child(s)
	s.value = 50.0
	press(s, Vector2(30, 10), true)
	move(s, Vector2(32, 60))
	press(s, Vector2(32, 60), false)
	check("a slider swiped up or down keeps its value", is_equal_approx(s.value, 50.0))
	press(s, Vector2(150, 10), true)
	move(s, Vector2(240, 12))
	press(s, Vector2(240, 12), false)
	check("dragged across, it takes the value", s.value > 70.0)
	press(s, Vector2(30, 10), true)
	press(s, Vector2(30, 10), false)
	check("tapped, it takes the value where it was touched", s.value < 15.0)
	s.value = 50.0
	press(s, Vector2(150, 10), true)
	s.position.y -= 200.0  # the list scrolled under a still finger: the slider went up with it
	press(s, Vector2(150, 10), false)
	check("carried off by the list scrolling, it keeps its value", is_equal_approx(s.value, 50.0))
	s.queue_free()
	var ce := CurveEditor.new()
	ce.in_scroll = true
	ce.size = Vector2(300, 60)
	root.add_child(ce)
	var n0 := ce.curve.points.size()
	press(ce, Vector2(150, 20), true)
	move(ce, Vector2(152, 55))
	press(ce, Vector2(152, 55), false)
	check("a swipe begun on a curve adds no point", ce.curve.points.size() == n0)
	press(ce, Vector2(150, 20), true)
	ce.position.y -= 200.0
	press(ce, Vector2(150, 20), false)
	check("carried off by the list scrolling, it adds none either", ce.curve.points.size() == n0)
	ce.position.y += 200.0
	press(ce, Vector2(150, 20), true)
	press(ce, Vector2(150, 20), false)
	check("a tap on it adds one", ce.curve.points.size() == n0 + 1)
	ce.queue_free()

	print("BRUSH_KEEP passed=%d failed=%d" % [passed, failed])
	quit(1 if failed else 0)


func press(c: Control, at: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = at
	c._gui_input(e)


func move(c: Control, at: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = at
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	c._gui_input(e)
