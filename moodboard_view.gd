class_name MoodboardView
extends Control

## The moodboard on screen, in the canvas's place: an endless board moved and zoomed like the
## canvas, with pictures, notes, palettes and snapshots that are dragged to move and grow from a
## corner handle. It keeps its own undo. Files, menus and the drawing are main's: it asks for them
## through its signals.

signal colour_picked(c: Color)
signal changed
signal board_menu_requested(from: Control)
signal import_menu_requested(from: Control)
signal item_menu_requested(item_id: String, at: Vector2)
signal snapshot_requested
signal key_pressed(e: InputEventKey)  # one nothing on the board took
signal window_requested  # into a window of its own, or back
signal find_requested
signal start_new_requested

const HANDLE := 14.0  # the corner handle's side, dp
const KNOB := 26.0  # how far over a picked thing its turning knob is, dp
const SNAP := deg_to_rad(4.0)  # a turn left this close to upright is set upright, as the page's
const HOLD_MENU := 0.5  # a still press this long opens the item's menu
const MIN_SIDE := 40.0  # the smallest a thing gets, in board units
const MIN_ZOOM := 0.05
const MAX_ZOOM := 8.0
const UNDO_STEPS := 100

var board: Moodboard
var ui_scale := 1.0
var zoom := 1.0
var angle := 0.0  # radians
var lock_turn := false  # two fingers do not turn the board (the page's own lock)
var offset := Vector2.ZERO  # where the board's origin is on screen
var picked := ""  # the picked item's id
var picking := false  # Pick colour on: a tap takes a colour instead of moving
var room := Rect2()  # the part free of the app's floating bars, in the board view's own coordinates
var missing := false  # the drawing's board is not where its link says

var _space: Control  # holds the items; its position and scale are the board's pan and zoom
var _marks: Control  # the picked item's outline and handle, over everything
var _nodes := {}  # item id -> Control
var _textures := {}  # image key -> ImageTexture
var _empty: Control
var _missing_box: Control
var _bar: PanelContainer
var _name: Button
var _status: Label
var _pick_btn: Button
var _window_btn: Button
var _note_edit: TextEdit
var _editing := ""
var _texts: Array[Label] = []  # words on the board, drawn at screen size so zoom never blurs them
var _lifted_from: Variant = null  # the board's offset before a note was lifted over the keyboard

var _undo: Array = []
var _redo: Array = []
var _drag := ""  # "", "move", "size", "turn", "pan"
var _drag_from := Vector2.ZERO
var _drag_start := {}  # the dragged item's box when the drag began
var _drag_moved := false
var _press_at := Vector2.ZERO
var _press_item := ""
var _hold := 0.0
var _touches := {}  # finger id -> point, for two-finger moves
var _pinch_from := {}
var _pinch_item := ""  # the thing two fingers turn; "" when it is the board
var _picked_before := ""  # what was picked before the press going on
var _pressed := false


func build(scale: float) -> void:
	ui_scale = scale
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	_empty = _make_empty()
	add_child(_empty)
	_space = Control.new()
	_space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_space)
	_marks = Control.new()
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.set_anchors_preset(Control.PRESET_FULL_RECT)
	_marks.draw.connect(_draw_marks)
	add_child(_marks)
	_missing_box = _make_missing()
	add_child(_missing_box)
	_bar = _make_bar()
	add_child(_bar)
	resized.connect(_place_fixed)


func _make_empty() -> Control:
	var box := Control.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	var middle := VBoxContainer.new()
	middle.alignment = BoxContainer.ALIGNMENT_CENTER
	middle.set_anchors_preset(Control.PRESET_FULL_RECT)
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle.add_theme_constant_override("separation", roundi(14 * ui_scale))
	box.add_child(middle)
	# The paw pressed into the board, as an engraving: a light edge under it and a dark one over it.
	var engraved := Control.new()
	engraved.custom_minimum_size = Vector2(170, 170) * ui_scale
	engraved.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle.add_child(engraved)
	var tex: Texture2D = load("res://icons/paw_silhouette.svg")
	for layer: Array in [[Vector2(0, 1.5), Color(1, 1, 1, 0.55)], [Vector2(0, -1), Color(0, 0, 0, 0.10)], [Vector2.ZERO, Color(UiTheme.TEXT, 0.07)]]:
		var paw := TextureRect.new()
		paw.texture = tex
		paw.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		paw.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		paw.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		paw.mouse_filter = Control.MOUSE_FILTER_IGNORE
		paw.set_anchors_preset(Control.PRESET_FULL_RECT)
		paw.position = layer[0] * ui_scale
		paw.self_modulate = layer[1]
		engraved.add_child(paw)
	var words := Label.new()
	words.text = "M O O D B O A R D"
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.add_theme_font_size_override("font_size", UiTheme.font_px(20, ui_scale))
	words.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.13))
	words.add_theme_color_override("font_shadow_color", Color(1, 1, 1, 0.5))
	words.add_theme_constant_override("shadow_offset_y", roundi(1.5 * ui_scale))
	words.add_theme_constant_override("shadow_offset_x", 0)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle.add_child(words)
	return box


