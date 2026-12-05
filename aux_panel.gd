class_name AuxPanel
extends PanelContainer

## The standard column beside the right dock where a tool shows its interface:
## folding blocks, each under a bar with its icon and name.

signal folded(key: String, open: bool)

var ui_scale := 1.0
var touch := 36.0
var _blocks: VBoxContainer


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
	_blocks.add_theme_constant_override("separation", roundi(4 * scale))
	scroll.add_child(_blocks)


## A new block, open or folded; what it holds goes in what is returned.
func block(key: String, title: String, icon_name: String, open: bool) -> VBoxContainer:
	var head := Button.new()
	head.text = title
	head.icon = UiTheme.icon(icon_name)
	head.focus_mode = Control.FOCUS_NONE
	head.alignment = HORIZONTAL_ALIGNMENT_LEFT
	head.custom_minimum_size.y = touch
	head.set_meta("ui_name", "Aux_" + key)
	head.set_meta("keep_words", true)
	var skin := StyleBoxFlat.new()
	skin.bg_color = UiTheme.bar_color()
	skin.content_margin_left = 8.0 * ui_scale
	skin.content_margin_right = 8.0 * ui_scale
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		head.add_theme_stylebox_override(state, skin)
	_blocks.add_child(head)
	var arrow := TextureRect.new()
	arrow.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrow.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	arrow.offset_left = -28.0 * ui_scale
	arrow.offset_right = -6.0 * ui_scale
	head.add_child(arrow)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", roundi(4 * ui_scale))
	_blocks.add_child(body)
	var show := func(now: bool) -> void:
		body.visible = now
		arrow.texture = UiTheme.tinted("chevron-down" if now else "chevron-right", UiTheme.DIM, roundi(14 * ui_scale))
	show.call(open)
	head.pressed.connect(func() -> void:
		show.call(not body.visible)
		folded.emit(key, body.visible))
	return body
