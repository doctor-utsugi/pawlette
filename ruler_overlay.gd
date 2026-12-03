class_name RulerOverlay
extends Node2D

## The ruler on the page: faint guides (lines converging on vanishing
## points, parallel lines, circles round a centre, or the mirror line), and
## a handle on each of its points, bright while the Ruler tool is on.

const MAX_FAINT := 8  # unpicked rulers drawn at once
const GUIDE := Color(0.35, 0.55, 0.95, 0.35)
const HANDLE := Color(0.25, 0.5, 1.0)
const GRID := Color(0.35, 0.55, 0.95, 0.55)  # the perspective grid, a little firmer than the guides

var ruler: Ruler  # the one picked: edited, and drawn firm
var rulers: Array = []  # every ruler shown on this layer
var trim := Rect2()  # a comic page's trim line (main), or none
var safe := Rect2()  # and its safe area
var info := ""  # CSP's story information, written above the page
var inner := Rect2()  # CSP's inner border, where panels are laid out
var show_inner := false  # drawn while the Panel tool is in hand
var inner_pinned := false  # and while the inner border's settings are open
var camera := Rect2()  # the animation camera's frame at this frame (main), or none
var camera_key := false  # a key here: drawn solid
var camera_turn := 0.0  # and turned this much (radians) round its middle
var camera_path := PackedVector2Array()  # CSP's camera path: the frame's middle through every frame
var field_guides := false  # CSP's field guides: the frame's twelve-field rings and cross
var guides: Array = []  # main's guides, {"axis", "at"}: drawn across the page and past it
const GUIDE_LINE := Color(0.1, 0.7, 0.85, 0.85)
var page_size := Vector2.ZERO
var editing := false
var ui_scale := 1.0  # screen px per page px, inverted: keeps lines a screen width
var view_rect := Rect2()  # the page area on screen (main), to leave out what is off it


## A dash a screen width long is a few thousand of them round a page seen
## close up: only the part of an edge that is on screen is dashed. Edges
## here are level or upright, so the cut is along one axis; the dashes keep
## their phase, so panning does not make them crawl.
func _dashed_in_view(a: Vector2, b: Vector2, color: Color, width: float, dash: float) -> void:
	if view_rect.size == Vector2.ZERO:
		draw_dashed_line(a, b, color, width, dash)
		return
	var r := view_rect.grow(dash * 2.0)
	var axis := 0 if absf(b.x - a.x) > absf(b.y - a.y) else 1
	var fixed := a[1 - axis]
	if fixed < r.position[1 - axis] or fixed > r.end[1 - axis]:
		return
	var lo := maxf(minf(a[axis], b[axis]), r.position[axis])
	var hi := minf(maxf(a[axis], b[axis]), r.end[axis])
	if hi <= lo:
		return
	var start := minf(a[axis], b[axis])
	lo = start + floorf((lo - start) / (dash * 2.0)) * dash * 2.0  # on the same beat as the whole edge
	var p := a
	var q := a
	p[axis] = lo
	q[axis] = hi
	draw_dashed_line(p, q, color, width, dash)


