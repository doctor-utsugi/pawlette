class_name Stroke
extends RefCounted

## One stroke kept as vector data: every sample the pen delivered, with its
## pressure. It is not drawn from here: InkPainter rasterizes it into the layer,
## and this data is what edits work from.
##
## Treated as immutable once drawn: every edit returns a new Stroke, which is
## what lets undo keep plain snapshots of the stroke list.

const CHUNK := 16  # segments per bounding box in the crossing search

var points := PackedVector2Array()
var pressures := PackedFloat32Array()
var width := 8.0
var color := Color(0.08, 0.08, 0.1)
## The brush's response to pressure, kept per stroke so changing brushes
## never changes what is already drawn: radius runs from min_size (at no
## pressure) to full width, along the pressure curve (Krita's text form, see
## CubicCurve), or along pressure ^ gamma for strokes drawn before curves.
var min_size := 0.05
var gamma := 1.0
var curve := ""

## CSP's "start and end": over this many pixels of length the line narrows
## to nothing at its start and at its end. Part of the stroke, so it can be
## changed after drawing like everything else.
var taper_in := 0.0
var taper_out := 0.0
## Still under the pen: its length is not known yet, so a short start is not
## yet a dot (the rules for short strokes in _taper wait for the lift).
var drawing := false
var _lengths := PackedFloat32Array()
var _radii := PackedFloat32Array()  # see radii()  # distance along the stroke to each sample

## When it was made, in making order across the whole drawing (an edit
## makes a new stroke, so it counts as made then): the timelapse replays
## strokes in this order. Saved; loading moves the clock past it.
var born := 0
static var _clock := 1

static var _curves := {}  # curve text -> CubicCurve: strokes share them


func _init() -> void:
	born = _clock
	_clock += 1


## A loaded stroke keeps its place in the making order.
func set_born(n: int) -> void:
	born = n
	_clock = maxi(_clock, n + 1)
var is_copy := false  # made by Stress, not drawn by hand
var erase := false  # a pixel eraser stroke on a raster layer: takes ink away
var widths := PackedFloat32Array()  # each sample's share of the width (CSP's correct line width); empty, all 1
var mixed := PackedColorArray()  # CSP's colour mixing: the paint's colour at each sample, picked up from the canvas
var mix_lift := 0.0  # CSP's mixing replaces paint: a sample's density short of this takes paint under it away (bare layer picked up)
var alphas := PackedFloat32Array()  # each sample's opacity (CSP's correct opacity on a control point); empty, all 1
var pins := PackedInt32Array()  # samples made control points by hand (CSP's add control point), besides the ones its shape gives
## Paint settings, after Krita's pixel brushes. Dabs build up where they
## overlap ("build-up" mode), so flow is each dab's opacity.
var hardness := 1.0  # 1 a solid disc; down to 0 all falloff (see BrushTip)
var flow := 1.0
var spacing := 0.3  # dab spacing, as a fraction of the radius
## CSP's spacing: dabs that far apart along the line however slowly the pen goes (else one at
## least every sample, which a slow hand crowds: a translucent brush came out darker slow).
var even_spacing := false
var _phase := PackedFloat32Array()  # even spacing: the dabs due by each sample, counted along the line
var _phase_end := Vector2.INF  # the last sample _phase was worked out to, to see it moved
## Scatter (CSP's spray, droplet and decoration brushes): each stamp throws
## `density` dabs up to `scatter` radii from the line, their size, angle,
## opacity and hue varied by the jitters, with the shaped `tip` if any.
## Random but repeatable: seeded by the stroke, so a repaint is the same.
var scatter := 0.0
var density := 1
var size_jitter := 0.0
var angle_jitter := 0.0
var opacity_jitter := 0.0
var hue_jitter := 0.0
var sat_jitter := 0.0  # CSP's colour jitter of the tip: each dab's saturation and brightness, as its hue
var val_jitter := 0.0
var tip := ""  # "" a round dab of the stroke's hardness, else a TipShapes name
var particle := 1.0  # each scattered dab's size, as a fraction of the radius (a spray's specks are small)
var tip_follow := false  # a shaped tip turns with the stroke's direction (calligraphic and textured tips)
var ribbon := ""  # CSP's ribbon brush: a picture from Ribbons laid along the line as a strip, rather than dabs
## CSP's effect lines stay one object: every line of a set shares this id,
## and the set's drag and settings ride on its lines (main.gd makes it again).
var effect_id := 0
var effect := {}
var paper := ""  # what the paper grain is: "" or a PaperTextures name; its strength is `grain`
var paper_scale := 1.0
var pigment := false  # translucent ink laid as paint mixes (Kubelka-Munk), not light: blue over yellow is green
## CSP's dual brush: a second tip stamped along the same line, the stroke
## showing only where both cover. {"tip" (TipShapes name, "" round),
## "size" (of the stroke's width), "scatter"}; empty for none.
var dual := {}
var grain := 0.0  # how much the paper's grain shows through, 0..1
var pressure_flow := false  # pressure also sets each dab's opacity, via the curve
var flow_curve := ""  # the opacity's own pressure curve (CSP's per effector); "" the size's
var scatter_curve := ""  # pressure in, share of the scatter out; "" none (the scatter as set)
var density_curve := ""  # likewise for how many dabs a stamp throws
## CSP's tip direction beyond turning with the line (tip_follow) and at
## random (angle_jitter): "pressure" turns it by up to tip_turn radians as
## pressure goes from none to full; "tilt" points it where the pen leans
## (azimuths, kept per sample for such strokes only).
var tip_angle := ""
var tip_turn := PI
## CSP's tip settings beyond its shape: "thickness" (its height to its width, 1 round; with
## "across" its width to its height),
## "direction" (degrees it is turned by besides the rest), "tips" (several tip names, laid one
## after another), "flip" ("", "x", "y" or "random"), "dry_out" (how far the paint lasts,
## in brush widths: the line breaks into streaks as it runs out, Procreate's dry out) and
## "dry_in" (how far, in widths, the line starts streaky before it is full).
var tip_opts := {}
var azimuths := PackedFloat32Array()
## The whole stroke's opacity, where flow is each dab's: a translucent stroke
## is painted on its own (see Layer.bake) and laid down at this opacity, so
## where it crosses itself it does not darken.
var opacity := 1.0
## Laid down as watercolour: darker where the wash dries at its edges, and
## granulating on the paper. Watercolour strokes are translucent, so they go
## through a bake, and the effect is applied as the bake is laid down.
var watercolor := false
var watercolor_edge := 0.5  # how dark the pooled edge is, 0 none .. 1 strong (CSP's watercolour edge)
var watercolor_vivid := false  # CSP 5.1's "Vivid" edge: brighter, more saturated where the paint pools, not darker
var taper_affects := 0  # what the tapers ease: 0 the size, 1 the opacity, 2 both (CSP's starting and ending)
var sprays := false  # CSP's continuous spraying: paint keeps coming on a clock, held still or moving
var texture_pressure := false  # CSP's texture density by pressure: the grain shows less the harder the pen presses
## CSP's watercolour: going back over the same stroke leaves it as it was (a crossing stroke
## still deepens it). Its bake holds each pass's density in its colour, the last pass's winning.
var flat_wash := false
var crisp_wash := false  # a flat wash cut off sharp where the water reached, as CSP's round watercolour
var replaces := false  # CSP's gouache: laid over its own colour it comes no deeper than one stroke (RunPainter cover)
## CSP's texture settings: "invert", "contrast" (1 as it is), "angle" (degrees) and "mode"
## ("multiply", "subtract" or "compare"); empty, all as they were. A flat wash also reads
## "edge_reach", "bleed" (its feather further out, fading in a curve), "wash_grain" (0: no paper
## mottle, 2: a broad one), "tooth" (true: the round watercolour's cells, "noise": a fine speckle) and "hold".
var texture_opts := {}
var blend := "normal"  # CSP's blending mode of the brush: the stroke over the layer's own paint (BakeDrawer.BLENDS)
var sub_color := Color.WHITE
var sub_mix := 0.0  # CSP's sub colour in the brush: how far a light touch goes towards sub_color
var antialias := 2  # CSP's anti-aliasing: 0 none, 1 weak, 2 medium (the dab as it always was), 3 strong
var bake: SubViewport  # this stroke rasterized alone, while translucent
var bake_origin := Vector2.ZERO
var bake_ready := false
## Colouring inside the lines, or a stroke kept to the selection: the coverage its ink is cut to
## (L8, page px, at keep_origin), so it repaints in order with what is under it. Before, the
## stroke gave way to a picture of the whole box round it, which brought back whatever an undo
## took away under it (squares). The image is never changed once set: shared between copies.
var keep_mask: Image = null
var keep_origin := Vector2.ZERO
var _keep_png := PackedByteArray()
var _keep_tex: ImageTexture = null


