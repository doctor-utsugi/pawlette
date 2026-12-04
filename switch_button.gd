class_name SwitchButton
extends Button

## An on/off switch: a pill with a knob, filled with the accent while on.
## The button itself is as tall as a finger needs; the pill is centred in it.

var track := Vector2(44, 26)  # px


static func of(on: bool, pill: Vector2) -> SwitchButton:
	var b := SwitchButton.new()
	b.track = pill
	b.toggle_mode = true
	b.button_pressed = on
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(pill.x, maxf(pill.y, pill.x * 0.8))
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	return b


func _draw() -> void:
	var r := Rect2(Vector2(size.x - track.x, (size.y - track.y) * 0.5), track)
	var back := StyleBoxFlat.new()
	back.bg_color = UiTheme.ACCENT if button_pressed else UiTheme.EDGE.darkened(0.06)
	back.set_corner_radius_all(ceili(track.y * 0.5))
	back.corner_detail = 12
	draw_style_box(back, r)
	var pad := track.y * 0.12
	var radius := track.y * 0.5 - pad
	var x := r.end.x - pad - radius if button_pressed else r.position.x + pad + radius
	draw_circle(Vector2(x, r.get_center().y), radius, Color.WHITE, true, -1.0, true)