func _make_missing() -> Control:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.visible = false
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", roundi(12 * ui_scale))
	center.add_child(box)
	var words := Label.new()
	words.text = "This drawing's moodboard is missing"
	words.theme_type_variation = "Heading"
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(words)
	for a: Array in [["Find moodboard...", "search", find_requested, "Mb_find"], ["Start a new one", "file-plus", start_new_requested, "Mb_start_new"]]:
		var b := Button.new()
		b.text = a[0]
		b.icon = UiTheme.icon(a[1])
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(220, 48) * ui_scale
		b.set_meta("ui_name", a[3])
		var sig: Signal = a[2]
		b.pressed.connect(func() -> void: sig.emit())
		box.add_child(b)
	return center


func _make_bar() -> PanelContainer:
	var bar := PanelContainer.new()
	bar.theme_type_variation = "Pill"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(6 * ui_scale))
	bar.add_child(row)
	var name_box := VBoxContainer.new()
	name_box.add_theme_constant_override("separation", 0)
	_name = Button.new()
	_name.flat = true
	_name.focus_mode = Control.FOCUS_NONE
	_name.icon = UiTheme.icon("chevron-down")
	_name.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_name.expand_icon = false
	_name.tooltip_text = "The moodboard's menu"
	_name.set_meta("ui_name", "Mb_menu")
	_name.pressed.connect(func() -> void: board_menu_requested.emit(_name))
	name_box.add_child(_name)
	_status = Label.new()
	_status.theme_type_variation = "Caption"
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var inset := MarginContainer.new()  # lined up with the name's letters, clear of the pill's round end
	inset.add_theme_constant_override("margin_left", roundi(10 * ui_scale))
	inset.add_theme_constant_override("margin_bottom", roundi(4 * ui_scale))
	inset.add_child(_status)
	name_box.add_child(inset)
	row.add_child(name_box)
	var imp := _bar_button(row, "Import", "image-plus", "Mb_import", "Pictures from a file, the clipboard or the materials")
	imp.pressed.connect(func() -> void: import_menu_requested.emit(imp))
	_bar_button(row, "Note", "sticky-note", "Mb_note", "A note to write on").pressed.connect(add_note)
	_bar_button(row, "Snapshot", "camera", "Mb_snapshot", "A picture of the drawing as it is now").pressed.connect(func() -> void: snapshot_requested.emit())
	_bar_button(row, "Tidy up", "layout-grid", "Mb_tidy", "Put everything side by side again").pressed.connect(tidy)
	_pick_btn = _bar_button(row, "Pick colour", "pipette", "Mb_pick", "A tap on a picture takes its colour")
	_pick_btn.toggle_mode = true
	_pick_btn.toggled.connect(func(on: bool) -> void: picking = on)
	_window_btn = _bar_button(row, "", "picture-in-picture-2", "Mb_window", "")
	_window_btn.pressed.connect(func() -> void: window_requested.emit())
	_window_btn.visible = false
	return bar


func _bar_button(row: HBoxContainer, text: String, icon_name: String, ui_name: String, tip: String) -> Button:
	var b := Button.new()
	b.text = text
	b.icon = UiTheme.icon(icon_name)
	b.theme_type_variation = "PillButton"
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(0, 40) * ui_scale
	b.set_meta("ui_name", ui_name)
	b.set_meta("words", text)
	row.add_child(b)
	return b


## The part of the board free of the app's floating bars: the bar sits in it, fitting fills it.
func set_room(r: Rect2) -> void:
	room = r
	_place_fixed()


## Whether the board can have a window of its own, and is in it.
func set_window(possible: bool, apart: bool) -> void:
	_window_btn.visible = possible
	_window_btn.set_meta("words", "Dock" if apart else "Own window")
	_window_btn.tooltip_text = "Back in the canvas's place" if apart else "In a window of its own, beside the canvas"
	_place_fixed.call_deferred()


## The narrowest the board can be with its bar whole.
func least_width() -> float:
	_word_buttons(true)
	var least := _bar.get_combined_minimum_size().x + 28.0 * ui_scale
	_place_fixed()
	return least


## The bar's buttons with their words, or as icons alone (the tooltips still say it).
func _word_buttons(on: bool) -> void:
	for b: Node in _pick_btn.get_parent().get_children():
		if b.has_meta("words"):
			b.text = b.get_meta("words") if on else ""


func _room() -> Rect2:
	return room if room.has_area() else Rect2(Vector2.ZERO, size)


func _place_fixed() -> void:
	if _bar == null:
		return
	var margin := 14.0 * ui_scale
	var r := _room()
	_word_buttons(true)
	if _bar.get_combined_minimum_size().x > r.size.x - margin * 2.0:
		_word_buttons(false)
	_bar.reset_size()
	_bar.position = Vector2(r.position.x + maxf(margin, (r.size.x - _bar.size.x) * 0.5), r.end.y - _bar.size.y - margin)
	_marks.queue_redraw()


func show_name(text: String) -> void:
	_name.text = text
	_place_fixed.call_deferred()  # the bar fits the new name: shrinks for a shorter one


