class_name AdjustPanel
extends Control

## An adjustment layer's settings, applied live as they change: the kind
## (levels, hue/saturation, curves, invert, and CSP's tonal corrections:
## brightness/contrast, colour balance, binarization, posterization and
## gradient map) and its values.

signal changed(values: Dictionary)
signal closed

var values := {}
var colors: Callable  # "main" or "sub" -> the canvas's colour, for the gradient map's ends
var ui_scale := 1.0
var _params: VBoxContainer
var _channel := "curve"  # the curve being edited: RGB's, or one channel's


func open(current: Dictionary, scale: float) -> void:
	values = current.duplicate()
	ui_scale = scale
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()  # no dimming: the page shows the effect
	add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 380 * ui_scale
	panel.add_child(box)
	var title := Label.new()
	title.text = "Adjustment"
	title.theme_type_variation = "Heading"
	box.add_child(title)
	var kinds := GridContainer.new()
	kinds.columns = 3
	box.add_child(kinds)
	var group := ButtonGroup.new()
	for k in [["Levels", "levels"], ["Hue/Sat", "hsv"], ["Curves", "curves"], ["Bright/Contr.", "bc"], ["Balance", "balance"],
			["Binarize", "threshold"], ["Posterize", "posterize"], ["Gradient map", "gradient_map"], ["Invert", "invert"]]:
		var b := Button.new()
		b.text = k[0]
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = values["kind"] == k[1]
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.set_meta("ui_name", "Adjust_" + k[1])
		b.pressed.connect(func() -> void:
			_put("kind", k[1])
			_build())
		kinds.add_child(b)
	_params = VBoxContainer.new()
	box.add_child(_params)
	var ok := Button.new()
	ok.text = "Done"
	ok.focus_mode = Control.FOCUS_NONE
	ok.set_meta("ui_name", "Adjust_done")
	ok.pressed.connect(close)
	box.add_child(ok)
	_build()
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel)


func _put(key: String, v: Variant) -> void:
	values[key] = v
	changed.emit({key: v})


func _build() -> void:
	for c in _params.get_children():
		c.get_parent().remove_child(c)  # out now, freed later: the button pressed may be among them, still in its signal
		c.queue_free()
	match values["kind"]:
		"levels":
			_slider("Black", "lo", 0.0, 100.0, 100.0)
			_slider("White", "hi", 0.0, 100.0, 100.0)
			_slider("Gamma", "gamma", 10.0, 300.0, 100.0)
		"hsv":
			_slider("Hue", "hue", -180.0, 180.0, 360.0)
			_slider("Saturation", "sat", 0.0, 200.0, 100.0)
			_slider("Value", "val", 0.0, 200.0, 100.0)
		"curves":
			var channels := HBoxContainer.new()
			_params.add_child(channels)
			var group := ButtonGroup.new()
			for c in [["RGB", "curve"], ["Red", "curve_r"], ["Green", "curve_g"], ["Blue", "curve_b"]]:
				var b := _small(c[0], channels, "Adjust_" + c[1])
				b.toggle_mode = true
				b.button_group = group
				b.button_pressed = _channel == c[1]
				b.pressed.connect(func() -> void:
					_channel = c[1]
					_build())
			var editor := CurveEditor.new()
			editor.curve = CubicCurve.from_string(values.get(_channel, "0,0;1,1;"))
			editor.custom_minimum_size = Vector2(0, 200) * ui_scale
			editor.handle = 11.0 * ui_scale
			var key := _channel
			editor.changed.connect(func(c: CubicCurve) -> void: _put(key, c.to_string_krita()))
			_params.add_child(editor)
		"bc":
			_slider("Brightness", "bright", -100.0, 100.0, 100.0)
			_slider("Contrast", "contrast", 0.0, 300.0, 100.0)
		"balance":
			_slider("Cyan - Red", "cr", -100.0, 100.0, 100.0)
			_slider("Magenta - Green", "mg", -100.0, 100.0, 100.0)
			_slider("Yellow - Blue", "yb", -100.0, 100.0, 100.0)
		"threshold":
			_slider("Threshold", "thresh", 1.0, 99.0, 100.0)
		"posterize":
			_slider("Levels", "steps", 2.0, 16.0, 1.0)
		"gradient_map":
			# From dark to light, as CSP's gradient map: stops on a bar, a tap adding one in
			# the main colour; a map from before stops came starts from its two ends.
			var stops: Array = values.get("map_stops", []).duplicate(true)
			if stops.size() < 2:
				stops = [[0.0, values["map_dark"]], [1.0, values["map_light"]]]
			var bar := GradientStops.new()
			bar.stops = stops
			bar.new_color = colors.call("main")
			bar.handle = 12.0 * ui_scale
			bar.custom_minimum_size.y = 64 * ui_scale
			bar.set_meta("ui_name", "Adjust_map_stops")
			bar.changed.connect(func(now: Array) -> void: _put("map_stops", now.duplicate(true)))
			_params.add_child(bar)
			var row := HBoxContainer.new()
			_params.add_child(row)
			_small("Main colour to the stop", row, "Adjust_stop_color", "palette").pressed.connect(func() -> void: bar.color_chosen(colors.call("main")))
			_small("Remove stop", row, "Adjust_stop_remove", "x").pressed.connect(bar.remove_chosen)
			var perc := CheckButton.new()
			perc.text = "Perceptual mixing"
			perc.button_pressed = values.get("map_perceptual", true)
			perc.focus_mode = Control.FOCUS_NONE
			perc.set_meta("ui_name", "Adjust_map_perceptual")
			perc.toggled.connect(func(on: bool) -> void: _put("map_perceptual", on))
			_params.add_child(perc)
			var sets := HFlowContainer.new()
			_params.add_child(sets)
			for name: String in Gradient2DItem.PRESETS:
				_small(name, sets, "Adjust_map_" + name.replace(" ", "_")).pressed.connect(func() -> void:
					_put("map_stops", Gradient2DItem.PRESETS[name].duplicate(true))
					_build())

func _small(text: String, parent: Control, ui_name: String, icon := "") -> Button:
	var b := Button.new()
	b.text = text
	if icon != "":
		b.icon = UiTheme.icon(icon)
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.set_meta("ui_name", ui_name)
	parent.add_child(b)
	return b


## A slider over `low`..`high` in its own units, kept in `values` divided by `unit`.
func _slider(title: String, key: String, low: float, high: float, unit: float) -> void:
	var s := ValueSlider.new()
	s.label = title
	s.linear = true
	s.min_value = low
	s.max_value = high
	s.suffix = ""
	s.value = values[key] * unit
	s.custom_minimum_size.y = 32 * ui_scale
	s.set_meta("ui_name", "Adjust_" + key)
	s.value_changed.connect(func(v: float) -> void: _put(key, v / unit))
	_params.add_child(s)


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(e: InputEvent) -> void:
	accept_event()