func keep_png() -> PackedByteArray:
	if _keep_png.is_empty() and keep_mask:
		_keep_png = keep_mask.save_png_to_buffer()
	return _keep_png


func keep_texture() -> ImageTexture:
	if _keep_tex == null and keep_mask:
		_keep_tex = ImageTexture.create_from_image(keep_mask)
	return _keep_tex


var bake_dropped := false  # its bake was let go for the budget (Layer.trim_bakes): made again when needed
var bounds := Rect2()
var _chunks: Array[Rect2] = []


## All of a saved stroke's samples at once, as add_sample would leave them: opening a painted
## drawing went through hundreds of thousands of samples one call at a time.
func set_samples(pts: PackedVector2Array, prs: PackedFloat32Array, az: PackedFloat32Array) -> void:
	points = pts
	pressures = prs
	if pressures.size() < points.size():
		pressures.resize(points.size())
	azimuths = PackedFloat32Array()
	if tip_angle == "tilt":
		azimuths = az
		azimuths.resize(points.size())
	_lengths.clear()
	_chunks.clear()
	if points.is_empty():
		bounds = Rect2()
		return
	var lo := points[0]
	var hi := points[0]
	var bows := _bows()
	for i in range(1, points.size()):
		var p := points[i]
		var b := points[i - 1].distance_to(p) * 0.25 if bows else 0.0
		lo = Vector2(minf(lo.x, p.x - b), minf(lo.y, p.y - b))
		hi = Vector2(maxf(hi.x, p.x + b), maxf(hi.y, p.y + b))
	bounds = Rect2(lo, hi - lo)


func add_sample(p: Vector2, pressure: float, azimuth := 0.0) -> void:
	if points.is_empty():
		bounds = Rect2(p, Vector2.ZERO)
	else:
		# The curve bows out past its samples by up to about a quarter of a step: kept inside.
		var bow := Vector2.ONE * points[-1].distance_to(p) * (0.25 if _bows() else 0.0)
		bounds = bounds.expand(p + bow).expand(p - bow)
	if not _lengths.is_empty() and _lengths.size() == points.size():
		_lengths.append(_lengths[-1] + points[-1].distance_to(p))
	points.append(p)
	pressures.append(pressure)
	if tip_angle == "tilt" and azimuths.size() == points.size() - 1:
		azimuths.append(azimuth)
	_chunks.clear()


func radius(i: int) -> float:
	var p := clampf(pressures[i], 0.0, 1.0)
	if curve != "":
		if not _curves.has(curve):
			_curves[curve] = CubicCurve.from_string(curve)
		p = _curves[curve].value(p)
	else:
		p = pow(p, gamma)
	var share := widths[i] if i < widths.size() else 1.0
	return width * 0.5 * lerpf(min_size, 1.0, p) * share * (_taper(i) if taper_affects != 1 else 1.0)


## Each dab's opacity at sample i: the flow, scaled by pressure through the
## curve when the brush says so.
func dab_alpha(i: int) -> float:
	var fade := (_taper(i) if taper_affects != 0 else 1.0) * _alpha_share(i)
	if not pressure_flow:
		return flow * fade
	if flat_wash and texture_opts.get("hold", false):
		# CSP's wet wash: where the line lightens it still lies over its own darker paint, which stays
		var k := _pressure_alpha(i)
		var j := i - 1
		while j >= 0 and points[j].distance_to(points[i]) < radius(j):
			k = maxf(k, _pressure_alpha(j))
			j -= 1
		return flow * k * fade
	return flow * _pressure_alpha(i) * fade


