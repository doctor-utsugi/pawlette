class_name PoseHandles
extends Node2D

## The current pose layer's joints, as dots the pen can take: the hips
## (which move the figure) larger, the one being dragged bright.

const DOT := Color(0.25, 0.5, 1.0, 0.85)
const HOT := Color(1.0, 0.55, 0.15)
const LEFT := Color(0.25, 0.45, 1.0, 0.85)
const RIGHT := Color(0.95, 0.25, 0.25, 0.85)
const MIDDLE := Color(0.2, 0.75, 0.3, 0.85)

var view: PoseView
var held := ""
var ui_scale := 1.0  # as RulerOverlay: page px per screen px


func _draw() -> void:
	if view == null:
		return
	if view.light_tool:
		_draw_sun(view.sun_gizmo())
		return
	for r: Array in view.ring_handles():  # the rotate rings: X red, Y green, Z blue
		var tint: Color = {"x": RIGHT, "y": MIDDLE, "z": LEFT}[String(r[0]).split(":")[1]]
		draw_polyline(r[1], HOT if held == r[0] else tint, (4.0 if held == r[0] else 2.5) * ui_scale, true)
	for h: Array in view.axis_handles():  # the picked object's axes: X red, Y green, Z blue
		var tint: Color = {"x": RIGHT, "y": MIDDLE, "z": LEFT}[String(h[0]).split(":")[1]]
		draw_line(h[1], h[2], HOT if held == h[0] else tint, 3.0 * ui_scale, true)
		draw_circle(h[2], 8.0 * ui_scale, HOT if held == h[0] else tint)
		draw_arc(h[2], 8.0 * ui_scale, 0.0, TAU, 16, Color.WHITE, 1.5 * ui_scale, true)
	for i in view.prop_count():  # the objects: squares, so they read apart from joints
		var at := view.prop_at(i)
		var r := 9.0 * ui_scale
		draw_rect(Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), HOT if held == "prop:%d" % i else DOT)
		draw_rect(Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), Color.WHITE, false, 1.5 * ui_scale)
	for name: String in view.handle_names():
		var at := view.joint_at(name)
		var big := name == "hips" or name == "bone:mixamorigHips"
		var r := (11.0 if big else 7.0) * ui_scale
		draw_circle(at, r, HOT if name == held else _side_color(name))
		draw_arc(at, r, 0.0, TAU, 20, Color.WHITE, 1.5 * ui_scale, true)


## As PoseForge colours its bone helpers: the left side blue, the right
## red, the middle green (the mannequin's joints keep the one blue).
func _side_color(name: String) -> Color:
	if not name.begins_with("bone:"):
		return DOT
	if name.contains("Left"):
		return LEFT
	if name.contains("Right"):
		return RIGHT
	return MIDDLE


## The light's handle: a faceted gold ball orbiting the figure, its orbit faint behind the figure.
func _draw_sun(g: Dictionary) -> void:
	var gold := HOT if held == "sun" else Color(0.98, 0.72, 0.2)
	for seg: Array in g.ring:
		draw_line(seg[0], seg[1], Color(gold, 0.25 if seg[2] else 0.7), (1.0 if seg[2] else 1.5) * ui_scale, true)
	draw_line(g.at, g.centre, Color(gold, 0.35), 1.0 * ui_scale, true)
	var edge := gold.darkened(0.45)
	for f: Array in g.faces:
		draw_colored_polygon(f[0], gold.darkened(0.35).lerp(Color(1.0, 0.95, 0.7), f[1]))
		var poly: PackedVector2Array = f[0]
		draw_polyline(poly + PackedVector2Array([poly[0]]), edge, 1.0 * ui_scale, true)
