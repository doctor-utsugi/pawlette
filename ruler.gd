class_name Ruler
extends RefCounted

## CSP's rulers, one per page, as handles on it (`points`):
## - "perspective": one, two or three vanishing points. A stroke follows a
##   straight line through where it began, in the family (towards a point
##   or, with fewer than three, vertical) its first movement is closest to.
## - "parallel": a direction, from the first handle to the second; strokes
##   run along it.
## - "concentric": a centre; strokes keep to the circle round it they began on.
## - "symmetry": CSP's symmetry ruler: `lines` mirror lines through the
##   first handle, the first along the second handle; every stroke is drawn
##   again in each of the 2 x lines - 1 other places they map it to (one
##   line: a mirror; more: a kaleidoscope). No snapping.
## - "curve": CSP's curve ruler: a centripetal Catmull-Rom curve through the
##   handles (the strokes' own curve), running on straight past its ends. A
##   stroke keeps the distance from it that it began at: on the ruler when
##   begun on it, a parallel curve (CSP's parallel curve ruler) further off.
## - "linear": CSP's linear ruler: a straight edge between the handles. A
##   stroke begun near it (within `reach` on screen, see applies_at) is laid
##   on it; one begun further off is free, as a ruler on the desk would be.
## - "ellipse", "rectangle": CSP's figure rulers. An ellipse through its
##   centre (first handle) and a corner of its box (second); a rectangle
##   between two corners. As with the linear ruler, a stroke begun near the
##   outline is laid on it, all the way round; one begun further off is free.
## - "radial_curve": CSP's radial curve ruler: a curve from the centre (first
##   handle) through the others; each stroke follows that curve turned round
##   the centre until it passes where the stroke began, so curved lines all
##   fan out from one point (hair, a whirlpool, speed lines that bend).
## - "multiple_curve": CSP's multiple curve ruler: two curves, the first half
##   of the handles and the second; a stroke follows the curve between them
##   (or beyond) that passes where it began, blending one into the other.
## - "radial": CSP's radial lines ruler: every stroke runs straight towards
##   the centre (the first handle), wherever it begins: speed lines.
## - "parallel_curve": CSP's parallel curve ruler: the curve through the handles,
##   moved (not offset) so it passes where the stroke began: every line the same shape.
## - "cross": CSP's cross ruler: strokes run along the handles' direction or square to it.
## - "guide": a guide as a ruler: the line through the handles, without ends; a stroke
##   begun near it is laid on it, as on the linear ruler.

var kind := "perspective"
var shown := true  # hidden, it neither shows nor snaps
var layer_uid := 0  # the layer it was made on (Layer.uid)
var everywhere := true  # CSP's ruler range: on every layer, or on its own layer alone
var points := PackedVector2Array()
var snap := true
var lines := 1  # the symmetry ruler's mirror lines
## CSP's fisheye perspective (two or three points): lines to the horizon's points are arcs
## through both of them, and with a third point the uprights arcs through it and its mirror.
var fisheye := false
## The fisheye's lens: the arcs bend through points this share of the way from the eye level's
## middle to the vanishing points (under 1 a stronger lens, over 1 a gentler one).
var lens := 1.0
## CSP's vanishing points at infinity: index -> where its direction is taken from. Its lines run
## parallel, the way from there to its handle.
var infinite := {}
## CSP's perspective grid: the ground plane of a perspective ruler squared
## off, from `grid_origin`, a cell `grid_size` px deep along the first
## vanishing point's direction there (the second handle sets it).
var grid := false
var grid_origin := Vector2.ZERO
var grid_size := 0.0
var _path := PackedVector2Array()  # the curve as a fine polyline, for `points` as they were
var _path_of := PackedVector2Array()


