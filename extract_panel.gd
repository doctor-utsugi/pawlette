class_name ExtractPanel
extends Control

## CSP's extract line (its line and tone conversion), for drawings and photos of them alike:
## uneven light evened out, how thick the lines are, how faint an edge still makes one, how
## dark counts as solid black, specks dropped, and whether the mid greys come out too, as a
## screentone layer. Every change shows on the layer as it is made.

signal setting_up(on: bool)  # the canvas waits, in its working mode, while Auto reads the picture
signal tracing(on: bool)  # likewise while the vector preview is traced
signal chosen(thickness: float, detail: float, black: float, tone: bool, flatten: float, specks: float, dark: float, bright: float, vector: bool, read: Image, gaps: float, smooth: float, weight: float)
signal closed

const PREVIEW_SIDE := 8192  # the preview worked out at the page's own size (a whole page reads in well under a second), so it is what Extract gives

var _flatten: ValueSlider
var _specks: ValueSlider
var _gaps: ValueSlider
var _smooth: ValueSlider  # how much vector lines are evened out once traced
var _weight: ValueSlider  # px added to (or taken from) every line's width, raster or vector
var _wjob := 0  # the raster preview made wider or thinner
var _dark: ValueSlider
var _bright: ValueSlider
var layer: Layer
var _source: Image  # the layer on paper, at the preview's size
var _scale := 1.0  # preview pixels per page pixel
var _page := Vector2.ONE
var _job := 0
var _dirty := false
var _shower: Node2D
var _shown: ImageTexture
var _lines_out: Image  # the last preview's lines, as raster: what the vector preview traces
var _vec_job := 0
var _strokes: Array = []  # the vector preview's clean lines, [points, radii] in preview pixels
var _traced: Array = []  # the same lines as traced, before smoothing: a new smoothing needs no new trace
var _resmooth := false
var _panel: PanelContainer
var _busy: Label  # "Working..." while the preview or Auto is worked out; its line always kept
var _since := 0  # when the preview being worked out started
var _setting_up := true  # Auto still reading the picture: everything but Cancel waits for it
var _guess_job := 0
var _extracting := false
var _vector: Button
var _buttons_row: HBoxContainer

var _thickness: ValueSlider
var _detail: ValueSlider
var _black: ValueSlider
var _tone: Button
var settings: Settings  # set by main: where presets are kept
var _presets_row: HFlowContainer
var _name: LineEdit
# A line_art plugin, when one is on, reads the lines first; the sliders then work on its result.
var _ai_job := 0
var _ai_page: Image  # its lines at the page's size
var _ai_small: Image  # and at the preview's
var _ai_area := Rect2i()  # the part of the page the model reads: where the layer has anything
var _ai_sent := Vector2i()  # that part's size as the model got it
var _plain: Image  # the picture itself at the preview's size
var _use_ai: SwitchButton
var _ai_row: Control
var _ok_waiting := false  # Extract pressed while the plugin was still reading


