class_name LineClean
extends RefCounted

## Vector lines traced off a picture, redrawn as clean strokes (extract line art's smoothing).
## `unit`: pixels of the picture traced per pixel of the page, so a preview smooths as the page does.


## The vectorize job's answer as lines: [points, radii] each.
static func decode(bytes: PackedByteArray) -> Array:
	var lines := []
	var at := 0
	while at + 4 <= bytes.size():
		var n := bytes.decode_u32(at)
		at += 4
		var pts := PackedVector2Array()
		var radii := PackedFloat32Array()
		for k in n:
			pts.append(Vector2(bytes.decode_float(at), bytes.decode_float(at + 4)))
			radii.append(bytes.decode_float(at + 8))
			at += 12
		if pts.size() >= 2:
			lines.append([pts, radii])
	return lines


## Traced lines ([points, radii] each) redrawn clean. A short line that touches no other is a
## stray mark and goes; short ones meeting others are the pieces a junction splits a line into.
static func clean(lines: Array, amount: float, unit := 1.0) -> Array:
	var ends := {}  # a 4 px cell -> how many line ends fall in it
	for l: Array in lines:
		for p: Vector2 in [l[0][0], l[0][-1]]:
			var cell := Vector2i((p / (4.0 * unit)).floor())
			ends[cell] = ends.get(cell, 0) + 1
	var out := []
	for l: Array in lines:
		var pts: PackedVector2Array = l[0]
		var length := 0.0
		for k in range(1, pts.size()):
			length += pts[k - 1].distance_to(pts[k])
		if length < (3.0 + amount * 12.0) * unit and not (_meets(ends, pts[0], unit) or _meets(ends, pts[-1], unit)):
			continue
		out.append(_clean_trace(pts, l[1], amount, unit))
	return out


## The lines as a Stroke draws them (centripetal Catmull-Rom through every point), sampled
## about `step` apart: what the vector preview shows.
static func curved(lines: Array, step: float) -> Array:
	var out := []
	for l: Array in lines:
		var pts: PackedVector2Array = l[0]
		var radii: PackedFloat32Array = l[1]
		var dense := PackedVector2Array([pts[0]])
		var rs := PackedFloat32Array([radii[0]])
		for i in range(1, pts.size()):
			var p1 := pts[i - 1]
			var p2 := pts[i]
			var p0 := pts[i - 2] if i >= 2 else p1 * 2.0 - p2
			var p3 := pts[i + 1] if i + 1 < pts.size() else p2 * 2.0 - p1
			var d0 := sqrt(maxf(p0.distance_to(p1), 0.0001))
			var d1 := sqrt(maxf(p1.distance_to(p2), 0.0001))
			var d2 := sqrt(maxf(p2.distance_to(p3), 0.0001))
			var m1 := ((p1 - p0) / d0 - (p2 - p0) / (d0 + d1) + (p2 - p1) / d1) * d1
			var m2 := ((p2 - p1) / d1 - (p3 - p1) / (d1 + d2) + (p3 - p2) / d2) * d1
			var n := maxi(1, ceili(p1.distance_to(p2) / step))
			for k in range(1, n + 1):
				var t := float(k) / n
				var t2 := t * t
				var t3 := t2 * t
				dense.append(p1 * (2.0 * t3 - 3.0 * t2 + 1.0) + m1 * (t3 - 2.0 * t2 + t) + p2 * (3.0 * t2 - 2.0 * t3) + m2 * (t3 - t2))
				rs.append(lerpf(radii[i - 1], radii[i], t))
		out.append([dense, rs])
	return out


## Every line made `by` pixels wider (thinner when negative), as new arrays.
static func weigh(lines: Array, by: float) -> Array:
	var out := []
	for l: Array in lines:
		var radii: PackedFloat32Array = l[1].duplicate()
		for k in radii.size():
			radii[k] = maxf(radii[k] + by * 0.5, 0.5)
		out.append([l[0], radii])
	return out


static func _meets(ends: Dictionary, p: Vector2, unit: float) -> bool:
	var c := Vector2i((p / (4.0 * unit)).floor())
	var n := 0
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			n += ends.get(c + Vector2i(dx, dy), 0)
	return n > 1  # its own end is one


