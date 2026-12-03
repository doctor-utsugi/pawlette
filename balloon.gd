class_name Balloon
extends Stroke

## A speech balloon, filled with paper and outlined, in CSP's shapes:
## "ellipse", "rect" (rounded), "flash" (spiky, for a shout), "cloud", and
## "thought" (a cloud whose tail is a trail of little bubbles). The tail is
## straight or bent (`bend`, a share of its length sideways).
## Its geometry is samples, so every edit that maps points (move, scale,
## flip) works on it: the first box's corners, the tail's tip, then the
## corners of each box joined on (CSP joins overlapping balloons into one
## outline) and the tips of more tails (pressure TAIL).

const PAPER := Color(1, 1, 1)
const TAIL := 0.5  # the pressure that marks a sample as another tail's tip
const SHAPES := ["ellipse", "rect", "square", "rough", "flash", "urchin", "cloud", "thought", "free"]

var shape := "ellipse"
var bend := 0.0
var fill := PAPER  # CSP fills a balloon with the sub colour (its alpha: CSP's fill opacity)
var line_on := true  # CSP's line and fill: the outline drawn, the inside filled, or both
var fill_on := true
var tail_width := 0.22  # the tail's root, a share of the balloon's smaller half-size
var tail_round := false  # CSP's rounded tail: bowed sides and a round tip
var tone := 0.0  # CSP's balloon toning: the fill laid over with dots in the line colour, this dense (0: none)
const TONE_LPI := 60.0
var _tone_tex: Texture2D  # the dots over the balloon's box, made once for the size and density they are for
var _tone_key := ""
## CSP's balloon pen: a "free" balloon's outline as drawn, in shares of its
## first box (0..1 both ways), so moving and sizing the box carry it.
var free_outline := PackedVector2Array()


## A balloon drawn by hand (CSP's balloon pen): its outline as the path
## went, its box round it, the tail as the others' until moved.
static func make_free(path: PackedVector2Array, border: float, tail_bend := 0.0) -> Balloon:
	var box := Rect2(path[0], Vector2.ZERO)
	for p in path:
		box = box.expand(p)
	var bl := make(box.position, box.end, border, "free", tail_bend)
	var size := box.size.max(Vector2.ONE)
	for p in path:
		bl.free_outline.append((p - box.position) / size)
	return bl


static func make(a: Vector2, b: Vector2, border: float, of_shape := "ellipse", tail_bend := 0.0) -> Balloon:
	var bl := Balloon.new()
	bl.width = border
	bl.color = Color(0.08, 0.08, 0.1)
	bl.shape = of_shape
	bl.bend = tail_bend
	var box := Rect2(a, Vector2.ZERO).expand(b)
	bl.add_sample(box.position, 1.0)
	bl.add_sample(box.end, 1.0)
	# The tail points down and to the left, past the ellipse, until moved.
	bl.add_sample(box.position + Vector2(box.size.x * 0.25, box.size.y * 1.35), 1.0)
	return bl


func box() -> Rect2:
	return Rect2(points[0], Vector2.ZERO).expand(points[1])


## Every box, the first and those joined on.
func boxes() -> Array[Rect2]:
	var out: Array[Rect2] = [box()]
	var k := 3
	while k < points.size():
		if pressures[k] == TAIL:
			k += 1
			continue
		if k + 1 < points.size():
			out.append(Rect2(points[k], Vector2.ZERO).expand(points[k + 1]))
		k += 2
	return out


## The samples that are tail tips: the first tail's, then any more.
func tails() -> PackedInt32Array:
	var out := PackedInt32Array([2])
	for k in range(3, points.size()):
		if pressures[k] == TAIL:
			out.append(k)
	return out


func with_new_tail(tip: Vector2) -> Balloon:
	var pts := points.duplicate()
	var prs := pressures.duplicate()
	pts.append(tip)
	prs.append(TAIL)
	return with_samples(pts, prs) as Balloon


func without_tail(k: int) -> Balloon:
	var pts := points.duplicate()
	var prs := pressures.duplicate()
	pts.remove_at(k)
	prs.remove_at(k)
	return with_samples(pts, prs) as Balloon


func with_tail(tip: Vector2, k := 2) -> Balloon:
	var pts := points.duplicate()
	pts[k] = tip
	return with_samples(pts, pressures) as Balloon


