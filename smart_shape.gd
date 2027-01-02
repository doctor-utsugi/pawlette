class_name SmartShape
extends RefCounted

## CSP 5.0's Smart Shape: a stroke held still at its end becomes the figure it was drawn as.
## Open, mostly straight: a line. Closed: a triangle or a quadrilateral by its corners, else an
## ellipse fitted along the stroke's own axes (a circle when they are close). Nothing when the
## stroke is none of these (a scribble stays a scribble).


## The figure's outline, or an empty array; `tol` is how far a hand may wander, in page px.
## `square`: Shift held, as CSP: a line to 15-degree steps, a figure made regular.
static func recognize(pts: PackedVector2Array, tol: float, square := false) -> PackedVector2Array:
	if pts.size() < 4:
		return PackedVector2Array()
	var length := 0.0
	for i in range(1, pts.size()):
		length += pts[i - 1].distance_to(pts[i])
	if length < tol * 4.0:
		return PackedVector2Array()
	var a := pts[0]
	var b := pts[-1]
	var closed := a.distance_to(b) < maxf(length * 0.12, tol * 2.0)
	if not closed:
		var far := 0.0
		for p in pts:
			far = maxf(far, _to_chord(p, a, b))
		var chord := a.distance_to(b)
		if far < maxf(tol, chord * 0.05) and length < chord * 1.15:  # straight, not a wave that ends level
			if square:
				b = a + Vector2.from_angle(snappedf((b - a).angle(), deg_to_rad(15.0))) * chord
			return _line(a, b)
		return PackedVector2Array()
	var ring := _evenly(pts, maxf(length / 200.0, 0.5))
	ring[-1] = ring[0]
	var corners := _corners(ring, maxf(tol * 1.5, length * 0.045))
	if corners.size() == 3 or corners.size() == 4:
		var sharp := true
		for k in corners.size():  # corners worth the name: turned by more than 35 degrees
			var p := corners[k]
			var prev := corners[(k - 1 + corners.size()) % corners.size()]
			var next := corners[(k + 1) % corners.size()]
			if absf((prev - p).angle_to(next - p)) > deg_to_rad(145.0):
				sharp = false
		if sharp and _fits_polygon(ring, corners, maxf(tol * 1.5, length * 0.035)):
			corners = _regular(corners, square)
			var poly := PackedVector2Array()
			for k in corners.size():
				poly.append_array(_line(corners[k], corners[(k + 1) % corners.size()]).slice(0, -1))
			poly.append(corners[0])
			return poly
	return _ellipse(ring)


## Points `gap` apart along the stroke: the pen held still at its end leaves hundreds on one
## spot, which pulled the ellipse's middle towards it.
static func _evenly(pts: PackedVector2Array, gap: float) -> PackedVector2Array:
	var out := PackedVector2Array([pts[0]])
	var left := gap
	for i in range(1, pts.size()):
		var at := pts[i - 1]
		var d := at.distance_to(pts[i])
		while d >= left:
			at = at.move_toward(pts[i], left)
			out.append(at)
			d -= left
			left = gap
		left -= d
	out.append(pts[-1])
	return out


## Corners nearly regular made so: an equilateral triangle, a rectangle squared to its own axes
## (a square if its sides are near); `always` (Shift) makes them so whatever their shape.
static func _regular(c: PackedVector2Array, always: bool) -> PackedVector2Array:
	var mid := Vector2.ZERO
	for p in c:
		mid += p
	mid /= c.size()
	var lo := INF
	var hi := 0.0
	for k in c.size():
		var side := c[k].distance_to(c[(k + 1) % c.size()])
		lo = minf(lo, side)
		hi = maxf(hi, side)
	if c.size() == 3:
		if not (always or lo > hi * 0.88):
			return c
		var r := (c[0].distance_to(mid) + c[1].distance_to(mid) + c[2].distance_to(mid)) / 3.0
		var start := (c[0] - mid).angle()
		var turn := signf((c[1] - c[0]).cross(c[2] - c[1]))  # the way it was drawn round
		return PackedVector2Array([mid + Vector2.from_angle(start) * r, mid + Vector2.from_angle(start + turn * TAU / 3.0) * r,
				mid + Vector2.from_angle(start + turn * TAU * 2.0 / 3.0) * r])
	var right := true
	for k in 4:
		if absf(absf((c[(k + 3) % 4] - c[k]).angle_to(c[(k + 1) % 4] - c[k])) - PI * 0.5) > deg_to_rad(12.0):
			right = false
	if not (always or right):
		return c
	var axis := (c[1] - c[0]).angle()
	if always:
		axis = snappedf(axis, deg_to_rad(15.0))
	var u := Vector2.from_angle(axis)
	var v := Vector2(-u.y, u.x)
	var w := 0.0
	var h := 0.0
	for p in c:
		w = maxf(w, absf((p - mid).dot(u)))
		h = maxf(h, absf((p - mid).dot(v)))
	if always or minf(w, h) > maxf(w, h) * 0.88:
		w = (w + h) * 0.5
		h = w
	var out := PackedVector2Array([mid - u * w - v * h, mid + u * w - v * h, mid + u * w + v * h, mid - u * w + v * h])
	if signf((c[1] - c[0]).cross(c[2] - c[1])) != signf((out[1] - out[0]).cross(out[2] - out[1])):
		out = PackedVector2Array([out[0], out[3], out[2], out[1]])
	return out