## A traced line redrawn clean: resampled evenly, its path and its width each eased with a
## gaussian (the width more, as an inked line's width changes slowly), then thinned of
## needless points.
static func _clean_trace(pts: PackedVector2Array, radii: PackedFloat32Array, amount: float, unit: float) -> Array:
	var step := 1.5
	var closed := pts.size() > 3 and pts[0].distance_to(pts[-1]) < 3.0 * unit
	# Evenly spaced samples, so the smoothing reach is a distance along the line.
	var even := PackedVector2Array([pts[0]])
	var width := PackedFloat32Array([radii[0]])
	var into := step  # how far along the next segment the next sample falls
	for k in range(1, pts.size()):
		var seg := pts[k - 1].distance_to(pts[k])
		while into <= seg:
			var t := into / seg
			even.append(pts[k - 1].lerp(pts[k], t))
			width.append(lerpf(radii[k - 1], radii[k], t))
			into += step
		into -= seg
	if not closed and even[-1].distance_to(pts[-1]) > 0.01:
		even.append(pts[-1])
		width.append(radii[-1])
	var n := even.size()
	if n < 3:
		return [pts, radii]
	var path := _gauss(even, amount * 12.0 * unit / step, closed)
	var ws := _gauss_f(width, amount * 16.0 * unit / step, closed)
	# Fewer points where the line runs straight (Stroke curves through what is kept).
	var keep := _simplify(path, 0.15 + amount * 0.5)
	var out_p := PackedVector2Array()
	var out_r := PackedFloat32Array()
	for k in keep:
		out_p.append(path[k])
		out_r.append(ws[k])
	if closed:
		out_p.append(out_p[0])
		out_r.append(out_r[0])
	return [out_p, out_r]


static func _gauss(p: PackedVector2Array, sigma: float, closed: bool) -> PackedVector2Array:
	if sigma < 0.5:
		return p
	var r := ceili(sigma * 2.5)
	var w := PackedFloat32Array()
	for i in range(-r, r + 1):
		w.append(exp(-0.5 * i * i / (sigma * sigma)))
	var n := p.size()
	var out := PackedVector2Array()
	out.resize(n)
	for k in n:
		var sum := Vector2.ZERO
		var total := 0.0
		for i in range(-r, r + 1):
			var j := k + i
			if closed:
				j = posmod(j, n)
			elif j < 0 or j >= n:
				continue  # an open line's ends stay where they were drawn to
			sum += p[j] * w[i + r]
			total += w[i + r]
		out[k] = sum / total
	if not closed:
		out[0] = p[0]
		out[n - 1] = p[n - 1]
	return out


static func _gauss_f(v: PackedFloat32Array, sigma: float, closed: bool) -> PackedFloat32Array:
	var as_pts := PackedVector2Array()
	for x in v:
		as_pts.append(Vector2(x, 0.0))
	var eased := _gauss(as_pts, sigma, closed)
	var out := PackedFloat32Array()
	for k in eased.size():
		out.append(eased[k].x)
	return out


## Douglas-Peucker: the indices of the points kept within `tolerance` px of the line.
static func _simplify(p: PackedVector2Array, tolerance: float) -> PackedInt32Array:
	var keep := PackedByteArray()
	keep.resize(p.size())
	keep[0] = 1
	keep[p.size() - 1] = 1
	var stack := [Vector2i(0, p.size() - 1)]
	while not stack.is_empty():
		var span: Vector2i = stack.pop_back()
		var far := -1
		var most := tolerance
		for k in range(span.x + 1, span.y):
			var d := p[k].distance_to(Geometry2D.get_closest_point_to_segment(p[k], p[span.x], p[span.y]))
			if d > most:
				most = d
				far = k
		if far >= 0:
			keep[far] = 1
			stack.append(Vector2i(span.x, far))
			stack.append(Vector2i(far, span.y))
	var out := PackedInt32Array()
	for k in p.size():
		if keep[k] == 1:
			out.append(k)
	return out