## Fitted when it first shows: a board opened for the first time has no view of its own yet.
func fit_if_new() -> void:
	if board == null or not board.view.has("zoom"):
		fit()


## Shows `mb` (null: the empty board of a drawing that has none yet).
func show_board(mb: Moodboard) -> void:
	finish_note()  # on the board it was typed on, before that board goes
	board = mb
	missing = false
	picked = ""
	_undo.clear()
	_redo.clear()
	_rebuild()
	if board and board.view.has("zoom"):
		zoom = clampf(float(board.view["zoom"]), MIN_ZOOM, MAX_ZOOM)
		offset = Vector2(float(board.view.get("x", 0.0)), float(board.view.get("y", 0.0)))
		angle = float(board.view.get("angle", 0.0))
		_apply_view()
	elif is_visible_in_tree():
		fit()  # not on screen yet: fit_if_new, once it has its size


func show_missing(name: String) -> void:
	board = null
	missing = true
	picked = ""
	_rebuild()
	_name.text = name
	_status.text = "missing"


func set_status(text: String) -> void:
	_status.text = text


## Everything in view, with a margin; the board's corner at the middle when it is empty.
func fit() -> void:
	angle = 0.0
	if board == null or board.items.is_empty():
		zoom = 1.0
		offset = _room().get_center()
		_apply_view()
		return
	var r := board.bounds()
	var free := _room()
	var pad := 24.0 * ui_scale
	if _bar:
		free.size.y -= _bar.size.y + 14.0 * ui_scale  # clear of the bar along the foot
	free = free.grow(-pad)
	zoom = clampf(minf(free.size.x / maxf(r.size.x, 1.0), free.size.y / maxf(r.size.y, 1.0)), MIN_ZOOM, 1.5 * ui_scale)
	offset = free.get_center() - (r.position + r.size * 0.5) * zoom
	_apply_view()


func _apply_view() -> void:
	_space.position = offset
	_space.rotation = angle
	_space.scale = Vector2(zoom, zoom)
	if board:
		board.view = {"zoom": zoom, "x": offset.x, "y": offset.y, "angle": angle}
	for t: Label in _texts:
		if is_instance_valid(t):
			_sharpen(t)
	_marks.queue_redraw()
	queue_redraw()


## Words of a fixed board size: the label holds the size the zoom gives them and is scaled back,
## so the letters are drawn at their size on screen instead of stretched from a small bitmap.
func _board_text(label: Label, px: int, box := Vector2.ZERO) -> void:
	label.set_meta("px", px)
	label.set_meta("box", box)
	_texts.append(label)
	_sharpen(label)


func _sharpen(label: Label) -> void:
	label.add_theme_font_size_override("font_size", maxi(1, roundi(int(label.get_meta("px")) * zoom)))
	label.scale = Vector2.ONE / zoom
	var box: Vector2 = label.get_meta("box")
	if box != Vector2.ZERO:
		label.size = box * zoom


func to_board(p: Vector2) -> Vector2:
	return _on_screen().affine_inverse() * p


func to_screen(b: Vector2) -> Vector2:
	return _on_screen() * b


func _on_screen() -> Transform2D:
	return Transform2D(angle, Vector2(zoom, zoom), 0.0, offset)


## Where screen point `p` is on a thing, from its own corner.
func _on_item(it: Dictionary, p: Vector2) -> Vector2:
	return (_on_screen() * Moodboard.turned(it)).affine_inverse() * p


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UiTheme.INSET)
	# Dots every 20 board units, sparser when far out so they never turn into a grey wash.
	var step := 20.0 * zoom
	while step < 14.0 * ui_scale:
		step *= 2.0
	var dot := Color(UiTheme.EDGE, 0.9)
	var r := maxf(1.0, 1.1 * ui_scale)
	var turn := Transform2D(angle, offset)
	var seen := turn.affine_inverse() * Rect2(Vector2.ZERO, size)
	draw_set_transform_matrix(turn)
	var y := ceilf(seen.position.y / step) * step
	while y < seen.end.y:
		var x := ceilf(seen.position.x / step) * step
		while x < seen.end.x:
			draw_rect(Rect2(Vector2(x, y) - Vector2(r, r) * 0.5, Vector2(r, r)), dot)
			x += step
		y += step
	draw_set_transform_matrix(Transform2D.IDENTITY)


func _rebuild() -> void:
	for n: Node in _space.get_children():
		n.queue_free()
	_nodes.clear()
	_texts.clear()
	var has := board != null and not board.items.is_empty()
	_empty.visible = not has and not missing
	_missing_box.visible = missing
	_bar.visible = not missing
	if board:
		_name.text = board.title if board.title != "" else "New moodboard"
		for it: Dictionary in board.items:
			_add_node(it)
	elif not missing:
		_name.text = "New moodboard"
		_status.text = "nothing on it yet"
	_place_fixed.call_deferred()
	_marks.queue_redraw()


