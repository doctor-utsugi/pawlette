class_name AuxPanel
extends PanelContainer

## The standard column beside the right dock where a tool shows its interface:
## folding blocks, each under a head with its icon, name and, folded, a summary.

signal folded(key: String, open: bool)

var ui_scale := 1.0
var touch := 36.0
var _blocks: VBoxContainer
var _sums := {}  # key: the Label on its head that says what the folded block holds


## `row_height` is a bar's and a button's height here, in pixels.
func setup(scale: float, row_height: float) -> void:
	ui_scale = scale
	touch = row_height
	theme_type_variation = "Dock"
	mouse_filter = Control.MOUSE_FILTER_STOP
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.set_meta("scroll_list", true)
	add_child(scroll)
	_blocks = VBoxContainer.new()
	_blocks.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_blocks.add_theme_constant_override("separation", 0)
	scroll.add_child(_blocks)


## A new block, open or folded; what it holds goes in what is returned.
func block(key: String, title: String, icon_name: String, open: bool) -> VBoxContainer:
	if _blocks.get_child_count() > 0:
		var line := ColorRect.new()
		line.color = UiTheme.EDGE
		line.custom_minimum_size.y = maxf(1.0, roundf(ui_scale))
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_blocks.add_child(line)
	var head := Button.new()
	head.text = title
	head.icon = UiTheme.icon(icon_name)
	head.focus_mode = Control.FOCUS_NONE
	head.alignment = HORIZONTAL_ALIGNMENT_LEFT
	head.custom_minimum_size.y = touch * 1.15
	head.set_meta("ui_name", "Aux_" + key)
	head.set_meta("keep_words", true)
	head.ready.connect(func() -> void: head.add_theme_font_override("font", head.get_theme_font("font", "Heading")))
	head.add_theme_font_size_override("font_size", UiTheme.font_px(11, ui_scale))
	var skin := StyleBoxFlat.new()
	skin.bg_color = Color(0, 0, 0, 0)
	skin.content_margin_left = 6.0 * ui_scale
	skin.content_margin_right = 30.0 * ui_scale
	var lit := skin.duplicate() as StyleBoxFlat
	lit.bg_color = UiTheme.HOVER
	for state: String in ["normal", "pressed"]:
		head.add_theme_stylebox_override(state, skin)
	for state: String in ["hover", "hover_pressed"]:
		head.add_theme_stylebox_override(state, lit)
	for state: String in ["font_pressed_color", "font_hover_pressed_color"]:
		head.add_theme_color_override(state, UiTheme.TEXT)
	_blocks.add_child(head)
	var arrow := TextureRect.new()
	arrow.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrow.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	arrow.offset_left = -28.0 * ui_scale
	arrow.offset_right = -6.0 * ui_scale
	head.add_child(arrow)
	var sum := Label.new()
	sum.add_theme_color_override("font_color", UiTheme.DIM)
	sum.add_theme_font_size_override("font_size", UiTheme.font_px(10, ui_scale))
	sum.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sum.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sum.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sum.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sum.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	sum.offset_left = -130.0 * ui_scale
	sum.offset_right = -30.0 * ui_scale
	head.add_child(sum)
	_sums[key] = sum
	var room := MarginContainer.new()
	for side: String in ["left", "right"]:
		room.add_theme_constant_override("margin_" + side, roundi(4 * ui_scale))
	room.add_theme_constant_override("margin_bottom", roundi(14 * ui_scale))
	_blocks.add_child(room)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", roundi(10 * ui_scale))
	room.add_child(body)
	var show := func(now: bool) -> void:
		room.visible = now
		sum.visible = not now
		arrow.texture = UiTheme.tinted("chevron-down" if now else "chevron-right", UiTheme.DIM, roundi(14 * ui_scale))
	show.call(open)
	head.pressed.connect(func() -> void:
		show.call(not room.visible)
		folded.emit(key, room.visible))
	return body


## What block `key` says on its head while folded.
func summary(key: String, text: String) -> void:
	if _sums.has(key) and _sums[key].text != text:
		_sums[key].text = text
