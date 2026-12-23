class_name ColorStation
extends VBoxContainer

## The colour picker artists expect (CSP's colour wheel and main/sub colour
## boxes, Krita's selector): the main and sub colours, overlapping, with a
## swap and the transparent colour (which paints by taking ink away); a hue
## ring around a saturation/value square; H, S and V sliders and a hex field
## for exact values; and the colours used last.
##
## It shows the canvas's colours and reports what the user picks; the canvas
## owns them (main.gd: main_color, sub_color, color_slot).

signal picked(color: Color)  # a new colour for the slot in use
signal live_picked(color: Color)  # the wheel being dragged: the colour now, before it is let go
signal slot_chosen(slot: String)  # "main", "sub" or "clear"
signal swapped
signal folded  # the exact values shown or put away: the dock's height changed
signal alpha_changed(value: float)  # the Alpha slider moved: 0..1 (main makes it the brush's opacity)
signal alpha_released(value: float)
signal fast_wanted  # the Fast palette button
signal shade_stepped(dir: int)  # -1 a step into shadow, +1 into light
signal shade_settings  # a step button held: the Shade page wanted
signal pick_dragged(slot: String, at: Vector2, phase: int)  # a colour button dragged out: 0 begins, 1 moves, 2 lets go

static var approx_axis := "value"  # the approximate palette's rows: "value" (lighter up) or "saturation"
const APPROX_COLS := 7  # across: the hue, 10 degrees a step either way
const APPROX_ROWS := 5
static var _tab := "wheel"  # the palette showing in the wheel's place: "wheel", "values" or "approx"

const RECENT := 6  # beside the hex field, in one row
const HISTORY := 64  # CSP's colour history: the colours used, newest first, kept between runs
const HISTORY_PATH := "user://color_history.json"

var ui_scale := 1.0
var _wheel: ColorWheel
var _alpha: ValueSlider
var _main_b: Button
var _sub_b: Button
var _clear_b: Button
var _h: ValueSlider
var _k: ValueSlider  # CMYK's fourth (black), shown in that model only
var _model_row: HFlowContainer
static var _model := "hsv"  # the values shown: "hsv", "rgb", "hsl", "cmyk" or "lab" (CSP 5.1), as CSP's colour slider palette offers
var _s: ValueSlider
var _v: ValueSlider
var _hex: LineEdit
var _recent_row: HBoxContainer
var _recent: Array[Color] = []
var _history: Array[Color] = []
var _history_grid: GridContainer
var _colors_stale := false  # colours that came in while out of sight
var _swatches_stale := false  # the same for the history and the recent row
var _mix: GridContainer  # CSP's intermediate colours: main to sub across, lighter up, darker down
const MIX_COLS := 7
const MIX_ROWS := 3
## CSP's intermediate colour palette: four corner colours, the grid between
## them blended both ways; a corner held takes the colour in use. Empty: the
## main to sub row with its lighter and darker rows.
static var _corners: Array = []
var _approx: GridContainer  # CSP's approximate colours, round the colour in use
var _axis_b: Button
var _approx_of := Color.BLACK
var _pages := {}  # tab key: the palette shown for it in the wheel's place
var _tabs: HFlowContainer  # wraps: six palettes need two rows in a narrow dock
var mix_pad: MixPad
var _tab_group := ButtonGroup.new()
var _panes: VBoxContainer
var reveal := 1.0  # how much of the wheel shows (set_wheel_reveal)
var collapsed := false  # only the two colours showing (set_collapsed)
var _was_shown := {}
var _wheel_side := 150.0
var _quiet := false
var _shade_b: Array[Button] = []
var shade_config := Callable()  # the "shade" settings as a Dictionary (ShadeStep)
var shade_set := Callable()  # (key, value): one of them changed on the Shade page