## The default ruler of a kind for a page. For perspective, `count` is the
## number of vanishing points: on a horizon two fifths down, the third far
## below, for a bird's-eye view.
static func make(of_kind: String, page: Vector2, count := 2) -> Ruler:
	var r := Ruler.new()
	r.kind = of_kind
	var centre := page * 0.5
	match of_kind:
		"perspective":
			r.grid_origin = Vector2(page.x * 0.5, page.y * 0.8)
			r.grid_size = page.x * 0.08
			var horizon := page.y * 0.4
			match count:
				1:
					r.points = PackedVector2Array([Vector2(page.x * 0.5, horizon)])
				2:
					r.points = PackedVector2Array([Vector2(-page.x * 0.3, horizon), Vector2(page.x * 1.3, horizon)])
				_:
					r.points = PackedVector2Array([Vector2(-page.x * 0.3, horizon), Vector2(page.x * 1.3, horizon),
						Vector2(page.x * 0.5, page.y * 2.2)])
		"parallel":
			r.points = PackedVector2Array([centre - Vector2(300, 0), centre + Vector2(300, 0)])
		"concentric":
			r.points = PackedVector2Array([centre])
		"symmetry":
			r.points = PackedVector2Array([Vector2(centre.x, page.y * 0.3), Vector2(centre.x, page.y * 0.7)])
		"linear":
			r.points = PackedVector2Array([centre - Vector2(page.x * 0.3, 0), centre + Vector2(page.x * 0.3, 0)])
		"radial":
			r.points = PackedVector2Array([centre])
		"radial_curve":
			r.points = PackedVector2Array([centre, centre + Vector2(page.x * 0.12, -page.y * 0.08), centre + Vector2(page.x * 0.3, -page.y * 0.06)])
		"multiple_curve":
			r.points = PackedVector2Array([
					Vector2(page.x * 0.15, page.y * 0.35), Vector2(page.x * 0.4, page.y * 0.3), Vector2(page.x * 0.6, page.y * 0.4), Vector2(page.x * 0.85, page.y * 0.35),
					Vector2(page.x * 0.15, page.y * 0.65), Vector2(page.x * 0.4, page.y * 0.7), Vector2(page.x * 0.6, page.y * 0.6), Vector2(page.x * 0.85, page.y * 0.68)])
		"ellipse":
			r.points = PackedVector2Array([centre, centre + Vector2(page.x * 0.3, page.y * 0.15)])
		"rectangle":
			r.points = PackedVector2Array([centre - Vector2(page.x * 0.3, page.y * 0.2), centre + Vector2(page.x * 0.3, page.y * 0.2)])
		"curve", "parallel_curve":
			r.points = PackedVector2Array([Vector2(page.x * 0.2, page.y * 0.55), Vector2(page.x * 0.4, page.y * 0.4),
				Vector2(page.x * 0.6, page.y * 0.6), Vector2(page.x * 0.8, page.y * 0.45)])
		"cross":
			r.points = PackedVector2Array([centre, centre + Vector2(300, -120)])
		"guide":
			r.points = PackedVector2Array([centre - Vector2(300, 0), centre + Vector2(300, 0)])
	return r


## The curve ruler one handle longer: a new end, on past the last as far as
## the last two are apart.
func add_point() -> void:
	var n := points.size()
	points.append(points[n - 1] * 2.0 - points[n - 2] if n >= 2 else points[n - 1] + Vector2(200, 0))


## The curve ruler's line, in fine straight steps, with a long straight run
## on from each end (a stroke past the end goes on along it).
func path() -> PackedVector2Array:
	if _path_of == points and not _path.is_empty():
		return _path
	var st := Stroke.new()
	st.points = points
	var out := PackedVector2Array()
	for i in range(1, points.size()):
		var seg := st.segment(i)
		for k in 24:
			out.append(Stroke.curve_at(seg, k / 24.0))
	out.append(points[-1])
	var reach := 20000.0
	var head := (out[0] - out[1]).normalized()
	var tail := (out[-1] - out[-2]).normalized()
	out.insert(0, out[0] + head * reach)
	out.append(out[-1] + tail * reach)
	_path = out
	_path_of = points.duplicate()
	return out


## The ruler's own line to draw along (CSP 4.0's Draw along ruler): a straight edge's segment, a
## figure ruler's outline, a curve ruler's curve; empty for rulers that are families of lines.
func drawable_line() -> PackedVector2Array:
	match kind:
		"linear":
			return PackedVector2Array([points[0], points[1]])
		"ellipse":
			var out := PackedVector2Array()
			var c := points[0]
			var r := (points[1] - c).abs().max(Vector2.ONE)
			var n := maxi(48, ceili(PI * (r.x + r.y) / 6.0))
			for i in n + 1:
				out.append(c + Vector2(cos(TAU * i / n) * r.x, sin(TAU * i / n) * r.y))
			return out
		"rectangle":
			var box := Rect2(points[0], Vector2.ZERO).expand(points[1])
			return PackedVector2Array([box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y), box.position])
		"curve", "parallel_curve":
			var p := path()
			return p.slice(1, p.size() - 1)  # without the runs past its ends
	return PackedVector2Array()


