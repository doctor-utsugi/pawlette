class_name CompactArrange
extends Control

## Settings > Compact layout > Arrange on the screen: over the compact interface, each part that
## moves outlined; dragged, it stays where it is let go (interface/compact_spots, as shares of the
## window, so a turned screen keeps it). The eye on a part puts it away; the bar on top brings
## back what is away, puts every part back in its place, and ends. Dragged near an edge, a corner
## or the middle of the window, a part snaps to it, a light line showing where.

signal done

const EYED := {"main": "", "undo": "", "options": "options", "sliders": "sliders", "tools": "", "layers": "layers", "fast": "fast"}
const NAMES := {"main": "Main buttons", "undo": "Undo and redo", "options": "Tool options", "sliders": "Size and opacity",
		"tools": "Tools", "layers": "Layers", "fast": "Fast palette"}
const SNAP := 16.0  # dp: this near an edge, a corner or a middle line, a part snaps to it

var shell: Node  # CompactShell
var main: Node
var ui_scale := 1.0
var _bar: PanelContainer
var _away_row: HBoxContainer
var _eyes := {}  # part -> Button
var _held := ""
var _grab := Vector2.ZERO
var _guides := []  # [x or NAN, y or NAN]: the lines the held part snapped to


func open(compact: Node, canvas: Node, scale: float) -> void:
	shell = compact
	main = canvas
	ui_scale = scale
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_bar = PanelContainer.new()
	var skin := StyleBoxFlat.new()
	skin.bg_color = UiTheme.TEXT
	skin.set_corner_radius_all(roundi(22 * scale))
	skin.content_margin_left = 16 * scale
	skin.content_margin_right = 6 * scale
	skin.content_margin_top = 6 * scale
	skin.content_margin_bottom = 6 * scale
	_bar.add_theme_stylebox_override("panel", skin)
	add_child(_bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(8 * scale))
	_bar.add_child(row)
	var words := Label.new()
	words.text = "Drag a part to move it · the eye puts it away"
	words.add_theme_color_override("font_color", UiTheme.PANEL)
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(words)
	_away_row = HBoxContainer.new()
	_away_row.add_theme_constant_override("separation", roundi(6 * scale))
	row.add_child(_away_row)
	row.add_child(_pill_button("Reset", "Arrange_reset", false, _reset))
	row.add_child(_pill_button("Done", "Arrange_done", true, _finish))
	for part: String in EYED:
		if EYED[part] == "":
			continue
		var eye := Button.new()
		eye.icon = UiTheme.icon("eye-off")
		eye.tooltip_text = "Put away"
		eye.focus_mode = Control.FOCUS_NONE
		eye.custom_minimum_size = Vector2(36, 36) * scale
		eye.set_meta("ui_name", "Arrange_hide_" + part)
		eye.pressed.connect(_put_away.bind(EYED[part]))
		add_child(eye)
		_eyes[part] = eye
	_refresh_away()


func _pill_button(text: String, ui_name: String, strong: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 36) * ui_scale
	b.set_meta("ui_name", ui_name)
	var look := StyleBoxFlat.new()
	look.bg_color = UiTheme.ACCENT if strong else Color(1, 1, 1, 0.14)
	look.set_corner_radius_all(roundi(18 * ui_scale))
	look.content_margin_left = 14 * ui_scale
	look.content_margin_right = 14 * ui_scale
	for state in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(state, look)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.pressed.connect(cb)
	return b


## The node a part is on screen, or null when it is away or not there.
func _node(part: String) -> Control:
	var c: Control = shell.layer_col if part == "layers" else shell.part_node(part)
	return c if c and c.is_visible_in_tree() else null


func _rect(part: String) -> Rect2:
	var c := _node(part)
	return shell.screen_rect(c) if c else Rect2()


func _process(_delta: float) -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size  # over the whole window, whatever the parent
	_bar.reset_size()
	_bar.position = Vector2(roundf((size.x - _bar.size.x) * 0.5), 10 * ui_scale)
	for part: String in _eyes:
		var r := _rect(part)
		var eye: Button = _eyes[part]
		eye.visible = r.has_area()
		eye.position = Vector2(r.end.x - eye.size.x * 0.5, r.position.y - eye.size.y * 0.5) \
				.clamp(Vector2.ZERO, size - eye.size)
	queue_redraw()


