class_name HistoryPanel
extends Control

## The undo history as a list, oldest first: tap any step to go back (or
## A tap goes to just after that step (Start: before any). Stays open to compare steps;
## a tap beside it, the close button or Escape closes it.

signal jump(steps: int)  # negative: undo that many; positive: redo
signal closed

var _history: Callable  # -> [done, undone], the two stacks as they are now
var _scroll: ScrollContainer
var _list: VBoxContainer
var _rows: Array[Button] = []  # row k: the page just after step k (0: before any)
var _ui_scale := 1.0
var _pressed_beside := false


## `beside`: the button it was held open from, on screen; the list hangs under it,
## with nothing dimmed, so the page is seen changing. Empty (from the menu): at the side.
func open(history: Callable, ui_scale: float, beside := Rect2()) -> void:
	_history = history
	_ui_scale = ui_scale
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	var head := HBoxContainer.new()
	column.add_child(head)
	var title := Label.new()
	title.text = "History"
	title.theme_type_variation = "Heading"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close_b := Button.new()
	close_b.icon = UiTheme.icon("x")
	close_b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	close_b.custom_minimum_size = Vector2(40, 40) * ui_scale
	close_b.focus_mode = Control.FOCUS_NONE
	close_b.set_meta("ui_name", "Close_history")
	close_b.pressed.connect(close)
	head.add_child(close_b)
	_scroll = ScrollContainer.new()
	_scroll.scroll_hint_mode = ScrollContainer.SCROLL_HINT_MODE_ALL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_list)
	_fill()

	var hanging := beside.size != Vector2.ZERO
	var gap := 6.0 * ui_scale
	var room := size.y - (beside.end.y + gap * 3.0 if hanging else 80.0 * ui_scale) - 60.0 * ui_scale
	var most := clampf(room, 120.0 * ui_scale, 420.0 * ui_scale)
	var rows := minf(_list.get_combined_minimum_size().y, most)  # as tall as its steps, up to a point
	_scroll.custom_minimum_size = Vector2((250.0 if hanging else 380.0) * ui_scale, maxf(rows, 90.0 * ui_scale))
	await get_tree().process_frame
	panel.reset_size()
	if hanging:
		var look := StyleBoxFlat.new()
		look.bg_color = UiTheme.DOCK
		look.border_color = UiTheme.EDGE
		look.set_border_width_all(maxi(1, roundi(ui_scale)))
		look.set_corner_radius_all(roundi(10 * ui_scale))
		look.set_content_margin_all(8 * ui_scale)
		look.shadow_color = Color(0, 0, 0, 0.25)
		look.shadow_size = roundi(10 * ui_scale)
		panel.add_theme_stylebox_override("panel", look)
		panel.reset_size()
		panel.position = Vector2(clampf(beside.position.x, gap, maxf(gap, size.x - panel.size.x - gap)),
				clampf(beside.end.y + gap * 2.0, gap, maxf(gap, size.y - panel.size.y - gap)))
	else:
		UiTheme.place(self, panel)
	await get_tree().process_frame
	_show_here()


func close() -> void:
	closed.emit()
	queue_free()


## The rows as the history now stands; the same buttons are kept, so the list
## stays where it was scrolled to.
func _fill() -> void:
	var stacks: Array = _history.call()
	var done: Array = stacks[0]
	var undone: Array = stacks[1]
	var n := done.size()
	var total := n + undone.size() + 1
	while _rows.size() < total:
		_rows.append(_row(_rows.size()))
	while _rows.size() > total:
		var gone: Button = _rows.pop_back()
		_list.remove_child(gone)
		gone.queue_free()
	for k in total:
		var b := _rows[k]
		var text := "Start"
		if k > 0:
			var snap: Dictionary = done[k - 1] if k <= n else undone[undone.size() - (k - n)]
			text = "%d. %s" % [k, _label(snap)]
		b.text = text
		b.set_pressed_no_signal(k == n)
		b.modulate.a = 0.5 if k > n else 1.0  # undone: faint until gone back to
		b.set_meta("steps", k - n)


func _row(k: int) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = 38 * _ui_scale
	b.set_meta("ui_name", "History_start" if k == 0 else "History_%d" % k)
	b.pressed.connect(func() -> void:
		var steps: int = b.get_meta("steps")
		if steps != 0:
			jump.emit(steps)
		_fill())
	_list.add_child(b)
	return b


func _show_here() -> void:
	for b in _rows:
		if b.button_pressed:
			_scroll.ensure_control_visible(b)


func _label(snap: Dictionary) -> String:
	var op := String(snap.get("label", "edit"))
	return "Change object" if op == "replace" else op.replace("_", " ").capitalize()  # moved, sized, recoloured...


## On the release, and only of a press seen here: the release of the hold that
## opened the list is not a tap beside it.
func _gui_input(e: InputEvent) -> void:
	accept_event()
	if not (e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT):
		return
	if e.pressed:
		_pressed_beside = true
	elif _pressed_beside:
		close()


func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()