func _texture(key: String) -> Texture2D:
	if _textures.has(key):
		return _textures[key]
	var img := board.shown(key) if board else null
	if img == null:
		return null
	var t := ImageTexture.create_from_image(img)
	_textures[key] = t
	return t


func _add_node(it: Dictionary) -> void:
	var node: Control
	match it["kind"]:
		"picture", "snapshot":
			var pic := TextureRect.new()
			pic.texture = _texture(it.get("file", ""))
			pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pic.stretch_mode = TextureRect.STRETCH_SCALE
			pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			node = pic
			if it["kind"] == "snapshot":
				var when := Label.new()
				when.text = "Snapshot · " + Time.get_datetime_string_from_unix_time(int(it.get("taken", 0)) + _tz(), true).substr(0, 16)
				when.add_theme_color_override("font_color", UiTheme.DIM)
				when.position = Vector2(0, it["h"] + 4)
				when.mouse_filter = Control.MOUSE_FILTER_IGNORE
				pic.add_child(when)
				_board_text(when, 16)
		"note":
			var panel := Panel.new()
			var style := StyleBoxFlat.new()
			style.bg_color = Color(it.get("tint", Moodboard.NOTE_TINTS[0]))
			style.shadow_color = Color(0, 0, 0, 0.18)
			style.shadow_size = 4
			style.shadow_offset = Vector2(0, 1)
			panel.add_theme_stylebox_override("panel", style)
			var words := Label.new()
			words.text = str(it.get("text", ""))
			words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			words.add_theme_color_override("font_color", Color("#3f3a22"))
			words.position = Vector2(14, 12)
			words.clip_text = true
			words.mouse_filter = Control.MOUSE_FILTER_IGNORE
			panel.add_child(words)
			_board_text(words, 22, Vector2(it["w"] - 28, it["h"] - 24))
			node = panel
		"palette":
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 0)
			for c: String in it.get("colours", []):
				var sw := ColorRect.new()
				sw.color = Color(c)
				sw.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
				row.add_child(sw)
			node = row
		_:
			return
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_put(node, it)
	_space.add_child(node)
	_nodes[it["id"]] = node


static func _tz() -> int:
	return int(Time.get_time_zone_from_system().get("bias", 0)) * 60


func _put(node: Control, it: Dictionary) -> void:
	node.position = Vector2(it["x"], it["y"])
	node.size = Vector2(it["w"], it["h"])
	node.pivot_offset = node.size * 0.5
	node.rotation = float(it.get("rot", 0.0))


func _place_node(it: Dictionary) -> void:
	var node: Control = _nodes.get(it["id"])
	if node == null:
		return
	_put(node, it)
	if it["kind"] == "note" and node.get_child_count() > 0:
		var words: Label = node.get_child(0)
		words.set_meta("box", Vector2(it["w"] - 28, it["h"] - 24))
		_sharpen(words)
	elif it["kind"] == "snapshot" and node.get_child_count() > 0:
		(node.get_child(0) as Control).position = Vector2(0, it["h"] + 4)


func _draw_marks() -> void:
	if board == null or picked == "":
		return
	var it := board.item(picked)
	if it.is_empty():
		return
	var r := Rect2(Vector2.ZERO, Vector2(it["w"], it["h"]) * zoom)
	_marks.draw_set_transform(to_screen(Moodboard.turned(it).origin), angle + float(it.get("rot", 0.0)))
	_marks.draw_rect(r.grow(2.0 * ui_scale), UiTheme.ACCENT, false, 2.0 * ui_scale)
	var h := HANDLE * ui_scale
	var top := Vector2(r.size.x * 0.5, 0.0)
	var knob := top - Vector2(0.0, KNOB * ui_scale)
	_marks.draw_line(top, knob, UiTheme.ACCENT, 2.0 * ui_scale)
	for c: Vector2 in [r.end, knob]:
		_marks.draw_circle(c, h * 0.5, Color.WHITE)
		_marks.draw_arc(c, h * 0.5, 0, TAU, 24, UiTheme.ACCENT, 2.0 * ui_scale)
	_marks.draw_set_transform(Vector2.ZERO)


# --- Input ------------------------------------------------------------------------------------

func _item_at(p: Vector2) -> String:
	if board == null:
		return ""
	for i in range(board.items.size() - 1, -1, -1):
		var it: Dictionary = board.items[i]
		if Rect2(0.0, 0.0, it["w"], it["h"]).has_point(_on_item(it, p)):
			return it["id"]
	return ""


## The picked thing's handle under `p`: "size" at its corner, "turn" over it, or "".
func _handle_at(p: Vector2) -> String:
	var it := board.item(picked) if board and picked != "" else {}
	if it.is_empty():
		return ""
	var on := _on_item(it, p) * zoom
	var reach := HANDLE * ui_scale
	if on.distance_to(Vector2(it["w"], it["h"]) * zoom) <= reach:
		return "size"
	return "turn" if on.distance_to(Vector2(it["w"] * zoom * 0.5, -KNOB * ui_scale)) <= reach else ""