static func _line(a: Vector2, b: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := maxi(2, ceili(a.distance_to(b) / 4.0))
	for i in n + 1:
		out.append(a.lerp(b, float(i) / n))
	return out


static func _to_chord(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	if ab.length_squared() < 0.0001:
		return p.distance_to(a)
	return absf(ab.cross(p - a)) / ab.length()


## Ramer-Douglas-Peucker on the closed ring, from its two points furthest apart.
static func _corners(ring: PackedVector2Array, tol: float) -> PackedVector2Array:
	var n := ring.size() - 1
	var i0 := 0
	var i1 := 0
	var best := 0.0
	for i in n:
		var d := ring[i].distance_squared_to(ring[0])
		if d > best:
			best = d
			i1 = i
	var keep := {i0: true, i1: true}
	_rdp(ring, i0, i1, tol, keep)
	_rdp(ring, i1, n, tol, keep)
	var idx := keep.keys()
	idx.sort()
	var out := PackedVector2Array()
	for i: int in idx:
		if i < n:
			out.append(ring[i])
	return out


static func _rdp(pts: PackedVector2Array, lo: int, hi: int, tol: float, keep: Dictionary) -> void:
	var worst := 0.0
	var at := -1
	for i in range(lo + 1, hi):
		var d := _to_chord(pts[i], pts[lo], pts[hi])
		if d > worst:
			worst = d
			at = i
	if at >= 0 and worst > tol:
		keep[at] = true
		_rdp(pts, lo, at, tol, keep)
		_rdp(pts, at, hi, tol, keep)


static func _fits_polygon(ring: PackedVector2Array, corners: PackedVector2Array, tol: float) -> bool:
	for p in ring:
		var near := INF
		for k in corners.size():
			var a := corners[k]
			var b := corners[(k + 1) % corners.size()]
			var ab := b - a
			var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
			near = minf(near, p.distance_to(a + ab * t))
		if near > tol:
			return false
	return true


## Fitted on the stroke's principal axes (its covariance), radii from its spread along them.
static func _ellipse(ring: PackedVector2Array) -> PackedVector2Array:
	var c := Vector2.ZERO
	for p in ring:
		c += p
	c /= ring.size()
	var sxx := 0.0
	var syy := 0.0
	var sxy := 0.0
	for p in ring:
		var d := p - c
		sxx += d.x * d.x
		syy += d.y * d.y
		sxy += d.x * d.y
	var angle := 0.5 * atan2(2.0 * sxy, sxx - syy)
	var u := Vector2.from_angle(angle)
	var v := Vector2(-u.y, u.x)
	var ru := 0.0
	var rv := 0.0
	for p in ring:
		ru = maxf(ru, absf((p - c).dot(u)))
		rv = maxf(rv, absf((p - c).dot(v)))
	if absf(ru - rv) < maxf(ru, rv) * 0.12:  # near round: a circle
		ru = (ru + rv) * 0.5
		rv = ru
	var out := PackedVector2Array()
	var n := maxi(32, ceili(PI * (ru + rv) / 4.0))
	for i in n + 1:
		var t := TAU * i / n
		out.append(c + u * cos(t) * ru + v * sin(t) * rv)
	return out
