class_name FilterPanel
extends Control

## Filters for the current raster layer, docked beside the page: each with its own parameters,
## previewed on the layer as they change; applied, the result is the layer's one image, undoably.

signal chosen(kind: String, params: Dictionary)
signal closed

## [title, kind, icon, [[param, label, min, max, default, suffix], ...]]; "cx"/"cy" are the
## centre as shares of the page, also set by a tap on it.
const CENTRE := [["cx", "Centre X", 0.0, 100.0, 50.0, "%"], ["cy", "Centre Y", 0.0, 100.0, 50.0, "%"]]
const FILTERS := [
	["Gaussian blur", "blur", "droplet", [["radius", "Radius", 1.0, 100.0, 10.0, " px"]]],
	["Blur (stronger)", "blur_strong", "droplet", [["radius", "Radius", 10.0, 300.0, 40.0, " px"]]],
	["Motion blur", "motion_blur", "wind", [["length", "Length", 2.0, 300.0, 30.0, " px"], ["angle", "Angle", 0.0, 180.0, 0.0, "°"]]],
	["Zoom blur", "zoom_blur", "zoom-in", [["amount", "Amount", 1.0, 100.0, 30.0, "%"]] + CENTRE],
	["Spin blur", "spin_blur", "rotate-cw", [["degrees", "Angle", 1.0, 45.0, 10.0, "°"]] + CENTRE],
	["Sharpen", "sharpen", "zap", [["amount", "Amount", 1.0, 100.0, 30.0, "%"]]],
	["Sharpen more", "sharpen_more", "zap", [["amount", "Amount", 1.0, 100.0, 70.0, "%"]]],
	["Unsharp mask", "unsharp", "zap", [["radius", "Radius", 1.0, 50.0, 8.0, " px"], ["amount", "Amount", 10.0, 300.0, 150.0, "%"]]],
	["Glow", "glow", "sparkles", [["radius", "Radius", 2.0, 100.0, 15.0, " px"], ["amount", "Amount", 10.0, 100.0, 60.0, "%"]]],
	["Wave", "wave", "waves", [["amplitude", "Amplitude", 1.0, 60.0, 10.0, " px"], ["wavelength", "Wavelength", 10.0, 400.0, 100.0, " px"]]],
	["Fish-eye", "fisheye", "circle-dot", [["amount", "Amount", 1.0, 100.0, 30.0, "%"]] + CENTRE],
	["Pinch", "pinch", "shrink", [["amount", "Amount", 1.0, 100.0, 30.0, "%"]] + CENTRE],
	["Chromatic aberration", "chromatic", "blend", [["offset", "Offset", 1.0, 60.0, 10.0, " px"]] + CENTRE],
	["Noise", "noise", "grid-3x3", [["amount", "Amount", 1.0, 100.0, 30.0, "%"]]],
	["Mosaic", "mosaic", "hash", [["cell", "Cell", 2.0, 100.0, 16.0, " px"]]],
	["Desaturate", "desaturate", "palette", [["amount", "Amount", 1.0, 100.0, 100.0, "%"]]],
	["Polar coordinates", "polar", "circle-dot", [["amount", "Amount", 1.0, 100.0, 100.0, "%"]]],
	["Ripple", "ripple", "waves", [["amplitude", "Amplitude", 1.0, 60.0, 12.0, " px"], ["wavelength", "Wavelength", 10.0, 400.0, 80.0, " px"]] + CENTRE],
	["Whirlpool", "whirl", "rotate-cw", [["degrees", "Turn", -720.0, 720.0, 180.0, "°"], ["reach", "Reach", 5.0, 100.0, 45.0, "%"]] + CENTRE],
	["Smoothing", "median", "droplet", [["radius", "Radius", 1.0, 2.0, 1.0, " px"]]],
	["Line width", "line_width", "pencil-line", [["by", "Thicker or thinner", -10.0, 10.0, 2.0, " px"]]],
	["Remove tone (dots to grey)", "descreen", "grid-3x3", [["cell", "Dot spacing", 2.0, 40.0, 8.0, " px"]]],
	["Remove dust", "dust", "eraser", [["size", "Specks up to", 1.0, 60.0, 12.0, " px across"]]],
	["Perlin noise", "perlin", "cloud", [["cell", "Size", 8.0, 600.0, 120.0, " px"], ["contrast", "Contrast", 20.0, 300.0, 100.0, "%"]]],
	["Posterize", "posterize", "layers", [["levels", "Levels", 2.0, 16.0, 6.0, ""]]],
	["Lens blur", "lens_blur", "focus", [["radius", "Radius", 1.0, 60.0, 8.0, " px"]]],
	["Artistic", "artistic", "palette", [["levels", "Colour steps", 2.0, 12.0, 6.0, ""], ["edges", "Outlines", 0.0, 100.0, 60.0, "%"]]],
	["Pencil drawing", "pencil", "pencil-line", [["edges", "Lines", 0.0, 200.0, 100.0, "%"], ["shading", "Shading", 0.0, 100.0, 50.0, "%"]]],
	["Retro film", "retro_film", "film", [["vignette", "Dark rim", 0.0, 100.0, 50.0, "%"], ["grain", "Grain", 0.0, 100.0, 30.0, "%"]]],
	["Crystallize", "crystallize", "hexagon", [["cell", "Cell", 3.0, 100.0, 16.0, " px"]]],
	["Normal map", "normal_map", "box", [["depth", "Depth", 1.0, 50.0, 10.0, ""]]],
	["Drop shadow", "drop_shadow", "copy", [["dx", "Across", -200.0, 200.0, 20.0, " px"], ["dy", "Down", -200.0, 200.0, 20.0, " px"],
			["blur", "Softness", 0.0, 100.0, 12.0, " px"], ["opacity", "Opacity", 0.0, 100.0, 60.0, "%"], ["shade", "Black 0 .. main colour 100", 0.0, 100.0, 0.0, "%"]]],
	["Inflate", "inflate", "circle", [["size", "Roundness", 2.0, 120.0, 24.0, " px"], ["depth", "Depth", 10.0, 300.0, 100.0, "%"]]],
	["Zigzag", "zigzag", "audio-waveform", [["degrees", "Turn", 1.0, 90.0, 20.0, "°"], ["ridges", "Ridges", 1.0, 30.0, 8.0, ""]] + CENTRE],
	["Curved surface", "curved", "unfold-horizontal", [["amount", "Curve", -100.0, 100.0, 50.0, "%"], ["vertical", "Across 0, up and down 1", 0.0, 1.0, 0.0, ""]]],
	["Geometric distortion", "geometric", "scan", [["amount", "Barrel (+) or pincushion (-)", -100.0, 100.0, 30.0, "%"]]],
	["Remove JPEG noise", "jpeg_noise", "sparkles", [["tolerance", "Tolerance", 2.0, 60.0, 16.0, ""]]],
	["Quick filter", "quick", "zap", [["look", "Look: warm, cool, vivid, faded, B&W, sepia, night", 0.0, 6.0, 0.0, ""], ["amount", "Amount", 0.0, 100.0, 100.0, "%"]]],
]
const PREVIEW_SIDE := 1024  # the preview's longest side: quick to filter, sharp enough at a page's view

