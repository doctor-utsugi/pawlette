class_name SelectionOverlay
extends Node2D

## Outlines the selection above the ink: the main stroke's centerline,
## control points and bounds, the other selected strokes' centerlines, all
## shifted by the drag offset while they are being moved; and the lasso
## while one is being drawn.

const COLOR := Color(0.2, 0.5, 1.0)

var stroke: Stroke
var others: Array[Stroke] = []
var lasso := PackedVector2Array()
var trail := PackedVector2Array()  # an open path: where a blur or smudge has been
var offset := Vector2.ZERO
var xform := Transform2D.IDENTITY  # a transform being dragged, previewed
var handles := false  # the transform box and its handles, for the Select tool
var controls := PackedVector2Array()  # the selected line's control points, in the Select tool's Points mode
var control_kinds := PackedByteArray()  # each one's kind: 0 an end (square), 1 a corner (diamond), 2 smooth (round)
var control_size := 6.0  # their size, screen px (a setting)
var box := Rect2()  # the selection's bounds, for the handles
var paths: Array = []  # CSP's View > Show vector paths: lines' centres, drawn thin over the page
var tone_areas: Array = []  # CSP's View > Show tone area: [Texture2D, Rect2] of each toned layer's paint
var pivot := Vector2.INF  # CSP's reference point, where the user put it (INF: none; the box's middle shows)
var ui_scale := 1.0


func show_stroke(s: Stroke, drag := Vector2.ZERO) -> void:
	stroke = s
	offset = drag
	queue_redraw()


const REACH := 22.0  # a handle's reach for the pen or a finger, in interface px (main._handle_at)


## How far out from its corner each corner handle sits: on a small box the corners' reach (and
## the middle's reference point) covered what a drag inside it should move.
func corner_push() -> float:
	return maxf(0.0, 2.2 * REACH * ui_scale - minf(box.size.x, box.size.y) * 0.5)


## Where each handle is: four corners, the rotate handle above, the reference point, then the
## middle of each side (top, right, bottom, left), which stretches one way only.
func handle_points() -> PackedVector2Array:
	var d := corner_push()
	var top := Vector2(box.get_center().x, box.position.y - 40.0 * ui_scale - d)
	var mid := box.get_center()
	return PackedVector2Array([box.position - Vector2(d, d), Vector2(box.end.x + d, box.position.y - d), box.end + Vector2(d, d),
		Vector2(box.position.x - d, box.end.y + d), top, mid if pivot == Vector2.INF else pivot,
		Vector2(mid.x, box.position.y - d), Vector2(box.end.x + d, mid.y), Vector2(mid.x, box.end.y + d), Vector2(box.position.x - d, mid.y)])


func show_others(list: Array[Stroke]) -> void:
	others = list
	queue_redraw()


func show_trail(points: PackedVector2Array) -> void:
	trail = points
	queue_redraw()


func show_lasso(points: PackedVector2Array) -> void:
	lasso = points
	queue_redraw()


