class_name Panels
extends Node

## The studio's panel modules: docked beside the tool strip ("strip"), on the far side ("other"),
## or floating. Kept in interface/layout (docs/plans/workspace-panels.md); main lays out the columns.

signal changed

const VERSION := 1
const SECTIONS := ["navigator", "info", "quick", "auto", "size", "materials"]  # the dock sections, each a module
const TITLES := {"tool_settings": "Tool settings", "color": "Colour", "layers": "Layers", "navigator": "Navigator",
		"info": "Information", "quick": "Quick access", "auto": "Auto actions", "size": "Brush size", "materials": "Materials"}
const FILLS := ["tool_settings", "layers"]  # they take what their column has left
const FLOAT_SIZE := Vector2(280, 360)  # dp, a panel floated for the first time

var main: Node
var ui_scale := 1.0
var bar_h := 30.0
var frames := {}  # id -> PanelFrame
var layout := {}
var float_layer: Control
var attached := false
var extra := {}  # id -> {title, node}: modules added after the start (plugin panels)
var _drag := {}
var _mark: Control  # where a dragged panel would land, drawn over everything
var _ghost: PanelContainer


func setup(m: Node, scale: float, bar_height: float) -> void:
	main = m
	ui_scale = scale
	bar_h = bar_height
	float_layer = Control.new()
	float_layer.name = "FloatLayer"
	float_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	float_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	main.add_child(float_layer)
	_mark = Control.new()
	_mark.top_level = true
	_mark.z_index = 100
	_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mark.draw.connect(_draw_mark)
	float_layer.add_child(_mark)
	layout = _checked(main.settings.get_value("interface", "panel_layout"))
	if layout.is_empty():
		layout = default_layout(main.settings)
	for id: String in all_ids():
		_frame(id)


func all_ids() -> Array:
	return ["tool_settings", "color", "layers"] + SECTIONS + extra.keys()


func title_of(id: String) -> String:
	return TITLES.get(id, extra.get(id, {}).get("title", id))


## The arrangement as it looked before panels could move: tool settings over the colours beside
## the strip, the dock's sections in the user's order over the layers on the other side.
static func default_layout(settings: Settings) -> Dictionary:
	var order: Array = settings.get_value("interface", "dock_order")
	var others := []
	for key in order:
		if key in SECTIONS and not key in others:
			others.append(key)
	for key: String in SECTIONS:
		if not key in others:
			others.append(key)
	var folds: Dictionary = settings.get_value("interface", "dock_folds")
	var open := {}
	for key: String in SECTIONS:
		open[key] = bool(folds.get(key, false))
	return {"version": VERSION, "strip": [{"id": "tool_settings"}, {"id": "color"}],
			"other": others.map(func(k: String) -> Dictionary: return {"id": k}) + [{"id": "layers"}],
			"floating": [], "hidden": [], "open": open}


## A layout read from settings or a file: unknown ids are kept (a plugin not installed yet), a
## known module missing from it goes where the default puts it, a duplicate is dropped.
func _checked(d: Variant) -> Dictionary:
	if not d is Dictionary or (d as Dictionary).is_empty() or int(d.get("version", 0)) > VERSION:
		return {}
	var out := {"version": VERSION, "strip": [], "other": [], "floating": [], "hidden": [], "open": {}}
	var seen := {}
	for col: String in ["strip", "other"]:
		for e in d.get(col, []):
			if e is Dictionary and e.get("id", "") is String and not seen.has(e["id"]):
				seen[e["id"]] = true
				out[col].append({"id": e["id"]})
	for e in d.get("floating", []):
		if e is Dictionary and e.get("id", "") is String and not seen.has(e["id"]):
			seen[e["id"]] = true
			out["floating"].append(_float_entry(e))
	for id in d.get("hidden", []):
		if id is String:
			out["hidden"].append(id)
	if d.get("open") is Dictionary:
		for k in d["open"]:
			out["open"][String(k)] = bool(d["open"][k])
	var fallback := default_layout(main.settings)
	for col: String in ["strip", "other"]:
		for e: Dictionary in fallback[col]:
			if not seen.has(e["id"]):
				seen[e["id"]] = true
				out[col].append(e)
	return out