func _pressure_alpha(i: int) -> float:
	var p := clampf(pressures[i], 0.0, 1.0)
	var c := flow_curve if flow_curve != "" else curve
	if c != "":
		if not _curves.has(c):
			_curves[c] = CubicCurve.from_string(c)
		p = _curves[c].value(p)
	return p


## A dab's share of the sample's own opacity: dabs overlap about 2 / spacing deep, so each is
## lighter for the line across them to come out at that opacity.
func _alpha_share(i: int) -> float:
	if alphas.is_empty():
		return 1.0
	var a := clampf(alphas[clampi(i, 0, alphas.size() - 1)], 0.0, 1.0)
	if a >= 0.999:
		return 1.0
	return 1.0 - pow(1.0 - a, minf(spacing * 0.5, 1.0))


## A density shared out among the dabs that overlap there (as _alpha_share): laid whole by
## each, a brush that picked up bare layer still came out dark in a few px.
func _share(dens: float) -> float:
	dens = clampf(dens, 0.0, 1.0)
	return dens if dens >= 0.999 else 1.0 - pow(1.0 - dens, minf(spacing * 0.5, 1.0))


## How much of the paint under sample i its mixing takes away, shared as its density is.
func lift_at(i: int) -> float:
	return _share(mix_lift - mixed[clampi(i, 0, mixed.size() - 1)].a) * color.a if not mixed.is_empty() else 0.0


## The colour at sample i: towards the sub colour as the pen presses less, as far as sub_mix.
func color_at(i: int) -> Color:
	var base := color
	if not mixed.is_empty():
		base = mixed[clampi(i, 0, mixed.size() - 1)]
		base.a = color.a * _share(base.a)
	if sub_mix <= 0.0 or pressures.is_empty():
		return base
	var c := base.lerp(sub_color, sub_mix * (1.0 - clampf(pressures[clampi(i, 0, pressures.size() - 1)], 0.0, 1.0)))
	c.a = color.a
	return c


## 1 in the body of the stroke, easing to 0 at the tapered ends.
func _taper(i: int) -> float:
	if taper_in <= 0.0 and taper_out <= 0.0:
		return 1.0
	_length_table()
	var total := _lengths[-1]
	if drawing:
		total = INF  # how long it will be is not known: no dot rule, no sharing yet
	elif total < width * 1.5:
		return 1.0  # a dot, a freckle: tapered from both ends it came out a hairline, as good as gone
	# Tapers longer than the line between them share its length out, so the
	# line still reaches its width (each ate the other's, and it never did).
	var t_in := taper_in
	var t_out := taper_out
	if not drawing and t_in + t_out > total * 0.9:
		var k := total * 0.9 / (t_in + t_out)
		t_in *= k
		t_out *= k
	var f := 1.0
	if t_in > 0.0:
		f = minf(f, smoothstep(0.0, t_in, _lengths[i]))
	if t_out > 0.0:
		f = minf(f, smoothstep(0.0, t_out, _lengths[-1] - _lengths[i]))
	return maxf(f, 0.04)  # a hairline at the very tip, not a gap


## Same look, no samples.
func blank() -> Stroke:
	var s := Stroke.new()
	s.width = width
	s.color = color
	s.min_size = min_size
	s.gamma = gamma
	s.curve = curve
	s.taper_in = taper_in
	s.taper_out = taper_out
	s.drawing = drawing
	s.erase = erase
	s.hardness = hardness
	s.flow = flow
	s.spacing = spacing
	s.even_spacing = even_spacing
	s.scatter = scatter
	s.density = density
	s.size_jitter = size_jitter
	s.angle_jitter = angle_jitter
	s.opacity_jitter = opacity_jitter
	s.hue_jitter = hue_jitter
	s.sat_jitter = sat_jitter
	s.val_jitter = val_jitter
	s.tip = tip
	s.particle = particle
	s.tip_follow = tip_follow
	s.ribbon = ribbon
	s.paper = paper
	s.paper_scale = paper_scale
	s.pigment = pigment
	s.dual = dual.duplicate()
	s.grain = grain
	s.pressure_flow = pressure_flow
	s.opacity = opacity
	s.watercolor = watercolor
	s.watercolor_edge = watercolor_edge
	s.watercolor_vivid = watercolor_vivid
	s.antialias = antialias
	s.sub_color = sub_color
	s.blend = blend
	s.texture_pressure = texture_pressure
	s.flat_wash = flat_wash
	s.crisp_wash = crisp_wash
	s.replaces = replaces
	s.mix_lift = mix_lift
	s.sprays = sprays
	s.texture_opts = texture_opts.duplicate()
	s.sub_mix = sub_mix
	s.taper_affects = taper_affects
	s.flow_curve = flow_curve
	s.scatter_curve = scatter_curve
	s.density_curve = density_curve
	s.tip_angle = tip_angle
	s.tip_opts = tip_opts.duplicate(true)
	s.tip_turn = tip_turn
	s.is_copy = is_copy
	s.keep_mask = keep_mask
	s.keep_origin = keep_origin
	s._keep_png = _keep_png
	s._keep_tex = _keep_tex
	return s


func with_samples(pts: PackedVector2Array, prs: PackedFloat32Array) -> Stroke:
	var s := blank()
	s._take_samples(pts, prs)
	if azimuths.size() == pts.size():  # as many samples (moved, transformed): the pen's lean goes with them
		s.azimuths = azimuths.duplicate()
	if pins.size() > 0 and points.size() == pts.size():
		s.pins = pins.duplicate()  # the same samples: the hand-made control points go with them
	if widths.size() == pts.size():
		s.widths = widths.duplicate()
	if mixed.size() == pts.size():
		s.mixed = mixed.duplicate()
	if alphas.size() == pts.size():
		s.alphas = alphas.duplicate()
	return s