var layer: Layer
var source: Image  # the layer at the preview's size
var mask := PackedByteArray()  # the selection at that size, or empty
var page_size := Vector2.ONE
var kind := ""
var params := {}
var seed := float(Time.get_ticks_usec() % 1000000)  # one noise for the preview and the result
var main_color := Color.BLACK  # the colour in use, for a drop shadow in it
var _scale := 1.0  # preview pixels per page pixel
var _ui_scale := 1.0
var _panel: PanelContainer
var _params_box: VBoxContainer
var _sliders := {}
var _hint: Label
var _apply: Button
var _preview_button: Button
var _shower: Node2D
var _shown_tex: ImageTexture
var _job := 0
var _dirty := false


## The parameters as one filter op and its arguments for Jobs.start, px values at `scale`.
static func args_for(of: String, p: Dictionary, scale: float) -> Array:
	var centre := [p.get("cx", 50.0) / 100.0, p.get("cy", 50.0) / 100.0]
	match of:
		"blur", "blur_strong":
			return ["blur", [maxf(0.5, p["radius"] * scale)]]
		"motion_blur":
			return ["motion_blur", [p["angle"], maxf(1.0, roundf(p["length"] * scale))]]
		"zoom_blur":
			return ["zoom_blur", [p["amount"] / 100.0 * 0.4] + centre]
		"spin_blur":
			return ["spin_blur", [p["degrees"]] + centre]
		"sharpen_more":  # CSP's Sharpen more: the same, twice as strong over a wider reach
			return ["sharpen", [maxf(1.0, 3.0 * scale), p["amount"] / 100.0 * 6.0]]
		"sharpen":
			return ["sharpen", [maxf(1.0, 2.0 * scale), p["amount"] / 100.0 * 3.0]]
		"unsharp":
			return ["sharpen", [maxf(1.0, p["radius"] * scale), p["amount"] / 100.0]]
		"glow":
			return ["glow", [maxf(1.0, p["radius"] * scale), p["amount"] / 100.0]]
		"wave":
			return ["wave", [p["amplitude"] * scale, maxf(2.0, p["wavelength"] * scale)]]
		"fisheye":
			return ["fisheye", [p["amount"] / 100.0 * 1.5] + centre]
		"pinch":
			return ["fisheye", [-p["amount"] / 100.0 * 0.8] + centre]
		"chromatic":
			return ["chromatic", [maxf(0.5, p["offset"] * scale)] + centre]
		"noise":
			return ["noise", [p["amount"] / 100.0 * 0.5, p.get("seed", 0.0)]]
		"mosaic":
			return ["mosaic", [maxf(1.0, roundf(p["cell"] * scale))]]
		"posterize":
			return ["posterize", [roundf(p["levels"])]]
		"polar":
			return ["polar", [p["amount"] / 100.0]]
		"ripple":
			return ["ripple", [p["amplitude"] * scale, maxf(2.0, p["wavelength"] * scale)] + centre]
		"whirl":
			return ["whirl", [p["degrees"], p["reach"] / 100.0] + centre]
		"median":
			return ["median", [maxf(1.0, roundf(p["radius"] * scale))]]
		"line_width":  # whole pixels: at the preview's scale, at least one where the page has one
			var px: float = p["by"] * scale
			return ["line_width", [signf(px) * maxf(roundf(absf(px)), 1.0 if absf(p["by"]) >= 0.5 else 0.0)]]
		"lens_blur":
			return ["lens_blur", [maxf(1.0, p["radius"] * scale)]]
		"artistic":
			return ["artistic", [roundf(p["levels"]), p["edges"] / 100.0]]
		"pencil":
			return ["pencil", [p["edges"] / 100.0, p["shading"] / 100.0]]
		"retro_film":
			return ["retro_film", [p["vignette"] / 100.0, p["grain"] / 100.0]]
		"crystallize":
			return ["crystallize", [maxf(2.0, p["cell"] * scale)]]
		"drop_shadow":  # its colour: black towards the main colour (p["main"], set by main)
			var main_c: Color = p.get("main", Color.BLACK)
			var c := Color.BLACK.lerp(main_c, p["shade"] / 100.0)
			return ["drop_shadow", [p["dx"] * scale, p["dy"] * scale, p["blur"] * scale, p["opacity"] / 100.0, c.r, c.g, c.b]]
		"inflate":
			return ["inflate", [maxf(2.0, p["size"] * scale), p["depth"] / 100.0]]
		"normal_map":  # the slope per pixel grows as the preview shrinks: the depth shrinks with it
			return ["normal_map", [p["depth"] * scale]]
		"zigzag":
			return ["zigzag", [p["degrees"], p["ridges"]] + centre]
		"curved":
			return ["curved", [p["amount"] / 100.0, roundf(p["vertical"])]]
		"geometric":
			return ["geometric", [p["amount"] / 100.0]]
		"jpeg_noise":
			return ["jpeg_noise", [p["tolerance"]]]
		"quick":
			return ["quick", [roundf(p["look"]), p["amount"] / 100.0]]
		"descreen":  # a screentone's dots averaged over their own spacing: the grey they stood for
			return ["blur", [maxf(0.5, p["cell"] * 0.5 * scale)]]
		"dust":
			return ["dust", [maxf(1.0, roundf(PI * pow(p["size"] * scale * 0.5, 2.0)))]]  # a speck that wide, as an area
		"perlin":
			return ["perlin", [maxf(2.0, p["cell"] * scale), p["contrast"] / 100.0, p.get("seed", 0.0)]]
	return [of, []]


