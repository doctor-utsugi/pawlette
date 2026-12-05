class_name RadialMenu
extends Control

## Eight commands in a ring under the pen. A tap runs one; holding a slot (or a right click)
## asks to change it; a tap anywhere else closes.

signal chosen(action: String)
signal change_wanted(slot: int)
signal closed

const SLOTS := 8
const RADIUS := 96.0  # dp, from the middle to a slot's middle
const SLOT := 56.0  # dp
const HOLD := 0.6  # s

var _name: Label
var _presses := 0  # tells a hold from the press that came after it


## `entries`: [action, icon name, words] for each slot, clockwise from the top.
func open(at: Vector2, entries: Array, ui_scale: float) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var view := get_viewport_rect().size
	var reach := (RADIUS + SLOT * 0.5 + 8.0) * ui_scale
	var middle := at.clamp(Vector2(reach, reach), view - Vector2(reach, reach))
	for k in mini(entries.size(), SLOTS):
		var entry: Array = entries[k]
		var b := _round(entry[1], SLOT, ui_scale)
		b.position = middle + Vector2.UP.rotated(TAU * k / SLOTS) * RADIUS * ui_scale - b.size * 0.5
		b.tooltip_text = entry[2]
		b.set_meta("ui_name", "Radial_%d" % k)
		b.mouse_entered.connect(func() -> void: _name.text = entry[2])
		b.button_down.connect(_hold.bind(b, k, entry[2]))
		b.pressed.connect(func() -> void:
			_presses += 1
			chosen.emit(entry[0])
			close())
		b.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_RIGHT and e.pressed:
				change_wanted.emit(k)
				close())
	var shut := _round("x", 40.0, ui_scale)
	shut.position = middle - shut.size * 0.5
	shut.set_meta("ui_name", "Radial_close")
	shut.pressed.connect(close)
	_name = Label.new()
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name.clip_text = true
	_name.size = Vector2(2.0 * RADIUS - SLOT, 20.0) * ui_scale
	_name.position = middle + Vector2(-_name.size.x * 0.5, 24.0 * ui_scale)
	add_child(_name)


func close() -> void:
	if is_queued_for_deletion():
		return
	closed.emit()
	queue_free()


func _gui_input(e: InputEvent) -> void:
	accept_event()
	if e is InputEventMouseButton and e.pressed:
		close()


func _hold(b: Button, slot: int, words: String) -> void:
	_name.text = words
	_presses += 1
	var mine := _presses
	await get_tree().create_timer(HOLD).timeout
	if mine == _presses and is_instance_valid(b) and b.button_pressed:
		change_wanted.emit(slot)
		close()


func _round(icon_name: String, side: float, ui_scale: float) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.icon = UiTheme.icon(icon_name)
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.size = Vector2(side, side) * ui_scale
	for state: String in ["normal", "hover", "pressed"]:
		var skin := StyleBoxFlat.new()
		skin.bg_color = UiTheme.ACCENT if state != "normal" else Color(UiTheme.PANEL, 1.0)
		skin.border_color = UiTheme.EDGE
		skin.set_border_width_all(maxi(1, roundi(ui_scale)))
		skin.set_corner_radius_all(roundi(side * 0.5 * ui_scale))
		skin.set_content_margin_all(side * 0.26 * ui_scale)
		b.add_theme_stylebox_override(state, skin)
	b.add_theme_color_override("icon_normal_color", UiTheme.TEXT)
	b.add_theme_color_override("icon_hover_color", Color.WHITE)
	b.add_theme_color_override("icon_pressed_color", Color.WHITE)
	add_child(b)
	b.size = Vector2(side, side) * ui_scale
	return b