func _unhandled_key_input(e: InputEvent) -> void:
	key_pressed.emit(e)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		_mouse_button(e)
		accept_event()
	elif e is InputEventMouseMotion:
		_mouse_motion(e)
		accept_event()
	elif e is InputEventMagnifyGesture:
		_zoom_at(e.position, e.factor)
		accept_event()
	elif e is InputEventPanGesture:
		offset -= e.delta * 8.0 * ui_scale
		_apply_view()
		accept_event()


func _mouse_button(e: InputEventMouseButton) -> void:
	if e.button_index == MOUSE_BUTTON_WHEEL_UP or e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		if e.pressed:
			_zoom_at(e.position, 1.15 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.15)
		return
	if e.button_index == MOUSE_BUTTON_MIDDLE:
		_drag = "pan" if e.pressed else ""
		_drag_from = e.position
		return
	if e.button_index == MOUSE_BUTTON_RIGHT:
		if e.pressed:
			var hit := _item_at(e.position)
			if hit != "":
				_pick(hit)
				item_menu_requested.emit(hit, e.position)
		return
	if e.button_index != MOUSE_BUTTON_LEFT:
		return
	if e.pressed and _touches.size() >= 2:
		return  # a finger's press come late, its gesture already going
	_pressed = e.pressed
	if e.pressed:
		finish_note()
		_picked_before = picked
		_press_at = e.position
		_drag_from = e.position
		_drag_moved = false
		_hold = 0.0
		if Input.is_key_pressed(KEY_SPACE):
			_drag = "pan"
			return
		if picking or e.alt_pressed:
			var c: Variant = colour_at(e.position)
			if c != null:
				colour_picked.emit(c)
			_drag = ""
			return
		var handle := _handle_at(e.position)
		if handle != "":
			_begin_item_drag(picked, handle)
			return
		var hit := _item_at(e.position)
		_press_item = hit
		if hit == "":
			_pick("")
			_drag = "pan"
			return
		_pick(hit)
		_begin_item_drag(hit, "move")
		if e.double_click and board.item(hit)["kind"] == "note":
			_drag = ""
			_begin_note_edit(hit)
	else:
		var was := _drag
		_drag = ""
		_hold = -1.0
		if was in ["move", "size", "turn"]:
			if _drag_moved:
				if was == "turn":
					_settle_item(board.item(picked))
				_changed()
			else:
				_undo.pop_back()  # a tap: nothing changed
				_tap_item(_press_item, e.position)


func _begin_item_drag(item_id: String, how: String) -> void:
	_drag = how
	_drag_start = board.item(item_id).duplicate()
	_push_undo()


func _mouse_motion(e: InputEventMouseMotion) -> void:
	if _drag == "":
		return
	var d := e.position - _drag_from
	if not _drag_moved and e.position.distance_to(_press_at) < 4.0 * ui_scale:
		return
	_drag_moved = true
	_hold = -1.0
	match _drag:
		"pan":
			offset += e.relative
			_apply_view()
		"move":
			var it := board.item(picked)
			d = d.rotated(-angle) / zoom
			it["x"] = _drag_start["x"] + d.x
			it["y"] = _drag_start["y"] + d.y
			_place_node(it)
			_marks.queue_redraw()
		"size":
			var it := board.item(picked)
			d = d.rotated(-angle - float(it.get("rot", 0.0))) / zoom
			var w := maxf(MIN_SIDE, _drag_start["w"] + d.x)
			if it["kind"] in ["picture", "snapshot"]:
				it["w"] = w
				it["h"] = w * _drag_start["h"] / _drag_start["w"]
			else:
				it["w"] = w
				it["h"] = maxf(MIN_SIDE * 0.5, _drag_start["h"] + d.y)
			var slid := Moodboard.turned(_drag_start).origin - Moodboard.turned(it).origin  # its own corner stays put
			it["x"] += slid.x
			it["y"] += slid.y
			_place_node(it)
			_marks.queue_redraw()
		"turn":
			var it := board.item(picked)
			var centre := to_screen(Vector2(_drag_start["x"] + _drag_start["w"] * 0.5, _drag_start["y"] + _drag_start["h"] * 0.5))
			it["rot"] = wrapf(float(_drag_start.get("rot", 0.0)) + (e.position - centre).angle() - (_drag_from - centre).angle(), -PI, PI)
			_place_node(it)
			_marks.queue_redraw()


func _process(delta: float) -> void:
	if _editing != "":
		_lift_note()
	# A still press on a thing opens its menu, as a right click does.
	if _hold < 0.0 or _drag != "move" or _drag_moved:
		return
	_hold += delta
	if _hold >= HOLD_MENU:
		_hold = -1.0
		_drag = ""
		_undo.pop_back()
		item_menu_requested.emit(picked, _press_at)


func _tap_item(item_id: String, at: Vector2) -> void:
	if item_id == "":
		return
	var it := board.item(item_id)
	if it.get("kind", "") == "palette":
		var cols: Array = it.get("colours", [])
		if cols.is_empty():
			return
		var k := clampi(int(_on_item(it, at).x / it["w"] * cols.size()), 0, cols.size() - 1)
		colour_picked.emit(Color(cols[k]))