## A curve through `through`, in fine steps (no runs past its ends).
static func curve_through(through: PackedVector2Array) -> PackedVector2Array:
	var st := Stroke.new()
	st.points = through
	var out := PackedVector2Array()
	for i in range(1, through.size()):
		var seg := st.segment(i)
		for k in 24:
			out.append(Stroke.curve_at(seg, k / 24.0))
	out.append(through[-1])
	return out


## The same line resampled at n even steps along its length.
static func resampled(line: PackedVector2Array, n: int) -> PackedVector2Array:
	var lengths := PackedFloat32Array([0.0])
	for i in range(1, line.size()):
		lengths.append(lengths[-1] + line[i].distance_to(line[i - 1]))
	var out := PackedVector2Array()
	var j := 1
	for k in n:
		var want := lengths[-1] * k / float(n - 1)
		while j < line.size() - 1 and lengths[j] < want:
			j += 1
		var span := maxf(lengths[j] - lengths[j - 1], 0.0001)
		out.append(line[j - 1].lerp(line[j], clampf((want - lengths[j - 1]) / span, 0.0, 1.0)))
	return out


var _family_of := Vector2.INF  # the origin _family_line was found for
var _family_points := PackedVector2Array()
var _family_line := PackedVector2Array()
var _family_arc := PackedFloat32Array()  # length along _family_line at each of its points
var _along := 0.0  # where on it the stroke is now, by length
var _along_from := Vector2.ZERO  # the sample that put it there


## The radial or multiple curve ruler's curve through `origin`: kept while
## the stroke lasts (the same origin), found again for the next.
func _family(origin: Vector2) -> PackedVector2Array:
	if origin == _family_of and _family_points == points and not _family_line.is_empty():
		return _family_line
	var out := PackedVector2Array()
	if kind == "parallel_curve":
		var by: Vector2 = origin - _nearest(origin)[0]
		for p in path():
			out.append(p + by)
	elif kind == "radial_curve":
		var c := points[0]
		var line := curve_through(points)
		var r := origin.distance_to(c)
		var q := line[-1]
		for i in range(1, line.size()):  # where the curve is as far from the centre as the stroke began
			var a := line[i - 1].distance_to(c)
			var b := line[i].distance_to(c)
			if (a - r) * (b - r) <= 0.0 and absf(b - a) > 0.0001:
				q = line[i - 1].lerp(line[i], (r - a) / (b - a))
				break
		var turn := (origin - c).angle() - (q - c).angle()
		for p in line:
			out.append(c + (p - c).rotated(turn))
		var tail := (out[-1] - out[-2]).normalized()
		out.append(out[-1] + tail * 20000.0)  # on past the end, as the curve ruler runs on
	else:
		var half := points.size() / 2
		var a := resampled(curve_through(points.slice(0, half)), 160)
		var b := resampled(curve_through(points.slice(half)), 160)
		var best := INF
		var best_t := 0.0
		for k in range(-150, 251):  # between them and as far again either side
			var t := k / 100.0
			var d := INF
			for i in range(0, 160, 4):
				d = minf(d, a[i].lerp(b[i], t).distance_squared_to(origin))
			if d < best:
				best = d
				best_t = t
		for i in 160:
			out.append(a[i].lerp(b[i], best_t))
	_family_of = origin
	_family_points = points.duplicate()
	_family_line = out
	_family_arc = PackedFloat32Array([0.0])
	for i in range(1, out.size()):
		_family_arc.append(_family_arc[i - 1] + out[i - 1].distance_to(out[i]))
	_along = _arc_at(out, origin, -INF, INF)[1]
	_along_from = origin
	return out


## The nearest point of the line to p among its stretch from `lo` to `hi` (by length along
## it), and that point's length along it.
func _arc_at(line: PackedVector2Array, p: Vector2, lo: float, hi: float) -> Array:
	var best := INF
	var at := [line[0], 0.0]
	for i in range(1, line.size()):
		if _family_arc[i] < lo or _family_arc[i - 1] > hi:
			continue
		var a := line[i - 1]
		var ab := line[i] - a
		var l2 := ab.length_squared()
		if l2 < 0.000001:
			continue
		var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
		var q := a + ab * t
		var d := q.distance_squared_to(p)
		if d < best:
			best = d
			at = [q, lerpf(_family_arc[i - 1], _family_arc[i], t)]
	return at