static func _float_entry(e: Dictionary) -> Dictionary:
	var corner: String = e.get("corner", "tl") if e.get("corner", "tl") in ["tl", "tr", "bl", "br"] else "tl"
	var off: Array = e.get("off", [80, 80]) if e.get("off") is Array and e["off"].size() == 2 else [80, 80]
	var sz: Array = e.get("size", [FLOAT_SIZE.x, FLOAT_SIZE.y]) if e.get("size") is Array and e["size"].size() == 2 else [FLOAT_SIZE.x, FLOAT_SIZE.y]
	return {"id": e["id"], "corner": corner, "off": [clampf(float(off[0]), 0, 4000), clampf(float(off[1]), 0, 4000)],
			"size": [clampf(float(sz[0]), 120, 2000), clampf(float(sz[1]), 60, 2000)]}


func save() -> void:
	main.settings.set_value("interface", "panel_layout", layout.duplicate(true))
	changed.emit()


## Puts a whole layout in place (a workspace brought back, a file imported).
func use_layout(d: Dictionary) -> void:
	var good := _checked(d)
	if good.is_empty():
		return
	layout = good
	save()
	if attached:
		_apply_open()
		_place_floats()
	main._layout()


# --- Modules and frames ---------------------------------------------------------------

## The panel a module shows: main's own nodes, a dock section, or one added later.
func node_of(id: String) -> Control:
	match id:
		"tool_settings":
			return main.rail
		"color":
			return main.color_panel
		"layers":
			return main.layer_panel
	if id in SECTIONS:
		return main.dock_sections._sections.get(id)
	return extra.get(id, {}).get("node")


func _frame(id: String) -> PanelFrame:
	if frames.has(id):
		return frames[id]
	var f := PanelFrame.new()
	var section := id in SECTIONS
	var sbar: Control = null
	if section:
		var sec: Control = node_of(id)
		if sec == null:
			return null
		sbar = sec.get_child(0)
	f.setup(id, title_of(id), ui_scale, bar_h, sbar)
	f.visible = false
	main.add_child(f)
	main.move_child(f, float_layer.get_index())  # docked frames under the floating ones
	f.menu_asked.connect(_menu.bind(id))
	f.grip_input.connect(_on_grip.bind(id))
	f.folded.connect(_keep_open.bind(id))
	f.minimum_size_changed.connect(main.queue_layout)  # the materials rewrapped, a section unrolled
	f.wants_changed.connect(main.queue_layout)
	frames[id] = f
	return f


## A module added after the start (a plugin's panel): it floats until moved.
func add_module(id: String, title: String, node: Control) -> void:
	extra[id] = {"title": title, "node": node}
	var f := _frame(id)
	if not _placed(id):
		layout["floating"].append(_float_entry({"id": id, "off": [120, 120]}))
	if attached and f:
		_take(id)
		_apply_open()
		_place_floats()
		main._layout()


func remove_module(id: String) -> void:
	var f: PanelFrame = frames.get(id)
	if f:
		var node := f.release()
		if node:
			node.queue_free()
		f.queue_free()
		frames.erase(id)
	extra.erase(id)
	if attached:
		main._layout()


func _placed(id: String) -> bool:
	return where(id) != ""


## "strip", "other", "floating", or "" for a module the layout does not have.
func where(id: String) -> String:
	for col: String in ["strip", "other"]:
		for e: Dictionary in layout[col]:
			if e["id"] == id:
				return col
	for e: Dictionary in layout["floating"]:
		if e["id"] == id:
			return "floating"
	return ""


func hidden(id: String) -> bool:
	return id in layout["hidden"]


## Into their frames, out of where the compact shell and the start left them.
func attach() -> void:
	if attached:
		return
	attached = true
	for id: String in frames:
		_take(id)
	_apply_open()
	_place_floats()