## CSP's pinch: the end nearer `from` drawn to a point over `length` px of the line.
func with_pinched_end(from: Vector2, length: float) -> Stroke:
	var s := with_samples(points, pressures)
	if s.widths.size() != points.size():
		s.widths.resize(points.size())
		s.widths.fill(1.0)
	var table := _length_table()
	var total := table[-1]
	var from_start := points[0].distance_to(from) <= points[-1].distance_to(from)
	for i in points.size():
		var along: float = table[i] if from_start else total - table[i]
		if along < length:
			s.widths[i] *= smoothstep(0.0, 1.0, along / maxf(length, 1.0))
	return s


## Fattened (factor over 1) or thinned where `path` passed, fully within `reach` and
## easing off to nothing at twice that: CSP's correct line width, a stretch at a time.
func with_widths_by(path: PackedVector2Array, reach: float, factor: float) -> Stroke:
	var s := with_samples(points, pressures)
	if s.widths.size() != points.size():
		s.widths.resize(points.size())
		s.widths.fill(1.0)
	for i in points.size():
		var d := INF
		for k in path.size():
			var q := path[k] if path.size() == 1 or k == 0 else Geometry2D.get_closest_point_to_segment(points[i], path[k - 1], path[k])
			d = minf(d, points[i].distance_to(q))
		var t := clampf(2.0 - d / reach, 0.0, 1.0)  # 1 inside reach, 0 past twice
		if t > 0.0:
			s.widths[i] = clampf(s.widths[i] * lerpf(1.0, factor, smoothstep(0.0, 1.0, t)), 0.05, 20.0)
	return s


## The pressure, so the width, of the stretch `path` passed set again from the pen's pressure
## on that pass (`pressures`, one a point of the path), fully within `reach`, easing off to
## twice that: CSP's redraw vector line width.
func with_pressures_from(path: PackedVector2Array, path_pressures: PackedFloat32Array, reach: float) -> Stroke:
	var s := with_samples(points, pressures)
	for i in points.size():
		var d := INF
		var near := 0
		for k in path.size():
			var dk := points[i].distance_to(path[k])
			if dk < d:
				d = dk
				near = k
		var t := clampf(2.0 - d / reach, 0.0, 1.0)
		if t > 0.0 and near < path_pressures.size():
			s.pressures[i] = lerpf(s.pressures[i], path_pressures[near], smoothstep(0.0, 1.0, t))
	s._take_samples(s.points, s.pressures)
	return s


## Sample i made a control point (CSP's add control point: a tap on the line).
func with_pin(i: int) -> Stroke:
	var s := with_samples(points, pressures)
	if i >= 0 and i < points.size() and not s.pins.has(i):
		s.pins.append(i)
		s.pins.sort()
	return s


## Samples set whole (copied as arrays, not one add_sample at a time: the
## eraser cuts long lines into pieces every frame).
func _take_samples(pts: PackedVector2Array, prs: PackedFloat32Array) -> void:
	points = pts.duplicate()
	pressures = prs.duplicate()
	if points.is_empty():
		return
	var lo := points[0]
	var hi := points[0]
	var step := 0.0
	for i in points.size():
		lo = lo.min(points[i])
		hi = hi.max(points[i])
		if i > 0:
			step = maxf(step, points[i].distance_to(points[i - 1]))
	bounds = Rect2(lo, hi - lo).grow(step * 0.25 if _bows() else 0.0)
	_phase.clear()
	_lengths.clear()
	_chunks.clear()
	_radii.clear()


func with_width(w: float) -> Stroke:
	var s := with_samples(points, pressures)
	s.width = w
	return s


func with_taper(t_in: float, t_out: float) -> Stroke:
	var s := with_samples(points, pressures)
	s.taper_in = t_in
	s.taper_out = t_out
	return s


func with_paint(new_flow: float, new_hardness: float, new_grain: float) -> Stroke:
	var s := with_samples(points, pressures)
	s.flow = new_flow
	s.hardness = new_hardness
	s.grain = new_grain
	return s


func with_opacity(o: float) -> Stroke:
	var s := with_samples(points, pressures)
	s.opacity = o
	return s


## How far past its line a stroke's ink can reach: its width, or for a scatter brush where its
## farthest dab lands (thrown up to `scatter` diameters off, `particle` radii wide).
func ink_margin() -> float:
	if not scatters():
		return width
	return maxf(width, width * 0.5 * (scatter * 2.0 + particle * (1.0 + size_jitter)) + 2.0)


## The paint left at `t` of the way into sample i's segment: 1 full, 0 run dry. It starts
## drying a third of the way to "dry_out", over the first "dry_in" it comes in streaky, and
## under a light touch it is streaky all along.
func paint_load(i: int, t := 1.0) -> float:
	var reach := float(tip_opts.get("dry_out", 0.0)) * width
	var come := float(tip_opts.get("dry_in", 0.0)) * width
	if reach <= 0.0 and come <= 0.0:
		return 1.0
	_length_table()
	var d := _lengths[i] if i == 0 else lerpf(_lengths[i - 1], _lengths[i], t)
	var load := 1.0 - smoothstep(reach * 0.3, reach, d) if reach > 0.0 else 1.0
	if come > 0.0:
		load = minf(load, lerpf(0.2, 1.0, smoothstep(0.0, come, d)))
	if not pressures.is_empty():  # a light touch drags the brush dry, a firm one lays it full
		var k := clampi(i, 0, pressures.size() - 1)
		var p := lerpf(pressures[maxi(k - 1, 0)], pressures[k], t) if i > 0 else pressures[k]
		load *= lerpf(0.4, 1.0, smoothstep(0.15, 0.75, p))
	return load


func scatters() -> bool:
	return scatter > 0.0 or density > 1 or tip != "" or size_jitter > 0.0 or angle_jitter > 0.0 or not tip_opts.is_empty()


## Laid down from a bake of its own (rendered alone, then put on the layer
## once): translucent strokes, so their dabs never stack up darker; and
## textured ones, so the paper texture shows once through the whole stroke
## rather than once a dab (overlapping dabs filled it in).
func translucent() -> bool:
	if erase:  # a partial erase: taken away once, at its opacity, however its dabs overlap
		return opacity < 0.999 and not drawn_whole()
	return (opacity < 0.999 or grain > 0.02 or not dual.is_empty() or blend != "normal" or keep_mask != null) and not drawn_whole()