## `whole`: the layer's pixels as they show, on white paper.
## `used`: where the layer has anything on the page (the model reads that part alone).
func open(ui_scale: float, of_layer: Layer, whole: Image, used := Rect2i()) -> void:
	layer = of_layer
	_page = Vector2(whole.get_size())
	_scale = minf(1.0, PREVIEW_SIDE / maxf(_page.x, _page.y))
	_source = whole.duplicate() as Image
	var small := Vector2i((_page * _scale).round()).max(Vector2i.ONE)
	_source.resize(small.x, small.y, Image.INTERPOLATE_BILINEAR)
	_plain = _source
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # the page stays in sight beside it
	var panel := PanelContainer.new()
	_panel = panel
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 360 * ui_scale
	box.add_theme_constant_override("separation", roundi(6 * ui_scale))
	panel.add_child(box)
	var title := Label.new()
	title.text = "Extract line art"
	title.theme_type_variation = "Heading"
	box.add_child(title)
	var note := Label.new()
	note.text = "The lines go on a new layer above this one, which is then hidden."
	note.add_theme_color_override("font_color", UiTheme.DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(note)
	_start_ai(whole, used, box, ui_scale)
	var auto := Button.new()
	auto.text = "Auto: settings from this picture"
	auto.icon = UiTheme.icon("sparkles")
	auto.focus_mode = Control.FOCUS_NONE
	auto.set_meta("ui_name", "Extract_auto")
	auto.pressed.connect(_guess)
	box.add_child(auto)
	var status := HBoxContainer.new()
	status.add_theme_constant_override("separation", roundi(8 * ui_scale))
	status.custom_minimum_size.y = UiTheme.font_px(12.0, ui_scale) * 1.6
	box.add_child(status)
	_busy = Label.new()
	_busy.theme_type_variation = "Hint"
	_busy.add_theme_color_override("font_color", UiTheme.ACCENT)
	_busy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status.add_child(_busy)
	_caption(box, "Lines", ui_scale)
	_flatten = _slider(box, "Even out light", 0.0, 200.0, 40.0, " px", "Extract_flatten", ui_scale)
	_dark = _slider(box, "Darken lines", 0.0, 100.0, 0.0, "%", "Extract_dark", ui_scale)
	_bright = _slider(box, "Keep faint lines", 0.0, 100.0, 100.0, "%", "Extract_bright", ui_scale)
	_thickness = _slider(box, "Width to look for", 1.0, 12.0, 3.0, " px", "Extract_width", ui_scale)
	_detail = _slider(box, "Detail", 0.0, 100.0, 50.0, "%", "Extract_detail", ui_scale)
	_black = _slider(box, "Fill dark areas", 0.0, 60.0, 15.0, "%", "Extract_black", ui_scale)
	_gaps = _slider(box, "Close gaps", 0.0, 20.0, 0.0, " px", "Extract_gaps", ui_scale)
	_specks = _slider(box, "Remove specks", 0.0, 400.0, 30.0, " px", "Extract_specks", ui_scale)
	for s: ValueSlider in [_flatten, _dark, _bright, _thickness, _detail, _black, _gaps, _specks]:
		s.value_changed.connect(func(_v: float) -> void: _dirty = true)
	_caption(box, "Result", ui_scale)
	_weight = _slider(box, "Line weight", -6.0, 10.0, 0.0, " px", "Extract_weight", ui_scale)
	_weight.value_changed.connect(func(_v: float) -> void: _reweigh())
	_vector = _switch_row(box, "As vector lines (smooth, editable)", "Extract_vector", ui_scale)
	_smooth = _slider(box, "Smooth vector lines", 0.0, 100.0, 60.0, "%", "Extract_smooth", ui_scale)
	_smooth.value_changed.connect(func(_v: float) -> void: _resmooth = true)  # once a frame at most
	_smooth.visible = _vector.button_pressed
	_vector.toggled.connect(func(on: bool) -> void:
		_smooth.visible = on  # it only shapes vector lines
		if _panel:
			_panel.reset_size()
		_trace())
	_tone = _switch_row(box, "Greys as screentone too", "Extract_tone", ui_scale)
	# CSP 4.0's presets for line and tone extraction: the settings kept by name, one tap back.
	_caption(box, "Presets", ui_scale)
	_presets_row = HFlowContainer.new()
	box.add_child(_presets_row)
	var keep_row := HBoxContainer.new()
	box.add_child(keep_row)
	_name = LineEdit.new()
	_name.placeholder_text = "Name for these settings"
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.set_meta("ui_name", "Extract_preset_name")
	keep_row.add_child(_name)
	var keep := Button.new()
	keep.text = "Keep"
	keep.icon = UiTheme.icon("bookmark-plus")
	keep.focus_mode = Control.FOCUS_NONE
	keep.set_meta("ui_name", "Extract_preset_keep")
	keep.pressed.connect(_keep_preset)
	keep_row.add_child(keep)
	_fill_presets()
	var row := HBoxContainer.new()
	_buttons_row = row
	row.add_theme_constant_override("separation", roundi(8 * ui_scale))
	box.add_child(row)
	for pair in [["Cancel", close, "Extract_cancel", "DialogButton"], ["Extract", _ok, "Extract_ok", "PrimaryButton"]]:
		var b := Button.new()
		b.text = pair[0]
		b.theme_type_variation = pair[3]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size.y = 40 * ui_scale
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.set_meta("ui_name", pair[2])
		b.pressed.connect(pair[1])
		row.add_child(b)
	_fit_sliders()
	_lock(true)
	if _ai_job == 0:
		_guess()
	_dirty = true
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel)


func _caption(box: Control, words: String, ui_scale: float) -> void:
	var cap := Label.new()
	cap.text = words.to_upper()
	cap.theme_type_variation = "Caption"
	cap.add_theme_constant_override("line_spacing", 0)
	var gap := Control.new()
	gap.custom_minimum_size.y = 4 * ui_scale
	box.add_child(gap)
	box.add_child(cap)