## A stroke on a family curve moves along it only about as far as the pen moved, so a
## stroke that strays from the curve runs on along it instead of jumping across a bend.
func _follow(line: PackedVector2Array, p: Vector2) -> Vector2:
	if p == _family_of:  # a new stroke from where the last began: from its start again
		_along = _arc_at(line, p, -INF, INF)[1]
		_along_from = p
	var reach := maxf(40.0, p.distance_to(_along_from) * 3.0)
	var got := _arc_at(line, p, _along - reach, _along + reach)
	_along = got[1]
	_along_from = p
	return got[0]


static func _nearest_on(line: PackedVector2Array, p: Vector2) -> Vector2:
	var best := INF
	var at := line[0]
	for i in range(1, line.size()):
		var a := line[i - 1]
		var ab := line[i] - a
		var l2 := ab.length_squared()
		if l2 < 0.000001:
			continue
		var q := a + ab * clampf((p - a).dot(ab) / l2, 0.0, 1.0)
		var d := q.distance_squared_to(p)
		if d < best:
			best = d
			at = q
	return at


## The nearest point of the curve to p, and the curve's unit normal there
## (its left as it runs from the first handle to the last).
func _nearest(p: Vector2) -> Array:
	var line := path()
	var best := INF
	var at := line[0]
	var normal := Vector2.UP
	for i in range(1, line.size()):
		var a := line[i - 1]
		var ab := line[i] - a
		var l2 := ab.length_squared()
		if l2 < 0.000001:
			continue
		var q := a + ab * clampf((p - a).dot(ab) / l2, 0.0, 1.0)
		var d := q.distance_squared_to(p)
		if d < best:
			best = d
			at = q
			normal = Vector2(-ab.y, ab.x).normalized()
	return [at, normal]


## The rulers that lay a stroke on their own edge (rather than on a line
## through where it began): from the first sample on.
func lays_on_edge() -> bool:
	return kind in ["linear", "ellipse", "rectangle", "guide"]


## The nearest point of a figure ruler's outline.
func _on_outline(p: Vector2) -> Vector2:
	if kind == "ellipse":
		var c := points[0]
		var r := (points[1] - c).abs().max(Vector2(1, 1))
		# Where the ray from the centre meets it, in the circle it is squashed from.
		var a := atan2((p.y - c.y) / r.y, (p.x - c.x) / r.x)
		return c + Vector2(cos(a) * r.x, sin(a) * r.y)
	var box := Rect2(points[0], Vector2.ZERO).expand(points[1])
	var q := p.clamp(box.position, box.end)
	if box.has_point(p):  # inside: out to the nearest side
		var to := [p.x - box.position.x, box.end.x - p.x, p.y - box.position.y, box.end.y - p.y]
		match to.find(to.min()):
			0: q.x = box.position.x
			1: q.x = box.end.x
			2: q.y = box.position.y
			_: q.y = box.end.y
	return q


## Whether strokes are constrained (symmetry mirrors instead).
func snaps() -> bool:
	return snap and kind != "symmetry"


## Whether a stroke begun at p goes along the ruler: always, but for the
## linear ruler, which takes only those begun within `reach` of its edge.
func applies_at(p: Vector2, reach: float) -> bool:
	if kind in ["ellipse", "rectangle"]:
		return _on_outline(p).distance_to(p) <= reach
	if kind == "guide":
		return project(p, points[0], (points[1] - points[0]).normalized()).distance_to(p) <= reach
	if kind != "linear":
		return true
	var d := (points[1] - points[0])
	var t := clampf((p - points[0]).dot(d) / maxf(d.length_squared(), 0.001), 0.0, 1.0)
	return (points[0] + d * t).distance_to(p) <= reach


## Whether it takes only strokes begun near it (a linear or figure ruler).
func is_local() -> bool:
	return kind in ["linear", "ellipse", "rectangle", "guide"]


## The direction of the ruler line through `origin` that the movement
## `moved` follows most closely; for concentric rulers, unused.
func direction(origin: Vector2, moved: Vector2) -> Vector2:
	var families: Array[Vector2] = []
	match kind:
		"curve", "ellipse", "rectangle", "radial_curve", "multiple_curve", "parallel_curve":
			return Vector2.RIGHT  # unused: the curve or the figure itself is the line
		"parallel", "linear", "guide":
			families.append((points[1] - points[0]).normalized())
		"cross":
			var d := (points[1] - points[0]).normalized()
			families.append(d)
			families.append(Vector2(-d.y, d.x))
		"radial":
			if points[0].distance_to(origin) > 1.0:
				families.append((points[0] - origin).normalized())
			else:
				families.append(moved.normalized() if moved.length() > 0.001 else Vector2.RIGHT)
		_:
			for i in points.size():
				if infinite.has(i):
					families.append(vp_dir(i, origin))
				elif points[i].distance_to(origin) > 1.0:
					families.append((points[i] - origin).normalized())
			if points.size() < 3:
				families.append(Vector2.DOWN)
			if points.size() == 1:
				families.append(Vector2.RIGHT)  # one-point perspective keeps its horizontals too
	var best := families[0]
	for f in families:
		if absf(f.dot(moved.normalized())) > absf(best.dot(moved.normalized())):
			best = f
	return best