## Two fingers move, zoom and turn the board, or the thing already picked when they come down over
## it. From Android's own channel (Godot sends no drags during a pinch); one finger is Godot's mouse.
func finger(kind: int, id: int, p: Vector2) -> void:
	p -= global_position
	match kind:
		PenSample.DOWN:
			_touches[id] = p
			if _touches.size() == 2:
				if _drag in ["move", "size", "turn"]:
					_undo_gesture()
				_drag = ""
				_hold = -1.0
				_pinch_from = _touches.duplicate()
				_begin_pinch()
		PenSample.MOVE:
			if not _touches.has(id):
				return
			_touches[id] = p
			if _touches.size() >= 2 and _pinch_from.size() >= 2:
				var ids := _pinch_from.keys()
				if not _touches.has(ids[0]) or not _touches.has(ids[1]):
					return
				var a0: Vector2 = _pinch_from[ids[0]]
				var b0: Vector2 = _pinch_from[ids[1]]
				var a1: Vector2 = _touches[ids[0]]
				var b1: Vector2 = _touches[ids[1]]
				var mid0 := (a0 + b0) * 0.5
				var mid1 := (a1 + b1) * 0.5
				var f := a1.distance_to(b1) / maxf(1.0, a0.distance_to(b0))
				# The turn fades in as the fingers part, as the page's: close together their angle jitters.
				var apart := minf(a0.distance_to(b0), a1.distance_to(b1)) / ui_scale
				var turn := wrapf((b1 - a1).angle() - (b0 - a0).angle(), -PI, PI) * smoothstep(40.0, 70.0, apart)
				_pinch_from = _touches.duplicate()
				if _pinch_item != "":
					_pinch_thing(to_board(mid0), to_board(mid1), f, turn)
					return
				var anchor := to_board(mid0)
				zoom = clampf(zoom * f, MIN_ZOOM, MAX_ZOOM)
				if not lock_turn:
					angle = wrapf(angle + turn, -PI, PI)
				_pin(anchor, mid1)
		_:
			var ended := _pinch_from.has(id)
			var middle := Vector2.ZERO
			for at: Vector2 in _pinch_from.values():
				middle += at / _pinch_from.size()
			_touches.erase(id)
			if ended:
				_pinch_from.clear()
				_end_pinch(middle)


## Two fingers are down: over the thing picked before them they turn it, anywhere else the board,
## which leaves picked what was (the first finger's press picked what it landed on).
func _begin_pinch() -> void:
	_pinch_item = ""
	if board == null:
		return
	var was := _picked_before if _pressed else picked
	var it := board.item(was) if was != "" else {}
	_pick(was if not it.is_empty() else "")
	if it.is_empty() or picking:
		return
	var middle := Vector2.ZERO
	for at: Vector2 in _pinch_from.values():
		middle += at / _pinch_from.size()
	if Rect2(0.0, 0.0, it["w"], it["h"]).grow(20.0 * ui_scale / zoom).has_point(_on_item(it, middle)):
		_pinch_item = was
		_push_undo()


## The picked thing follows two fingers: from `m0` to `m1` on the board, `f` times as big, turned.
func _pinch_thing(m0: Vector2, m1: Vector2, f: float, turn: float) -> void:
	var it := board.item(_pinch_item)
	if it.is_empty():
		return
	var old := Vector2(it["w"], it["h"])
	f = maxf(f, minf(1.0, MIN_SIDE / minf(old.x, old.y)))
	var centre := m1 + (Vector2(it["x"], it["y"]) + old * 0.5 - m0).rotated(turn) * f
	it["w"] = old.x * f
	it["h"] = old.y * f
	it["x"] = centre.x - it["w"] * 0.5
	it["y"] = centre.y - it["h"] * 0.5
	it["rot"] = wrapf(float(it.get("rot", 0.0)) + turn, -PI, PI)
	_place_node(it)
	_marks.queue_redraw()


func _end_pinch(middle: Vector2) -> void:
	if _pinch_item != "":
		_settle_item(board.item(_pinch_item))
		_pinch_item = ""
		_changed()
	elif angle != 0.0 and absf(angle) < SNAP:
		var anchor := to_board(middle)
		angle = 0.0
		_pin(anchor, middle)


## A thing left almost upright, or almost on its side, is set so.
func _settle_item(it: Dictionary) -> void:
	var rot := float(it.get("rot", 0.0))
	var square := snappedf(rot, PI * 0.5)
	if absf(rot - square) < SNAP:
		rot = wrapf(square, -PI, PI)
	if is_zero_approx(rot):
		it.erase("rot")
	elif not it.is_empty():
		it["rot"] = rot


func straighten(item_id: String) -> void:
	_push_undo()
	board.item(item_id).erase("rot")
	_changed()


## The view moved so board point `anchor` shows at screen point `p`.
func _pin(anchor: Vector2, p: Vector2) -> void:
	offset = p - (anchor * zoom).rotated(angle)
	_apply_view()


func _undo_gesture() -> void:
	if _undo.is_empty():
		return
	board.items = _undo.pop_back()
	_rebuild()


