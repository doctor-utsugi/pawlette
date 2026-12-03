class_name Gradient2DItem
extends Stroke

## A gradient on the page, from the colour (at the first sample) to nothing
## (at the second). Linear: solid before its start and empty past its end,
## as a gradient tool lays one over a whole layer. Circle: solid at its
## middle, fading out to nothing at the radius (CSP's circular gradient).
## Drawn whole; its geometry is its two samples, so moving and transforming
## work on it.


const REACH := 20000.0  # past any page, in every direction
const RIM := 96  # a circle's sides

var shape := "linear"  # or "circle", or "ellipse" (its radii the drag's box, from the middle)
var to_clear := true  # fades to nothing; false: to `end_color` (CSP's main to sub colour), solid past the end
var end_color := Color.WHITE
## CSP's gradient sets: stops [[0..1, Color], ...] over the line (empty: the
## colour to clear or to end_color, as above), and how it goes on past its
## ends: "none" (the end colours, solid), "repeat", "mirror", "clip" (nothing past the ends, CSP's
## do not draw) or "centre" (a linear one both ways from its start, CSP's start from center).
var stops: Array = []
var repeat := "none"
## CSP's dithering: a level's worth of noise over the ramp, so 8 bits per channel do not band.
## Only on a gradient solid all over: on a clear part the noise would show as dust.
var dither := false
var perceptual := false  # CSP 2.0's perceptual gradient mixing (OkLab); drawings from before keep RGB
## CSP's freeform gradient (shape "free"): a colour at each sample, the page between them each
## point's colour weighted by nearness (inverse distance squared).
var free_colors := PackedColorArray()
var _free_tex: ImageTexture
var _free_key := ""
var _free_rect := Rect2()
static var _noise_light: Texture2D
static var _noise_dark: Texture2D

## Gradient sets to start from, as CSP lists some of its own.
const PRESETS := {
	"Rainbow": [[0.0, Color("#e53935")], [0.17, Color("#fb8c00")], [0.33, Color("#fdd835")], [0.5, Color("#43a047")],
			[0.67, Color("#1e88e5")], [0.83, Color("#3949ab")], [1.0, Color("#8e24aa")]],
	"Sky": [[0.0, Color("#1f4e9c")], [0.6, Color("#6fa8e8")], [1.0, Color("#e6f2ff")]],
	"Sunset": [[0.0, Color("#2b1055")], [0.45, Color("#d6336c")], [0.75, Color("#ff8c42")], [1.0, Color("#ffd27f")]],
	"Black to white": [[0.0, Color.BLACK], [1.0, Color.WHITE]],
	"Metal": [[0.0, Color("#3a3a3a")], [0.3, Color("#d9d9d9")], [0.5, Color("#7a7a7a")], [0.72, Color("#f2f2f2")], [1.0, Color("#4a4a4a")]],
}


static func make(a: Vector2, b: Vector2, ink: Color, kind := "linear", end: Variant = null, with_stops := [], repeats := "none") -> Gradient2DItem:
	var g := Gradient2DItem.new()
	g.shape = kind
	g.stops = with_stops.duplicate(true)
	g.repeat = repeats
	if end is Color:
		g.to_clear = false
		g.end_color = end
	g.color = ink
	g.add_sample(a, 1.0)
	g.add_sample(b, 1.0)
	return g


func dithered(on: bool) -> Gradient2DItem:
	dither = on
	return self


func perceptually(on_perceptual: bool) -> Gradient2DItem:
	perceptual = on_perceptual
	return self


## CSP's Flip gradient: its colours the other way round, end to start.
func flipped(on: bool) -> Gradient2DItem:
	if on:
		var st := _plain_stops()
		var back := []
		for k in range(st.size() - 1, -1, -1):
			back.append([1.0 - float(st[k][0]), st[k][1]])
		stops = back
	return self


## A gradient reaches the whole layer (its far side is solid, its near
## side empty but cleared): its bounds say so, or a repaint of any part of
## the layer it does not "touch" would leave it out there.
func add_sample(p: Vector2, pressure: float, _azimuth := 0.0) -> void:
	super(p, pressure)
	_reach()