## The dual brush's line: this one's samples, in white, with the second
## tip's shape, size and scatter, to cut this stroke with (see Layer).
func dual_stroke() -> Stroke:
	var d := Stroke.new()
	d._take_samples(points, pressures)
	d.width = width * float(dual.get("size", 1.0))
	d.color = Color.WHITE
	d.min_size = min_size
	d.gamma = gamma
	d.curve = curve
	d.taper_in = taper_in
	d.taper_out = taper_out
	d.tip = dual.get("tip", "")
	d.hardness = 0.4  # a soft second tip: its edges grade the cut
	d.spacing = 0.9  # a diameter apart, gaps between: what the cut is for
	d.scatter = float(dual.get("scatter", 0.0))
	d.density = 2 if d.scatter > 0.0 else 1
	# CSP: the second tip turns as the main one does (its tilt, its direction), unless set to tumble.
	d.tip_angle = tip_angle
	d.azimuths = azimuths
	d.tip_follow = tip_follow
	d.angle_jitter = float(dual.get("tumble", 1.0)) if d.tip != "" else 0.0  # strokes from before: tumbling, as they were
	d.particle = 1.0
	return d


## Items drawn in one go rather than stamped (lettering, balloons): their
## opacity is applied as they are drawn, and they repaint whole.
func drawn_whole() -> bool:
	return false


## Whether its samples are a curve through them (a line), not corners (a box, a panel, a patch).
func _bows() -> bool:
	return not drawn_whole()


func with_color(c: Color) -> Stroke:
	var s := with_samples(points, pressures)
	s.color = c
	return s


## The stroke bent, as CSP's line-correcting tools bend a vector line: the
## sample at `at` (a param) moves by `by`, and its neighbours along the line
## follow, less the further they are, to nothing at `reach` px of length.
func bent(at: float, by: Vector2, reach: float) -> Stroke:
	var lengths := _length_table()
	var at_length := lerpf(lengths[floori(at)], lengths[mini(floori(at) + 1, lengths.size() - 1)], at - floori(at))
	var pts := points.duplicate()
	for i in pts.size():
		var d := absf(lengths[i] - at_length)
		if d < reach:
			pts[i] += by * 0.5 * (1.0 + cos(PI * d / reach))
	return with_samples(pts, pressures)


## Fewer samples along the same line (Ramer-Douglas-Peucker): a sample stays
## only if dropping it would move the line more than `tolerance` px. The ends
## always stay, and so does the pressure of every sample kept.
func simplified(tolerance: float) -> Stroke:
	if points.size() < 3:
		return with_samples(points, pressures)
	var pts := PackedVector2Array()
	var prs := PackedFloat32Array()
	for i in control_points(tolerance):
		pts.append(points[i])
		prs.append(pressures[i])
	return with_samples(pts, prs)