func _take(id: String) -> void:
	var f: PanelFrame = frames[id]
	var node := node_of(id)
	if node == null:
		return
	if id in ["tool_settings", "color", "layers"]:
		node.add_theme_stylebox_override("panel", StyleBoxEmpty.new())  # the frame is the card now
	if id == "layers":
		main.layers_bar.visible = false  # the frame's own bar says Layers
	if id == "color":
		main.colour_head.visible = false  # and Colour: folded, the frame leaves the two colours
		f._open = not main.color_station.collapsed
		f.on_fold = func(open: bool) -> void: main.fold_colours(not open)
	f.hold(node, not id in ["tool_settings", "color", "layers"])  # those three scroll on their own
	if id in SECTIONS:
		var row: Container = f.bar.get_child(0)
		f.adopt_section_bar(row, f.grip if f.grip else row.get_child(row.get_child_count() - 1))
		f.menu.visible = true


## Back where the compact shell wants them: main's own panels on main, the sections in the layer dock.
func detach() -> void:
	if not attached:
		return
	attached = false
	for id: String in frames:
		var f: PanelFrame = frames[id]
		f.visible = false
		f.show_corner(false, Callable())
		var node := f.release()
		if node == null:
			continue
		if id in ["tool_settings", "color", "layers"]:
			node.remove_theme_stylebox_override("panel")
			main.add_child(node)
			main.move_child(node, f.get_index())
		elif id in SECTIONS:
			f.menu.visible = false  # in the compact layer dock a section keeps only its own bar
			main.dock_sections.add_child(node)
		else:
			f.hold(node)  # a plugin's panel stays in its frame, out of sight
	main.layers_bar.visible = true
	main.colour_head.visible = true
	main.dock_sections.apply_order(layout["other"].map(func(e: Dictionary) -> String: return e["id"]))


func _apply_open() -> void:
	var wanted: Dictionary = layout["open"].duplicate()  # a section opened here rewrites layout["open"] from the screen
	for id: String in wanted:
		var f: PanelFrame = frames.get(id)
		if f == null:
			continue
		var want: bool = wanted[id]
		if id in SECTIONS:
			main.dock_sections.set_folds({id: want})
		else:
			f.set_open(want)


func _keep_open(id: String) -> void:
	layout["open"][id] = frames[id].is_open()
	save()
	main._layout()


## A dock section folded or opened by its own head.
func section_folded() -> void:
	if not attached:
		return
	var now: Dictionary = main.dock_sections.folds()
	for id: String in SECTIONS:
		var sec: Control = node_of(id)
		var shown: Variant = _section_open(sec) if sec else null
		if shown != null:
			now[id] = shown
	for id: String in SECTIONS:
		layout["open"][id] = now.get(id, false)
	save()
	main._layout()


## Null when the section's fold is not a direct child (Materials keeps its own inside it).
func _section_open(sec: Control) -> Variant:
	for c in sec.get_children():
		if c is DockSections.Roll:
			for body in c.get_children():
				return (body as Control).visible
	return null


# --- Placing ------------------------------------------------------------------------------

## The docked modules of a column, in order, that show.
func column(col: String) -> Array:
	var out := []
	for e: Dictionary in layout[col]:
		if frames.has(e["id"]) and not hidden(e["id"]) and node_of(e["id"]) != null:
			out.append(e["id"])
	return out


func floating() -> Array:
	var out := []
	for e: Dictionary in layout["floating"]:
		if frames.has(e["id"]) and not hidden(e["id"]):
			out.append(e["id"])
	return out


## Every frame on screen, docked or floating, for the pen's hit test.
func covers(p: Vector2) -> bool:
	if not attached:
		return false
	for f: PanelFrame in frames.values():
		if f.is_visible_in_tree() and f.get_global_rect().grow(2).has_point(p):
			return true
	return _drag.get("moved", false)


func frames_of(col: String) -> Array:
	return column(col).map(func(id: String) -> PanelFrame: return frames[id])