## Desaturate runs here (Godot's own, quick); the rest go to Jobs.
static func desaturated(img: Image, p: Dictionary) -> Image:
	var out := img.duplicate() as Image
	out.adjust_bcs(1.0, 1.0, 1.0 - p["amount"] / 100.0)
	return out


func open(ui_scale: float, of_layer: Layer, whole: Image, selection_mask: PackedByteArray) -> void:
	_ui_scale = ui_scale
	layer = of_layer
	page_size = Vector2(whole.get_size())
	_scale = minf(1.0, PREVIEW_SIDE / maxf(page_size.x, page_size.y))
	var small := Vector2i((page_size * _scale).round()).max(Vector2i.ONE)
	source = whole.duplicate() as Image
	source.resize(small.x, small.y, Image.INTERPOLATE_BILINEAR)
	if not selection_mask.is_empty():
		var m := Image.create_from_data(whole.get_width(), whole.get_height(), false, Image.FORMAT_L8, selection_mask)
		m.resize(small.x, small.y, Image.INTERPOLATE_BILINEAR)
		mask = m.get_data()
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # the page beside it stays in view and takes a tap for the centre
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_panel)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.custom_minimum_size.x = 380 * ui_scale
	_panel.add_child(box)
	var title := Label.new()
	title.text = "Filter"
	title.theme_type_variation = "Heading"
	box.add_child(title)
	# CSP's filter menu, two to a row, scrolling on its own: the settings and Apply under it
	# stay in sight however many filters there are.
	# CSP's Quick effects: one tap applies the effect as it comes, no settings.
	var quick := HFlowContainer.new()
	box.add_child(quick)
	for q in [["blur", "droplet", "Blur"], ["sharpen", "zap", "Sharpen"], ["artistic", "palette", "Artistic"], ["retro_film", "film", "Retro film"],
			["chromatic", "blend", "Chromatic aberration"], ["noise", "grid-3x3", "Noise"]]:
		var qb := _button("", q[1], quick, "Quick_" + q[0])
		qb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		qb.tooltip_text = q[2] + " (one tap)"
		_quick_thumb(q[0], qb)
		qb.pressed.connect(func() -> void:
			var spec: Array = FILTERS.filter(func(x: Array) -> bool: return x[1] == q[0])[0][3]
			var defaults := {"seed": seed, "main": main_color}
			for p: Array in spec:
				defaults[p[0]] = p[4]
			chosen.emit(q[0], defaults)
			close())
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.set_meta("scroll_list", true)
	box.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)
	var group := ButtonGroup.new()
	for f in FILTERS:
		var b := Button.new()
		b.text = f[0]
		b.icon = UiTheme.icon(f[2])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE
		b.toggle_mode = true
		b.button_group = group
		b.clip_text = true
		b.set_meta("ui_name", "Filter_" + f[1])
		b.pressed.connect(pick.bind(f[1]))
		grid.add_child(b)
	_params_box = VBoxContainer.new()
	box.add_child(_params_box)
	_hint = Label.new()
	_hint.text = "Tap the page to set the centre"
	_hint.theme_type_variation = "Hint"
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.visible = false
	box.add_child(_hint)
	_preview_button = _button("Preview", "eye", box, "Filter_preview")
	_preview_button.toggle_mode = true
	_preview_button.button_pressed = true
	_preview_button.toggled.connect(func(_on: bool) -> void: _refresh())
	var row := HBoxContainer.new()
	box.add_child(row)
	_apply = _button("Apply", "check", row, "Filter_apply")
	_apply.disabled = true
	_apply.pressed.connect(func() -> void:
		chosen.emit(kind, params.duplicate())
		close())
	_button("Cancel", "x", row, "Filter_cancel").pressed.connect(close)
	await get_tree().process_frame
	UiTheme.place(self, _panel)