func build(scale: float) -> void:
	ui_scale = scale
	visibility_changed.connect(_catch_up)
	add_theme_constant_override("separation", roundi(6 * scale))
	# Main and sub side by side, each a button that makes it the one in use;
	# the swap between them, the transparent colour after.
	var top := HBoxContainer.new()
	add_child(top)
	_main_b = _slot_button("Main colour", "Color_main", "main")
	top.add_child(_main_b)
	var swap := _icon_button("Swap main and sub colour", "arrow-left-right", "Color_swap")
	swap.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	swap.pressed.connect(func() -> void: swapped.emit())
	top.add_child(swap)
	_sub_b = _slot_button("Sub colour", "Color_sub", "sub")
	top.add_child(_sub_b)
	_clear_b = _icon_button("Transparent colour (paints by erasing)", "eraser", "Color_clear")
	_clear_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_clear_b.toggle_mode = true
	_clear_b.pressed.connect(func() -> void: slot_chosen.emit("clear"))
	top.add_child(_clear_b)
	for dir in [-1, 1]:  # a step into shadow and into light, each showing the colour it gives
		var b := Button.new()
		b.icon = UiTheme.icon("chevron-down" if dir < 0 else "chevron-up")
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.tooltip_text = "Shadow step (hold: settings)" if dir < 0 else "Light step (hold: settings)"
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(26, 32) * scale
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		b.set_meta("ui_name", "Shade_down" if dir < 0 else "Shade_up")
		_hold_or_tap(b, func() -> void: shade_stepped.emit(dir), func() -> void: shade_settings.emit())
		top.add_child(b)
		_shade_b.append(b)
	_hex = LineEdit.new()
	_hex.placeholder_text = "#rrggbb"
	_hex.set_meta("ui_name", "Color_hex")
	_hex.text_submitted.connect(func(t: String) -> void:
		var c := Color.from_string(t.strip_edges(), Color(-1, 0, 0))
		if c.r >= 0.0:
			_emit(c)
		_hex.release_focus())

	_wheel = ColorWheel.new()
	_wheel.custom_minimum_size = Vector2(150, 150) * scale
	_wheel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wheel.set_meta("ui_name", "Color_wheel")
	_wheel.name = "Wheel"
	_wheel.color_changed.connect(func(c: Color) -> void: live_picked.emit(c))
	_wheel.color_committed.connect(func(c: Color) -> void: _emit(c, false))
	add_child(_wheel)

	_h = _slider("H", 0.0, 360.0, "°", "Color_h")
	_s = _slider("S", 0.0, 100.0, "%", "Color_s")
	_v = _slider("V", 0.0, 100.0, "%", "Color_v")
	_k = _slider("K", 0.0, 100.0, "%", "Color_k")
	for sl in [_h, _s, _v, _k]:
		sl.value_changed.connect(func(_x: float) -> void:
			if not _quiet:
				_emit(_slid_color()))
	_model_row = HFlowContainer.new()
	var models := ButtonGroup.new()
	for m in ["hsv", "rgb", "hsl", "cmyk", "lab"]:
		var b := Button.new()
		b.text = m.to_upper()
		b.toggle_mode = true
		b.button_group = models
		b.button_pressed = m == _model
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", UiTheme.font_px(11, scale))
		b.set_meta("ui_name", "Color_model_" + m)
		b.pressed.connect(func() -> void:
			_model = m
			_label_sliders()
			show_colors(_last_main, _last_sub, _last_slot))
		_model_row.add_child(b)
	add_child(_model_row)
	_label_sliders()

	add_child(_hex)
	_recent_row = HBoxContainer.new()
	add_child(_recent_row)
	var cap := Button.new()
	cap.text = "IN BETWEEN"
	cap.flat = true
	cap.alignment = HORIZONTAL_ALIGNMENT_LEFT
	cap.theme_type_variation = "Caption"
	cap.focus_mode = Control.FOCUS_NONE
	cap.tooltip_text = "Tap: main to sub, or four corners (hold a corner to give it the colour in use)"
	cap.set_meta("ui_name", "Mix_corners")
	cap.pressed.connect(func() -> void:
		if _corners.is_empty():
			_corners = [_last_main, _last_sub, _last_sub.lerp(Color.BLACK, 0.5), _last_main.lerp(Color.WHITE, 0.5)]  # top left, top right, bottom left, bottom right
		else:
			_corners = []
		cap.text = "IN BETWEEN: FOUR CORNERS" if not _corners.is_empty() else "IN BETWEEN"
		_paint_mix(_last_main, _last_sub))
	add_child(cap)
	_mix = GridContainer.new()
	_mix.columns = MIX_COLS
	_mix.add_theme_constant_override("h_separation", roundi(2 * scale))
	_mix.add_theme_constant_override("v_separation", roundi(2 * scale))
	add_child(_mix)
	for r in MIX_ROWS:
		for c in MIX_COLS:
			var b := Button.new()
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(0, 12) * scale  # low: the values page fits over Alpha with its tabs in two rows
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.set_meta("ui_name", "Mix_%d_%d" % [r, c])
			b.pressed.connect(func() -> void:
				if b.get_meta("held", false):  # the release of a hold that set a corner
					b.set_meta("held", false)
					return
				_emit(b.get_meta("color", Color.BLACK)))
			var corner: int = {Vector2i(0, 0): 0, Vector2i(MIX_COLS - 1, 0): 1, Vector2i(0, MIX_ROWS - 1): 2, Vector2i(MIX_COLS - 1, MIX_ROWS - 1): 3}.get(Vector2i(c, r), -1)
			if corner >= 0:
				b.button_down.connect(func() -> void:
					await get_tree().create_timer(0.5).timeout
					if b.button_pressed and not _corners.is_empty():
						b.set_meta("held", true)
						_corners[corner] = _last_sub if _last_slot == "sub" else _last_main
						_paint_mix(_last_main, _last_sub))
			_mix.add_child(b)
	# CSP's approximate colour palette: round the colour in use, the hue
	# across and the brightness (or saturation) up and down; a tap picks
	# one, and the grid centres on it.
	var approx_row := HBoxContainer.new()
	add_child(approx_row)
	var approx_cap := Label.new()
	approx_cap.text = "APPROXIMATE"
	approx_cap.theme_type_variation = "Caption"
	approx_cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	approx_row.add_child(approx_cap)
	_axis_b = Button.new()
	_axis_b.flat = true
	_axis_b.focus_mode = Control.FOCUS_NONE
	_axis_b.theme_type_variation = "Caption"
	_axis_b.set_meta("ui_name", "Approx_axis")
	_axis_b.pressed.connect(pick_axis)
	Dropdown.mark(_axis_b)
	approx_row.add_child(_axis_b)
	_approx = GridContainer.new()
	_approx.columns = APPROX_COLS
	_approx.add_theme_constant_override("h_separation", roundi(2 * scale))
	_approx.add_theme_constant_override("v_separation", roundi(2 * scale))
	add_child(_approx)
	for r in APPROX_ROWS:
		for c in APPROX_COLS:
			var b := Button.new()
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(0, 20) * scale
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.set_meta("ui_name", "Approx_%d_%d" % [r, c])
			b.pressed.connect(func() -> void: _emit(b.get_meta("color", Color.BLACK)))
			_approx.add_child(b)
	# CSP keeps the wheel, the exact values and the approximate colours as
	# palettes of their own: here they share the wheel's place, one at a
	# time, picked from a row of tabs (all three at once ran past the dock).
	var more := VBoxContainer.new()
	more.add_theme_constant_override("separation", roundi(6 * scale))
	add_child(more)
	for c in [_model_row, _h, _s, _v, _k, _hex, _recent_row, cap, _mix]:
		c.reparent(more)
	# Saturation and value side by side, the hex field and the recent
	# colours in one row: the values fit in the wheel's place.
	var sv := GridContainer.new()
	sv.columns = 2  # two rows in every model: H and S over V; C and M over Y and K
	more.add_child(sv)
	more.move_child(sv, _h.get_index())
	for sl in [_h, _s, _v, _k]:
		sl.reparent(sv)
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hex_row := HBoxContainer.new()
	more.add_child(hex_row)
	more.move_child(hex_row, _hex.get_index())
	_hex.custom_minimum_size.x = 110 * ui_scale
	_hex.reparent(hex_row)
	_recent_row.reparent(hex_row)
	_recent_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var approx_box := VBoxContainer.new()
	approx_box.add_theme_constant_override("separation", roundi(6 * scale))
	add_child(approx_box)
	for c in [approx_row, _approx]:
		c.reparent(approx_box)
	var panes := VBoxContainer.new()
	panes.name = "Panes"
	panes.add_theme_constant_override("separation", roundi(6 * scale))
	add_child(panes)
	move_child(panes, _wheel.get_index())
	_panes = panes
	_tabs = HFlowContainer.new()
	panes.add_child(_tabs)
	add_page("wheel", "Wheel", "Color_wheel_tab", _wheel)
	add_page("values", "Values", "Color_more", more)
	add_page("approx", "Approx", "Color_approx", approx_box)
	add_page("harmony", "Harmony", "Color_harmony", _build_harmony())
	add_page("shade", "Shade", "Color_shade", _build_shade())
	# CSP's colour mixing palette: paint mixed on a sheet, picked back up.
	mix_pad = MixPad.new()
	mix_pad.setup(scale)
	mix_pad.picked.connect(func(c: Color) -> void: picked.emit(c))
	add_page("mix", "Mix", "Color_mix", mix_pad)
	_history_grid = GridContainer.new()
	_history_grid.columns = 8
	_history_grid.add_theme_constant_override("h_separation", roundi(3 * scale))
	_history_grid.add_theme_constant_override("v_separation", roundi(3 * scale))
	_history_grid.sort_children.connect(square_cells.bind(_history_grid))
	var kept: Variant = JSON.parse_string(FileAccess.get_file_as_string(HISTORY_PATH)) if FileAccess.file_exists(HISTORY_PATH) else null
	if kept is Array:
		for h in kept:
			_history.append(Color.html(String(h)))
	_fill_history()
	add_page("history", "History", "Color_history", _history_grid)
	# Alpha under whichever palette shows: the colour's see-through, laid down
	# evenly as the brush's opacity (the top bar's Opacity, kept in step).
	_alpha = ValueSlider.new()
	_alpha.label = "Alpha"
	_alpha.suffix = "%"
	_alpha.linear = true
	_alpha.min_value = 0.0
	_alpha.max_value = 100.0
	_alpha.value = 100.0
	_alpha.default_value = 100.0
	_alpha.custom_minimum_size.y = 30 * scale
	_alpha.set_meta("ui_name", "Color_alpha")
	_alpha.value_changed.connect(func(v: float) -> void: alpha_changed.emit(v / 100.0))
	_alpha.released.connect(func(v: float) -> void: alpha_released.emit(v / 100.0))
	add_child(_alpha)
	move_child(_alpha, panes.get_index() + 1)
	var fast := Button.new()
	fast.text = "Fast palette"
	fast.icon = UiTheme.icon("pipette")
	fast.focus_mode = Control.FOCUS_NONE
	fast.custom_minimum_size.y = 32 * scale
	fast.set_meta("ui_name", "Color_fast")
	fast.pressed.connect(func() -> void: fast_wanted.emit())
	add_child(fast)
	move_child(fast, _alpha.get_index() + 1)