func _zoom_at(p: Vector2, f: float) -> void:
	var anchor := to_board(p)
	zoom = clampf(zoom * f, MIN_ZOOM, MAX_ZOOM)
	_pin(anchor, p)


func _pick(item_id: String) -> void:
	picked = item_id
	_marks.queue_redraw()


## The colour on screen under `p` from a picture, a snapshot, a note or a palette; null elsewhere.
func colour_at(p: Vector2) -> Variant:
	var hit := _item_at(p)
	if hit == "":
		return null
	var it := board.item(hit)
	var q := _on_item(it, p) / Vector2(it["w"], it["h"])
	match it["kind"]:
		"picture", "snapshot":
			var img := board.shown(it.get("file", ""))
			if img == null:
				return null
			var px := Vector2i(clampi(int(q.x * img.get_width()), 0, img.get_width() - 1), clampi(int(q.y * img.get_height()), 0, img.get_height() - 1))
			var c := img.get_pixelv(px)
			c.a = 1.0
			return c
		"note":
			return Color(it.get("tint", Moodboard.NOTE_TINTS[0]))
		"palette":
			var cols: Array = it.get("colours", [])
			return Color(cols[clampi(int(q.x * cols.size()), 0, cols.size() - 1)]) if not cols.is_empty() else null
	return null


# --- Notes ------------------------------------------------------------------------------------

func _begin_note_edit(item_id: String) -> void:
	var it := board.item(item_id)
	if _note_edit == null:
		_note_edit = TextEdit.new()
		_note_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		_note_edit.focus_exited.connect(finish_note)
		add_child(_note_edit)
	_editing = item_id
	_note_edit.text = str(it.get("text", ""))
	# Written on the note itself: its colour, its letters at the board's zoom.
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color(it.get("tint", Moodboard.NOTE_TINTS[0]))
	paper.set_content_margin_all(12.0 * zoom)
	paper.border_color = UiTheme.ACCENT
	paper.set_border_width_all(2)
	for state in ["normal", "focus"]:
		_note_edit.add_theme_stylebox_override(state, paper)
	_note_edit.add_theme_color_override("font_color", Color("#3f3a22"))
	_note_edit.add_theme_color_override("caret_color", Color("#3f3a22"))
	_note_edit.add_theme_font_size_override("font_size", maxi(10, roundi(22.0 * zoom)))
	_place_note_edit()
	_note_edit.visible = true
	_note_edit.grab_focus()
	_note_edit.set_caret_line(_note_edit.get_line_count() - 1)
	_note_edit.set_caret_column(_note_edit.get_line(_note_edit.get_line_count() - 1).length())


func _place_note_edit() -> void:
	var it := board.item(_editing)
	if it.is_empty():
		return
	_note_edit.position = to_screen(Moodboard.turned(it).origin)
	_note_edit.rotation = angle + float(it.get("rot", 0.0))
	_note_edit.size = Vector2(maxf(it["w"] * zoom, 160 * ui_scale), maxf(it["h"] * zoom, 110 * ui_scale))


## A note typed in on a tablet: the board slid up until the note clears the on-screen keyboard,
## and slid back when the keyboard goes.
func _lift_note() -> void:
	var kb := 0.0
	if _note_edit and _note_edit.has_focus() and DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		kb = DisplayServer.virtual_keyboard_get_height() / get_viewport().get_final_transform().get_scale().y
	if kb <= 0.0:
		_drop_note()
		return
	var box := _note_edit.get_global_transform() * Rect2(Vector2.ZERO, _note_edit.size)
	var under := box.end.y - (get_viewport_rect().size.y - kb - 12.0 * ui_scale)
	var room := box.position.y - get_global_rect().position.y - 12.0 * ui_scale
	under = minf(under, room)  # a tall note keeps its top line in view
	if under > 1.0:
		if _lifted_from == null:
			_lifted_from = offset
		offset.y -= under
		_apply_view()
		_place_note_edit()


func _drop_note() -> void:
	if _lifted_from == null:
		return
	offset = _lifted_from
	_lifted_from = null
	_apply_view()
	if _editing != "":
		_place_note_edit()


func finish_note() -> void:
	if _note_edit == null or not _note_edit.visible:
		return
	_drop_note()
	_note_edit.visible = false
	var it := board.item(_editing) if board else {}
	_editing = ""
	if it.is_empty() or str(it.get("text", "")) == _note_edit.text:
		return
	_push_undo()
	it["text"] = _note_edit.text
	_rebuild()
	_changed()


func edit_note(item_id: String) -> void:
	_pick(item_id)
	_begin_note_edit(item_id)


func next_tint(item_id: String) -> void:
	var it := board.item(item_id)
	if it.is_empty():
		return
	_push_undo()
	var k: int = Moodboard.NOTE_TINTS.find(it.get("tint", Moodboard.NOTE_TINTS[0]))
	it["tint"] = Moodboard.NOTE_TINTS[(k + 1) % Moodboard.NOTE_TINTS.size()]
	_changed()