## The floating frames placed from their corners, inside the window, the layer's z kept.
func _place_floats() -> void:
	var view: Vector2 = main.get_viewport_rect().size
	for e: Dictionary in layout["floating"]:
		var f: PanelFrame = frames.get(e["id"])
		if f == null or node_of(e["id"]) == null:
			continue
		if f.get_parent() != float_layer:
			f.reparent(float_layer, false)
		var want := Vector2(e["size"][0], e["size"][1]) * ui_scale
		var least := f.get_combined_minimum_size()
		var sz := want.max(least).min(view)
		if f.scrolls():  # no taller than what it holds: folded, its bar alone
			sz.y = maxf(least.y, minf(maxf(sz.y, FLOAT_SIZE.y * 0.5 * ui_scale), f.want_height()))
		elif not f.is_open() and e["id"] != "color":
			sz.y = least.y
		var off := Vector2(e["off"][0], e["off"][1]) * ui_scale
		var pos := off
		if e["corner"] in ["tr", "br"]:
			pos.x = view.x - off.x - sz.x
		if e["corner"] in ["bl", "br"]:
			pos.y = view.y - off.y - sz.y
		f.position = pos.clamp(Vector2.ZERO, (view - sz).max(Vector2.ZERO)).round()
		f.size = sz
		f.visible = not hidden(e["id"]) and attached and _floats_shown()
		f.show_corner(f.visible, _on_corner.bind(e["id"]))
	for col: String in ["strip", "other"]:
		for e: Dictionary in layout[col]:
			var f: PanelFrame = frames.get(e["id"])
			if f and f.get_parent() == float_layer:
				f.reparent(main, false)
				main.move_child(f, float_layer.get_index())
				f.show_corner(false, Callable())


func _floats_shown() -> bool:
	return main.settings.get_value("interface", "show_tools") or main.settings.get_value("interface", "show_layers")


## Called by main's layout: the floating frames follow the window and the show/hide of the docks.
func lay_floats() -> void:
	if attached:
		_place_floats()
	for id: String in frames:
		if not attached or (hidden(id) or where(id) == ""):
			frames[id].visible = false


## A floating frame's spot kept from where it is now, from its nearest corner, in dp.
func _keep_float(id: String) -> void:
	var f: PanelFrame = frames[id]
	var view: Vector2 = main.get_viewport_rect().size
	for e: Dictionary in layout["floating"]:
		if e["id"] != id:
			continue
		var right := f.position.x + f.size.x * 0.5 > view.x * 0.5
		var low := f.position.y + f.size.y * 0.5 > view.y * 0.5
		e["corner"] = ("b" if low else "t") + ("r" if right else "l")
		var off := Vector2(view.x - f.position.x - f.size.x if right else f.position.x, view.y - f.position.y - f.size.y if low else f.position.y)
		e["off"] = [roundf(off.x / ui_scale), roundf(off.y / ui_scale)]
		e["size"] = [roundf(f.size.x / ui_scale), roundf(f.size.y / ui_scale)]
	save()


# --- Moving ---------------------------------------------------------------------------------

## Takes `id` out of wherever it is and puts it in `col` ("strip", "other") at `at`, or floating at `spot`.
func move(id: String, col: String, at := -1, spot := Vector2.INF) -> void:
	var was_float := where(id) == "floating"
	for c: String in ["strip", "other"]:
		layout[c] = layout[c].filter(func(e: Dictionary) -> bool: return e["id"] != id)
	var kept: Dictionary = {}
	for e: Dictionary in layout["floating"]:
		if e["id"] == id:
			kept = e
	layout["floating"] = layout["floating"].filter(func(e: Dictionary) -> bool: return e["id"] != id)
	layout["hidden"].erase(id)
	if col == "floating":
		var e := kept if not kept.is_empty() else _float_entry({"id": id})
		if spot != Vector2.INF:
			var f: PanelFrame = frames[id]
			var sz := Vector2(e["size"][0], e["size"][1]) * ui_scale
			if not was_float and f.size.y > 0:
				sz = Vector2(maxf(f.size.x, FLOAT_SIZE.x * ui_scale), FLOAT_SIZE.y * 1.4 * ui_scale)  # room to unfold in
			e["size"] = [roundf(sz.x / ui_scale), roundf(sz.y / ui_scale)]
			e["corner"] = "tl"
			e["off"] = [roundf(maxf(spot.x, 0) / ui_scale), roundf(maxf(spot.y, 0) / ui_scale)]
		layout["floating"].append(e)
	else:
		var list: Array = layout[col]
		if at < 0:  # from the menu: last, but above the layers, which take what is left at the bottom
			at = list.size()
			for i in list.size():
				if list[i]["id"] == "layers":
					at = i
		list.insert(clampi(at, 0, list.size()), {"id": id})
	save()
	_place_floats()
	main._layout()
	main._report_buttons.call_deferred()