## Where a sample goes on the ruler, for a stroke that began at `origin`
## and was given direction `dir`.
func constrain(p: Vector2, origin: Vector2, dir: Vector2) -> Vector2:
	if kind == "concentric":
		var r := origin.distance_to(points[0])
		var out := p - points[0]
		return points[0] + (out.normalized() * r if out.length() > 0.001 else Vector2(r, 0))
	if kind in ["linear", "guide"]:
		return project(p, points[0], (points[1] - points[0]).normalized())  # on the edge itself, wherever begun near it
	if kind in ["ellipse", "rectangle"]:
		return _on_outline(p)
	if kind in ["radial_curve", "multiple_curve", "parallel_curve"]:
		return _follow(_family(origin), p)
	if kind == "curve":
		var o: Array = _nearest(origin)
		var away: Vector2 = origin - o[0]
		var offset: float = away.length() * signf(away.dot(o[1]))  # at a corner the normal is only a side
		var q: Array = _nearest(p)
		return q[0] + q[1] * offset
	if fisheye and kind == "perspective" and points.size() >= 2 and infinite.is_empty():
		var circle := fisheye_circle(origin, dir)
		if circle.z > 0.0:
			var c := Vector2(circle.x, circle.y)
			var out := p - c
			return c + (out.normalized() * circle.z if out.length() > 0.001 else Vector2(circle.z, 0))
	return project(p, origin, dir)


## The way lines to vanishing point i run from `origin`: towards it, or, at infinity, all one way.
func vp_dir(i: int, origin: Vector2) -> Vector2:
	if infinite.has(i):
		return (points[i] - Vector2(infinite[i])).normalized()
	return (points[i] - origin).normalized()


## Where the lens handle sits: on the eye level, `lens` of the way to the second point.
func lens_handle() -> Vector2:
	var mid := (points[0] + points[1]) * 0.5
	return mid + (points[1] - mid) * lens * 0.5


func set_lens_by(p: Vector2) -> void:
	var mid := (points[0] + points[1]) * 0.5
	var half := (points[1] - mid).length()
	if half > 1.0:
		lens = clampf((p - mid).dot((points[1] - mid) / half) / half * 2.0, 0.2, 4.0)


## The fisheye arc a stroke from `origin` in direction `dir` follows, as a circle (centre x, y,
## radius); radius 0 when it runs straight (through the horizon, or upright with two points).
func fisheye_circle(origin: Vector2, dir: Vector2) -> Vector3:
	var mid := (points[0] + points[1]) * 0.5
	var a := mid + (points[0] - mid) * lens
	var b := mid + (points[1] - mid) * lens
	var upright := dir.dot(Vector2.DOWN) > 0.99 or (points.size() >= 3 and points[2].distance_to(origin) > 1.0 and absf(dir.dot((points[2] - origin).normalized())) > 0.999)
	if upright:
		if points.size() < 3:
			return Vector3.ZERO
		var v := points[2]
		var foot := project(v, a, (b - a).normalized())
		a = v
		b = foot * 2.0 - v  # its mirror across the eye level
	return circle_through(a, b, origin)


static func circle_through(p1: Vector2, p2: Vector2, p3: Vector2) -> Vector3:
	var d := 2.0 * (p1.x * (p2.y - p3.y) + p2.x * (p3.y - p1.y) + p3.x * (p1.y - p2.y))
	if absf(d) < 0.001:
		return Vector3.ZERO  # in a line: straight
	var s1 := p1.length_squared()
	var s2 := p2.length_squared()
	var s3 := p3.length_squared()
	var c := Vector2((s1 * (p2.y - p3.y) + s2 * (p3.y - p1.y) + s3 * (p1.y - p2.y)) / d,
			(s1 * (p3.x - p2.x) + s2 * (p1.x - p3.x) + s3 * (p2.x - p1.x)) / d)
	var radius := c.distance_to(p1)
	return Vector3(c.x, c.y, radius) if radius < 1000000.0 else Vector3.ZERO