## The samples that make the line's shape, by index (Ramer-Douglas-Peucker,
## as simplified() keeps them): CSP's control points, for editing a line.
func control_points(tolerance: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	if points.size() < 3:
		for i in points.size():
			out.append(i)
		return out
	var keep := PackedByteArray()
	keep.resize(points.size())
	keep[0] = 1
	keep[points.size() - 1] = 1
	var stack: Array[Vector2i] = [Vector2i(0, points.size() - 1)]
	while not stack.is_empty():
		var span: Vector2i = stack.pop_back()
		var worst := 0.0
		var at := -1
		for i in range(span.x + 1, span.y):
			var d := _distance_to_chord(points[i], points[span.x], points[span.y])
			if d > worst:
				worst = d
				at = i
		if at >= 0 and worst > tolerance:
			keep[at] = 1
			stack.append(Vector2i(span.x, at))
			stack.append(Vector2i(at, span.y))
	for i in pins:
		if i >= 0 and i < points.size():
			keep[i] = 1
	for i in points.size():
		if keep[i]:
			out.append(i)
	return out


## Control point k (of `controls`, from control_points) moved by `by`: the
## samples between it and the control points either side follow, less the
## further along they are, so the line stays in one smooth piece.
func moved_point(controls: PackedInt32Array, k: int, by: Vector2) -> Stroke:
	var lengths := _length_table()
	var at := controls[k]
	var from := controls[k - 1] if k > 0 else at
	var to := controls[k + 1] if k + 1 < controls.size() else at
	var pts := points.duplicate()
	# A straight run beside the point stays straight (CSP 4.0): moved evenly along it, not eased.
	var straight_before := _straight_between(from, at)
	var straight_after := _straight_between(at, to)
	for i in range(from, to + 1):
		var span := (lengths[at] - lengths[from]) if i <= at else (lengths[to] - lengths[at])
		var f := clampf(1.0 if span <= 0.0 else 1.0 - absf(lengths[i] - lengths[at]) / span, 0.0, 1.0)
		var even := straight_before if i <= at else straight_after
		pts[i] += by * (f if even else 0.5 - 0.5 * cos(PI * f))
	return with_samples(pts, pressures)


## Whether the samples from a to b lie on the straight line between them (within a pixel).
func _straight_between(a: int, b: int) -> bool:
	if b - a < 2:
		return true
	var p := points[a]
	var q := points[b]
	var d := q - p
	if d.length_squared() < 1.0:
		return false
	for i in range(a + 1, b):
		if absf(d.cross(points[i] - p)) / d.length() > 1.0:
			return false
	return true


## Control point k taken out: the samples between its neighbours go, and the
## line runs straight on through them (the curve smooths it); at an end, the
## line ends at the next control point instead.
func without_point(controls: PackedInt32Array, k: int) -> Stroke:
	var pts := PackedVector2Array()
	var prs := PackedFloat32Array()
	var lo := controls[k - 1] if k > 0 else -1
	var hi := controls[k + 1] if k + 1 < controls.size() else points.size()
	var az := PackedFloat32Array()
	var moved := PackedInt32Array()  # each pin's new index, the samples between taken out
	moved.resize(points.size())
	for i in points.size():
		moved[i] = -1
		if i <= lo or i >= hi:
			moved[i] = pts.size()
			pts.append(points[i])
			prs.append(pressures[i])
			if azimuths.size() == points.size():
				az.append(azimuths[i])
	var s := with_samples(pts, prs)
	s.azimuths = az
	for i in pins:
		if i < moved.size() and moved[i] >= 0:
			s.pins.append(moved[i])
	return s


## Control point k made a corner, the line either side running straight into it; a corner
## already, made smooth again, a curve through it and its neighbouring control points
## (CSP's switch corner). The samples stay as many, only moved.
func with_corner(controls: PackedInt32Array, k: int) -> Stroke:
	if k <= 0 or k >= controls.size() - 1:
		return self
	var lo := controls[k - 1]
	var at := controls[k]
	var hi := controls[k + 1]
	var lengths := _length_table()
	var straight := true
	for i in range(lo + 1, hi):
		var a := points[lo] if i < at else points[at]
		var b := points[at] if i < at else points[hi]
		if i != at and _distance_to_chord(points[i], a, b) > 0.75:
			straight = false
			break
	var pts := points.duplicate()
	var p0 := points[controls[k - 2]] if k >= 2 else points[lo] * 2.0 - points[at]
	var p4 := points[controls[k + 2]] if k + 2 < controls.size() else points[hi] * 2.0 - points[at]
	var halves := [[lo, at, p0, points[hi]], [at, hi, points[lo], p4]]
	for h: Array in halves:
		var from: int = h[0]
		var to: int = h[1]
		var span := maxf(lengths[to] - lengths[from], 0.0001)
		var seg := [points[from], (points[to] - (h[2] as Vector2)) * 0.5, points[to], ((h[3] as Vector2) - points[from]) * 0.5]
		for i in range(from + 1, to):
			var t := (lengths[i] - lengths[from]) / span
			pts[i] = Stroke.curve_at(seg, t) if straight else points[from].lerp(points[to], t)
	var s := with_samples(pts, pressures)
	return s.with_pin(at) if not s.pins.has(at) else s


## Control point k's opacity set to `alpha`, the samples towards the control points either
## side easing back to what they had (CSP's correct opacity).
func with_alpha(controls: PackedInt32Array, k: int, alpha: float) -> Stroke:
	var lengths := _length_table()
	var at := controls[k]
	var from := controls[k - 1] if k > 0 else at
	var to := controls[k + 1] if k + 1 < controls.size() else at
	var s := with_samples(points, pressures)
	if s.alphas.size() != points.size():
		s.alphas.resize(points.size())
		s.alphas.fill(1.0)
	for i in range(from, to + 1):
		var span := (lengths[at] - lengths[from]) if i <= at else (lengths[to] - lengths[at])
		var f := 1.0 if span <= 0.0 else 1.0 - absf(lengths[i] - lengths[at]) / span
		s.alphas[i] = lerpf(s.alphas[i], alpha, 0.5 - 0.5 * cos(PI * clampf(f, 0.0, 1.0)))
	return s


func alpha_at(i: int) -> float:
	return alphas[i] if i < alphas.size() else 1.0


## This stroke and `other` as one line, joined where their ends are closest;
## the result keeps this stroke's look.
func joined(other: Stroke) -> Stroke:
	var a := points
	var b := other.points
	var pa := pressures
	var pb := other.pressures
	# Of the four ways two lines can meet end to end, take the shortest gap.
	var options := [
		[a[-1].distance_to(b[0]), false, false],
		[a[-1].distance_to(b[-1]), false, true],
		[a[0].distance_to(b[0]), true, false],
		[a[0].distance_to(b[-1]), true, true],
	]
	options.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	if options[0][1]:
		a = _reversed(a)
		pa = _reversed_f(pa)
	if options[0][2]:
		b = _reversed(b)
		pb = _reversed_f(pb)
	var pts := a.duplicate()
	pts.append_array(b)
	var prs := pa.duplicate()
	prs.append_array(pb)
	return with_samples(pts, prs)


## The closest gap between an end of this stroke and an end of `other`.
func end_gap(other: Stroke) -> float:
	return minf(minf(points[0].distance_to(other.points[0]), points[0].distance_to(other.points[-1])),
			minf(points[-1].distance_to(other.points[0]), points[-1].distance_to(other.points[-1])))


## Where the dabs of a widely spaced stroke (spacing over one radius) fall
## between sample i-1 and sample i, as fractions of that segment: every
## `step` px of the distance along the stroke, counted from its start, so the
## gaps hold however densely the pen reported (a dab per sample, as closer
## spacings get, would close them up). With the dab's number, for its dice.
func spaced_dabs(i: int) -> Array:  # of [t, n]
	var step := maxf(width * 0.5 * spacing, 1.0)
	if i == 0:
		return [[1.0, 0]]
	var table := _length_table()
	var a := table[i - 1]
	var b := table[i]
	if sprays and b - a < 0.01:  # held still and spraying: a stamp all the same, its dice its own
		return [[1.0, 1000000 + i]]
	var out := []
	for n in range(floori(a / step) + 1, floori(b / step) + 1):
		out.append([(n * step - a) / maxf(b - a, 0.0001), n])
	return out


## Even spacing's dabs between sample i - 1 and i: [t along the segment, dab number], one each
## `spacing` radii (the radius there) along the line.
func even_dabs(i: int) -> Array:
	if not _phase.is_empty() and (_phase.size() > points.size() or points[_phase.size() - 1] != _phase_end):
		_phase.resize(maxi(0, mini(_phase.size(), points.size()) - 3))  # the line's end was redrawn
	while _phase.size() <= i:
		var k := _phase.size()
		_phase.append(0.0 if k == 0 else _phase[k - 1] + points[k - 1].distance_to(points[k]) / maxf(radius(k) * spacing, 0.5))
	_phase_end = points[_phase.size() - 1]
	if i == 0:
		return [[1.0, 0]]
	var a := _phase[i - 1]
	var b := _phase[i]
	var out := []
	for n in range(floori(a) + 1, floori(b) + 1):
		out.append([(n - a) / maxf(b - a, 0.0001), n])
	if i == 1 and out.is_empty() and b > a:
		out.append([1.0, floori(b)])  # the first move gets a dab however short: a 1 px tap leaves a dot, as in CSP
	return out


## The curve the line follows from sample i-1 to sample i, as Hermite end
## points and tangents [p1, m1, p2, m2] for curve_at(): centripetal
## Catmull-Rom through the samples either side, which passes through every
## sample without the loops and overshoots of the uniform kind. Pen samples
## come several px apart on a quick line (3 to 12 typically, up to 20), and
## joined straight they showed as corners on every curve. Past either end the
## neighbour is the next sample mirrored, so an end runs on straight.
func segment(i: int) -> Array:
	var p1 := points[i - 1]
	var p2 := points[i]
	var p0 := points[i - 2] if i >= 2 else p1 * 2.0 - p2
	var p3 := points[i + 1] if i + 1 < points.size() else p2 * 2.0 - p1
	var d0 := sqrt(maxf(p0.distance_to(p1), 0.0001))
	var d1 := sqrt(maxf(p1.distance_to(p2), 0.0001))
	var d2 := sqrt(maxf(p2.distance_to(p3), 0.0001))
	if d1 < 0.05:
		return [p1, Vector2.ZERO, p2, Vector2.ZERO]  # no length to bend
	var m1 := ((p1 - p0) / d0 - (p2 - p0) / (d0 + d1) + (p2 - p1) / d1) * d1
	var m2 := ((p2 - p1) / d1 - (p3 - p1) / (d1 + d2) + (p3 - p2) / d2) * d1
	return [p1, m1, p2, m2]


## A point along a segment(), t from 0 (sample i-1) to 1 (sample i).
static func curve_at(seg: Array, t: float) -> Vector2:
	var t2 := t * t
	var t3 := t2 * t
	return seg[0] * (2.0 * t3 - 3.0 * t2 + 1.0) + seg[1] * (t3 - 2.0 * t2 + t) \
			+ seg[2] * (3.0 * t2 - 2.0 * t3) + seg[3] * (t3 - t2)


## Each sample's half-width, worked out once (a finished stroke never changes;
## the eraser asks for it thousands of times a frame on a crowded page).
func radii() -> PackedFloat32Array:
	if _radii.size() != points.size():
		_radii.resize(points.size())
		for i in points.size():
			_radii[i] = radius(i)
	return _radii


func _length_table() -> PackedFloat32Array:
	if _lengths.size() != points.size():
		_lengths.resize(points.size())
		_lengths[0] = 0.0
		for k in range(1, points.size()):
			_lengths[k] = _lengths[k - 1] + points[k - 1].distance_to(points[k])
	return _lengths


static func _distance_to_chord(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 == 0.0:
		return p.distance_to(a)
	return p.distance_to(a + ab * clampf((p - a).dot(ab) / l2, 0.0, 1.0))


static func _reversed(v: PackedVector2Array) -> PackedVector2Array:
	var out := v.duplicate()
	out.reverse()
	return out


static func _reversed_f(v: PackedFloat32Array) -> PackedFloat32Array:
	var out := v.duplicate()
	out.reverse()
	return out


## The stroke through an affine transform: its points mapped, and its width
## and tapers scaled by how much the transform scales area.
func transformed(xform: Transform2D) -> Stroke:
	var pts := points.duplicate()
	for i in pts.size():
		pts[i] = xform * pts[i]
	var s := with_samples(pts, pressures)
	for i in s.azimuths.size():  # the lean turned (or mirrored) with the stroke
		s.azimuths[i] = xform.basis_xform(Vector2.from_angle(s.azimuths[i])).angle()
	if xform.basis_xform(Vector2.RIGHT) == Vector2.RIGHT and xform.basis_xform(Vector2.DOWN) == Vector2.DOWN:
		s.keep_origin = keep_origin + xform.origin
	else:
		s.keep_mask = null  # turned or scaled: its cut no longer fits it
	var k := sqrt(absf(xform.determinant()))
	s.width = width * k
	s.taper_in = taper_in * k
	s.taper_out = taper_out * k
	return s


func translated(by: Vector2) -> Stroke:
	var pts := points.duplicate()
	for i in pts.size():
		pts[i] += by
	var s := with_samples(pts, pressures)
	s.keep_origin = keep_origin + by
	return s


## A position along the stroke: the integer part picks the segment, the
## fraction how far along it.
func point_at(param: float) -> Vector2:
	var i := clampi(floori(param), 0, points.size() - 1)
	if i >= points.size() - 1:
		return points[i]
	return points[i].lerp(points[i + 1], param - i)


func pressure_at(param: float) -> float:
	var i := clampi(floori(param), 0, points.size() - 1)
	if i >= points.size() - 1:
		return pressures[i]
	return lerpf(pressures[i], pressures[i + 1], param - i)


## The part of the stroke between two params, with exact interpolated ends.
## The page rect the stretch between two params covers, ink and all.
func bounds_between(from: float, to: float) -> Rect2:
	var r := Rect2(point_at(from), Vector2.ZERO).expand(point_at(to))
	for i in range(floori(from) + 1, ceili(to)):
		r = r.expand(points[i])
	return r.grow(width * 0.5 + 2.0)


func slice(from: float, to: float) -> Stroke:
	var s := blank()
	# A cut end is a clean end: only the stroke's own ends keep their tapers.
	if from > 0.0:
		s.taper_in = 0.0
	if to < points.size() - 1:
		s.taper_out = 0.0
	var a := floori(from) + 1
	var b := ceili(to)
	var pts := PackedVector2Array([point_at(from)])
	var prs := PackedFloat32Array([pressure_at(from)])
	if b > a:
		pts.append_array(points.slice(a, b))
		prs.append_array(pressures.slice(a, b))
	pts.append(point_at(to))
	prs.append(pressure_at(to))
	s._take_samples(pts, prs)
	if azimuths.size() == points.size():  # cut with the line, each end's from its sample
		var az := PackedFloat32Array([azimuths[clampi(floori(from), 0, points.size() - 1)]])
		if b > a:
			az.append_array(azimuths.slice(a, b))
		az.append(azimuths[clampi(ceili(to), 0, points.size() - 1)])
		s.azimuths = az
	s.widths = _cut_f(widths, from, to)
	s.alphas = _cut_f(alphas, from, to)
	if mixed.size() == points.size():
		var mx := PackedColorArray([mixed[floori(from)].lerp(mixed[mini(floori(from) + 1, points.size() - 1)], from - floori(from))])
		if b > a:
			mx.append_array(mixed.slice(a, b))
		mx.append(mixed[floori(to)].lerp(mixed[mini(floori(to) + 1, points.size() - 1)], to - floori(to)))
		s.mixed = mx
	return s


## A per-sample list cut as slice() cuts the samples (empty stays empty).
func _cut_f(list: PackedFloat32Array, from: float, to: float) -> PackedFloat32Array:
	if list.size() != points.size():
		return PackedFloat32Array()
	var at := func(f: float) -> float: return lerpf(list[floori(f)], list[mini(floori(f) + 1, list.size() - 1)], f - floori(f))
	var out := PackedFloat32Array([at.call(from)])
	if ceili(to) > floori(from) + 1:
		out.append_array(list.slice(floori(from) + 1, ceili(to)))
	out.append(at.call(to))
	return out


## Bounding boxes of CHUNK-segment runs, so a crossing search skips most of a
## long stroke without testing its segments one by one.
func chunks() -> Array[Rect2]:
	if _chunks.is_empty() and points.size() >= 2:
		for c in range(0, points.size() - 1, CHUNK):
			var r := Rect2(points[c], Vector2.ZERO)
			for j in range(c + 1, mini(c + CHUNK, points.size() - 1) + 1):
				r = r.expand(points[j])
			_chunks.append(r.grow(1))
	return _chunks


## Weighted moving average (1-2-3-2-1) of positions and pressure, ends pinned.
## Each pass irons out more of the hand's wobble.
## CSP's smart smoothing: the shake taken out of the line as drawn, its
## corners kept. Corners (a turn of more than 55 degrees across about a
## brush and a half either way) stay pinned, and the runs between them are
## smoothed along their length (see below). `level` 1 to 3: light, medium,
## strong.
func smart_smoothed(level: int) -> Stroke:
	var n := points.size()
	if n < 5 or level <= 0:
		return with_samples(points, pressures)
	var lengths := _length_table()
	var reach := maxf(width * 1.5, 10.0)
	var pinned := PackedByteArray()
	pinned.resize(n)
	pinned[0] = 1
	pinned[n - 1] = 1
	var turn := PackedFloat32Array()
	turn.resize(n)
	var back := 0
	var ahead := 0
	for i in range(1, n - 1):
		while back < i and lengths[i] - lengths[back + 1] >= reach:
			back += 1
		ahead = maxi(ahead, i)
		while ahead < n - 1 and lengths[ahead] - lengths[i] < reach:
			ahead += 1
		var a := points[i] - points[back]
		var b := points[ahead] - points[i]
		if a.length() > 0.5 and b.length() > 0.5:
			turn[i] = absf(a.angle_to(b))
	for i in range(1, n - 1):  # the sharpest sample of each bend is its corner
		if turn[i] > deg_to_rad(55.0) and turn[i] >= turn[i - 1] and turn[i] >= turn[i + 1]:
			pinned[i] = 1
	# Each run between pins smoothed on its own, by a Gaussian along its
	# length (sigma level x the brush, at least 8 px): a hand's shake, whose
	# waves are a few brush widths long, goes; the run's ends stay put.
	var sigma := maxf(width, 8.0) * level
	var pts := points.duplicate()
	var prs := pressures.duplicate()
	var start := 0
	for end in range(1, n):
		if pinned[end] == 0:
			continue
		var lo := start
		for i in range(start + 1, end):
			var acc := Vector2.ZERO
			var pr := 0.0
			var w := 0.0
			while lengths[lo] < lengths[i] - sigma * 2.5:
				lo += 1
			var j := lo
			while j <= end and lengths[j] <= lengths[i] + sigma * 2.5:
				var d := (lengths[j] - lengths[i]) / sigma
				var wj := exp(-0.5 * d * d)
				acc += points[j] * wj
				pr += pressures[j] * wj
				w += wj
				j += 1
			# Near a pin the window is cut short on one side, which would pull
			# the line in; the pin's side is mirrored to keep it centred.
			var room := minf(lengths[i] - lengths[start], lengths[end] - lengths[i])
			var k := clampf(room / (sigma * 2.5), 0.0, 1.0)
			pts[i] = points[i].lerp(acc / w, k)
			prs[i] = lerpf(pressures[i], pr / w, k)
		start = end
	return with_samples(pts, prs)


func smoothed() -> Stroke:
	var n := points.size()
	if n < 3:
		return with_samples(points, pressures)
	var s := blank()
	for i in n:
		var az := azimuths[i] if azimuths.size() == n else 0.0
		if i == 0 or i == n - 1:
			s.add_sample(points[i], pressures[i], az)
			continue
		var acc := Vector2.ZERO
		var pr := 0.0
		var w := 0.0
		for k in range(-2, 3):
			var j := clampi(i + k, 0, n - 1)
			var wk := 3.0 - absf(k)
			acc += points[j] * wk
			pr += pressures[j] * wk
			w += wk
		s.add_sample(acc / w, pr / w, az)
	return s


func _notification(what: int) -> void:
	# A stroke dropped from history takes its bake with it.
	if what == NOTIFICATION_PREDELETE and is_instance_valid(bake):
		bake.queue_free()


## A pressure curve's value at sample i (`text` as CubicCurve takes it), or
## 1 with no curve: how much of an effector pressure leaves.
func curve_value(text: String, i: int) -> float:
	if text == "":
		return 1.0
	if not _curves.has(text):
		_curves[text] = CubicCurve.from_string(text)
	return _curves[text].value(clampf(pressures[i], 0.0, 1.0))


## The tip's turn at sample i from pressure or the pen's lean (see tip_angle).
func tip_turn_at(i: int) -> float:
	var by := deg_to_rad(float(tip_opts.get("direction", 0.0)))
	match tip_angle:
		"pressure":
			return clampf(pressures[i], 0.0, 1.0) * tip_turn + by
		"tilt":
			return (azimuths[i] if i < azimuths.size() else 0.0) + by
	if tip_angle.begins_with("fixed:"):  # a nib held at one angle, in degrees: calligraphy
		return deg_to_rad(tip_angle.trim_prefix("fixed:").to_float()) + by
	return by