## This balloon with another's boxes and tails joined on: one outline round both.
func merged_with(other: Balloon) -> Balloon:
	var pts := points.duplicate()
	var prs := pressures.duplicate()
	for r in other.boxes():
		pts.append_array([r.position, r.end])
		prs.append_array([1.0, 1.0])
	for k in other.tails():
		pts.append(other.points[k])
		prs.append(TAIL)
	return with_samples(pts, prs) as Balloon


func drawn_whole() -> bool:
	return true


func blank() -> Stroke:
	var bl := Balloon.new()
	bl.width = width
	bl.color = color
	bl.opacity = opacity
	bl.shape = shape
	bl.bend = bend
	bl.fill = fill
	bl.free_outline = free_outline.duplicate()
	bl.line_on = line_on
	bl.fill_on = fill_on
	bl.tail_width = tail_width
	bl.tail_round = tail_round
	bl.tone = tone
	return bl


## A box's outline in the balloon's shape, round its centre.
func _body(b: Rect2) -> PackedVector2Array:
	var c := b.get_center()
	var r := b.size * 0.5
	var out := PackedVector2Array()
	match shape:
		"free":
			for q in free_outline:
				out.append(b.position + q * b.size)
			if out.size() < 3:
				return _body_ellipse(b)
		"square":  # CSP 5.0's box balloon with square corners
			out = PackedVector2Array([b.position, Vector2(b.end.x, b.position.y), b.end, Vector2(b.position.x, b.end.y)])
			for k in range(3, -1, -1):  # each side in a few steps: a tail joins it as cleanly as a curve's
				var p0 := out[k]
				var p1 := out[(k + 1) % 4]
				for i in range(7, 0, -1):
					out.insert(k + 1, p0.lerp(p1, i / 8.0))
		"rough":  # CSP 5.1's rough rounded balloon: a rounded box drawn by an unsteady hand
			var round := minf(r.x, r.y) * 0.3
			var inner := b.grow(-round)
			var seed := b.size.x * 0.0173 + b.size.y * 0.0311  # the same wobble each redraw for this box
			for q in 4:
				var corner: Vector2 = [inner.end, Vector2(inner.position.x, inner.end.y), inner.position, Vector2(inner.end.x, inner.position.y)][q]
				for i in 9:
					var a := PI * 0.5 * (q + i / 8.0)
					out.append(corner + Vector2(cos(a), sin(a)) * round)
			var wobbly := PackedVector2Array()
			var n := out.size()
			var along := 0.0  # by the length gone round, so the corners wobble as the sides do
			for i in n:
				var p := out[i]
				var nxt := out[(i + 1) % n]
				var steps := maxi(1, ceili(p.distance_to(nxt) / 8.0))
				for j in steps:
					var q := p.lerp(nxt, float(j) / steps)
					var amp := minf(r.x, r.y) * 0.02 * (sin(along * 0.035 + seed) + 0.5 * sin(along * 0.09 + seed * 3.0))
					wobbly.append(q + (q - c).normalized() * amp)
					along += p.distance_to(nxt) / steps
			out = wobbly
		"rect":
			var round := minf(r.x, r.y) * 0.35
			var inner := b.grow(-round)
			for q in 4:
				var corner: Vector2 = [inner.end, Vector2(inner.position.x, inner.end.y), inner.position, Vector2(inner.end.x, inner.position.y)][q]
				for i in 9:
					var a := PI * 0.5 * (q + i / 8.0)
					out.append(corner + Vector2(cos(a), sin(a)) * round)
		"flash":
			# Spikes out from an ellipse, unevenly (the same each redraw).
			var n := clampi(roundi((r.x + r.y) / 18.0), 14, 40) * 2
			for i in n:
				var a := TAU * i / n
				var k := 1.0 if i % 2 == 0 else 0.72 + 0.08 * sin(i * 12.9898)
				if i % 2 == 0:
					k += 0.12 * sin(i * 78.233)
				out.append(c + Vector2(cos(a) * r.x, sin(a) * r.y) * k)
		"urchin":
			# CSP's sea urchin flash: many long thin spikes from a small core, unevenly.
			var n := clampi(roundi((r.x + r.y) / 10.0), 28, 80) * 2
			for i in n:
				var a := TAU * i / n
				var k := 1.0 + 0.1 * sin(i * 78.233) if i % 2 == 0 else 0.5 + 0.06 * sin(i * 12.9898)
				out.append(c + Vector2(cos(a) * r.x, sin(a) * r.y) * k)
		"cloud", "thought":
			# Round bumps along an ellipse a little inside the box.
			# Each bump a half circle's profile, so they read as round puffs.
			var n := clampi(roundi((r.x + r.y) / 45.0), 8, 16)
			var bump := minf(r.x, r.y) * 0.12
			for i in n:
				for j in 12:
					var u := j / 12.0
					var a := TAU * (i + u) / n
					var dir := Vector2(cos(a), sin(a))
					out.append(c + Vector2(dir.x * (r.x - bump), dir.y * (r.y - bump)) + dir * bump * sqrt(maxf(1.0 - pow(2.0 * u - 1.0, 2.0), 0.0)))
		_:
			out = _body_ellipse(b)
	return out