## The wheel and its palettes' tabs shown, or folded away leaving the two colours, the set's
## swatches and Alpha (the studio dock's grip switches between the two).
func set_wheel_shown(on: bool) -> void:
	set_wheel_reveal(1.0 if on else 0.0)


## Everything but the row of the two colours put away, or back as it was.
func set_collapsed(on: bool) -> void:
	if on == collapsed:
		return
	collapsed = on
	for i in range(1, get_child_count()):
		var c := get_child(i) as Control
		if on:
			_was_shown[c] = c.visible
			c.visible = false
		else:
			c.visible = _was_shown.get(c, true)
	if not on:
		set_wheel_reveal(reveal)
	folded.emit()


## How much of the wheel shows, 0 (folded) to 1: its height and the palettes' fade follow it, so
## the grip's pull or the unfolding can be seen as it goes.
func set_wheel_reveal(f: float) -> void:
	reveal = clampf(f, 0.0, 1.0)
	if _panes:
		_panes.visible = reveal > 0.0 and not collapsed
		_panes.modulate.a = reveal
	fit_wheel(_wheel_side)


## The wheel's side (px); its height is the share of it that shows.
func fit_wheel(side: float) -> void:
	_wheel_side = side
	if _wheel:
		_wheel.custom_minimum_size = Vector2(side, maxf(1.0, side * reveal))