func _draw() -> void:
	if _held != "":
		var guide := Color(UiTheme.ACCENT, 0.45)
		if not is_nan(_guides[0]):
			draw_line(Vector2(_guides[0], 0), Vector2(_guides[0], size.y), guide, maxf(1.0, ui_scale))
		if not is_nan(_guides[1]):
			draw_line(Vector2(0, _guides[1]), Vector2(size.x, _guides[1]), guide, maxf(1.0, ui_scale))
	for part: String in NAMES:
		var r := _rect(part)
		if not r.has_area():
			continue
		r = r.grow(4 * ui_scale)
		var line := UiTheme.ACCENT if part == _held or part != "layers" else Color(UiTheme.ACCENT, 0.5)
		var dash := 8.0 * ui_scale
		for edge: Array in [[r.position, Vector2(r.end.x, r.position.y)], [Vector2(r.end.x, r.position.y), r.end],
				[r.end, Vector2(r.position.x, r.end.y)], [Vector2(r.position.x, r.end.y), r.position]]:
			draw_dashed_line(edge[0], edge[1], line, 2.0 * ui_scale, dash)
		if part in shell.MOVABLE:
			var font := get_theme_default_font()
			var px := roundi(12 * ui_scale)
			var w := font.get_string_size(NAMES[part], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 12 * ui_scale
			var tag := Rect2(r.position + Vector2(0, -22 * ui_scale), Vector2(w, 20 * ui_scale))
			if tag.position.y < 0:
				tag.position.y = r.end.y + 2 * ui_scale
			draw_rect(tag, UiTheme.ACCENT)
			draw_string(font, tag.position + Vector2(6 * ui_scale, 15 * ui_scale), NAMES[part], HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color.WHITE)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_held = ""
			for part: String in shell.MOVABLE:
				var r := _rect(part).grow(6 * ui_scale)
				if r.has_point(e.position):
					_held = part
					_grab = e.position - _rect(part).position
					_guides = [NAN, NAN]
					break
		elif _held != "":
			var c := _node(_held)
			if c:
				var at: Vector2 = _rect(_held).position
				var spots: Dictionary = (main.settings.get_value("interface", "compact_spots") as Dictionary).duplicate()
				spots[_held] = [at.x / size.x, at.y / size.y]
				main.settings.set_value("interface", "compact_spots", spots)  # laid out again, kept on screen
				print("PENARRANGE %s %.2f %.2f" % [_held, spots[_held][0], spots[_held][1]])
			_held = ""
		accept_event()
	elif e is InputEventMouseMotion and _held != "":
		var c := _node(_held)
		if c:
			var box := _rect(_held)
			var at: Vector2 = (e.position - _grab).clamp(Vector2.ZERO, (size - box.size).max(Vector2.ZERO))
			var x := _snap(at.x, box.size.x, size.x)
			var y := _snap(at.y, box.size.y, size.y)
			_guides = [x[1], y[1]]
			shell.place_part(c, Vector2(x[0], y[0]))
		accept_event()


## `from`, the start of a part `span` long in a window `whole` long, snapped to the near edge
## (a margin in), the far edge or the middle when it comes within SNAP: [where, the guide's line or NAN].
func _snap(from: float, span: float, whole: float) -> Array:
	var m := 12.0 * ui_scale
	var best := SNAP * ui_scale
	var out := [from, NAN]
	for spot: Array in [[m, 0.0], [whole - m - span, whole], [(whole - span) * 0.5, whole * 0.5]]:
		var d := absf(from - float(spot[0]))
		if d <= best:
			best = d
			out = [float(spot[0]), float(spot[1])]
	return out


## `what` away: "sliders" are both of them.
func _put_away(what: String) -> void:
	var hide: Array = (main.settings.get_value("interface", "compact_hide") as Array).duplicate()
	for p: String in (["size", "opacity"] if what == "sliders" else [what]):
		if not p in hide:
			hide.append(p)
	main.settings.set_value("interface", "compact_hide", hide)
	_refresh_away()


func _refresh_away() -> void:
	for c in _away_row.get_children():
		c.queue_free()
	var hide: Array = main.settings.get_value("interface", "compact_hide")
	var shown := {}
	for p: String in hide:
		var key := "sliders" if p in ["size", "opacity"] else p
		if shown.has(key) or not NAMES.has(key):
			continue
		shown[key] = true
		_away_row.add_child(_pill_button("Show " + NAMES[key].to_lower(), "Arrange_show_" + key, false, _bring_back.bind(key)))


func _bring_back(key: String) -> void:
	var hide: Array = (main.settings.get_value("interface", "compact_hide") as Array).duplicate()
	for p: String in (["size", "opacity"] if key == "sliders" else [key]):
		hide.erase(p)
	main.settings.set_value("interface", "compact_hide", hide)
	_refresh_away.call_deferred()


func _reset() -> void:
	main.settings.set_value("interface", "compact_spots", {})
	main.settings.set_value("interface", "compact_hide", [])
	_refresh_away.call_deferred()


func _finish() -> void:
	done.emit()
	queue_free()
