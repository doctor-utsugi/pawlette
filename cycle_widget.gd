class_name CycleWidget
extends PanelContainer

## Shown at the top of the canvas when a key with several functions is pressed: its functions,
## the one it ran marked. It fades out by itself.

const SHOWN_FOR := 1.6  # s before it fades

var _row: HBoxContainer
var _tween: Tween


func setup(ui_scale: float) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 60
	var skin := StyleBoxFlat.new()
	skin.bg_color = Color(UiTheme.PANEL, 0.97)
	skin.border_color = UiTheme.EDGE
	skin.set_border_width_all(maxi(1, roundi(ui_scale)))
	skin.set_corner_radius_all(roundi(12 * ui_scale))
	skin.set_content_margin_all(8 * ui_scale)
	skin.shadow_color = Color(0, 0, 0, 0.18)
	skin.shadow_size = roundi(10 * ui_scale)
	add_theme_stylebox_override("panel", skin)
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", roundi(6 * ui_scale))
	add_child(_row)
	modulate.a = 0.0
	set_meta("ui_scale", ui_scale)


func show_turn(_chord: String, names: Array, picked: int, icons: Array = []) -> void:
	var s: float = get_meta("ui_scale")
	for c in _row.get_children():
		_row.remove_child(c)
		c.queue_free()
	for k in names.size():
		var chip := PanelContainer.new()
		var skin := StyleBoxFlat.new()
		skin.bg_color = UiTheme.ACCENT if k == picked else UiTheme.BUTTON
		skin.set_corner_radius_all(roundi(8 * s))
		skin.content_margin_left = 10 * s
		skin.content_margin_right = 10 * s
		skin.content_margin_top = 6 * s
		skin.content_margin_bottom = 6 * s
		chip.add_theme_stylebox_override("panel", skin)
		var inside := VBoxContainer.new()  # the icon over the name
		inside.add_theme_constant_override("separation", roundi(2 * s))
		chip.add_child(inside)
		var ink := Color.WHITE if k == picked else UiTheme.TEXT
		var tex: Texture2D = UiTheme.icon(icons[k]) if k < icons.size() and icons[k] != "" else null
		if tex:
			var ic := TextureRect.new()
			ic.texture = tex
			ic.custom_minimum_size = Vector2(22, 22) * s
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.modulate = ink
			inside.add_child(ic)
		var l := Label.new()
		l.text = names[k]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_color_override("font_color", ink)
		inside.add_child(l)
		_row.add_child(chip)
	var widest := 0.0  # every function the same width, whatever its name's length
	for chip: Control in _row.get_children():
		widest = maxf(widest, chip.get_combined_minimum_size().x)
	for chip: Control in _row.get_children():
		chip.custom_minimum_size.x = widest
	reset_size()
	var room := get_parent_area_size()
	position = Vector2((room.x - size.x) * 0.5, 64 * s)
	if _tween:
		_tween.kill()
	modulate.a = 1.0
	_tween = create_tween()
	_tween.tween_interval(SHOWN_FOR)
	_tween.tween_property(self, "modulate:a", 0.0, 0.3)
