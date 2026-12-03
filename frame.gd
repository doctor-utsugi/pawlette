class_name Frame
extends Stroke

## A comic panel on a frames layer: its outline (a convex polygon in page
## coordinates) and the width of its border. A Stroke only so it sits in the
## layer's ordered list, and undoes and saves with everything else.

const GUTTER := 40.0  # px between the two panels a cut leaves, unless the cut says

var polygon := PackedVector2Array()
var border := 8.0
var rough := false  # CSP 5.1's rough border: drawn as by an unsteady hand
static var rough_default := false  # what new panels get (the Panel tool's border style)


func setup(poly: PackedVector2Array, border_width := 8.0) -> Frame:
	polygon = poly
	border = border_width
	rough = rough_default
	for p in poly:  # its corners as samples: bounds for repaints and the index
		add_sample(p, 1.0)
	return self


## The border's path: the outline itself, or for a rough border the same wobbling a little,
## every few px, the same each redraw.
func border_path() -> PackedVector2Array:
	var loop := polygon.duplicate()
	loop.append(polygon[0])
	if not rough:
		return loop
	var out := PackedVector2Array()
	var t := 0.0
	var seed := polygon[0].x * 0.013 + polygon[0].y * 0.029
	for k in loop.size() - 1:
		var a := loop[k]
		var b := loop[k + 1]
		var n := maxi(1, ceili(a.distance_to(b) / 6.0))
		var side := (b - a).normalized().orthogonal()
		for i in n:
			var p := a.lerp(b, float(i) / n)
			var amp := border * 0.3 * (sin(t * 0.02 + seed) + 0.4 * sin(t * 0.07 + seed * 2.0))
			out.append(p + side * amp * (0.0 if i == 0 else 1.0))  # the corners stay where they are
			t += a.distance_to(b) / n
	out.append(loop[-1])
	return out


## The panel cut along the line through a and b, a gutter between the two
## halves: [one side, other side], either missing if the line misses it.
func cut(a: Vector2, b: Vector2, gutter := GUTTER) -> Array[Frame]:
	var dir := (b - a).normalized()
	var normal := Vector2(-dir.y, dir.x)
	var far := 100000.0
	var out: Array[Frame] = []
	for side in [1.0, -1.0]:
		var shift: Vector2 = normal * side * gutter * 0.5
		var half := PackedVector2Array([
			a + shift - dir * far, a + shift + dir * far,
			a + shift + dir * far + normal * side * far, a + shift - dir * far + normal * side * far,
		])
		for piece in Geometry2D.intersect_polygons(polygon, half):
			if piece.size() >= 3 and absf(_area(piece)) > 1.0:
				out.append(Frame.new().setup(piece, border))
	return out


static func _area(poly: PackedVector2Array) -> float:
	var a := 0.0
	for i in poly.size():
		a += poly[i].cross(poly[(i + 1) % poly.size()])
	return a * 0.5


## The panel through an affine transform: its corners mapped.
func transformed(xform: Transform2D) -> Stroke:
	var poly := PackedVector2Array()
	for p in polygon:
		poly.append(xform * p)
	var f := Frame.new().setup(poly, border * sqrt(absf(xform.determinant())))
	f.set_born(born)
	return f


func translated(by: Vector2) -> Stroke:
	return transformed(Transform2D(0.0, by))


func _bows() -> bool:
	return false  # its samples are corners