static func project(p: Vector2, origin: Vector2, dir: Vector2) -> Vector2:
	return origin + dir * (p - origin).dot(dir)


## Where the symmetry ruler copies p: the turns by a lines-th of a circle
## about the centre, and the reflections across each mirror line (the
## dihedral group of `lines` lines), the identity left out. In a fixed order,
## so the copy of each sample goes to the same stroke.
func images(p: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	var c := points[0]
	var axis := (points[1] - points[0]).angle()
	var v := p - c
	for k in range(1, lines):
		out.append(c + v.rotated(TAU * k / lines))
	for k in lines:
		var d := Vector2.from_angle(axis + PI * k / lines)
		out.append(c + d * 2.0 * v.dot(d) - v)
	return out


## A point of the ground plane, (u, v) cells from the grid's origin: u
## towards the first vanishing point, v towards the second (or across, with
## one point). Its weight w goes to 0 at the horizon; null behind the eye.
func ground(u: float, v: float, near_horizon := 0.02) -> Variant:
	var o := grid_origin
	var v1 := points[0]
	var t := clampf(grid_size / maxf(o.distance_to(v1), 1.0), 0.0001, 0.95)
	var a := t / (1.0 - t)
	var num: Vector2
	var w: float
	if points.size() >= 2:
		var v2 := points[1]
		var t2 := clampf(grid_size / maxf(o.distance_to(v2), 1.0), 0.0001, 0.95)
		var b := t2 / (1.0 - t2)
		num = a * u * v1 + b * v * v2 + o
		w = a * u + b * v + 1.0
	else:  # the second direction across the page, its vanishing point at infinity
		num = a * u * v1 + Vector2(v * grid_size, 0.0) + o
		w = a * u + 1.0
	if w < near_horizon:
		return null
	return num / w


## The grid's lines as polylines on the page: each a run of ground points.
func grid_lines(cells := 16) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	if kind != "perspective" or not grid or points.is_empty() or grid_size <= 0.0 or not infinite.is_empty():
		return out
	var lo := -cells / 2
	for fixed in range(lo, cells + 1):
		for along_u in [true, false]:
			var run := PackedVector2Array()
			for k in range(lo * 4, cells * 4 + 1):
				# Stopped short of the horizon, where the lines crowd into a band.
				var p: Variant = ground(k / 4.0, fixed, 0.12) if along_u else ground(fixed, k / 4.0, 0.12)
				if p == null:
					if run.size() > 1:
						out.append(run)
					run = PackedVector2Array()
					continue
				run.append(p)
			if run.size() > 1:
				out.append(run)
	return out


## Where the grid's handles are: its origin, and one cell along u (its size).
func grid_handles() -> PackedVector2Array:
	var one: Variant = ground(1.0, 0.0)
	return PackedVector2Array([grid_origin, one if one != null else grid_origin])


## The size handle dragged to `p`: the cell as deep as the origin to p,
## measured towards the first vanishing point.
func set_grid_size_by(p: Vector2) -> void:
	var dir := (points[0] - grid_origin).normalized()
	var d := (p - grid_origin).dot(dir)
	if d > 4.0:
		grid_size = d  # ground(1, 0) lies grid_size along that direction


func to_dict() -> Dictionary:
	return {"kind": kind, "points": points, "snap": snap, "lines": lines, "fisheye": fisheye, "lens": lens, "grid": grid, "grid_origin": grid_origin, "grid_size": grid_size,
			"shown": shown, "layer_uid": layer_uid, "everywhere": everywhere,
			"infinite": infinite.keys().map(func(i: int) -> Array: return [i, infinite[i].x, infinite[i].y])}


static func from_dict(d: Dictionary) -> Ruler:
	var r := Ruler.new()
	r.kind = d.get("kind", "perspective")
	r.points = d.get("points", d.get("vps", PackedVector2Array()))  # "vps": before rulers had kinds
	r.snap = d.get("snap", true)
	r.lines = d.get("lines", 1)
	r.fisheye = d.get("fisheye", false)
	r.lens = d.get("lens", 1.0)
	r.grid = d.get("grid", false)
	r.grid_origin = d.get("grid_origin", Vector2.ZERO)
	r.grid_size = d.get("grid_size", 0.0)
	r.shown = d.get("shown", true)
	r.layer_uid = int(d.get("layer_uid", 0))
	r.everywhere = d.get("everywhere", true)
	for e: Array in d.get("infinite", []):
		r.infinite[int(e[0])] = Vector2(e[1], e[2])
	return r