func _draw() -> void:
	if (show_inner or inner_pinned) and inner.has_area():
		draw_dashed_line(inner.position, Vector2(inner.end.x, inner.position.y), Color(0.1, 0.65, 0.45, 0.8), 1.5 * ui_scale, 10.0 * ui_scale)
		draw_dashed_line(Vector2(inner.end.x, inner.position.y), inner.end, Color(0.1, 0.65, 0.45, 0.8), 1.5 * ui_scale, 10.0 * ui_scale)
		draw_dashed_line(inner.end, Vector2(inner.position.x, inner.end.y), Color(0.1, 0.65, 0.45, 0.8), 1.5 * ui_scale, 10.0 * ui_scale)
		draw_dashed_line(Vector2(inner.position.x, inner.end.y), inner.position, Color(0.1, 0.65, 0.45, 0.8), 1.5 * ui_scale, 10.0 * ui_scale)
	if info != "":
		draw_string(ThemeDB.fallback_font, Vector2(0, -6 * ui_scale), info, HORIZONTAL_ALIGNMENT_LEFT, -1, int(13 * ui_scale), Color(0.35, 0.4, 0.5, 0.9))
	if trim.size != Vector2.ZERO:
		# The bleed shaded, the trim line firm, the safe area dashed.
		var shade := Color(0.2, 0.3, 0.5, 0.08)
		draw_rect(Rect2(0, 0, page_size.x, trim.position.y), shade)
		draw_rect(Rect2(0, trim.end.y, page_size.x, page_size.y - trim.end.y), shade)
		draw_rect(Rect2(0, trim.position.y, trim.position.x, trim.size.y), shade)
		draw_rect(Rect2(trim.end.x, trim.position.y, page_size.x - trim.end.x, trim.size.y), shade)
		draw_rect(trim, Color(0.2, 0.4, 0.9, 0.8), false, 1.5 * ui_scale)
		var c := [safe.position, Vector2(safe.end.x, safe.position.y), safe.end, Vector2(safe.position.x, safe.end.y)]
		for k in 4:
			_dashed_in_view(c[k], c[(k + 1) % 4], Color(0.2, 0.4, 0.9, 0.5), 1.2 * ui_scale, 12.0 * ui_scale)
	if camera.size != Vector2.ZERO:
		var cam_color := Color(0.95, 0.55, 0.1, 0.95 if camera_key else 0.6)
		draw_set_transform(camera.get_center(), camera_turn)
		draw_rect(Rect2(-camera.size * 0.5, camera.size), cam_color, false, (3.0 if camera_key else 1.6) * ui_scale)
		if field_guides:  # fields 1 to 11 in from the frame, its centre cross
			for k in range(1, 12):
				var f := camera.size * (1.0 - k / 12.0)
				draw_rect(Rect2(-f * 0.5, f), Color(cam_color, 0.25), false, 1.0 * ui_scale)
			draw_line(Vector2(-camera.size.x * 0.5, 0), Vector2(camera.size.x * 0.5, 0), Color(cam_color, 0.35), 1.0 * ui_scale)
			draw_line(Vector2(0, -camera.size.y * 0.5), Vector2(0, camera.size.y * 0.5), Color(cam_color, 0.35), 1.0 * ui_scale)
		draw_set_transform(Vector2.ZERO, 0.0)
		if camera_path.size() >= 2:
			draw_polyline(camera_path, Color(0.95, 0.55, 0.1, 0.5), 1.5 * ui_scale, true)
			for p in camera_path:
				draw_circle(p, 2.5 * ui_scale, Color(0.95, 0.55, 0.1, 0.7))
	var span := page_size.length() * 3.0
	for g in guides:
		var a: float = g["at"]
		if g["axis"] == "h":
			draw_line(Vector2(-span, a), Vector2(span, a), GUIDE_LINE, 1.2 * ui_scale, true)
		else:
			draw_line(Vector2(a, -span), Vector2(a, span), GUIDE_LINE, 1.2 * ui_scale, true)
	# The rulers not picked show fainter; only the newest few are drawn, or dozens of them (each a
	# fan of lines) cost the page its frame rate while the pen rests.
	var faint := 0
	for k in range(rulers.size() - 1, -1, -1):
		var r: Ruler = rulers[k]
		if r != ruler and r.shown and faint < MAX_FAINT:
			faint += 1
			modulate_ruler = 0.45
			_draw_ruler(r)
	modulate_ruler = 1.0
	if ruler != null and ruler.shown:
		_draw_ruler(ruler)


var modulate_ruler := 1.0


func _c(c: Color) -> Color:
	return Color(c, c.a * modulate_ruler)