## A label with an on/off switch at its end; the switch is what is returned.
func _switch_row(box: Control, words: String, ui_name: String, ui_scale: float, on := false) -> SwitchButton:
	var row := HBoxContainer.new()
	box.add_child(row)
	var label := Label.new()
	label.text = words
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var b := SwitchButton.of(on, Vector2(44, 26) * ui_scale)
	b.set_meta("ui_name", ui_name)
	row.add_child(b)
	return b


## Settings read off the picture, on a thread (lines_guess in the extension): how uneven its
## light is, its levels, how wide and how faint its lines are, and its size for the specks.
func _guess() -> void:
	if _guess_job != 0 or _ai_pending():
		return
	_guess_job = Jobs.start("lines_guess", _source.get_data(), _source.get_width(), _source.get_height(), PackedFloat32Array())
	_lock(true)


func _take_guess(got: PackedByteArray) -> void:
	var v := got.to_float32_array()
	if v.size() < 6:
		return
	_flatten.value = roundf(v[0] / _scale)
	# The plugin's lines are already on white: the photo's levels and speck size would wipe them out.
	_dark.value = 0.0 if _reading() else roundf(v[1] * 100.0)
	_bright.value = 100.0 if _reading() else roundf(v[2] * 100.0)
	_thickness.value = clampf(roundf(v[3] / _scale * 2.0) / 2.0, 1.0, 12.0)
	_detail.value = 50.0 if _reading() else roundf(v[4] * 100.0)  # the plugin's greys taken as read
	_black.value = 0.0
	_specks.value = clampf(roundf(v[5] / (_scale * _scale)), 0.0, 20.0 if _reading() else 400.0)
	print("PENEXTRACT guess flatten=%d levels=%d-%d width=%.1f detail=%d specks=%d" % [_flatten.value, _dark.value, _bright.value, _thickness.value, _detail.value, _specks.value])
	_dirty = true


## The first line_art plugin switched on reads the whole page on a thread.
func _start_ai(whole: Image, used: Rect2i, box: Control, ui_scale: float) -> void:
	var dir := Plugins.dir_of("line_art")
	var m := Plugins.read(dir) if dir != "" else {}
	if m.is_empty():
		return
	var weights := FileAccess.get_file_as_bytes(str(m["dir"]).path_join(str(m["model"]["file"])))
	# The model reads at `side` at most: a small picture on a big page would reach it as a
	# thumbnail and come back as noise, so it gets the picture's own part, brought up to `side`.
	var side := int(m["model"]["side"])
	var page := Rect2i(Vector2i.ZERO, whole.get_size())
	_ai_area = used.grow(maxi(8, roundi(maxf(used.size.x, used.size.y) * 0.02))).intersection(page) if used.has_area() else page
	var part := whole.get_region(_ai_area)
	var up := float(side) / maxf(part.get_width(), part.get_height())
	if up > 1.0:
		part.resize(maxi(1, roundi(part.get_width() * up)), maxi(1, roundi(part.get_height() * up)), Image.INTERPOLATE_CUBIC)
	_ai_sent = part.get_size()
	_ai_job = Upscale.start_lineart(weights, part.get_data(), part.get_width(), part.get_height(), side)
	if _ai_job == 0:
		return
	_use_ai = _switch_row(box, "Use the %s" % m["name"], "Extract_plugin", ui_scale, true)
	_ai_row = _use_ai.get_parent()
	_use_ai.toggled.connect(func(_on: bool) -> void:
		if _setting_up:
			return
		_source = _ai_small if _use_ai.button_pressed and _ai_small else _plain
		_fit_sliders()
		_guess()
		_dirty = true)
	print("PENEXTRACT plugin=%s reading" % m["id"])


## Whether the sliders work on the plugin's lines rather than on the picture.
func _reading() -> bool:
	return _ai_small != null and _use_ai != null and _use_ai.button_pressed


## Even out light and Width to look for only mean something to the app's own reading.
func _fit_sliders() -> void:
	var own := _use_ai == null or not _use_ai.button_pressed
	_flatten.visible = own
	_thickness.visible = own
	if _panel:
		_panel.reset_size()


func _ai_pending() -> bool:
	return _ai_job != 0 and _use_ai != null and _use_ai.button_pressed