## Whether a note is being written in: keys then belong to it, not to the app's shortcuts.
func typing() -> bool:
	return _note_edit != null and _note_edit.visible and _note_edit.has_focus()


# --- Changes ----------------------------------------------------------------------------------

func ensure_board() -> Moodboard:
	if board == null:
		board = Moodboard.new()
		board.title = ""
	return board


func _push_undo() -> void:
	if board == null:
		return
	_undo.append(board.items.duplicate(true))
	if _undo.size() > UNDO_STEPS:
		_undo.pop_front()
	_redo.clear()


func _changed() -> void:
	_rebuild()
	changed.emit()


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


func undo() -> bool:
	finish_note()
	if board == null or _undo.is_empty():
		return false
	_redo.append(board.items.duplicate(true))
	board.items = _undo.pop_back()
	_changed()
	_keep_in_view()
	return true


func redo() -> bool:
	if board == null or _redo.is_empty():
		return false
	_undo.append(board.items.duplicate(true))
	board.items = _redo.pop_back()
	_changed()
	_keep_in_view()
	return true


## After an undo or redo: fitted again only when something left the screen (undoing a tidy
## puts things back where the tidied view no longer shows them); a small step keeps the view.
func _keep_in_view() -> void:
	if board == null or board.items.is_empty():
		return
	var shown := _on_screen() * board.bounds()
	var free := _room()
	if _bar:
		free.size.y -= _bar.size.y
	if not free.grow(1.0).encloses(shown):
		fit()


## Pictures (their files' bytes) put on the board side by side; the last one is picked and shown.
func add_pictures(list: Array) -> int:
	var mb := ensure_board()
	var added := 0
	_push_undo()
	for bytes: PackedByteArray in list:
		var key := mb.add_bytes(bytes)
		var img := mb.shown(key) if key != "" else null
		if img == null:
			continue
		var it := mb.add_item("picture", _fit_side(img).x, _fit_side(img).y, {"file": key})
		picked = it["id"]
		added += 1
	if added == 0:
		_undo.pop_back()
		return 0
	_changed()
	_show_item(picked)
	return added


## A picture with no file of its own (pasted, a material, a snapshot).
func add_picture_image(img: Image, kind := "picture", more := {}) -> void:
	if img == null or img.is_empty():
		return
	var mb := ensure_board()
	_push_undo()
	var key := mb.add_image(img)
	var s := _fit_side(img)
	var extra := {"file": key}
	extra.merge(more)
	var it := mb.add_item(kind, s.x, s.y, extra)
	picked = it["id"]
	_changed()
	_show_item(picked)


## A picture's size when it lands: 320 units on its longer side.
static func _fit_side(img: Image) -> Vector2:
	var k := 320.0 / maxf(1.0, maxf(img.get_width(), img.get_height()))
	return Vector2(img.get_width(), img.get_height()) * k


func add_note() -> void:
	var mb := ensure_board()
	_push_undo()
	var tint: String = Moodboard.NOTE_TINTS[mb.items.filter(func(it: Dictionary) -> bool: return it["kind"] == "note").size() % Moodboard.NOTE_TINTS.size()]
	var it := mb.add_item("note", 240.0, 180.0, {"text": "", "tint": tint})
	picked = it["id"]
	_changed()
	_show_item(picked)
	_begin_note_edit(picked)


func add_palette(colours: PackedColorArray, near := "") -> void:
	if colours.is_empty():
		return
	var mb := ensure_board()
	_push_undo()
	var html: Array = []
	for c in colours:
		html.append("#" + c.to_html(false))
	var it := mb.add_item("palette", 60.0 * colours.size(), 60.0, {"colours": html})
	if near != "":
		var by := mb.item(near)
		if not by.is_empty():
			var over := Moodboard.area(by)
			var below := Rect2(over.position.x, over.end.y + Moodboard.GAP, it["w"], it["h"])
			var free := true
			for other: Dictionary in mb.items:
				if other["id"] != it["id"] and below.grow(Moodboard.GAP * 0.5 - 0.01).intersects(Moodboard.area(other)):
					free = false
					break
			if free:
				it["x"] = below.position.x
				it["y"] = below.position.y
	picked = it["id"]
	_changed()
	_show_item(picked)


func tidy() -> void:
	if board == null or board.items.is_empty():
		return
	_push_undo()
	board.tidy()
	_changed()
	fit()


func remove(item_id: String) -> void:
	_push_undo()
	board.items = board.items.filter(func(it: Dictionary) -> bool: return it["id"] != item_id)
	picked = ""
	_changed()


func to_front(item_id: String, front: bool) -> void:
	var it := board.item(item_id)
	if it.is_empty():
		return
	_push_undo()
	board.items.erase(it)
	if front:
		board.items.append(it)
	else:
		board.items.push_front(it)
	_changed()


## Brings a thing into view when it landed off screen.
func _show_item(item_id: String) -> void:
	var it := board.item(item_id) if board else {}
	if it.is_empty():
		return
	if board.items.size() == 1:
		fit()
		return
	var r := _on_screen() * Moodboard.area(it)
	if not _room().encloses(r):
		fit()  # everything in view again, the new one with it