func _body_ellipse(b: Rect2) -> PackedVector2Array:
	var out := PackedVector2Array()
	var c := b.get_center()
	var r := b.size * 0.5
	for i in 64:
		out.append(c + Vector2(cos(TAU * i / 64.0) * r.x, sin(TAU * i / 64.0) * r.y))
	return out


## The box a tail comes out of: the one whose centre is nearest its tip.
func _box_for(tip: Vector2) -> Rect2:
	var best := box()
	for r in boxes():
		if r.get_center().distance_to(tip) < best.get_center().distance_to(tip):
			best = r
	return best


## A tail as a wedge from its box's centre to the tip, its sides bowed by `bend`.
func _tail(tip: Vector2) -> PackedVector2Array:
	var b := _box_for(tip)
	var c := b.get_center()
	var r := b.size * 0.5
	var towards := (tip - c).normalized()
	var normal := Vector2(-towards.y, towards.x)
	var side := normal * minf(r.x, r.y) * tail_width
	if tail_round:
		return _round_tail(c, tip, side, normal)
	if absf(bend) < 0.01:
		return PackedVector2Array([c + side, tip, c - side])
	var push := normal * bend * c.distance_to(tip)
	var out := PackedVector2Array()
	for edge in [side, -side]:
		var from: Vector2 = c + edge
		var mid := (from + tip) * 0.5 + push
		var run := PackedVector2Array()
		for i in 13:
			var t := i / 12.0
			run.append(from.lerp(mid, t).lerp(mid.lerp(tip, t), t))
		if edge == -side:
			run.reverse()
		out.append_array(run)
	return out


## CSP's rounded tail: sides bowing out (and along the bend) to a small round tip.
func _round_tail(c: Vector2, tip: Vector2, side: Vector2, normal: Vector2) -> PackedVector2Array:
	var push := normal * bend * c.distance_to(tip)
	var towards := (tip - c).normalized()
	var radius := side.length() * 0.18
	var end := tip - towards * radius
	var out := PackedVector2Array()
	for sgn in [1.0, -1.0]:
		var from: Vector2 = c + side * sgn
		var to: Vector2 = end + normal * radius * sgn
		var mid: Vector2 = (from + to) * 0.5 + push + normal * sgn * side.length() * 0.35
		var run := PackedVector2Array()
		for i in 13:
			var t := i / 12.0
			run.append(from.lerp(mid, t).lerp(mid.lerp(to, t), t))
		if sgn < 0.0:
			run.reverse()
			var cap := PackedVector2Array()
			for i in range(1, 8):
				var a := towards.angle() + PI * 0.5 - PI * i / 8.0
				cap.append(end + Vector2.from_angle(a) * radius)
			out.append_array(cap)
		out.append_array(run)
	return out


## The little bubbles of a thought balloon's tail, from its edge to the tip.
func _bubbles(tip: Vector2) -> Array[PackedVector2Array]:
	var b := _box_for(tip)
	var c := b.get_center()
	var r := b.size * 0.5
	var out: Array[PackedVector2Array] = []
	if b.has_point(tip):
		return out
	var d := (tip - c).normalized()
	var edge := c + d * (r.x * r.y / maxf(Vector2(r.y * d.x, r.x * d.y).length(), 0.001))
	var size := minf(r.x, r.y)
	for k in 3:
		var t: float = [0.2, 0.55, 0.88][k]
		var radius: float = size * [0.16, 0.11, 0.07][k]
		var at := edge.lerp(tip, t)
		var dot := PackedVector2Array()
		for i in 24:
			dot.append(at + Vector2.from_angle(TAU * i / 24.0) * radius * Vector2(1.25, 1.0))
		out.append(dot)
	return out


