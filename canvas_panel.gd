class_name CanvasPanel
extends Control

## The page's size, as CSP's Change canvas size and Change image resolution:
## new width and height in pixels, and either the drawing kept as it is and
## placed by an anchor (the canvas grows or is cropped round it) or the
## drawing scaled to the new size. A sheet, as every dialog is.

signal chosen(size: Vector2, anchor: Vector2, scale: bool, every_page: bool, dpi: float)
signal closed

var _w: SpinBox
var _h: SpinBox
var _anchor := Vector2(0.5, 0.5)
var _scale := false
var smoothing := 3  # how raster pixels are resampled when scaled: 0 nearest .. 3 smart (Masks.set_interpolation)
var _every_page := false  # CSP's project-wide page size: each page resized the same way
var _anchor_buttons := {}


var _dpi: SpinBox
var _pct: SpinBox
var _scale_button: Button


func open(page: Vector2, ui_scale: float, dpi := 300.0) -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", roundi(10 * ui_scale))
	panel.add_child(box)
	var title := Label.new()
	title.text = "Canvas size"
	title.theme_type_variation = "Heading"
	box.add_child(title)
	for pair in [["Width (px)", "Canvas_w"], ["Height (px)", "Canvas_h"]]:
		var row := HBoxContainer.new()
		box.add_child(row)
		var l := Label.new()
		l.text = pair[0]
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var sp := SpinBox.new()
		sp.min_value = 64
		sp.max_value = 12000
		sp.step = 1
		sp.value = page.x if pair[1] == "Canvas_w" else page.y
		sp.custom_minimum_size.x = 150 * ui_scale
		sp.set_meta("ui_name", pair[1])
		row.add_child(sp)
		if pair[1] == "Canvas_w":
			_w = sp
		else:
			_h = sp
	var prow := HBoxContainer.new()  # both sides at once, by a percentage of the page as it is
	box.add_child(prow)
	var pl := Label.new()
	pl.text = "Size (%)"
	pl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prow.add_child(pl)
	_pct = SpinBox.new()
	_pct.min_value = 1
	_pct.max_value = 1000
	_pct.step = 1
	_pct.value = 100
	_pct.custom_minimum_size.x = 150 * ui_scale
	_pct.set_meta("ui_name", "Canvas_percent")
	prow.add_child(_pct)
	# CSP's resolution change: a new dpi scales the page and the drawing on it to match.
	var drow := HBoxContainer.new()
	box.add_child(drow)
	var dl := Label.new()
	dl.text = "Resolution (dpi)"
	dl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	drow.add_child(dl)
	_dpi = SpinBox.new()
	_dpi.min_value = 72
	_dpi.max_value = 1200
	_dpi.step = 1
	_dpi.value = dpi
	_dpi.custom_minimum_size.x = 150 * ui_scale
	_dpi.set_meta("ui_name", "Canvas_dpi")
	drow.add_child(_dpi)
	var mode := HBoxContainer.new()
	box.add_child(mode)
	var group := ButtonGroup.new()
	for m in [["Keep the drawing", false, "Canvas_keep"], ["Scale the drawing", true, "Canvas_scale"]]:
		var b := Button.new()
		b.text = m[0]
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = m[1] == false
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.set_meta("ui_name", m[2])
		b.pressed.connect(func() -> void:
			_scale = m[1]
			for a in _anchor_buttons.values():
				a.disabled = _scale)
		mode.add_child(b)
		if m[1]:
			_scale_button = b
	var smooth := Button.new()
	var smooth_label := func() -> void:
		smooth.text = "Pictures scaled: " + ["nearest pixel", "bilinear", "bicubic", "smart smoothing"][smoothing]
	smooth_label.call()
	smooth.icon = UiTheme.icon("scaling")
	smooth.tooltip_text = "How raster layers are resampled when the drawing is scaled (CSP's interpolation)"
	smooth.focus_mode = Control.FOCUS_NONE
	smooth.set_meta("ui_name", "Canvas_smoothing")
	Dropdown.mark(smooth)
	smooth.pressed.connect(func() -> void:
		PickPanel.of(self, "Pictures scaled", [0, 1, 2, 3], ["Nearest pixel", "Bilinear", "Bicubic", "Smart smoothing"], smoothing, func(v: int) -> void:
			smoothing = v
			smooth_label.call()))
	box.add_child(smooth)
	var busy := [false]  # each side set by the other, not back again
	_pct.value_changed.connect(func(v: float) -> void:
		if busy[0]:
			return
		busy[0] = true
		_w.value = roundf(page.x * v / 100.0)
		_h.value = roundf(page.y * v / 100.0)
		busy[0] = false
		_scale_button.button_pressed = true
		_scale_button.pressed.emit())
	_w.value_changed.connect(func(v: float) -> void:
		if busy[0]:
			return
		busy[0] = true
		_pct.value = roundf(v / page.x * 100.0)
		busy[0] = false)
	var was := dpi
	_dpi.value_changed.connect(func(v: float) -> void:
		_w.value = roundf(page.x * v / was)
		_h.value = roundf(page.y * v / was)
		_scale_button.button_pressed = true
		_scale_button.pressed.emit())
	var cap := Label.new()
	cap.text = "ANCHOR (where the drawing stays)"
	cap.theme_type_variation = "Caption"
	box.add_child(cap)
	var grid := GridContainer.new()
	grid.columns = 3
	box.add_child(grid)
	var anchor_group := ButtonGroup.new()
	for j in 3:
		for i in 3:
			var a := Vector2(i * 0.5, j * 0.5)
			var b := Button.new()
			b.toggle_mode = true
			b.button_group = anchor_group
			b.button_pressed = a == _anchor
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(44, 44) * ui_scale
			b.set_meta("ui_name", "Anchor_%d_%d" % [i, j])
			b.pressed.connect(func() -> void: _anchor = a)
			grid.add_child(b)
			_anchor_buttons[a] = b
	var every := CheckButton.new()
	every.text = "Every page"
	every.focus_mode = Control.FOCUS_NONE
	every.set_meta("ui_name", "Canvas_every_page")
	every.toggled.connect(func(on: bool) -> void: _every_page = on)
	box.add_child(every)
	var row2 := HBoxContainer.new()
	box.add_child(row2)
	for pair in [["Cancel", close, "Canvas_cancel"], ["Apply", _ok, "Canvas_ok"]]:
		var b := Button.new()
		b.text = pair[0]
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.set_meta("ui_name", pair[2])
		b.pressed.connect(pair[1])
		row2.add_child(b)
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel)


func _ok() -> void:
	chosen.emit(Vector2(_w.value, _h.value), _anchor, _scale, _every_page, _dpi.value)
	close()


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(_e: InputEvent) -> void:
	accept_event()