func _draw() -> void:
	for t: Array in tone_areas:
		draw_texture_rect(t[0], t[1], false, Color(0.25, 0.55, 1.0, 0.45))
	for p: PackedVector2Array in paths:
		draw_polyline(p, Color(0.1, 0.6, 1.0, 0.9), 1.0 * ui_scale, true)
	for k in controls.size():
		var c := controls[k] + offset
		var r := control_size * ui_scale
		var kind := control_kinds[k] if k < control_kinds.size() else 2
		if kind == 2:
			draw_circle(c, r, Color.WHITE, true, -1.0, true)
			draw_circle(c, r, COLOR, false, 1.6 * ui_scale, true)
		else:
			var shape := PackedVector2Array([c + Vector2(-r, -r), c + Vector2(r, -r), c + Vector2(r, r), c + Vector2(-r, r)]) if kind == 0 \
					else PackedVector2Array([c + Vector2(0, -r * 1.3), c + Vector2(r * 1.3, 0), c + Vector2(0, r * 1.3), c + Vector2(-r * 1.3, 0)])
			draw_colored_polygon(shape, Color.WHITE if kind == 1 else COLOR)
			shape.append(shape[0])
			draw_polyline(shape, COLOR, 1.6 * ui_scale, true)
	if trail.size() >= 2:
		draw_polyline(trail, Color(COLOR, 0.6), 6.0 * ui_scale, true)
	if lasso.size() >= 2:
		var loop := lasso.duplicate()
		loop.append(lasso[0])
		draw_polyline(loop, COLOR, 1.5 * ui_scale, true)
	if handles and stroke != null and offset == Vector2.ZERO and xform == Transform2D.IDENTITY:
		var h := handle_points()
		draw_rect(box, COLOR, false, 1.2 * ui_scale)
		draw_line(Vector2(box.get_center().x, box.position.y), h[4], COLOR, 1.2 * ui_scale, true)
		if corner_push() > 0.0:  # the handles set out from a small box: tied to its corners
			for i in 4:
				draw_line([box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)][i], h[i], COLOR, 1.2 * ui_scale, true)
		var side := Vector2(14, 14) * ui_scale
		for i in 4:
			draw_rect(Rect2(h[i] - side * 0.5, side), Color.WHITE)
			draw_rect(Rect2(h[i] - side * 0.5, side), COLOR, false, 1.5 * ui_scale)
		var small := Vector2(11, 11) * ui_scale
		for i in range(6, 10):
			draw_rect(Rect2(h[i] - small * 0.5, small), Color.WHITE)
			draw_rect(Rect2(h[i] - small * 0.5, small), COLOR, false, 1.5 * ui_scale)
		draw_circle(h[4], 8.0 * ui_scale, Color.WHITE, true, -1.0, true)
		draw_arc(h[4], 8.0 * ui_scale, 0.0, TAU, 20, COLOR, 1.5 * ui_scale, true)
		# The reference point: a target, firm once moved off the middle.
		var pr := 9.0 * ui_scale
		draw_arc(h[5], pr, 0.0, TAU, 20, COLOR, (2.2 if pivot != Vector2.INF else 1.2) * ui_scale, true)
		draw_line(h[5] - Vector2(pr * 1.5, 0), h[5] + Vector2(pr * 1.5, 0), COLOR, 1.2 * ui_scale, true)
		draw_line(h[5] - Vector2(0, pr * 1.5), h[5] + Vector2(0, pr * 1.5), COLOR, 1.2 * ui_scale, true)
	for o in others:
		var line := o.points.duplicate()
		for i in line.size():
			line[i] = xform * line[i] + offset
		if line.size() >= 2:
			draw_polyline(line, COLOR, 2.0 * ui_scale, true)
	if stroke == null:
		return
	if stroke is Fill:  # a picture: its outline, as it goes; its two samples are not a line
		var f := stroke as Fill
		var r := Rect2(Vector2.ZERO, Vector2(f.image.get_size()))
		var lay := f.place if f.kept else Transform2D(0.0, f.origin)
		var outline := PackedVector2Array()
		for c: Vector2 in [r.position, Vector2(r.end.x, 0), r.end, Vector2(0, r.end.y), r.position]:
			outline.append(xform * (lay * c) + offset)
		draw_polyline(outline, COLOR, 2.0 * ui_scale, true)
		return
	var pts := stroke.points.duplicate()
	for i in pts.size():
		pts[i] = xform * pts[i] + offset
	if pts.size() >= 2:
		draw_polyline(pts, COLOR, 2.0 * ui_scale, true)
	var every := maxi(1, pts.size() / 40)
	var dot := Vector2(5, 5) * ui_scale
	for i in range(0, pts.size(), every):
		draw_rect(Rect2(pts[i] - dot * 0.5, dot), COLOR)
	var box := stroke.bounds.grow(stroke.width * 0.5 + 6.0 * ui_scale)
	box.position += offset
	draw_rect(box, COLOR, false, 1.5 * ui_scale)
