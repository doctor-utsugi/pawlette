class_name CurvePanel
extends Control

## CSP's keyframe curve editor: how a key glides to the next as a cubic Bézier from (0, 0) to
## (1, 1), its two handles dragged on a graph (time across, travel up), or one of the presets.
## Applied as it is dragged; Cancel puts back what it was.

signal changed(curve: Array)  # [x1, y1, x2, y2]
signal closed

const PRESETS := [["Smooth", [0.42, 0.0, 0.58, 1.0]], ["Even", [0.0, 0.0, 1.0, 1.0]], ["Slow in", [0.42, 0.0, 1.0, 1.0]],
		["Slow out", [0.0, 0.0, 0.58, 1.0]], ["Overshoot", [0.3, 0.0, 0.6, 1.4]]]

var _undo: Callable
var _graph: _Graph


func open(scale: float, curve: Array, undo: Callable) -> void:
	_undo = undo
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # the page beside it stays in view
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 360 * scale
	panel.add_child(box)
	var head := Label.new()
	head.text = "Glide curve"
	head.theme_type_variation = "Heading"
	box.add_child(head)
	_graph = _Graph.new()
	_graph.curve = curve.duplicate()
	_graph.custom_minimum_size = Vector2(340, 300) * scale
	_graph.set_meta("ui_name", "Curve_graph")
	_graph.moved.connect(func() -> void: changed.emit(_graph.curve.duplicate()))
	box.add_child(_graph)
	var presets := GridContainer.new()
	presets.columns = 3
	box.add_child(presets)
	for p: Array in PRESETS:
		var b := Button.new()
		b.text = p[0]
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.set_meta("ui_name", "Curve_" + String(p[0]).replace(" ", "_"))
		b.pressed.connect(func() -> void:
			_graph.curve = p[1].duplicate()
			_graph.queue_redraw()
			changed.emit(_graph.curve.duplicate()))
		presets.add_child(b)
	var row := HBoxContainer.new()
	box.add_child(row)
	for b in [["Done", "check", "Curve_done", close], ["Cancel", "x", "Curve_cancel", func() -> void:
			_undo.call()
			close()]]:
		var btn := Button.new()
		btn.text = b[0]
		btn.icon = UiTheme.icon(b[1])
		btn.focus_mode = Control.FOCUS_NONE
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.set_meta("ui_name", b[2])
		btn.pressed.connect(b[3])
		row.add_child(btn)
	await get_tree().process_frame
	UiTheme.place(self, panel)


## The curve's travel at time t (both 0 to 1); its x solved for t by halving.
static func value_at(curve: Array, t: float) -> float:
	var lo := 0.0
	var hi := 1.0
	var s := t
	for _i in 24:
		s = (lo + hi) * 0.5
		if _bez(curve[0], curve[2], s) < t:
			lo = s
		else:
			hi = s
	return _bez(curve[1], curve[3], s)


static func _bez(a: float, b: float, s: float) -> float:
	var r := 1.0 - s
	return 3.0 * r * r * s * a + 3.0 * r * s * s * b + s * s * s


func close() -> void:
	closed.emit()
	queue_free()


class _Graph extends Control:
	signal moved
	var curve := [0.42, 0.0, 0.58, 1.0]
	var _held := -1

	func _box() -> Rect2:
		var pad := size.y * 0.2  # room above and below for overshoot
		return Rect2(Vector2(12, pad), Vector2(size.x - 24, size.y - pad * 2.0))

	func _to_screen(p: Vector2) -> Vector2:
		var b := _box()
		return Vector2(b.position.x + p.x * b.size.x, b.end.y - p.y * b.size.y)

	func _from_screen(s: Vector2) -> Vector2:
		var b := _box()
		return Vector2(clampf((s.x - b.position.x) / b.size.x, 0.0, 1.0), clampf((b.end.y - s.y) / b.size.y, -0.5, 1.5))

	func _draw() -> void:
		var b := _box()
		draw_rect(Rect2(Vector2.ZERO, size), UiTheme.INSET)
		draw_rect(b, UiTheme.EDGE, false, 1.0)
		for k in range(1, 4):
			draw_line(Vector2(b.position.x + b.size.x * k / 4.0, b.position.y), Vector2(b.position.x + b.size.x * k / 4.0, b.end.y), UiTheme.EDGE)
			draw_line(Vector2(b.position.x, b.position.y + b.size.y * k / 4.0), Vector2(b.end.x, b.position.y + b.size.y * k / 4.0), UiTheme.EDGE)
		var p0 := _to_screen(Vector2.ZERO)
		var p3 := _to_screen(Vector2.ONE)
		var h1 := _to_screen(Vector2(curve[0], curve[1]))
		var h2 := _to_screen(Vector2(curve[2], curve[3]))
		draw_line(p0, h1, UiTheme.ACCENT, 2.0)
		draw_line(p3, h2, UiTheme.ACCENT, 2.0)
		var pts := PackedVector2Array()
		for i in 49:
			var t := i / 48.0
			pts.append(_to_screen(Vector2(t, CurvePanel.value_at(curve, t))))
		draw_polyline(pts, UiTheme.TEXT, 3.0, true)
		for h in [h1, h2]:
			draw_circle(h, 10.0, UiTheme.ACCENT)
			draw_circle(h, 5.0, Color.WHITE)

	func _gui_input(e: InputEvent) -> void:
		if (e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT) or e is InputEventScreenTouch:  # a finger, not only the pen
			if e.pressed:
				var d1: float = e.position.distance_to(_to_screen(Vector2(curve[0], curve[1])))
				var d2: float = e.position.distance_to(_to_screen(Vector2(curve[2], curve[3])))
				_held = 0 if d1 <= d2 else 1
			else:
				_held = -1
			accept_event()
		elif (e is InputEventMouseMotion or e is InputEventScreenDrag) and _held >= 0:
			var p := _from_screen(e.position)
			curve[_held * 2] = p.x
			curve[_held * 2 + 1] = p.y
			queue_redraw()
			moved.emit()
			accept_event()