func _take_ai() -> void:
	var got := Upscale.take(_ai_job)
	_ai_job = 0
	var w := int(_page.x)
	var h := int(_page.y)
	if got.size() != _ai_sent.x * _ai_sent.y * 4:
		print("PENEXTRACT plugin failed")
		_ai_row.visible = false
		_use_ai.button_pressed = false  # the app's own reading, as without the plugin
		_guess()
		return
	var part := Image.create_from_data(_ai_sent.x, _ai_sent.y, false, Image.FORMAT_RGBA8, got)
	if _ai_sent != _ai_area.size:
		part.resize(_ai_area.size.x, _ai_area.size.y, Image.INTERPOLATE_BILINEAR)
	_ai_page = Image.create(w, h, false, Image.FORMAT_RGBA8)
	_ai_page.fill(Color.WHITE)  # the model's own background, where the layer has nothing
	_ai_page.blit_rect(part, Rect2i(Vector2i.ZERO, part.get_size()), _ai_area.position)
	_ai_small = _ai_page.duplicate() as Image
	_ai_small.resize(_plain.get_width(), _plain.get_height(), Image.INTERPOLATE_BILINEAR)
	if _use_ai.button_pressed:
		_source = _ai_small
	_fit_sliders()
	_guess()
	_dirty = true


## While Auto reads the picture (and the plugin its lines) nothing can be changed but Cancel,
## and the canvas shows it is working; the first preview comes with the settings found.
func _lock(on: bool) -> void:
	if on != _setting_up or on:
		setting_up.emit(on)
	_setting_up = on
	if on:
		_set_busy("Finding the best settings for this picture...")
	elif _busy and _busy.text.begins_with("Finding"):
		_set_busy("")
	_freeze(on)


## Every control but Cancel out of reach (or back), while something is worked out.
func _freeze(on: bool) -> void:
	if _panel == null:
		return
	for c: Node in _panel.find_children("*", "", true, false):
		if c is BaseButton and c.get_meta("ui_name", "") != "Extract_cancel":
			c.disabled = on
		elif c is LineEdit:
			c.editable = not on
		elif c is ValueSlider:
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE if on else Control.MOUSE_FILTER_STOP
			c.modulate.a = 0.45 if on else 1.0


func _set_busy(words: String) -> void:
	if _busy:
		_busy.text = words


func covers(screen: Vector2) -> bool:
	return _panel != null and _panel.get_global_rect().has_point(screen)


func _process(_delta: float) -> void:
	if _ai_job != 0 and Upscale.done(_ai_job):
		_take_ai()
	var waiting := "Reading the lines with the plugin..." if _ai_pending() else ""
	if _guess_job != 0 and Jobs.done(_guess_job):
		var guessed: PackedByteArray = Jobs.take(_guess_job)
		_guess_job = 0
		_take_guess(guessed)
	if _ok_waiting and _guess_job == 0 and not _ai_pending():
		_ok_waiting = false
		_ok()
	if _extracting:
		return
	if _job != 0 and Jobs.done(_job):
		var got: PackedByteArray = Jobs.take(_job)
		_job = 0
		if got.size() == _source.get_width() * _source.get_height() * 4:
			_lines_out = Image.create_from_data(_source.get_width(), _source.get_height(), false, Image.FORMAT_RGBA8, got)
			if _vector.button_pressed:
				_trace()  # the vector preview stays up until the new one is traced
			else:
				_reweigh()
	if _wjob != 0 and Jobs.done(_wjob):
		var weighed: PackedByteArray = Jobs.take(_wjob)
		_wjob = 0
		if not _vector.button_pressed and weighed.size() == _lines_out.get_width() * _lines_out.get_height() * 4:
			_show(Image.create_from_data(_lines_out.get_width(), _lines_out.get_height(), false, Image.FORMAT_RGBA8, weighed))
	if _vec_job != 0 and Jobs.done(_vec_job):
		_traced = LineClean.decode(Jobs.take(_vec_job))
		_vec_job = 0
		_tracing(false)
		_resmooth = true
	if _resmooth and _vec_job == 0 and not _traced.is_empty() and _vector.button_pressed:
		_resmooth = false  # a trace under way smooths with the value in place when it lands
		_strokes = LineClean.clean(_traced, _smooth.value / 100.0, _scale) if _smooth.value > 0.0 else _traced
		if _weight.value != 0.0:
			_strokes = LineClean.weigh(_strokes, _weight.value * _scale)
		_strokes = LineClean.curved(_strokes, 1.0)  # curved as the vector layer will draw them
		_show(null)
	if _setting_up:
		if _ai_pending() or _guess_job != 0:
			return  # no preview from half-made settings
		if not _dirty and _job == 0:
			_lock(false)  # the settings and their first preview are in
	if _guess_job == 0 and not _setting_up and _vec_job == 0:  # tracing says so itself
		var slow := _job != 0 and Time.get_ticks_msec() - _since > 500  # a quick preview says nothing
		_set_busy(waiting if waiting != "" else "Working..." if slow else "")
	if not _dirty or _job != 0 or _guess_job != 0:
		return
	_dirty = false
	_since = Time.get_ticks_msec()
	if not _setting_up:
		_set_busy(waiting)
	if _reading():
		_job = Jobs.start("lines_read", _source.get_data(), _source.get_width(), _source.get_height(), PackedFloat32Array([
				_detail.value / 100.0, _black.value / 100.0, _specks.value * _scale * _scale, _dark.value / 100.0, _bright.value / 100.0,
				_gaps.value * _scale]))
		return
	_job = Jobs.start("lines", _source.get_data(), _source.get_width(), _source.get_height(), PackedFloat32Array([
			maxf(1.0, _thickness.value * _scale), _detail.value / 100.0, _black.value / 100.0,
			_flatten.value * _scale, _specks.value * _scale * _scale, _dark.value / 100.0, _bright.value / 100.0, _gaps.value * _scale]))