func hide_module(id: String) -> void:
	if not id in layout["hidden"]:
		layout["hidden"].append(id)
	save()
	_place_floats()
	main._layout()
	main._report_buttons.call_deferred()


func show_module(id: String) -> void:
	layout["hidden"].erase(id)
	if not _placed(id):
		layout["floating"].append(_float_entry({"id": id}))
	save()
	_place_floats()
	main._layout()


func reset() -> void:
	use_layout(default_layout(main.settings))


func _menu(button: Button, id: String) -> void:
	var items := []
	var now := where(id)
	if now != "floating":
		items.append(["Float over the canvas", func() -> void: move(id, "floating", -1, _float_spot(id))])
	if now != "strip":
		items.append(["Dock beside the tools", func() -> void: move(id, "strip")])
	if now != "other":
		items.append(["Dock on the other side", func() -> void: move(id, "other")])
	items.append(["Hide " + title_of(id), func() -> void: hide_module(id)])
	items.append(["Panels...", func() -> void: main._open_settings("Interface")])
	KnobMenu.open(button, items)


## Where a docked panel floats from its menu: over the canvas, beside the side it left, at its height.
func _float_spot(id: String) -> Vector2:
	var f: PanelFrame = frames[id]
	var page: Rect2 = main.canvas_rect
	var gap := 16.0 * ui_scale
	var wide := maxf(f.size.x, FLOAT_SIZE.x * ui_scale)  # as move() sizes it
	var near_right := f.global_position.x + f.size.x * 0.5 > page.get_center().x
	var x := page.end.x - wide - gap if near_right else page.position.x + gap
	return Vector2(maxf(x, page.position.x), clampf(f.global_position.y, page.position.y + gap, page.end.y - 120.0 * ui_scale))


## A frame's grip: a docked one is carried (a line shows where it lands, or it floats where it is
## let go over the canvas); a floating one moves with the pen, and docks if let go over a column.
func _on_grip(e: InputEvent, grip: Control, id: String) -> void:
	var f: PanelFrame = frames[id]
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		grip.accept_event()
		var at: Vector2 = grip.get_global_mouse_position()
		if e.pressed:
			if main.active:
				return  # a stroke under way: the panels stay put
			_drag = {"id": id, "from": at, "grab": at - f.global_position, "moved": false, "floating": where(id) == "floating"}
		elif _drag.get("id", "") == id:
			_drop(at)
	elif e is InputEventMouseMotion and _drag.get("id", "") == id:
		grip.accept_event()
		var at: Vector2 = grip.get_global_mouse_position()
		if not _drag["moved"] and at.distance_to(_drag["from"]) < 8.0 * ui_scale:
			return
		_drag["moved"] = true
		if _drag["floating"]:
			var view: Vector2 = main.get_viewport_rect().size
			f.position = (at - _drag["grab"]).clamp(Vector2.ZERO, (view - f.size).max(Vector2.ZERO)).round()
		else:
			f.modulate.a = 0.4
		_drag["at"] = at
		_drag["target"] = _target(at)
		_mark.queue_redraw()


## Where a panel let go at `at` lands: [column, index] over a docked column, else ["floating", -1].
func _target(at: Vector2) -> Array:
	for col: String in ["strip", "other"]:
		var r: Rect2 = main.column_rects.get(col, Rect2())
		if r.size.x <= 0 or not r.grow_individual(16 * ui_scale, 0, 16 * ui_scale, 0).has_point(at):
			continue
		var i := 0
		for other: String in column(col):
			if other == _drag.get("id", "") and not _drag.get("floating", false):
				continue
			if frames[other].get_global_rect().get_center().y < at.y:
				i += 1
		return [col, i]
	return ["floating", -1]