## Moved or transformed (samples set whole): the reach again, not the box
## round its two points.
func _take_samples(pts: PackedVector2Array, prs: PackedFloat32Array) -> void:
	super(pts, prs)
	_reach()


## How far a circle or an ellipse reaches (an ellipse: its longer radius).
func _radius() -> float:
	var d := points[1] - points[0]
	return maxf(absf(d.x), absf(d.y)) if shape == "ellipse" else d.length()


## A ring of radius r drawn at (u * r * axes): the circle's own, or squashed to the ellipse.
func _axes() -> Vector2:
	if shape != "ellipse":
		return Vector2.ONE
	var d := (points[1] - points[0]).abs()
	return d / maxf(maxf(d.x, d.y), 1.0)


func _reach() -> void:
	if shape == "free":
		bounds = Rect2(-REACH, -REACH, REACH * 2.0, REACH * 2.0)
		return
	if shape in ["circle", "ellipse"] and to_clear and stops.is_empty() and repeat == "none":
		if points.size() >= 2:  # only as far as it reaches
			var r := _radius() + 2.0
			bounds = Rect2(points[0] - Vector2(r, r), Vector2(r, r) * 2.0)
		return
	bounds = Rect2(-REACH, -REACH, REACH * 2.0, REACH * 2.0)


func drawn_whole() -> bool:
	return true


func blank() -> Stroke:
	var g := Gradient2DItem.new()
	g.shape = shape
	g.to_clear = to_clear
	g.end_color = end_color
	g.color = color
	g.opacity = opacity
	g.stops = stops.duplicate(true)
	g.repeat = repeat
	g.dither = dither
	g.free_colors = free_colors.duplicate()
	return g


## Three bands across the page, far wider than it: solid, the ramp, empty.
func draw_on(canvas: CanvasItem) -> void:
	if shape == "free":
		_draw_free(canvas)
		return
	_draw_ramp(canvas)
	if dither and _solid():
		_draw_dither(canvas)


## A freeform gradient made with its first point.
static func make_free(at: Vector2, ink: Color) -> Gradient2DItem:
	var g := Gradient2DItem.new()
	g.shape = "free"
	g.color = ink
	g.free_colors = PackedColorArray([ink])
	g.add_sample(at, 1.0)
	return g


## This freeform gradient with one more point.
func with_point(at: Vector2, ink: Color) -> Gradient2DItem:
	var pts := points.duplicate()
	var prs := pressures.duplicate()
	pts.append(at)
	prs.append(1.0)
	var g := blank() as Gradient2DItem
	g._take_samples(pts, prs)
	g.free_colors.append(ink)
	return g


func _draw_free(canvas: CanvasItem) -> void:
	var n := mini(points.size(), free_colors.size())
	if n == 0:
		return
	var key := "%s|%s|%s" % [points, free_colors, opacity]
	if key != _free_key:
		var box := Rect2(points[0], Vector2.ZERO)
		for i in n:
			box = box.expand(points[i])
		box = box.grow(maxf(maxf(box.size.x, box.size.y), 600.0))
		var side := 256
		var w := maxi(2, roundi(side * box.size.x / maxf(box.size.x, box.size.y)))
		var h := maxi(2, roundi(side * box.size.y / maxf(box.size.x, box.size.y)))
		var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
		for y in h:
			for x in w:
				var p := box.position + Vector2((x + 0.5) / w * box.size.x, (y + 0.5) / h * box.size.y)
				var sum := Color(0, 0, 0, 0)
				var wsum := 0.0
				for i in n:
					var d2 := maxf(p.distance_squared_to(points[i]), 1.0)
					var wt := 1.0 / d2
					sum += free_colors[i] * wt
					wsum += wt
				var c := sum / wsum
				img.set_pixel(x, y, Color(c, c.a * opacity))
		_free_tex = ImageTexture.create_from_image(img)
		_free_rect = box
		_free_key = key
	var mean := Color(0, 0, 0, 0)
	for i in n:
		mean += free_colors[i]
	mean /= n
	canvas.draw_rect(Rect2(-REACH, -REACH, REACH * 2.0, REACH * 2.0), Color(mean, mean.a * opacity))  # far off, every point about as near
	canvas.draw_texture_rect(_free_tex, _free_rect, false)