## The vector preview: the last lines traced again, as the vector option would, and smoothed.
func _trace() -> void:
	if _lines_out == null:
		return
	if not _vector.button_pressed:
		stop_tracing()
		_strokes = []
		_reweigh()
		return
	if _vec_job != 0:
		JobDrop.job(_vec_job)
	else:
		_tracing(true)
	_since = Time.get_ticks_msec()
	_vec_job = Jobs.start("vectorize", _lines_out.get_data(), _lines_out.get_width(), _lines_out.get_height(),
			PackedFloat32Array([0.55, 6.0 * _scale, 0.15 if _reading() else 0.0]))


## Line weight on the preview: vector lines take it as they are smoothed, raster lines from a
## quick native pass (the newest value wins over one still being worked out).
func _reweigh() -> void:
	if _vector.button_pressed:
		_resmooth = true
		return
	if _lines_out == null:
		return
	JobDrop.job(_wjob)
	_wjob = 0
	var passes := roundf(_weight.value * _scale * 0.5)  # each pass adds a pixel on either side
	if passes == 0.0:
		_show(_lines_out)
		return
	_wjob = Jobs.start("line_width", _lines_out.get_data(), _lines_out.get_width(), _lines_out.get_height(), PackedFloat32Array([passes]))


## The canvas waits while the vector preview is traced; the panel stays free, and a change in it
## drops the trace under way for one with the new settings (Smooth alone needs no new trace).
func _tracing(on: bool) -> void:
	tracing.emit(on)
	if not _setting_up:
		_set_busy("Tracing the vector lines..." if on else "")


## The vector preview given up (Escape on the canvas's working card): back to the raster lines.
func stop_tracing() -> void:
	if _vec_job != 0:
		JobDrop.job(_vec_job)
		_vec_job = 0
		_tracing(false)
	if _vector.button_pressed:
		_vector.button_pressed = false  # its toggled shows the raster lines again


## The lines in the layer's place as they would come out, black on clear: `out` as a picture,
## or null for the traced vector lines.
func _show(out: Image) -> void:
	if not is_instance_valid(layer.sprite):
		return
	if out:
		_strokes = []
		out = out.duplicate()
		out.premultiply_alpha()
		if _shown and Vector2i(_shown.get_size()) == out.get_size():
			_shown.update(out)
		else:
			_shown = ImageTexture.create_from_image(out)
	if _shower == null:
		_shower = Node2D.new()
		_shower.draw.connect(_draw_preview)
		_shower.position = -layer.sprite.position  # page coordinates, wherever the layer's area begins
		layer.sprite.add_child(_shower)
	layer.sprite.texture = null
	_shower.queue_redraw()