func _drop(at: Vector2) -> void:
	var id: String = _drag["id"]
	var f: PanelFrame = frames[id]
	var moved: bool = _drag["moved"]
	var was_float: bool = _drag["floating"]
	var t := _target(at)
	_drag = {}
	_mark.queue_redraw()
	f.modulate.a = 1.0
	if not moved:
		return
	if t[0] == "floating":
		if was_float:
			_keep_float(id)
		else:
			move(id, "floating", -1, at - Vector2(f.size.x * 0.5, 12 * ui_scale))
		return
	_drag = {"id": id}  # for _layout_index: its own place is not counted
	var idx := _layout_index(t[0], t[1])
	_drag = {}
	move(id, t[0], idx)


## A place among the column's shown modules as a place in its layout list (hidden ones keep theirs),
## counted without the module moved: move() takes it out before it puts it back.
func _layout_index(col: String, shown_at: int) -> int:
	var id: String = _drag.get("id", "")
	var shown := column(col).filter(func(x: String) -> bool: return x != id)
	var before: String = shown[shown_at] if shown_at < shown.size() else ""
	var i := 0
	for e: Dictionary in layout[col]:
		if e["id"] == before:
			return i
		if e["id"] != id:
			i += 1
	return i


func _on_corner(e: InputEvent, id: String) -> void:
	var f: PanelFrame = frames[id]
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		f.corner.accept_event()
		if e.pressed:
			_drag = {"resize": id, "from": f.corner.get_global_mouse_position(), "size": f.size}
		elif _drag.get("resize", "") == id:
			_drag = {}
			_keep_float(id)
	elif e is InputEventMouseMotion and _drag.get("resize", "") == id:
		f.corner.accept_event()
		var want: Vector2 = _drag["size"] + f.corner.get_global_mouse_position() - _drag["from"]
		f.size = want.max(f.get_combined_minimum_size()).max(Vector2(120, 60) * ui_scale)
		main._fit_floating(id, f)


func _draw_mark() -> void:
	if not _drag.get("moved", false) or not _drag.has("target"):
		return
	var t: Array = _drag["target"]
	var at: Vector2 = _drag["at"]
	var accent := UiTheme.ACCENT
	if t[0] == "floating":
		if not _drag["floating"]:
			var f: PanelFrame = frames[_drag["id"]]
			var r := Rect2(at - Vector2(f.size.x * 0.5, 12 * ui_scale), Vector2(f.size.x, minf(f.size.y, 200 * ui_scale)))
			_mark.draw_rect(r, Color(accent, 0.15))
			_mark.draw_rect(r, accent, false, 2.0 * ui_scale)
		return
	var col: String = t[0]
	var r: Rect2 = main.column_rects[col]
	var shown := column(col).filter(func(x: String) -> bool: return x != _drag["id"])
	var y := r.position.y
	if t[1] > 0 and t[1] <= shown.size():
		y = frames[shown[t[1] - 1]].get_global_rect().end.y
	_mark.draw_rect(r, Color(accent, 0.08))
	_mark.draw_line(Vector2(r.position.x + 6 * ui_scale, y), Vector2(r.end.x - 6 * ui_scale, y), accent, 4.0 * ui_scale, true)


# --- Files ---------------------------------------------------------------------------------

## The layout and the interface keys that go with it, as a workspace file holds them.
func to_file(interface: Dictionary, keys: Dictionary, modifiers: Dictionary) -> String:
	var d := {"format": "pawlette-workspace", "version": VERSION, "layout": layout.duplicate(true), "interface": interface}
	if not keys.is_empty() or not modifiers.is_empty():
		d["keys"] = keys
		d["modifiers"] = modifiers
	return JSON.stringify(d, "  ")


## A workspace file read: {layout, interface, keys, modifiers}, or {"error": why}.
static func from_file(text: String) -> Dictionary:
	var d: Variant = JSON.parse_string(text)
	if not d is Dictionary or d.get("format", "") != "pawlette-workspace":
		return {"error": "This is not a Pawlette workspace file."}
	if int(d.get("version", 0)) > VERSION:
		return {"error": "This workspace was saved by a newer Pawlette. Update Pawlette to open it."}
	return {"layout": d.get("layout", {}) if d.get("layout") is Dictionary else {},
			"interface": d.get("interface", {}) if d.get("interface") is Dictionary else {},
			"keys": d.get("keys", {}) if d.get("keys") is Dictionary else {},
			"modifiers": d.get("modifiers", {}) if d.get("modifiers") is Dictionary else {}}
