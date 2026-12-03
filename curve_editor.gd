# Pawlette - (c) 2026 Doctor Utsugi. All rights reserved. See LICENSE.
class_name CurveEditor
extends Control

## A graph that edits a CubicCurve: input across, output up. A press adds a
## point or grabs one, a drag moves it, dragging it off the widget deletes
## it. The middle button resets; a right click or a long press opens a menu
## with the reset and some preset shapes. Works with fingers as with a pen.

signal changed(curve: CubicCurve)

const POINT_AREA := 1e-4  # the least x gap kept between neighbours
const AWAY := 15.0  # px past the widget's edges where a dragged point is deleted
const SHAPES := [
	["Soft (light pressure counts more)", "0,0;0.3,0.6;1,1;"],
	["Hard (press harder)", "0,0;0.6,0.3;1,1;"],
	["S-curve", "0,0;0.3,0.15;0.7,0.85;1,1;"],
	["Flat (no pressure)", "0,1;1,1;"],
]

## The curve shown and edited. Owners may swap it; that is not an edit, so no signal.
var curve: CubicCurve = CubicCurve.new():
	set(c):
		curve = c
		queue_redraw()
var handle := 9.0  # grab radius, px
var default_curve := "0,0;1,1;"
var in_scroll := false  # in a scrolling list: a press on empty space waits to see if it is a tap

var _held := -1  # the grabbed point, -1 none
var _grip := Vector2.ZERO  # grabbed point minus pointer, in curve units: no jump on grabbing
var _press_id := 0
var _press_text := ""  # the curve as the press found it, for a long press to undo
var _press_at := Vector2.ZERO
var _travel := 0.0  # farthest the pointer went from the press, px
var _tap_waiting := false
var _tap_unit := Vector2.ZERO
var _tap_screen := Vector2.ZERO  # canvas position: a list scrolling under a still finger moves the widget, not this
var _removed := false  # the held point was dragged away and taken out
var _removed_point := Vector2.ZERO


func set_curve_text(text: String) -> void:
	curve = CubicCurve.from_string(text)
	changed.emit(curve)


func reset() -> void:
	set_curve_text(default_curve)


func _pad() -> float:
	return 0.55 * handle + 2.0


func _area() -> Rect2:
	var pad := _pad()
	return Rect2(pad, pad, maxf(size.x - 2.0 * pad, 1.0), maxf(size.y - 2.0 * pad, 1.0))


func _to_px(u: Vector2) -> Vector2:
	var a := _area()
	return Vector2(a.position.x + u.x * a.size.x, a.position.y + (1.0 - u.y) * a.size.y)


func _to_unit(px: Vector2) -> Vector2:
	var a := _area()
	return Vector2((px.x - a.position.x) / a.size.x, 1.0 - (px.y - a.position.y) / a.size.y)


## The nearest point within `handle` px, the first one on a tie; -1 if none.
func _point_at(at: Vector2) -> int:
	var best := -1
	var best_dist := handle
	for k in curve.points.size():
		var d := _to_px(curve.points[k]).distance_to(at)
		if d < best_dist or (best < 0 and d == best_dist):
			best = k
			best_dist = d
	return best


func _open_menu() -> void:
	var items: Array = [["Reset to the default", reset], []]
	for shape: Array in SHAPES:
		items.append([shape[0], set_curve_text.bind(shape[1])])
	KnobMenu.open(self, items)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_MIDDLE and e.pressed:
		reset()
		accept_event()
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_RIGHT and e.pressed:
		_open_menu()
		accept_event()
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_press(e.position)
		else:
			_release(e.position)
	elif e is InputEventMouseMotion and _held >= 0:
		_drag(e.position)