func _button(text: String, icon: String, parent: Control, ui_name: String) -> Button:
	var b := Button.new()
	b.text = text
	b.icon = UiTheme.icon(icon)
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.set_meta("ui_name", ui_name)
	parent.add_child(b)
	return b


func pick(of: String) -> void:
	kind = of
	params = {"seed": seed, "main": main_color}
	_sliders.clear()
	for c in _params_box.get_children():
		c.queue_free()
	var spec: Array = FILTERS.filter(func(f: Array) -> bool: return f[1] == of)[0][3]
	for p: Array in spec:
		params[p[0]] = p[4]
		var s := ValueSlider.new()
		s.label = p[1]
		s.suffix = p[5]
		s.linear = true
		s.min_value = p[2]
		s.max_value = p[3]
		s.value = p[4]
		s.custom_minimum_size.y = 34 * _ui_scale
		s.set_meta("ui_name", "Filter_" + p[0])
		s.value_changed.connect(func(v: float) -> void:
			params[p[0]] = v
			_refresh())
		_params_box.add_child(s)
		_sliders[p[0]] = s
	_hint.visible = params.has("cx")
	_apply.disabled = false
	print("PENFILTER pick=%s" % of)
	_refresh()


func covers(screen: Vector2) -> bool:
	return _panel != null and _panel.get_global_rect().has_point(screen)


