class_name BrushCursor
extends Node2D

## The brush's outline under the hovering pen, at the size the stroke will
## have on screen, so you see what you are about to draw before you touch.
## Tools without a size show a small crosshair instead. A size that follows
## pressure shows its least too, dashed inside (what a light touch leaves),
## and a shaped tip its silhouette, faint, at its turn.

var at := Vector2.ZERO
var radius := 0.0  # screen px; 0 for the crosshair
var ui_scale := 1.0
var least := 1.0  # the share of the radius a light touch leaves; 1 when pressure does not size it
var tip: Texture2D = null  # a shaped tip's picture, or null for a round one
var turn := 0.0  # the tip's turn, radians
var shape := "outline_cross"  # Settings > Brush cursor: "outline_cross", "outline", "cross" or "dot"


func show_at(p: Vector2, r: float, least_share := 1.0, tip_shape: Texture2D = null, tip_turn := 0.0) -> void:
	at = p
	radius = r
	least = least_share
	tip = tip_shape
	turn = tip_turn
	visible = true
	queue_redraw()


func _draw() -> void:
	var line := 1.2 * ui_scale
	if shape == "dot":
		draw_circle(at, 2.5 * ui_scale, Color(0, 0, 0, 0.75), true, -1.0, true)
		draw_arc(at, 2.5 * ui_scale, 0.0, TAU, 12, Color(1, 1, 1, 0.9), 1.0 * ui_scale, true)
		return
	if radius > 1.5 and shape != "cross":
		if tip and radius > 4.0:
			draw_set_transform(at, turn)
			draw_texture_rect(tip, Rect2(-Vector2(radius, radius), Vector2(radius, radius) * 2.0), false, Color(0, 0, 0, 0.28))
			draw_set_transform(Vector2.ZERO)
		draw_arc(at, radius, 0.0, TAU, 48, Color(0, 0, 0, 0.6), line + 1.0, true)
		draw_arc(at, radius, 0.0, TAU, 48, Color(1, 1, 1, 0.9), line, true)
		var inner := radius * least
		if least < 0.95 and inner > 2.5 and radius - inner > 3.0 * ui_scale:
			var dashes := clampi(roundi(inner * TAU / (6.0 * ui_scale)), 8, 48)
			for k in dashes:
				var a0 := TAU * k / dashes
				draw_arc(at, inner, a0, a0 + TAU * 0.5 / dashes, 4, Color(0, 0, 0, 0.55), line, true)
	if shape == "outline" and radius > 1.5:
		return  # the outline alone; a tiny brush keeps its cross, or nothing would show
	var c := 5.0 * ui_scale
	draw_line(at - Vector2(c, 0), at + Vector2(c, 0), Color(0, 0, 0, 0.7), line, true)
	draw_line(at - Vector2(0, c), at + Vector2(0, c), Color(0, 0, 0, 0.7), line, true)
