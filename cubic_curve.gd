# Pawlette - (c) 2026 Doctor Utsugi. All rights reserved. See LICENSE.
class_name CubicCurve
extends RefCounted

## A transfer curve from [0, 1] to [0, 1]: the natural cubic spline through
## its control points. Maps pressure to size or opacity, speed to effects, and
## shapes the tone curves. Its text form "x,y;x,y;" is saved in brushes,
## settings and documents, so reading and writing it must not change.

const TRANSFER_SIZE := 256

## The control points, kept sorted by x by the mutation methods. Read only:
## change them through set_points, add_point, remove_point and set_point.
var points := PackedVector2Array([Vector2(0, 0), Vector2(1, 1)])

var _solved := false
var _xs := PackedFloat64Array()
var _ys := PackedFloat64Array()
var _bends := PackedFloat64Array()  # the second derivative at each knot
var _table := PackedFloat32Array()  # float32 on purpose: value() reads the table brushes always read


## Reads the text form; never null. Fewer than two readable points leave the
## straight default.
static func from_string(text: String) -> CubicCurve:
	var c := CubicCurve.new()
	var read := PackedVector2Array()
	for piece in text.split(";", false):
		var fields := piece.split(",")
		if fields.size() >= 2:
			read.append(Vector2(fields[0].to_float(), fields[1].to_float()))
	if read.size() >= 2:
		c.set_points(read)
	return c


## The text form, points in stored order. The name says which format it is.
func to_string_krita() -> String:
	var out := ""
	for p in points:
		out += "%s,%s;" % [_number_text(p.x), _number_text(p.y)]
	return out


## Takes a copy of `pts`, sorted by x; points with the same x keep their order.
func set_points(pts: PackedVector2Array) -> void:
	var sorted := pts.duplicate()
	for i in range(1, sorted.size()):
		var p := sorted[i]
		var j := i - 1
		while j >= 0 and sorted[j].x > p.x:
			sorted[j + 1] = sorted[j]
			j -= 1
		sorted[j + 1] = p
	points = sorted
	_invalidate()


## Inserts `p` before the first point whose x is not smaller, and returns its index.
func add_point(p: Vector2) -> int:
	var k := 0
	while k < points.size() and points[k].x < p.x:
		k += 1
	points.insert(k, p)
	_invalidate()
	return k


func remove_point(k: int) -> void:
	points.remove_at(k)
	_invalidate()


## Moves point `k` as is: keeping x in order is the caller's job.
func set_point(k: int, p: Vector2) -> void:
	points[k] = p
	_invalidate()


## The curve through the lookup table, input and output clamped to [0, 1].
## Cheap after the first call: it runs once per dab.
func value(x: float) -> float:
	if _table.is_empty():
		_build_table()
	if is_nan(x):
		return _table[0]
	var u := clampf(x, 0.0, 1.0) * (TRANSFER_SIZE - 1)
	var k := mini(int(floor(u)), TRANSFER_SIZE - 2)
	return _table[k] + (_table[k + 1] - _table[k]) * (u - k)


## The exact spline, not clamped: it may overshoot [0, 1]. Flat beyond the
## end points; the identity with fewer than two points.
func spline_value(x: float) -> float:
	if not _solved:
		_solve()
	var n := _xs.size()  # the solved knots: stays consistent even if points was written directly
	if n < 2:
		return x
	if x <= _xs[0]:
		return _ys[0]
	if x >= _xs[n - 1]:
		return _ys[n - 1]
	var i := 0
	while i < n - 2 and not (x <= _xs[i + 1]):
		i += 1
	var h := _xs[i + 1] - _xs[i]
	var t := x - _xs[i]
	var m0 := _bends[i]
	var m1 := _bends[i + 1]
	var slope := (_ys[i + 1] - _ys[i]) / h - h * (2.0 * m0 + m1) / 6.0
	return _ys[i] + slope * t + m0 * t * t / 2.0 + (m1 - m0) * t * t * t / (6.0 * h)


func _invalidate() -> void:
	_solved = false
	_table = PackedFloat32Array()


## Second derivatives with natural ends, by tridiagonal elimination (Thomas).
func _solve() -> void:
	var n := points.size()
	_xs.resize(n)
	_ys.resize(n)
	for i in n:
		_xs[i] = points[i].x
		_ys[i] = points[i].y
	_bends = PackedFloat64Array()
	_bends.resize(n)
	_bends.fill(0.0)
	var inner := n - 2
	if inner > 0:
		var upper := PackedFloat64Array()
		var rhs := PackedFloat64Array()
		upper.resize(inner)
		rhs.resize(inner)
		for r in inner:
			var i := r + 1
			var h0 := _xs[i] - _xs[i - 1]
			var h1 := _xs[i + 1] - _xs[i]
			var diag := 2.0 * (h0 + h1)
			var d := 6.0 * ((_ys[i + 1] - _ys[i]) / h1 - (_ys[i] - _ys[i - 1]) / h0)
			if r > 0:
				diag -= h0 * upper[r - 1]
				d -= h0 * rhs[r - 1]
			upper[r] = h1 / diag
			rhs[r] = d / diag
		_bends[inner] = rhs[inner - 1]
		for r in range(inner - 2, -1, -1):
			_bends[r + 1] = rhs[r] - upper[r] * _bends[r + 2]
	_solved = true


func _build_table() -> void:
	_table.resize(TRANSFER_SIZE)
	for k in TRANSFER_SIZE:
		_table[k] = clampf(spline_value(k / float(TRANSFER_SIZE - 1)), 0.0, 1.0)


## Whole numbers bare, the rest to six decimals: the format saved files hold.
static func _number_text(v: float) -> String:
	if is_finite(v) and v == floorf(v):
		return str(int(v))
	return String.num(v, 6)