## The outlines to fill and stroke: the boxes and the tail joined into one
## (or more, if boxes stand apart), and a thought balloon's bubbles.
func pieces() -> Array[PackedVector2Array]:
	var parts: Array[PackedVector2Array] = []
	for r in boxes():
		parts.append(_body(r))
	if shape != "thought":
		for k in tails():
			parts.append(_tail(points[k]))
	var merged: Array[PackedVector2Array] = [parts[0]]
	for k in range(1, parts.size()):
		var next: Array[PackedVector2Array] = []
		var piece := parts[k]
		for m in merged:
			if Geometry2D.intersect_polygons(m, piece).is_empty():
				next.append(m)
				continue
			var union := Geometry2D.merge_polygons(m, piece)
			piece = m
			var best := 0.0
			for u in union:  # the outer ring, the largest; holes left out
				var area := _area(u)
				if area > best:
					best = area
					piece = u
		next.append(piece)
		merged = next
	if shape == "thought":
		for k in tails():
			merged.append_array(_bubbles(points[k]))
	return merged


static func _area(poly: PackedVector2Array) -> float:
	var a := 0.0
	for i in poly.size():
		a += poly[i].cross(poly[(i + 1) % poly.size()])
	return absf(a) * 0.5


## The main outline, for the preview while it is drawn.
func outline() -> PackedVector2Array:
	return pieces()[0]


func contains(p: Vector2) -> bool:
	for piece in pieces():
		if Geometry2D.is_point_in_polygon(p, piece):
			return true
	return false


## Drawn by InkPainter: paper inside, the border round it.
func draw_on(canvas: CanvasItem) -> void:
	for shape_poly in pieces():
		if fill_on:
			_fill_poly(canvas, shape_poly, Color(fill, fill.a * opacity))
			if tone > 0.0:
				_draw_tone(canvas, shape_poly)
		if line_on:
			var loop := shape_poly.duplicate()
			loop.append(shape_poly[0])
			canvas.draw_polyline(loop, Color(color, color.a * opacity), width, true)


## The dots over a piece: a picture of them across the balloon's box, laid on through the
## piece's outline (each corner's place in the box its UV), so they line up across pieces.
func _draw_tone(canvas: CanvasItem, poly: PackedVector2Array) -> void:
	var b := bounds
	if b.size.x < 2.0 or b.size.y < 2.0:
		return
	var key := "%d|%d|%.2f" % [b.size.x, b.size.y, tone]
	if key != _tone_key:
		_tone_tex = ImageTexture.create_from_image(_tone_image(Vector2i(b.size.ceil()), tone))
		_tone_key = key
	var uvs := PackedVector2Array()
	for p in poly:
		uvs.append((p - b.position) / b.size)
	_fill_poly(canvas, poly, Color(color, color.a * opacity), uvs, _tone_tex)


## A filled piece as triangles it is cut into here: a piece that cannot be cut (a stroke too short
## to enclose anything, a loop that crosses itself) is left unfilled, not an engine error each frame.
static func _fill_poly(canvas: CanvasItem, poly: PackedVector2Array, tint: Color, uvs := PackedVector2Array(), tex: Texture2D = null) -> void:
	if poly.size() < 3:
		return
	var tris := Geometry2D.triangulate_polygon(poly)
	for i in range(0, tris.size() - 2, 3):
		var tri := PackedVector2Array([poly[tris[i]], poly[tris[i + 1]], poly[tris[i + 2]]])
		var cols := PackedColorArray([tint, tint, tint])
		if uvs.is_empty():
			canvas.draw_primitive(tri, cols, PackedVector2Array())
		else:
			canvas.draw_primitive(tri, cols, PackedVector2Array([uvs[tris[i]], uvs[tris[i + 1]], uvs[tris[i + 2]]]), tex)


## Round dots on a 45° screen at TONE_LPI (page px at 300 dpi), covering `density` of the area:
## one tile (a dot in the middle, a quarter in each corner) made and repeated.
static func _tone_image(size: Vector2i, density: float) -> Image:
	var s := maxi(3, roundi(300.0 / TONE_LPI * sqrt(2.0)))
	var r := sqrt(density * s * s / 2.0 / PI)
	var tile := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in s:
		for x in s:
			var q := Vector2(x + 0.5, y + 0.5)
			var d := q.distance_to(Vector2(s, s) * 0.5)
			for c in [Vector2.ZERO, Vector2(s, 0), Vector2(0, s), Vector2(s, s)]:
				d = minf(d, q.distance_to(c))
			tile.set_pixel(x, y, Color(1, 1, 1, clampf(r + 0.5 - d, 0.0, 1.0)))
	var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y in range(0, size.y, s):
		for x in range(0, size.x, s):
			img.blit_rect(tile, Rect2i(0, 0, s, s), Vector2i(x, y))
	return img