func _draw_preview() -> void:
	var paper := Rect2(Vector2.ZERO, _page)
	_shower.draw_rect(paper, Color.WHITE)
	if _strokes.is_empty():
		if _shown:
			_shower.draw_texture_rect(_shown, paper, false)
		return
	var to_page := 1.0 / _scale
	for l: Array in _strokes:  # each point a disc, each step a quad between them: the stroke's outline
		var pts: PackedVector2Array = l[0]
		var radii: PackedFloat32Array = l[1]
		for k in pts.size():
			var q := pts[k] * to_page
			var r := maxf(radii[k], 0.5) * to_page
			_shower.draw_circle(q, r, Color.BLACK, true, -1.0, false)  # unsmoothed like the quads: no halo where they meet
			if k > 0:
				var a := pts[k - 1] * to_page
				var ra := maxf(radii[k - 1], 0.5) * to_page
				var d := (q - a).normalized().orthogonal()
				if d != Vector2.ZERO:
					_shower.draw_colored_polygon(PackedVector2Array([a + d * ra, q + d * r, q - d * r, a - d * ra]), Color.BLACK)


func _unshow() -> void:
	if _shower:
		_shower.queue_free()
		_shower = null
	if is_instance_valid(layer.sprite) and layer.ink:
		layer.sprite.texture = layer.ink.get_texture()


func _slider(box: Control, label: String, lo: float, hi: float, v: float, suffix: String, ui_name: String, ui_scale: float) -> ValueSlider:
	var s := ValueSlider.new()
	s.label = label
	s.linear = true
	s.min_value = lo
	s.max_value = hi
	s.value = v
	s.suffix = suffix
	s.custom_minimum_size.y = 34 * ui_scale
	s.set_meta("ui_name", ui_name)
	box.add_child(s)
	return s


func _fill_presets() -> void:
	for c in _presets_row.get_children():
		c.queue_free()
	if settings == null:
		return
	for p: Dictionary in settings.get_value("canvas", "extract_presets"):
		var b := Button.new()
		b.text = p["name"]
		b.icon = UiTheme.icon("bookmark")
		b.focus_mode = Control.FOCUS_NONE
		b.set_meta("ui_name", "Extract_preset_" + String(p["name"]).replace(" ", "_"))
		b.pressed.connect(func() -> void:
			_thickness.value = p["width"]
			_detail.value = p["detail"]
			_black.value = p["black"]
			_flatten.value = p.get("flatten", 0.0)
			_dark.value = p.get("dark", 0.0)
			_bright.value = p.get("bright", 100.0)
			_specks.value = p.get("specks", 0.0)
			_gaps.value = p.get("gaps", 0.0)
			_smooth.value = p.get("smooth", 60.0)
			_weight.value = p.get("weight", 0.0)
			_tone.button_pressed = p["tone"])
		_presets_row.add_child(b)


func _keep_preset() -> void:
	var name := _name.text.strip_edges()
	if name == "" or settings == null:
		return
	var list: Array = settings.get_value("canvas", "extract_presets").filter(func(p: Dictionary) -> bool: return p["name"] != name)
	list.append({"name": name, "width": _thickness.value, "detail": _detail.value, "black": _black.value, "tone": _tone.button_pressed,
			"flatten": _flatten.value, "specks": _specks.value, "dark": _dark.value, "bright": _bright.value, "gaps": _gaps.value, "smooth": _smooth.value, "weight": _weight.value})
	settings.set_value("canvas", "extract_presets", list)
	_name.text = ""
	_fill_presets()


func _ok() -> void:
	if _ai_pending() or _guess_job != 0:  # extracted with the settings read off the picture
		_ok_waiting = true
		for b: Button in _buttons_row.get_children():
			b.disabled = b.text == "Extract"
		return
	_extracting = true
	_set_busy("Extracting the lines...")
	for b: Button in _buttons_row.get_children():
		b.disabled = true
	chosen.emit(_thickness.value, _detail.value / 100.0, _black.value / 100.0, _tone.button_pressed, _flatten.value, _specks.value,
			_dark.value / 100.0, _bright.value / 100.0, _vector.button_pressed,
			_ai_page if _reading() else null, _gaps.value, _smooth.value / 100.0, _weight.value)


func close() -> void:
	for id: int in [_job, _guess_job, _vec_job, _wjob]:
		JobDrop.job(id)
	_wjob = 0
	_job = 0
	_guess_job = 0
	_vec_job = 0
	JobDrop.model(_ai_job)
	_ai_job = 0
	_unshow()
	closed.emit()
	queue_free()
