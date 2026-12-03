class_name StrokeIndex
extends RefCounted

## The canvas's spatial index, over the native InkIndex (native/src/lib.rs),
## which does the geometry: GDScript managed about a microsecond per
## operation, and the vector eraser on a dense drawing needs millions.
## This side only maps native ids back to Stroke objects.

var _native := InkIndex.new()
var _by_id := {}  # instance id -> Stroke


func add(s: Stroke) -> void:
	var id := s.get_instance_id()
	_by_id[id] = s
	_native.add(id, s.points, s.width)


func remove(s: Stroke) -> void:
	var id := s.get_instance_id()
	_by_id.erase(id)
	_native.remove(id)


func rebuild(strokes: Array[Stroke]) -> void:
	_native.clear()
	_by_id.clear()
	for s in strokes:
		add(s)


## The touched-area eraser's circle at p: [[Stroke, Vector2 (param from,
## to)], ...] for each line whose ink it touches (InkIndex.bites, natively).
## A stroke met for the first time hands the index its half-widths.
func bites(p: Vector2, radius: float) -> Array:
	for id in _native.hits(p, radius):
		if not _native.has_radii(id):
			_native.set_radii(id, _by_id[id].radii())
	var got: Dictionary = _native.bites(p, radius)
	var out := []
	var ids: PackedInt64Array = got["ids"]
	var spans: PackedVector2Array = got["bites"]
	for k in ids.size():
		out.append([_by_id[ids[k]], spans[k]])
	return out


## Strokes whose ink comes within reach of p.
func hits(p: Vector2, reach: float) -> Array[Stroke]:
	var out: Array[Stroke] = []
	for id in _native.hits(p, reach):
		out.append(_by_id[id])
	return out


## (distance, param) of the point on s closest to p.
func nearest(s: Stroke, p: Vector2) -> Vector2:
	return _native.nearest(s.get_instance_id(), p)


## The param on s closest to p (see Stroke.point_at).
func nearest_param(s: Stroke, p: Vector2) -> float:
	return _native.nearest(s.get_instance_id(), p).y


## The nearest param on s before (dir -1) or after (dir 1) `at` where another
## stroke crosses it, or -1 when none does.
## `ends_count`: another line's end resting on this one's ink (a T) counts
## as a crossing; without it only lines that cross do, as in CSP.
func next_crossing(s: Stroke, at: float, dir: int, ends_count := true) -> float:
	return _native.next_crossing(s.get_instance_id(), at, dir, ends_count)
