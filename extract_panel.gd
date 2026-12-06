class_name ExtractPanel
extends Control

## CSP's extract line (its line and tone conversion), for drawings and photos of them alike:
## uneven light evened out, how thick the lines are, how faint an edge still makes one, how
## dark counts as solid black, specks dropped, and whether the mid greys come out too, as a
## screentone layer. Every change shows on the layer as it is made.

signal chosen(thickness: float, detail: float, black: float, tone: bool, flatten: float, specks: float, dark: float, bright: float, vector: bool, read: Image, gaps: float)
signal closed

const PREVIEW_SIDE := 1024  # the preview's longest side: quick to work out, sharp enough to judge

var _flatten: ValueSlider
var _specks: ValueSlider
var _gaps: ValueSlider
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
var _panel: PanelContainer
var _busy: Label  # "Working..." while the preview or Auto is worked out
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
var _plain: Image  # the picture itself at the preview's size
var _use_ai: SwitchButton
var _ai_row: Control
var _ok_waiting := false  # Extract pressed while the plugin was still reading


## `whole`: the layer's pixels as they show, on white paper.
func open(ui_scale: float, of_layer: Layer, whole: Image) -> void:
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
	_start_ai(whole, box, ui_scale)
	var auto := Button.new()
	auto.text = "Auto: settings from this picture"
	auto.icon = UiTheme.icon("sparkles")
	auto.focus_mode = Control.FOCUS_NONE
	auto.set_meta("ui_name", "Extract_auto")
	auto.pressed.connect(_guess)
	box.add_child(auto)
	_busy = Label.new()
	_busy.theme_type_variation = "Hint"
	_busy.add_theme_color_override("font_color", UiTheme.ACCENT)
	_busy.visible = false
	box.add_child(_busy)
	_caption(box, "Lines", ui_scale)
	_flatten = _slider(box, "Even out light", 0.0, 200.0, 40.0, " px", "Extract_flatten", ui_scale)
	_dark = _slider(box, "Darken lines", 0.0, 100.0, 0.0, "%", "Extract_dark", ui_scale)
	_bright = _slider(box, "Keep faint lines", 0.0, 100.0, 100.0, "%", "Extract_bright", ui_scale)
	_thickness = _slider(box, "Line width", 1.0, 12.0, 3.0, " px", "Extract_width", ui_scale)
	_detail = _slider(box, "Detail", 0.0, 100.0, 50.0, "%", "Extract_detail", ui_scale)
	_black = _slider(box, "Fill dark areas", 0.0, 60.0, 15.0, "%", "Extract_black", ui_scale)
	_gaps = _slider(box, "Close gaps", 0.0, 20.0, 0.0, " px", "Extract_gaps", ui_scale)
	_specks = _slider(box, "Remove specks", 0.0, 400.0, 30.0, " px", "Extract_specks", ui_scale)
	for s: ValueSlider in [_flatten, _dark, _bright, _thickness, _detail, _black, _gaps, _specks]:
		s.value_changed.connect(func(_v: float) -> void: _dirty = true)
	_caption(box, "Result", ui_scale)
	_vector = _switch_row(box, "As vector lines (smooth, editable)", "Extract_vector", ui_scale)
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
	_set_busy("Reading the picture...")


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
func _start_ai(whole: Image, box: Control, ui_scale: float) -> void:
	var dir := Plugins.dir_of("line_art")
	var m := Plugins.read(dir) if dir != "" else {}
	if m.is_empty():
		return
	var weights := FileAccess.get_file_as_bytes(str(m["dir"]).path_join(str(m["model"]["file"])))
	_ai_job = Upscale.start_lineart(weights, whole.get_data(), whole.get_width(), whole.get_height(), int(m["model"]["side"]))
	if _ai_job == 0:
		return
	_use_ai = _switch_row(box, "Use the %s" % m["name"], "Extract_plugin", ui_scale, true)
	_ai_row = _use_ai.get_parent()
	_use_ai.toggled.connect(func(_on: bool) -> void:
		_source = _ai_small if _use_ai.button_pressed and _ai_small else _plain
		_fit_sliders()
		_guess()
		_dirty = true)
	print("PENEXTRACT plugin=%s reading" % m["id"])