func _press(at: Vector2) -> void:
	_press_text = curve.to_string_krita()
	_press_at = at
	_travel = 0.0
	_press_id += 1
	if is_inside_tree():
		# A method callback, not an await: freeing the widget drops it cleanly.
		get_tree().create_timer(0.5).timeout.connect(_on_long_press.bind(_press_id))
	_removed = false
	_tap_waiting = false
	var u := _to_unit(at)
	_held = _point_at(at)
	if _held < 0:
		if in_scroll:
			# Not taken: a swipe from here must still scroll the list.
			_tap_waiting = true
			_tap_unit = u
			_tap_screen = get_global_transform_with_canvas() * at
			return
		_held = curve.add_point(u.clamp(Vector2.ZERO, Vector2.ONE))
	_grip = curve.points[_held] - u
	changed.emit(curve)
	queue_redraw()
	accept_event()


func _release(at: Vector2) -> void:
	_held = -1
	_removed = false
	if _tap_waiting:
		_tap_waiting = false
		if (get_global_transform_with_canvas() * at).distance_to(_tap_screen) < 10.0:
			curve.add_point(_tap_unit.clamp(Vector2.ZERO, Vector2.ONE))
	changed.emit(curve)
	queue_redraw()
	accept_event()


func _drag(at: Vector2) -> void:
	_travel = maxf(_travel, at.distance_to(_press_at))
	var away := at.x < -AWAY or at.x > size.x + AWAY or at.y < -AWAY or at.y > size.y + AWAY
	if _removed:
		if away:
			return
		_held = curve.add_point(_removed_point)
		_removed = false
	var target := _to_unit(at) + _grip
	var n := curve.points.size()
	var lo := 0.0 if _held == 0 else curve.points[_held - 1].x + POINT_AREA
	var hi := 1.0 if _held == n - 1 else curve.points[_held + 1].x - POINT_AREA
	curve.set_point(_held, Vector2(clampf(target.x, lo, hi), clampf(target.y, 0.0, 1.0)))
	if away and n > 2:
		# Taken out but remembered: coming back before the release puts it back.
		_removed_point = curve.points[_held]
		_removed = true
		curve.remove_point(_held)
		_held = mini(_held, curve.points.size() - 1)
	changed.emit(curve)
	queue_redraw()
	accept_event()


## Held still on a point half a second: undo what the press did and open the menu.
func _on_long_press(id: int) -> void:
	if id != _press_id or _held < 0 or _travel > 10.0:
		return
	_held = -1
	_removed = false
	set_curve_text(_press_text)
	_open_menu()


func _draw() -> void:
	var whole := Rect2(Vector2.ZERO, size)
	draw_rect(whole, UiTheme.INSET)
	var a := _area()
	for k in range(1, 4):
		var gx := a.position.x + a.size.x * k / 4.0
		var gy := a.position.y + a.size.y * k / 4.0
		draw_line(Vector2(gx, a.position.y), Vector2(gx, a.end.y), UiTheme.EDGE, 1.0)
		draw_line(Vector2(a.position.x, gy), Vector2(a.end.x, gy), UiTheme.EDGE, 1.0)
	draw_rect(a, UiTheme.EDGE, false, 1.0)
	draw_line(Vector2(a.position.x, a.end.y), Vector2(a.end.x, a.position.y), UiTheme.DIM, 1.0)
	var steps := maxi(2, int(a.size.x / 2.0))
	var line := PackedVector2Array()
	line.resize(steps + 1)
	for i in steps + 1:
		var x := float(i) / steps
		line[i] = _to_px(Vector2(x, clampf(curve.spline_value(x), 0.0, 1.0)))
	draw_polyline(line, UiTheme.ACCENT, 2.0, true)
	var r := 0.55 * handle
	for k in curve.points.size():
		var at := _to_px(curve.points[k])
		# A point dragged away is gone: no neighbour lights up in its place.
		var held := k == _held and not _removed
		draw_circle(at, r, UiTheme.TEXT if held else UiTheme.PANEL, true, -1.0, true)
		draw_arc(at, r, 0.0, TAU, 20, UiTheme.TEXT, 1.5, true)
	draw_rect(whole, UiTheme.EDGE, false, 1.0)