## The Alpha slider as the brush's opacity now is (0..1), quietly.
func show_alpha(v: float) -> void:
	if _alpha:
		_alpha.set_value_quietly(v * 100.0)


## A palette in the wheel's place, with its tab (main adds the colour sets).
func add_page(key: String, label: String, ui_name: String, page: Control) -> void:
	var b := Button.new()
	b.text = label
	b.toggle_mode = true
	b.button_group = _tab_group
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", UiTheme.font_px(11, ui_scale))
	b.set_meta("ui_name", ui_name)
	b.set_pressed_no_signal(key == _tab)
	b.pressed.connect(show_page.bind(key))
	_tabs.add_child(b)
	_pages[key] = page
	if page.get_parent():
		page.reparent(_panes)
	else:
		_panes.add_child(page)
	page.visible = key == _tab


## The colours that go with the one in use, by their place on the hue circle.
const HARMONIES := [["COMPLEMENTARY", [0, 180]], ["ANALOGOUS", [-30, 0, 30]], ["TRIAD", [0, 120, 240]],
		["SPLIT COMPLEMENTARY", [0, 150, 210]], ["TETRAD", [0, 90, 180, 270]]]

var _harmony: Array[Button] = []


func _build_harmony() -> VBoxContainer:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", roundi(3 * ui_scale))
	for scheme: Array in HARMONIES:
		var caption := Label.new()
		caption.text = scheme[0]
		caption.theme_type_variation = "Caption"
		page.add_child(caption)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", roundi(2 * ui_scale))
		page.add_child(row)
		for turn: int in scheme[1]:
			var b := Button.new()
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(0, 22) * ui_scale
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.set_meta("turn", turn)
			b.set_meta("ui_name", "Harmony_%d" % _harmony.size())
			b.pressed.connect(func() -> void: _emit(b.get_meta("color", Color.BLACK)))
			row.add_child(b)
			_harmony.append(b)
	return page


## The Shade page: the colour in use with five steps into shadow and five into light, each
## a tap to take, and what a step is, as the step buttons and the compact swipe take them.
const SHADE_ROWS := [["step", "Step", 2.0, 20.0, " %", 100.0], ["hue", "Hue turn", 0.0, 30.0, "°", 1.0],
		["saturation", "Saturation", 0.0, 15.0, " %", 100.0], ["shadow_hue", "Shadow hue", 0.0, 360.0, "°", 1.0],
		["light_hue", "Light hue", 0.0, 360.0, "°", 1.0]]

var _shade_ramp: Array[Button] = []
var _shade_sliders := {}  # settings key: its slider