func _solid() -> bool:
	return opacity >= 0.999 and _stops().all(func(s: Array) -> bool: return (s[1] as Color).a >= 0.999)


## White and black noise, each a hair of alpha, over where the ramp runs: on average they
## cancel, pixel by pixel they nudge it a level up or down.
func _draw_dither(canvas: CanvasItem) -> void:
	if _noise_light == null:
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		var light := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		var dark := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 64:
				var v := rng.randf()
				light.set_pixel(x, y, Color(1, 1, 1, v))
				dark.set_pixel(x, y, Color(0, 0, 0, 1.0 - v))
		_noise_light = ImageTexture.create_from_image(light)
		_noise_dark = ImageTexture.create_from_image(dark)
	var a := points[0]
	var b := points[1]
	var reach := maxf(a.distance_to(b), 1.0)
	var area := Rect2(a - Vector2(reach, reach) * maxf(_axes().x, _axes().y), Vector2(reach, reach) * 2.0 * maxf(_axes().x, _axes().y))
	if shape not in ["circle", "ellipse"]:  # the strip the ramp runs along, turned with it
		canvas.draw_set_transform(a, (b - a).angle())
		area = Rect2(0.0, -REACH, reach, REACH * 2.0) if repeat == "none" else Rect2(-REACH, -REACH, REACH * 2.0, REACH * 2.0)
	for t: Texture2D in [_noise_light, _noise_dark]:
		canvas.draw_texture_rect(t, area, true, Color(1, 1, 1, 1.6 / 255.0 * 2.0))
	canvas.draw_set_transform(Vector2.ZERO, 0.0)


func _draw_ramp(canvas: CanvasItem) -> void:
	var a := points[0]
	var b := points[1]
	if not stops.is_empty() or repeat != "none":
		_draw_stops(canvas, a, b)
		return
	if shape in ["circle", "ellipse"]:
		# A fan of thin triangles, solid at the middle and clear at the rim.
		var r := _radius()
		var axes := _axes()
		var mid := Color(color, color.a * opacity)
		var rim := Color(color, 0.0) if to_clear else Color(end_color, end_color.a * opacity)
		if not to_clear:  # the far colour everywhere past the rim
			canvas.draw_rect(Rect2(-REACH, -REACH, REACH * 2.0, REACH * 2.0), rim)
		for k in RIM:
			var p0 := a + Vector2.from_angle(TAU * k / RIM) * r * axes
			var p1 := a + Vector2.from_angle(TAU * (k + 1) / RIM) * r * axes
			canvas.draw_primitive(PackedVector2Array([a, p0, p1]), PackedColorArray([mid, rim, rim]), PackedVector2Array())
		return
	var d := (b - a).normalized()
	var n := Vector2(-d.y, d.x) * REACH
	var solid := Color(color, color.a * opacity)
	var clear := Color(color, 0.0) if to_clear else Color(end_color, end_color.a * opacity)
	if not to_clear:  # past its end, the far colour solid
		canvas.draw_polygon(PackedVector2Array([b + n, b + d * REACH + n, b + d * REACH - n, b - n]), PackedColorArray([clear, clear, clear, clear]))
	canvas.draw_polygon(PackedVector2Array([a - d * REACH + n, a + n, a - n, a - d * REACH - n]),
			PackedColorArray([solid, solid, solid, solid]))
	canvas.draw_polygon(PackedVector2Array([a + n, b + n, b - n, a - n]), PackedColorArray([solid, clear, clear, solid]))


## The stops it runs through (its own, or the two ends it has without them).
func _stops() -> Array:
	var st := _plain_stops()
	if not perceptual or st.size() < 2:
		return st
	# Drawn as straight colour runs between stops: perceptual mixing laid in as many small runs.
	var dense := [st[0]]
	for k in range(1, st.size()):
		for i in range(1, 9):
			var t := i / 8.0
			dense.append([lerpf(st[k - 1][0], st[k][0], t), ColorMix.mix(st[k - 1][1], st[k][1], t)])
	return dense