## A tap on the page while a centred filter is picked: its centre goes there.
func page_tap(p: Vector2) -> void:
	if not params.has("cx"):
		return
	for k in ["cx", "cy"]:
		params[k] = clampf((p.x if k == "cx" else p.y) / (page_size.x if k == "cx" else page_size.y) * 100.0, 0.0, 100.0)
		_sliders[k].set_value_quietly(params[k])
	print("PENFILTER centre=%.0f,%.0f" % [params["cx"], params["cy"]])
	_refresh()


func _refresh() -> void:
	_dirty = true


var _thumb_jobs := {}  # job id -> the quick effect's button its picture goes on
var _thumb_src: Image
var _thumb_scale := 1.0


## CSP 4.0's quick effects with a preview: each button shows the layer with its effect, small.
func _quick_thumb(of: String, button: Button) -> void:
	if _thumb_src == null:
		var used := source.get_used_rect().grow(8).intersection(Rect2i(Vector2i.ZERO, source.get_size()))
		if used.size.x < 1 or used.size.y < 1:
			used = Rect2i(Vector2i.ZERO, source.get_size())
		_thumb_src = source.get_region(used)
		var k := 72.0 * _ui_scale / maxf(used.size.x, used.size.y)
		_thumb_src.resize(maxi(1, roundi(used.size.x * k)), maxi(1, roundi(used.size.y * k)), Image.INTERPOLATE_BILINEAR)
		_thumb_scale = k * _scale
	var spec: Array = FILTERS.filter(func(x: Array) -> bool: return x[1] == of)[0][3]
	var p := {"seed": seed, "main": main_color}
	for s: Array in spec:
		p[s[0]] = s[4]
	var a := args_for(of, p, _thumb_scale)
	var id: int = Jobs.start(a[0], _thumb_src.get_data(), _thumb_src.get_width(), _thumb_src.get_height(), PackedFloat32Array(a[1]))
	if id != 0:
		_thumb_jobs[id] = button
		button.custom_minimum_size = Vector2(56, 56) * _ui_scale
		button.expand_icon = true
		button.add_theme_constant_override("icon_max_width", roundi(48 * _ui_scale))


