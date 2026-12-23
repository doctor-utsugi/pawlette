class_name LightTablePanel
extends Control

## CSP's Animation Cels palette, as far as the light tables go: what is on them (an animated layer's
## cels, copies of layers, picture files), each on every cel (the general light table) or only
## behind one cel (the cel-specific one), with its opacity, look, flips and place, none of which
## changes what it shows.

signal closed

var main: Node
var _scale := 1.0
var _box: VBoxContainer
var _only_here := false  # new references go behind the cel on show only
var _from := 0  # the frame whose cel "Add a cel" takes


func open(of: Node, ui_scale: float) -> void:
	main = of
	_scale = ui_scale
	_from = maxi(0, main.anim_frame - 1)
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # the page beside it stays in view
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.scroll_hint_mode = ScrollContainer.SCROLL_HINT_MODE_ALL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(minf(520 * ui_scale, size.x - 32), minf(size.y - 64, 720 * ui_scale))
	panel.add_child(scroll)
	_box = VBoxContainer.new()
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_box)
	_fill()
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel)


func _fill() -> void:
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	var head := Label.new()
	head.text = "Light table"
	head.theme_type_variation = "Heading"
	_box.add_child(head)
	var where := HFlowContainer.new()
	_box.add_child(where)
	var group := ButtonGroup.new()
	for w in [[false, "On every cel", "LT_every"], [true, "Only behind the cel on show (frame %d)" % (main.anim_frame + 1), "LT_here"]]:
		var b := _btn(w[1], "layers" if not w[0] else "square", where, w[2])
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = _only_here == w[0]
		b.pressed.connect(func() -> void: _only_here = w[0])
	var lead: Layer = main._timing_lead()
	if not lead.cels.is_empty():
		var from := ValueSlider.new()
		from.label = "Cel from frame"
		from.linear = true
		from.min_value = 1.0
		from.max_value = maxf(main.anim_frames, 1.0001)
		from.value = _from + 1
		from.suffix = ""
		from.custom_minimum_size.y = 34 * _scale
		from.set_meta("ui_name", "LT_from")
		from.value_changed.connect(func(v: float) -> void: _from = int(v) - 1)
		_box.add_child(from)
	var adds := HFlowContainer.new()
	_box.add_child(adds)
	if not lead.cels.is_empty():
		_btn("Add that cel", "plus", adds, "LT_add_cel").pressed.connect(func() -> void:
			_add([lead, _from, {"name": "%s %d" % [lead.title, _from + 1]}]))
	_btn("Add a copy of this layer", "copy-plus", adds, "LT_add_layer").pressed.connect(func() -> void:
		var img: Image = main._layer_image(main.current)
		var used := img.get_used_rect()
		if not used.has_area():
			main._hint("This layer is empty")
			return
		_add([null, -1, {"name": main.current.title, "png": img.get_region(used).save_png_to_buffer(), "at": Vector2(used.position)}]))
	_btn("Add a picture file", "image-plus", adds, "LT_add_file").pressed.connect(func() -> void:
		main._pick_file("Picture", PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp"]), func(path: String) -> void:
			var img: Image = main._decode_image(path)
			if img == null:
				main._hint("Not a picture this can read")
				return
			_add([null, -1, {"name": path.get_file().get_basename(), "png": img.save_png_to_buffer(), "look": "own"}])))
	var cap := Label.new()
	cap.text = "ON THE LIGHT TABLE" if not main.light_cels.is_empty() else "Nothing on the light table yet"
	cap.theme_type_variation = "Caption"
	_box.add_child(cap)
	for e: Array in main.light_cels:
		_row(e)
	var done := _btn("Done", "check", _box, "LT_done")
	done.pressed.connect(close)


func _add(e: Array) -> void:
	var o: Dictionary = e[2]
	o["for"] = main.anim_frame if _only_here else -1
	if _only_here:
		o["owner"] = main._timing_lead()
		if o["owner"].cels.is_empty():
			main._hint("Only behind a cel: pick an animated layer first")
			return
	main.light_cels.append(e)
	_changed()


func _row(e: Array) -> void:
	var o: Dictionary = main._light_opts(e)
	var card := VBoxContainer.new()
	_box.add_child(card)
	var top := HBoxContainer.new()
	card.add_child(top)
	var name := Label.new()
	name.text = String(o.get("name", "Reference")) + ("  (cel %d only)" % (int(o["for"]) + 1) if int(o.get("for", -1)) >= 0 else "")
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name.clip_text = true
	top.add_child(name)
	var looks := ["tint", "own", "half", "grey"]
	var look := _btn({"tint": "Tinted", "own": "Own colours", "half": "Half colour", "grey": "Grey"}[o.get("look", "tint")], "palette", top, "LT_look")
	Dropdown.mark(look)
	look.pressed.connect(func() -> void:
		PickPanel.of(self, "Shown as", looks, ["Tinted", "Own colours", "Half colour", "Grey"], o.get("look", "tint"), func(v: String) -> void:
			o["look"] = v
			_changed()))
	for f in [["fx", "flip-horizontal"], ["fy", "flip-vertical"]]:
		var fb := _btn("", f[1], top, "LT_" + f[0])
		fb.pressed.connect(func() -> void:
			var place: Dictionary = o.get("place", {})
			place[f[0]] = not place.get(f[0], false)
			o["place"] = place
			_changed())
	var gone := _btn("", "trash-2", top, "LT_delete")
	gone.pressed.connect(func() -> void:
		main.light_cels.erase(e)
		_changed())
	var place: Dictionary = o.get("place", {})
	var sliders := GridContainer.new()
	sliders.columns = 2
	card.add_child(sliders)
	for s in [["Opacity", "opacity", 5.0, 100.0, float(o.get("opacity", main.LIGHT_TINT.a)) * 100.0, "%"],
			["Across", "x", -2000.0, 2000.0, float(place.get("x", 0.0)), " px"], ["Down", "y", -2000.0, 2000.0, float(place.get("y", 0.0)), " px"],
			["Size", "scale", 10.0, 400.0, float(place.get("scale", 1.0)) * 100.0, "%"], ["Turn", "turn", -180.0, 180.0, rad_to_deg(float(place.get("turn", 0.0))), "°"]]:
		var v := ValueSlider.new()
		v.label = s[0]
		v.linear = true
		v.min_value = s[2]
		v.max_value = s[3]
		v.value = s[4]
		v.suffix = s[5]
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.custom_minimum_size.y = 32 * _scale
		v.set_meta("ui_name", "LT_" + s[1])
		var key: String = s[1]
		v.value_changed.connect(func(x: float) -> void:
			if key == "opacity":
				o["opacity"] = x / 100.0
			else:
				var p: Dictionary = o.get("place", {})
				p[key] = x / 100.0 if key == "scale" else deg_to_rad(x) if key == "turn" else x
				o["place"] = p
			main._update_light())
		sliders.add_child(v)


func _changed() -> void:
	main._update_light()
	main._refresh_timeline()
	main.unsaved = true
	_fill.call_deferred()


func _btn(text: String, icon_name: String, parent: Control, ui_name: String) -> Button:
	var b := Button.new()
	b.text = text
	b.icon = UiTheme.icon(icon_name)
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = 38 * _scale
	b.set_meta("ui_name", ui_name)
	parent.add_child(b)
	return b


func close() -> void:
	closed.emit()
	queue_free()