func _build_shade() -> VBoxContainer:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", roundi(4 * ui_scale))
	var ends := HBoxContainer.new()
	page.add_child(ends)
	for words in ["SHADOW", "LIGHT"]:
		var caption := Label.new()
		caption.text = words
		caption.theme_type_variation = "Caption"
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if words == "SHADOW" else HORIZONTAL_ALIGNMENT_RIGHT
		ends.add_child(caption)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(2 * ui_scale))
	page.add_child(row)
	for k in 11:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 34 if k == 5 else 28) * ui_scale
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.set_meta("ui_name", "Shade_ramp_%d" % (k - 5))
		b.pressed.connect(func() -> void:
			print("PENSHADEPICK step=%d color=%s" % [k - 5, (b.get_meta("color", Color.BLACK) as Color).to_html(false)])
			_emit(b.get_meta("color", Color.BLACK)))
		b.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventMouseButton:
				print("PENSHADETAP step=%d button=%d pressed=%s at=%s" % [k - 5, e.button_index, e.pressed, e.position]))
		row.add_child(b)
		_shade_ramp.append(b)
	for r: Array in SHADE_ROWS:
		var sl := ValueSlider.new()
		sl.label = r[1]
		sl.linear = true
		sl.min_value = r[2]
		sl.max_value = r[3]
		sl.suffix = r[4]
		sl.custom_minimum_size.y = 30 * ui_scale
		sl.set_meta("ui_name", "Shade_" + r[0])
		var unit: float = r[5]
		var key: String = r[0]
		sl.value_changed.connect(func(v: float) -> void:
			if not _quiet and shade_set.is_valid():
				shade_set.call(key, v / unit))
		page.add_child(sl)
		_shade_sliders[key] = sl
	return page


## The ramp drawn again round the colour in use, and the sliders as the settings stand.
func refresh_shade() -> void:
	_paint_shade(_last_sub if _last_slot == "sub" else _last_main, true)
	show_slots(_last_main, _last_sub, _last_slot)


## Like the harmonies, the ramp stays put while one of its steps is picked, to walk along it.
func _paint_shade(c: Color, force := false) -> void:
	if _shade_ramp.is_empty() or not shade_config.is_valid():
		return
	if not force and _shade_ramp.any(func(b: Button) -> bool: return b.has_meta("color") and (b.get_meta("color") as Color).to_html(false) == c.to_html(false)):
		return
	var cfg: Dictionary = shade_config.call()
	var steps := ShadeStep.ramp(c, 5, cfg)
	for k in _shade_ramp.size():
		var b := _shade_ramp[k]
		b.set_meta("color", steps[k])
		b.tooltip_text = "#" + steps[k].to_html(false)
		var skin := StyleBoxFlat.new()
		skin.bg_color = steps[k]
		skin.border_color = UiTheme.ACCENT if k == 5 else UiTheme.EDGE
		skin.set_border_width_all(roundi((2 if k == 5 else 1) * ui_scale))
		skin.set_corner_radius_all(roundi(3 * ui_scale))
		for state: String in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(state, skin)
	_quiet = true
	for r: Array in SHADE_ROWS:
		_shade_sliders[r[0]].set_value_quietly(cfg[r[0]] * r[5])
	_quiet = false


## The swatches stay put while one of them is picked, so the set can be gone through.
func _paint_harmony(c: Color) -> void:
	if _harmony.is_empty() or _harmony.any(func(b: Button) -> bool: return b.has_meta("color") and (b.get_meta("color") as Color).to_html(false) == c.to_html(false)):
		return
	for b in _harmony:
		var turned := Color.from_hsv(fposmod(c.h + float(b.get_meta("turn")) / 360.0, 1.0), c.s, c.v)
		b.set_meta("color", turned)
		b.tooltip_text = "#" + turned.to_html(false)
		var skin := StyleBoxFlat.new()
		skin.bg_color = turned
		skin.border_color = UiTheme.EDGE
		skin.set_border_width_all(maxi(1, roundi(ui_scale)))
		skin.set_corner_radius_all(roundi(3 * ui_scale))
		for state: String in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(state, skin)


func show_page(key: String) -> void:
	_tab = key
	for k in _pages:
		_pages[k].visible = k == _tab
	if _tab == "harmony":
		_paint_harmony(_last_sub if _last_slot == "sub" else _last_main)
	if _tab == "shade":
		_paint_shade(_last_sub if _last_slot == "sub" else _last_main)
	for b in _tabs.get_children():
		b.set_pressed_no_signal(b.get_meta("ui_name") == {"wheel": "Color_wheel_tab", "values": "Color_more", "approx": "Color_approx"}.get(key, "Color_" + key))
	if _tab == "approx":
		_paint_approx(_approx_of)
	folded.emit()