func _draw_ruler(r: Ruler) -> void:
	if r.points.is_empty():
		return
	var page := Rect2(Vector2.ZERO, page_size)
	var line := 1.2 * ui_scale
	var reach := page.size.length()
	match r.kind:
		"perspective":
			if r.fisheye and r.points.size() >= 2 and not r.grid and r.infinite.is_empty():  # arcs through the points, not lines to them
				for k in range(-16, 17):
					var through := page.get_center() + Vector2(0, k * page.size.y / 16.0)
					var circle := r.fisheye_circle(through, (r.points[0] - through).normalized())
					if circle.z > 0.0:
						draw_arc(Vector2(circle.x, circle.y), circle.z, 0.0, TAU, 256, _c(GUIDE), line, true)
				if r.points.size() >= 3:
					for k in range(-16, 17):
						var through := page.get_center() + Vector2(k * page.size.x / 16.0, 0)
						var circle := r.fisheye_circle(through, (r.points[2] - through).normalized())
						if circle.z > 0.0:
							draw_arc(Vector2(circle.x, circle.y), circle.z, 0.0, TAU, 256, _c(GUIDE), line, true)
			if r.fisheye and r.points.size() >= 2 and r.infinite.is_empty():
				var h := r.lens_handle()
				draw_rect(Rect2(h - Vector2(9, 9) * ui_scale, Vector2(18, 18) * ui_scale), _c(HANDLE) if editing else _c(GUIDE), true)
				draw_rect(Rect2(h - Vector2(9, 9) * ui_scale, Vector2(18, 18) * ui_scale), Color.WHITE, false, line)
			for i in r.points.size() if not r.grid and not (r.fisheye and r.infinite.is_empty()) else 0:  # the grid instead of the fan, as CSP shows one or the other
				var vp := r.points[i]
				if r.infinite.has(i):  # parallel lines across the page
					var dir := r.vp_dir(i, vp)
					var across := Vector2(-dir.y, dir.x)
					for k in range(-32, 33):
						var through := page.get_center() + across * k * reach / 64.0
						draw_line(through - dir * reach, through + dir * reach, _c(GUIDE), line, true)
					continue
				# Guides to evenly spaced points round the page's edge.
				for k in 32:
					var t := float(k) / 32.0
					for edge in [Vector2(t * page.size.x, 0), Vector2(t * page.size.x, page.size.y),
							Vector2(0, t * page.size.y), Vector2(page.size.x, t * page.size.y)]:
						draw_line(vp, edge, _c(GUIDE), line, true)
			# The eye level: through the two points, or level through the one.
			var a := r.points[0]
			var b := r.points[1] if r.points.size() >= 2 else a + Vector2(1, 0)
			if r.infinite.has(1):
				b = a + r.vp_dir(1, a)
			elif r.infinite.has(0):
				a = b if r.points.size() >= 2 else a
				b = a + r.vp_dir(0, a)
			var d := (b - a).normalized() * reach * 3.0
			draw_line(a - d, b + d, _c(HANDLE), line * 1.5, true)
			for run in r.grid_lines():
				draw_polyline(run, _c(GRID), line, true)
			if r.grid:
				for h in r.grid_handles():
					draw_rect(Rect2(h - Vector2(9, 9) * ui_scale, Vector2(18, 18) * ui_scale), _c(HANDLE) if editing else _c(GUIDE), true)
					draw_rect(Rect2(h - Vector2(9, 9) * ui_scale, Vector2(18, 18) * ui_scale), Color.WHITE, false, line)
		"parallel":
			var d := (r.points[1] - r.points[0]).normalized()
			var n := Vector2(-d.y, d.x)
			for k in range(-40, 41):
				var at := page.get_center() + n * k * 90.0
				draw_line(at - d * reach, at + d * reach, _c(GUIDE), line, true)
		"linear":
			draw_line(r.points[0], r.points[1], _c(HANDLE), line * 2.0, true)
		"guide":
			var d := (r.points[1] - r.points[0]).normalized() * reach * 2.0
			draw_line(r.points[0] - d, r.points[1] + d, _c(HANDLE), line * 1.5, true)
		"cross":
			var d := (r.points[1] - r.points[0]).normalized()
			var n := Vector2(-d.y, d.x)
			for k in range(-40, 41):
				var at := r.points[0] + n * k * 90.0
				draw_line(at - d * reach, at + d * reach, _c(HANDLE) if k == 0 else _c(GUIDE), line, true)
				at = r.points[0] + d * k * 90.0
				draw_line(at - n * reach, at + n * reach, _c(HANDLE) if k == 0 else _c(GUIDE), line, true)
		"parallel_curve":
			var path := r.path()
			draw_polyline(path.slice(1, path.size() - 1), _c(HANDLE), line * 1.5, true)
			for k in [-3, -2, -1, 1, 2, 3]:  # the same curve moved: the lines strokes further off follow
				var moved := PackedVector2Array()
				for i in range(1, path.size() - 1):
					moved.append(path[i] + Vector2(0, k * 90.0))
				draw_polyline(moved, _c(GUIDE), line, true)
		"radial":
			for k in 48:
				var a := TAU * k / 48.0
				draw_line(r.points[0], r.points[0] + Vector2.from_angle(a) * reach, _c(GUIDE), line, true)
		"radial_curve":
			var c := r.points[0]
			var base := Ruler.curve_through(r.points)
			draw_polyline(base, _c(HANDLE), line * 2.0, true)
			for k in range(1, 24):
				var turned := PackedVector2Array()
				for p in base:
					turned.append(c + (p - c).rotated(TAU * k / 24.0))
				draw_polyline(turned, _c(GUIDE), line, true)
		"multiple_curve":
			var half := r.points.size() / 2
			var a := Ruler.resampled(Ruler.curve_through(r.points.slice(0, half)), 96)
			var b := Ruler.resampled(Ruler.curve_through(r.points.slice(half)), 96)
			for k in range(-4, 9):
				var mid := PackedVector2Array()
				for i in 96:
					mid.append(a[i].lerp(b[i], k / 4.0))
				draw_polyline(mid, _c(HANDLE) if k == 0 or k == 4 else _c(GUIDE), line * (2.0 if k == 0 or k == 4 else 1.0), true)
		"ellipse":
			var radii := (r.points[1] - r.points[0]).abs()
			var round := PackedVector2Array()
			for k in 129:
				round.append(r.points[0] + Vector2(cos(TAU * k / 128.0) * radii.x, sin(TAU * k / 128.0) * radii.y))
			draw_polyline(round, _c(HANDLE), line * 2.0, true)
		"rectangle":
			draw_rect(Rect2(r.points[0], Vector2.ZERO).expand(r.points[1]), _c(HANDLE), false, line * 2.0)
		"concentric":
			for k in range(1, 40):
				draw_arc(r.points[0], k * 90.0, 0.0, TAU, 96, _c(GUIDE), line, true)
		"curve":
			var path := r.path()
			draw_polyline(path.slice(1, path.size() - 1), _c(HANDLE), line * 1.5, true)
			for k in [-3, -2, -1, 1, 2, 3]:  # the parallel curves strokes further off follow
				# Inside a bend tighter than the offset the parallel curve
				# folds on itself; those points are nearer the ruler than
				# the offset, and are left out (no stroke can go there).
				var off := PackedVector2Array()
				for i in range(1, path.size() - 1):
					var t := (path[mini(i + 1, path.size() - 2)] - path[maxi(i - 1, 1)]).normalized()
					var at: Vector2 = path[i] + Vector2(-t.y, t.x) * k * 90.0
					if r._nearest(at)[0].distance_to(at) < absf(k) * 90.0 - 2.0:
						if off.size() > 1:
							draw_polyline(off, _c(GUIDE), line, true)
						off.clear()
						continue
					off.append(at)
				if off.size() > 1:
					draw_polyline(off, _c(GUIDE), line, true)
		"symmetry":
			var axis := (r.points[1] - r.points[0]).angle()
			for k in r.lines:
				var d := Vector2.from_angle(axis + PI * k / r.lines) * reach
				draw_line(r.points[0] - d, r.points[0] + d, _c(HANDLE) if k == 0 else _c(GUIDE), line * (1.5 if k == 0 else 1.0), true)
	for vp in r.points:
		draw_circle(vp, 12.0 * ui_scale, _c(HANDLE) if editing else _c(GUIDE), true, -1.0, true)
		draw_arc(vp, 12.0 * ui_scale, 0.0, TAU, 24, Color.WHITE, line, true)