func _plain_stops() -> Array:
	if not stops.is_empty():
		return stops
	return [[0.0, color], [1.0, Color(color, 0.0) if to_clear else end_color]]


## The colour at t along one run of the gradient.
static func _at(stops_: Array, t: float) -> Color:
	if t <= stops_[0][0]:
		return stops_[0][1]
	for k in range(1, stops_.size()):
		if t <= stops_[k][0]:
			var span: float = maxf(stops_[k][0] - stops_[k - 1][0], 0.00001)
			return (stops_[k - 1][1] as Color).lerp(stops_[k][1], (t - stops_[k - 1][0]) / span)
	return stops_[-1][1]


## With stops or repeating: bands between the stops, run after run along
## the line (or ring after ring out from the middle), each run reversed in
## "mirror"; past the runs drawn, the end colours, solid.
func _draw_stops(canvas: CanvasItem, a: Vector2, b: Vector2) -> void:
	var st := _stops()
	var tint := func(c: Color) -> Color: return Color(c, c.a * opacity)
	var length := maxf(_radius() if shape == "ellipse" else a.distance_to(b), 1.0)
	var axes := _axes()
	var runs := 0 if repeat in ["none", "clip", "centre"] else mini(ceili(REACH / length), 200)
	var spans := []  # [t0, t1, colour at t0, colour at t1] along the line, in lengths from a
	if repeat == "none":
		spans.append([-REACH / length, 0.0, st[0][1], st[0][1]])
	if repeat == "centre" and shape not in ["circle", "ellipse"]:
		for k in range(1, st.size()):  # the same run turned back the other way
			spans.append([-float(st[k][0]), -float(st[k - 1][0]), st[k][1], st[k - 1][1]])
		spans.append([-REACH / length, -1.0, st[-1][1], st[-1][1]])
	for run in range(-runs if shape not in ["circle", "ellipse"] else 0, runs + 1):
		var flip := repeat == "mirror" and posmod(run, 2) == 1
		for k in range(1, st.size()):
			var t0: float = st[k - 1][0]
			var t1: float = st[k][0]
			var c0: Color = st[k - 1][1]
			var c1: Color = st[k][1]
			if flip:
				spans.append([run + 1.0 - t1, run + 1.0 - t0, c1, c0])
			else:
				spans.append([run + t0, run + t1, c0, c1])
	var far: Color = st[-1][1] if not (repeat == "mirror" and posmod(runs, 2) == 1) else st[0][1]
	if repeat != "clip":
		spans.append([runs + 1.0, REACH / length, far, far])
	if shape in ["circle", "ellipse"]:
		for sp in spans:
			var r0 := maxf(float(sp[0]) * length, 0.0)
			var r1 := maxf(float(sp[1]) * length, 0.0)
			if r1 <= r0:
				continue
			var c0: Color = tint.call(sp[2])
			var c1: Color = tint.call(sp[3])
			for k in RIM:
				var u0 := Vector2.from_angle(TAU * k / RIM) * axes
				var u1 := Vector2.from_angle(TAU * (k + 1) / RIM) * axes
				canvas.draw_primitive(PackedVector2Array([a + u0 * r0, a + u0 * r1, a + u1 * r1, a + u1 * r0]),
						PackedColorArray([c0, c1, c1, c0]), PackedVector2Array())
		return
	var d := (b - a).normalized()
	var n := Vector2(-d.y, d.x) * REACH
	for sp in spans:
		var p0: Vector2 = a + d * float(sp[0]) * length
		var p1: Vector2 = a + d * float(sp[1]) * length
		var c0: Color = tint.call(sp[2])
		var c1: Color = tint.call(sp[3])
		canvas.draw_polygon(PackedVector2Array([p0 + n, p1 + n, p1 - n, p0 - n]), PackedColorArray([c0, c1, c1, c0]))