## What the canvas holds now: both colours, which slot is in use.
func show_colors(main: Color, sub: Color, slot: String) -> void:
	_last_main = main
	_last_sub = sub
	_last_slot = slot
	if not is_visible_in_tree():
		_colors_stale = true  # painted when next in sight: the grids alone take a frame
		show_slots(main, sub, slot)
		return
	_colors_stale = false
	if mix_pad:
		mix_pad.color = sub if slot == "sub" else main
	_paint_mix(main, sub)
	_paint_approx(sub if slot == "sub" else main)
	_paint_harmony(sub if slot == "sub" else main)
	_paint_shade(sub if slot == "sub" else main)
	show_slots(main, sub, slot)
	var c := sub if slot == "sub" else main
	_quiet = true
	_wheel.set_color(c)
	var vals := _values_of(c)
	for k in 4:
		if k == 0 and _model in ["hsv", "hsl"] and c.s <= 0.001:
			continue  # a grey has no hue: the slider keeps the one it had
		[_h, _s, _v, _k][k].set_value_quietly(vals[k])
	if not _hex.has_focus():
		_hex.text = "#" + c.to_html(false)
	_quiet = false


## Built into a panel already showing, no visibility change comes: caught up here.
func _ready() -> void:
	_catch_up.call_deferred()


func _catch_up() -> void:
	if not is_visible_in_tree():
		return
	if _colors_stale:
		show_colors(_last_main, _last_sub, _last_slot)
	if _swatches_stale:
		_fill_remembered()


## The main, sub and clear buttons alone: cheap enough to follow a dragged pick.
func show_slots(main: Color, sub: Color, slot: String) -> void:
	_paint_slot(_main_b, main, slot == "main")
	_paint_slot(_sub_b, sub, slot == "sub")
	_clear_b.set_pressed_no_signal(slot == "clear")
	var c := sub if slot == "sub" else main
	for k in _shade_b.size():
		var b: Button = _shade_b[k]
		b.disabled = slot == "clear" or not shade_config.is_valid()
		var next := ShadeStep.step(c, -1 if k == 0 else 1, shade_config.call()) if not b.disabled else UiTheme.EDGE
		_paint_slot(b, next, false)
		b.add_theme_color_override("icon_normal_color", Color.WHITE if next.get_luminance() < 0.55 else Color.BLACK)


## A tap does `tap`; held still for half a second, `hold` instead (and the release does nothing).
func _hold_or_tap(b: Button, tap: Callable, hold: Callable) -> void:
	b.button_down.connect(func() -> void:
		b.set_meta("down_ms", Time.get_ticks_msec())
		var at: int = b.get_meta("down_ms")
		await get_tree().create_timer(0.5).timeout
		if is_instance_valid(b) and b.button_pressed and b.get_meta("down_ms", 0) == at:
			b.set_meta("down_ms", -1)
			hold.call())
	b.pressed.connect(func() -> void:
		if b.get_meta("down_ms", 0) != -1:
			tap.call()
		b.set_meta("down_ms", 0))


## A colour put to use joins the recent ones (once, newest first).
func remember(c: Color) -> void:
	for k in range(_recent.size() - 1, -1, -1):
		if _recent[k].is_equal_approx(c):
			_recent.remove_at(k)
	_recent.push_front(c)
	_recent.resize(mini(_recent.size(), RECENT))
	for k in range(_history.size() - 1, -1, -1):
		if _history[k].is_equal_approx(c):
			_history.remove_at(k)
	_history.push_front(c)
	_history.resize(mini(_history.size(), HISTORY))
	var f := FileAccess.open(HISTORY_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_history.map(func(h: Color) -> String: return h.to_html(false))))
		f.close()
	_swatches_stale = true
	if is_visible_in_tree():
		_fill_remembered()


## The history grid and the recent row, as the lists now stand.
func _fill_remembered() -> void:
	_swatches_stale = false
	_fill_history()
	for child in _recent_row.get_children():
		_recent_row.remove_child(child)  # out now: the old row and the new are never both measured
		child.queue_free()
	for k in _recent.size():
		var col := _recent[k]
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 26) * ui_scale
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = "#" + col.to_html(false)
		b.set_meta("ui_name", "Recent_%d" % (k + 1))
		var box := StyleBoxFlat.new()
		box.bg_color = col
		box.set_corner_radius_all(roundi(4 * ui_scale))
		for state in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(state, box)
		b.pressed.connect(func() -> void: _emit(col))
		_recent_row.add_child(b)


func _emit(c: Color, to_wheel := true) -> void:
	if to_wheel:
		_wheel.set_color(c)
	picked.emit(c)


var _last_main := Color.BLACK
var _last_sub := Color.WHITE
var _last_slot := "main"


## The sliders named and ranged for the model shown.
func _label_sliders() -> void:
	var spec: Array = {"hsv": [["H", 360, "°"], ["S", 100, "%"], ["V", 100, "%"]],
			"hsl": [["H", 360, "°"], ["S", 100, "%"], ["L", 100, "%"]],
			"rgb": [["R", 255, ""], ["G", 255, ""], ["B", 255, ""]],
			"cmyk": [["C", 100, "%"], ["M", 100, "%"], ["Y", 100, "%"], ["K", 100, "%"]],
			"lab": [["L*", 100, ""], ["a*", 127, "", -128], ["b*", 127, "", -128]]}[_model]
	var sliders := [_h, _s, _v, _k]
	for k in 4:
		sliders[k].visible = k < spec.size()
		if k < spec.size():
			sliders[k].label = spec[k][0]
			sliders[k].min_value = float(spec[k][3]) if spec[k].size() > 3 else 0.0
			sliders[k].max_value = float(spec[k][1])
			sliders[k].suffix = spec[k][2]
			sliders[k].queue_redraw()