func _process(_delta: float) -> void:
	for id: int in _thumb_jobs.keys():
		if Jobs.done(id):
			var got: PackedByteArray = Jobs.take(id)
			var b: Button = _thumb_jobs[id]
			_thumb_jobs.erase(id)
			if is_instance_valid(b) and got.size() == _thumb_src.get_width() * _thumb_src.get_height() * 4:
				var pic := Image.create(_thumb_src.get_width(), _thumb_src.get_height(), false, Image.FORMAT_RGBA8)
				pic.fill(Color.WHITE)  # on paper, so a layer of lines reads
				pic.blend_rect(Image.create_from_data(_thumb_src.get_width(), _thumb_src.get_height(), false, Image.FORMAT_RGBA8, got), Rect2i(Vector2i.ZERO, pic.get_size()), Vector2i.ZERO)
				b.icon = ImageTexture.create_from_image(pic)
				for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color", "icon_focus_color"]:
					b.add_theme_color_override(state, Color.WHITE)  # a picture, not a glyph to tint
	if _job != 0 and Jobs.done(_job):
		var got: PackedByteArray = Jobs.take(_job)
		_job = 0
		if got.size() == source.get_width() * source.get_height() * 4:
			_show(Image.create_from_data(source.get_width(), source.get_height(), false, Image.FORMAT_RGBA8, got))
	if not _dirty or _job != 0:
		return
	_dirty = false
	if kind == "" or not _preview_button.button_pressed:
		_unshow()
		return
	if kind == "desaturate":
		_show(desaturated(source, params))
		return
	var a := args_for(kind, params, _scale)
	_job = Jobs.start(a[0], source.get_data(), source.get_width(), source.get_height(), PackedFloat32Array(a[1]))


## The filtered preview in the layer's place: drawn over the page by a child of its sprite,
## through the layer's own material, so its opacity, blend, clipping and mask hold.
func _show(out: Image) -> void:
	if not is_instance_valid(layer.sprite):
		return
	if not mask.is_empty():
		var w := source.get_width()
		out = Image.create_from_data(w, source.get_height(), false, Image.FORMAT_RGBA8,
				Masks.lerp_patch(source.get_data(), out.get_data(), mask, false, w, Rect2i(Vector2i.ZERO, source.get_size())))
	out.premultiply_alpha()  # as the layer's viewport holds it
	if _shown_tex and Vector2i(_shown_tex.get_size()) == out.get_size():
		_shown_tex.update(out)
	else:
		_shown_tex = ImageTexture.create_from_image(out)
	if _shower == null:
		_shower = Node2D.new()
		_shower.use_parent_material = true
		_shower.draw.connect(func() -> void:
			if _shown_tex:
				_shower.draw_texture_rect(_shown_tex, Rect2(Vector2.ZERO, page_size), false))
		layer.sprite.add_child(_shower)
	layer.sprite.texture = null  # the layer's own pixels give way to the preview
	_shower.queue_redraw()


func _unshow() -> void:
	if _shower:
		_shower.queue_free()
		_shower = null
	if is_instance_valid(layer.sprite) and layer.ink:
		layer.sprite.texture = layer.ink.get_texture()


func close() -> void:
	for id: int in _thumb_jobs:
		Jobs.take(id)
	_thumb_jobs.clear()
	if _job != 0:
		Jobs.take(_job)  # let it finish and drop it
		_job = 0
	_unshow()
	closed.emit()
	queue_free()
