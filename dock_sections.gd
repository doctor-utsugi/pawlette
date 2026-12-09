class_name DockSections
extends VBoxContainer

## The folding sections of the right dock: a slim bar each, over its body.
## A section moves by the grip on its bar; a line shows where it will land.

signal reordered(order: Array)
signal folded

## Holds a section's body and takes `reveal` of its height, so that it rolls open.
class Roll extends Container:
	var gap := 0.0
	var reveal := 1.0:
		set(v):
			reveal = v
			update_minimum_size()

	func _init() -> void:
		clip_contents = true

	func open() -> void:
		if is_inside_tree():
			reveal = 0.0
			create_tween().tween_property(self, "reveal", 1.0, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	func _get_minimum_size() -> Vector2:
		var out := Vector2.ZERO
		for c in get_children():
			var part := c as Control
			if part and part.visible:
				out = out.max(part.get_combined_minimum_size() + Vector2(0, gap))
		return Vector2(out.x, out.y * reveal)

	func _notification(what: int) -> void:
		if what != NOTIFICATION_SORT_CHILDREN:
			return
		for c in get_children():
			var part := c as Control
			if part:
				fit_child_in_rect(part, Rect2(0, gap, size.x, maxf(size.y - gap, part.get_combined_minimum_size().y)))


var ui_scale := 1.0
var _bar_height := 30.0
var _sections := {}  # key -> its VBoxContainer
var _heads := {}
var _bodies := {}
var _held := ""  # the key of the section being dragged
var _to := 0  # the place it would go: before the section now at this index
var _from_y := 0.0
var _moved := false
var _mouse := Vector2.ZERO
var _mark: Control  # the landing line and the carried bar, drawn over everything
var external_grip := Callable()  # while sections live in panel frames, their grips move the frames instead


func setup(scale: float, bar_height: float) -> void:
	ui_scale = scale
	_bar_height = bar_height
	add_theme_constant_override("separation", maxi(1, roundi(scale)))
	_mark = Control.new()
	_mark.top_level = true  # neither laid out by this box nor clipped by the dock's scroll
	_mark.z_index = 100
	_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mark.draw.connect(_draw_mark)
	add_child(_mark)


## A new section at the end, `head` on its bar; its body goes in what is returned.
func add(key: String, head: Button) -> VBoxContainer:
	var section := VBoxContainer.new()
	section.set_meta("dock_key", key)
	section.add_theme_constant_override("separation", 0)  # a shut body leaves no gap under its bar (see Roll)
	add_child(section)
	var bar := PanelContainer.new()
	var skin := StyleBoxFlat.new()
	skin.bg_color = UiTheme.bar_color()
	bar.add_theme_stylebox_override("panel", skin)
	section.add_child(bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	bar.add_child(row)
	var pad := StyleBoxEmpty.new()
	pad.content_margin_left = 6.0 * ui_scale
	pad.content_margin_right = 6.0 * ui_scale
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		head.add_theme_stylebox_override(state, pad)
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.custom_minimum_size.y = _bar_height * ui_scale
	row.add_child(head)
	var grip := Control.new()
	grip.custom_minimum_size = Vector2(_bar_height + 4.0, _bar_height) * ui_scale
	grip.mouse_default_cursor_shape = Control.CURSOR_DRAG
	grip.tooltip_text = "Drag to move " + head.text
	grip.set_meta("ui_name", "Dock_grip_" + key)
	grip.set_meta("no_drag_scroll", true)  # a vertical drag here moves the section, not the list
	grip.draw.connect(func() -> void:
		var middle := grip.size * 0.5
		for x: float in [-3.0, 3.0]:
			for y: float in [-5.0, 0.0, 5.0]:
				grip.draw_circle(middle + Vector2(x, y) * ui_scale, 1.5 * ui_scale, UiTheme.DIM, true, -1.0, true))
	grip.gui_input.connect(_on_grip_input.bind(key, grip))
	row.add_child(grip)
	# Lit a little while the pointer is over its bar.
	var lit := UiTheme.bar_color().lightened(0.06 if UiTheme.dark else 0.45)
	for part: Control in [head, grip]:
		part.mouse_entered.connect(func() -> void: skin.bg_color = lit)
		part.mouse_exited.connect(func() -> void: skin.bg_color = UiTheme.bar_color())
	_sections[key] = section
	_heads[key] = head
	return section


## What a section's bar folds away: `head` toggles it when pressed.
func watch(key: String, body: Control) -> void:
	_bodies[key] = body
	var roll := Roll.new()
	roll.gap = 4.0 * ui_scale
	body.add_sibling(roll)
	body.reparent(roll, false)
	var was := [body.visible]
	body.visibility_changed.connect(func() -> void:
		if body.visible != was[0]:
			was[0] = body.visible
			if body.visible:
				roll.open()
		folded.emit())


func folds() -> Dictionary:
	var out := {}
	for key: String in _bodies:
		out[key] = _bodies[key].visible
	return out


func set_folds(wanted: Dictionary) -> void:
	var now := folds()
	for key: String in now:
		if wanted.has(key) and bool(wanted[key]) != now[key]:
			_heads[key].pressed.emit()


func order() -> Array:
	var out := []
	for c in get_children():
		if c.has_meta("dock_key"):
			out.append(c.get_meta("dock_key"))
	return out


## Sections named come first, as listed; any not named keep their order after them.
func apply_order(wanted: Array) -> void:
	var at := 0
	for key in wanted:
		if _sections.has(key):
			move_child(_sections[key], at)
			at += 1
	move_child(_mark, -1)


func _on_grip_input(e: InputEvent, key: String, grip: Control) -> void:
	if external_grip.is_valid() and not _sections[key].get_parent() == self:
		external_grip.call(e, grip, key)
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		grip.accept_event()
		if e.pressed:
			_held = key
			_moved = false
			_mouse = grip.get_global_transform() * e.position
			_from_y = _mouse.y
			_to = order().find(key)
		elif _held != "":
			_drop()
	elif e is InputEventMouseMotion and _held != "":
		grip.accept_event()
		_mouse = grip.get_global_transform() * e.position
		if not _moved and absf(_mouse.y - _from_y) < 6.0 * ui_scale:
			return
		_moved = true
		_sections[_held].modulate.a = 0.35
		var keys := order()
		_to = 0
		for k: String in keys:
			if _sections[k].get_global_rect().get_center().y < _mouse.y:
				_to += 1
		_mark.queue_redraw()


func _drop() -> void:
	var keys := order()
	var from := keys.find(_held)
	var move := _moved and _to != from and _to != from + 1
	_sections[_held].modulate.a = 1.0
	if move:
		keys.remove_at(from)
		keys.insert(_to - 1 if _to > from else _to, _held)
		apply_order(keys)
	_held = ""
	_mark.queue_redraw()
	if move:
		reordered.emit(keys)


func _draw_mark() -> void:
	if _held == "" or not _moved:
		return
	var keys := order()
	var from := keys.find(_held)
	var held: Rect2 = _sections[_held].get_global_rect()
	var corners := [held.position, Vector2(held.end.x, held.position.y), held.end, Vector2(held.position.x, held.end.y)]
	for i in 4:
		_mark.draw_dashed_line(corners[i], corners[(i + 1) % 4], UiTheme.DIM, maxf(1.0, 1.5 * ui_scale), 5.0 * ui_scale)
	if _to != from and _to != from + 1:
		var y: float = _sections[keys[_to]].get_global_rect().position.y if _to < keys.size() else _sections[keys[-1]].get_global_rect().end.y
		var left := held.position.x + 5.0 * ui_scale
		var right := held.end.x - 5.0 * ui_scale
		_mark.draw_line(Vector2(left, y), Vector2(right, y), Color.WHITE, 8.0 * ui_scale)
		_mark.draw_line(Vector2(left, y), Vector2(right, y), UiTheme.ACCENT, 4.0 * ui_scale)
		for x: float in [left, right]:
			_mark.draw_circle(Vector2(x, y), 7.0 * ui_scale, Color.WHITE, true, -1.0, true)
			_mark.draw_circle(Vector2(x, y), 5.0 * ui_scale, UiTheme.ACCENT, true, -1.0, true)
	# The bar being carried, under the pointer.
	var head: Button = _heads[_held]
	var height := _bar_height * ui_scale
	var bar := Rect2(held.position.x + 12.0 * ui_scale, _mouse.y - height * 0.5, held.size.x - 12.0 * ui_scale, height)
	var skin := StyleBoxFlat.new()
	skin.bg_color = UiTheme.DOCK.lightened(0.1 if UiTheme.dark else 0.7)
	skin.border_color = UiTheme.ACCENT
	skin.set_border_width_all(maxi(2, roundi(2.0 * ui_scale)))
	skin.set_corner_radius_all(roundi(6 * ui_scale))
	skin.shadow_color = Color(0, 0, 0, 0.3)
	skin.shadow_size = roundi(10 * ui_scale)
	_mark.draw_style_box(skin, bar)
	var font := head.get_theme_font("font")
	var size := head.get_theme_font_size("font_size")
	var baseline := bar.position.y + (height - font.get_height(size)) * 0.5 + font.get_ascent(size)
	_mark.draw_string(font, Vector2(bar.position.x + 10.0 * ui_scale, baseline), head.text, HORIZONTAL_ALIGNMENT_LEFT, bar.size.x - 20.0 * ui_scale, size, UiTheme.TEXT)