## A colour as the model shows it: four values (the fourth only for CMYK).
static func _values_of(c: Color) -> Array:
	match _model:
		"rgb":
			return [c.r8, c.g8, c.b8, 0.0]
		"hsl":
			var l := (maxf(c.r, maxf(c.g, c.b)) + minf(c.r, minf(c.g, c.b))) * 0.5
			var d := maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b))
			var sat := 0.0 if d <= 0.0 else d / (1.0 - absf(2.0 * l - 1.0))
			return [c.h * 360.0, clampf(sat, 0.0, 1.0) * 100.0, l * 100.0, 0.0]
		"cmyk":
			var k := 1.0 - maxf(c.r, maxf(c.g, c.b))
			if k >= 0.9999:
				return [0.0, 0.0, 0.0, 100.0]
			return [(1.0 - c.r - k) / (1.0 - k) * 100.0, (1.0 - c.g - k) / (1.0 - k) * 100.0, (1.0 - c.b - k) / (1.0 - k) * 100.0, k * 100.0]
		"lab":
			var lab := ColorMix.to_lab(c)
			return [lab.x, lab.y, lab.z, 0.0]
	return [c.h * 360.0, c.s * 100.0, c.v * 100.0, 0.0]


## The colour the sliders say, in the model shown.
func _slid_color() -> Color:
	var a := [_h.value, _s.value, _v.value, _k.value]
	match _model:
		"rgb":
			return Color8(int(a[0]), int(a[1]), int(a[2]))
		"hsl":
			var l: float = a[2] / 100.0
			var sat: float = a[1] / 100.0
			var v := l + sat * minf(l, 1.0 - l)
			return Color.from_hsv(a[0] / 360.0, 0.0 if v <= 0.0 else 2.0 * (1.0 - l / v), v)
		"cmyk":
			var k: float = a[3] / 100.0
			return Color((1.0 - a[0] / 100.0) * (1.0 - k), (1.0 - a[1] / 100.0) * (1.0 - k), (1.0 - a[2] / 100.0) * (1.0 - k))
		"lab":
			return ColorMix.from_lab(Vector3(a[0], a[1], a[2]))
	return Color.from_hsv(a[0] / 360.0, a[1] / 100.0, a[2] / 100.0)


## The history's swatches, newest first; one taken is the colour in use.
## A grid of colour swatches shares its width among its columns: each as tall
## as it came out wide, square.
static func square_cells(grid: GridContainer) -> void:
	var side := floorf((grid.size.x - grid.get_theme_constant("h_separation") * (grid.columns - 1)) / grid.columns)
	for c: Control in grid.get_children():
		if c is Button and side > 0.0 and not is_equal_approx(c.custom_minimum_size.y, side):
			c.custom_minimum_size.y = side


func _fill_history() -> void:
	if _history_grid == null:
		return
	for child in _history_grid.get_children():
		_history_grid.remove_child(child)
		child.queue_free()
	if _history.is_empty():
		var none := Label.new()
		none.text = "The colours you use gather here"
		none.theme_type_variation = "Caption"
		_history_grid.add_child(none)
		return
	for k in _history.size():
		var col := _history[k]
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 16) * ui_scale  # no width of its own: eight across fit the dock, not widen it
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = "#" + col.to_html(false)
		b.set_meta("ui_name", "History_%d" % (k + 1))
		var box := StyleBoxFlat.new()
		box.bg_color = col
		box.set_corner_radius_all(roundi(3 * ui_scale))
		for state in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(state, box)
		b.pressed.connect(func() -> void: _emit(col))
		_history_grid.add_child(b)


func _slider(title: String, lo: float, hi: float, suffix: String, ui_name: String) -> ValueSlider:
	var s := ValueSlider.new()
	s.label = title
	s.linear = true
	s.min_value = lo
	s.max_value = hi
	s.suffix = suffix
	s.custom_minimum_size.y = 23 * ui_scale
	s.set_meta("ui_name", ui_name)
	add_child(s)
	return s


func _icon_button(tip: String, icon_name: String, ui_name: String) -> Button:
	var b := Button.new()
	b.icon = UiTheme.icon(icon_name)
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size = Vector2(32, 32) * ui_scale
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.set_meta("ui_name", ui_name)
	return b