## Whether the sliders work on the plugin's lines rather than on the picture.
func _reading() -> bool:
	return _ai_small != null and _use_ai != null and _use_ai.button_pressed


## Even out light and Line width only mean something to the app's own reading.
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
	if got.size() != w * h * 4:
		print("PENEXTRACT plugin failed")
		_ai_row.visible = false
		_use_ai.button_pressed = false  # the app's own reading, as without the plugin
		_guess()
		return
	_ai_page = Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, got)
	_ai_small = _ai_page.duplicate() as Image
	_ai_small.resize(_plain.get_width(), _plain.get_height(), Image.INTERPOLATE_BILINEAR)
	if _use_ai.button_pressed:
		_source = _ai_small
	_fit_sliders()
	_guess()
	_dirty = true


func _set_busy(words: String) -> void:
	if _busy:
		_busy.text = words
		_busy.visible = words != ""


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
			_show(Image.create_from_data(_source.get_width(), _source.get_height(), false, Image.FORMAT_RGBA8, got))
	if _guess_job == 0:
		_set_busy(waiting if waiting != "" else "" if _job == 0 and not _dirty else "Working...")
	if not _dirty or _job != 0 or _guess_job != 0:
		return
	_dirty = false
	_set_busy(waiting if waiting != "" else "Working...")
	if _reading():
		_job = Jobs.start("lines_read", _source.get_data(), _source.get_width(), _source.get_height(), PackedFloat32Array([
				_detail.value / 100.0, _black.value / 100.0, _specks.value * _scale * _scale, _dark.value / 100.0, _bright.value / 100.0,
				_gaps.value * _scale]))
		return
	_job = Jobs.start("lines", _source.get_data(), _source.get_width(), _source.get_height(), PackedFloat32Array([
			maxf(1.0, _thickness.value * _scale), _detail.value / 100.0, _black.value / 100.0,
			_flatten.value * _scale, _specks.value * _scale * _scale, _dark.value / 100.0, _bright.value / 100.0, _gaps.value * _scale]))


## The lines in the layer's place as they would come out, black on clear.
func _show(out: Image) -> void:
	if not is_instance_valid(layer.sprite):
		return
	out.premultiply_alpha()
	if _shown and Vector2i(_shown.get_size()) == out.get_size():
		_shown.update(out)
	else:
		_shown = ImageTexture.create_from_image(out)
	if _shower == null:
		_shower = Node2D.new()
		_shower.draw.connect(func() -> void:
			var paper := Rect2(Vector2.ZERO, _page)
			_shower.draw_rect(paper, Color.WHITE)
			if _shown:
				_shower.draw_texture_rect(_shown, paper, false))
		layer.sprite.add_child(_shower)
	layer.sprite.texture = null
	_shower.queue_redraw()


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
			_tone.button_pressed = p["tone"])
		_presets_row.add_child(b)


func _keep_preset() -> void:
	var name := _name.text.strip_edges()
	if name == "" or settings == null:
		return
	var list: Array = settings.get_value("canvas", "extract_presets").filter(func(p: Dictionary) -> bool: return p["name"] != name)
	list.append({"name": name, "width": _thickness.value, "detail": _detail.value, "black": _black.value, "tone": _tone.button_pressed,
			"flatten": _flatten.value, "specks": _specks.value, "dark": _dark.value, "bright": _bright.value, "gaps": _gaps.value})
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
			_ai_page if _reading() else null, _gaps.value)


func close() -> void:
	for id: int in [_job, _guess_job]:
		if id != 0:
			Jobs.take(id)  # let it finish and drop it
	_job = 0
	_guess_job = 0
	if _ai_job != 0:
		Upscale.cancel(_ai_job)
		Upscale.take(_ai_job)
		_ai_job = 0
	_unshow()
	closed.emit()
	queue_free()
