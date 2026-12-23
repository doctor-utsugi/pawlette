class_name TimesheetPanel
extends Control

## CSP EX's timesheet: the frames down, the animated layers across, each
## cell the cel that layer shows on that frame: a letter for each cel of
## its own (A, B, C... in the order they come), "|" where the cel before
## is held, the letter of an earlier cel where one is shown again. A tap on
## a held or reused cell steps it to the layer's next cel (CSP's cel
## specification); cells of their own stay (changing one would give up its
## drawing).

signal cell_set(layer: Layer, frame: int, cel: int)
signal closed

var main: Node
var _grid: GridContainer
var _scale := 1.0


func open(m: Node, ui_scale: float) -> void:
	main = m
	_scale = ui_scale
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(minf(size.x - 40, 900 * ui_scale), minf(size.y - 80 * ui_scale, 900 * ui_scale))
	panel.add_child(box)
	var title := Label.new()
	title.text = "Timesheet"
	title.theme_type_variation = "Heading"
	box.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.scroll_hint_mode = ScrollContainer.SCROLL_HINT_MODE_ALL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.set_meta("scroll_list", true)
	box.add_child(scroll)
	_grid = GridContainer.new()
	scroll.add_child(_grid)
	var close_b := Button.new()
	close_b.text = "Close"
	close_b.icon = UiTheme.icon("x")
	close_b.focus_mode = Control.FOCUS_NONE
	close_b.set_meta("ui_name", "Timesheet_close")
	close_b.pressed.connect(close)
	box.add_child(close_b)
	fill()
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel, "page")


## The animated layers, top first, as the layer list has them.
func _animated() -> Array:
	var out := []
	for k in range(main.layers.size() - 1, -1, -1):
		var l: Layer = main.layers[k]
		if not l.cels.is_empty():
			out.append(l)
	return out


## Each frame's cel index and its letter, for one layer.
static func letters(layer: Layer) -> Dictionary:
	var out := {}
	var n := 0
	for f in layer.cels.size():
		if layer.cels[f] is Array:
			out[f] = char(65 + n % 26) + ("" if n < 26 else str(n / 26))
			n += 1
	return out


func fill() -> void:
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	var cols := _animated()
	_grid.columns = cols.size() + 1
	if cols.is_empty():
		var none := Label.new()
		none.text = "No animated layers yet: Animate layer on the timeline makes one"
		none.theme_type_variation = "Caption"
		_grid.columns = 1
		_grid.add_child(none)
		return
	var head := Label.new()
	head.text = "Frame"
	head.theme_type_variation = "Caption"
	_grid.add_child(head)
	for l: Layer in cols:
		var h := Label.new()
		h.text = l.title
		h.theme_type_variation = "Caption"
		h.custom_minimum_size.x = 110 * _scale
		h.clip_text = true
		_grid.add_child(h)
	var names := {}
	for l: Layer in cols:
		names[l] = letters(l)
	for f in int(main.anim_frames):
		var num := Label.new()
		num.text = ("▶ " if f == main.anim_frame else "") + str(f + 1)
		_grid.add_child(num)
		for l: Layer in cols:
			var b := Button.new()
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(110, 34) * _scale
			b.set_meta("ui_name", "Sheet_%s_%d" % [l.title.replace(" ", "_"), f + 1])
			var cel = l.cels[f] if f < l.cels.size() else null
			var own: bool = cel is Array
			if own:
				b.text = names[l].get(f, "?")
				b.tooltip_text = "A cel of its own"
			elif cel == null:
				b.text = "|"
				b.tooltip_text = "The cel before, held: tap for another"
			else:
				b.text = "%s" % names[l].get(int(cel), "?")
				b.tooltip_text = "Shows cel %s again: tap for another" % b.text
			if not own:
				Dropdown.mark(b)
				b.pressed.connect(func() -> void:
					var owns: Array = names[l].keys()
					owns.sort()
					var now: int = main._cel_of(l, f)
					var labels := owns.map(func(c: int) -> String: return "Cel %s" % names[l][c])
					PickPanel.of(self, "Cel shown here", owns, labels, now, func(v: int) -> void:
						cell_set.emit(l, f, v)
						fill()))
			_grid.add_child(b)


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(_e: InputEvent) -> void:
	accept_event()