func _slot_button(tip: String, ui_name: String, slot: String) -> Button:
	var b := Button.new()
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 32) * ui_scale
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.set_meta("ui_name", ui_name)
	b.pressed.connect(func() -> void:
		if b.get_meta("picking_done", false):
			b.set_meta("picking_done", false)
			return
		slot_chosen.emit(slot))
	b.gui_input.connect(_drag_out.bind(b, slot))
	return b


## A colour button dragged further than a tap goes: the eyedropper, until it lets go.
func _drag_out(e: InputEvent, b: Button, slot: String) -> void:
	var at: Vector2 = b.get_global_transform_with_canvas() * e.position if e is InputEventMouse else Vector2.ZERO
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			b.set_meta("down_at", at)
			b.set_meta("picking", false)
			b.set_meta("picking_done", false)
		elif b.get_meta("picking", false):
			b.set_meta("picking", false)
			b.set_meta("picking_done", true)
			b.accept_event()
			pick_dragged.emit(slot, at, 2)
	elif e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT and b.has_meta("down_at"):
		if not b.get_meta("picking", false):
			if at.distance_to(b.get_meta("down_at")) < 24.0 * ui_scale:
				return
			b.set_meta("picking", true)
			pick_dragged.emit(slot, at, 0)
		b.accept_event()
		pick_dragged.emit(slot, at, 1)


## A colour button shows its colour; the one in use, ringed with the accent.
func _paint_slot(b: Button, c: Color, on: bool) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = c
	box.set_corner_radius_all(roundi(8 * ui_scale))
	box.border_color = UiTheme.ACCENT if on else UiTheme.EDGE
	box.set_border_width_all(roundi((3 if on else 1) * ui_scale))
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(state, box)


## The approximate palette's rows between brightness and saturation.
func pick_axis() -> void:
	PickPanel.of(self, "Rows vary in", ["value", "saturation"], ["Brightness", "Saturation"], approx_axis, _set_axis)


func _set_axis(axis: String) -> void:
	approx_axis = axis
	_paint_approx(_approx_of)
	print("PENAPPROX axis=%s" % approx_axis)


## Round `c`: across, its hue 10 degrees a step either way; up and down,
## lighter and darker (or more and less saturated), the middle cell c.
func _paint_approx(c: Color) -> void:
	if _approx == null:
		return
	_approx_of = c
	_axis_b.text = "Brightness" if approx_axis == "value" else "Saturation"
	if _approx.is_visible_in_tree():
		print("PENAPPROX centre=%s" % c.to_html(false))
	var k := 0
	for r in APPROX_ROWS:
		var dy := float(APPROX_ROWS / 2 - r) / float(APPROX_ROWS / 2)  # 1 at the top, -1 at the bottom
		for col in APPROX_COLS:
			var h := fposmod(c.h + (col - APPROX_COLS / 2) * 10.0 / 360.0, 1.0)
			var s := c.s
			var v := c.v
			if approx_axis == "value":
				v = clampf(v + dy * 0.25, 0.0, 1.0)
			else:
				s = clampf(s + dy * 0.3, 0.0, 1.0)
			var shade := Color.from_hsv(h, s, v) if col != APPROX_COLS / 2 or r != APPROX_ROWS / 2 else c
			var b: Button = _approx.get_child(k)
			b.set_meta("color", shade)
			var box := StyleBoxFlat.new()
			box.bg_color = shade
			box.set_corner_radius_all(roundi(2 * ui_scale))
			if col == APPROX_COLS / 2 and r == APPROX_ROWS / 2:
				box.border_color = UiTheme.ACCENT  # the colour in use
				box.set_border_width_all(roundi(2 * ui_scale))
			for state in ["normal", "hover", "pressed"]:
				b.add_theme_stylebox_override(state, box)
			k += 1


## The in-between grid: across, from the main colour to the sub; up, mixed
## toward white; down, toward black (the middle row is the plain blend).
func _paint_mix(main: Color, sub: Color) -> void:
	if _mix == null:
		return
	var k := 0
	for r in MIX_ROWS:
		var shade := float(r - MIX_ROWS / 2) / float(MIX_ROWS / 2)  # -1 (lightest) to 1 (darkest)
		for c in MIX_COLS:
			var col := main.lerp(sub, float(c) / (MIX_COLS - 1))
			col = col.lerp(Color.WHITE, -shade * 0.6) if shade < 0.0 else col.lerp(Color.BLACK, shade * 0.6)
			if not _corners.is_empty():
				var u := float(c) / (MIX_COLS - 1)
				var v := float(r) / (MIX_ROWS - 1)
				col = (_corners[0] as Color).lerp(_corners[1], u).lerp((_corners[2] as Color).lerp(_corners[3], u), v)
			var b: Button = _mix.get_child(k)
			b.set_meta("color", col)
			var box := StyleBoxFlat.new()
			box.bg_color = col
			box.set_corner_radius_all(roundi(2 * ui_scale))
			for state in ["normal", "hover", "pressed"]:
				b.add_theme_stylebox_override(state, box)
			k += 1
