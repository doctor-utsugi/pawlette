class_name InkPainter
extends Node2D

## Lives inside a SubViewport that is never cleared, so every piece of ink is
## drawn exactly once: a frame costs what arrived since the previous frame, not
## everything on the canvas.
##
## Ink is stamped: a soft round dab every fraction of the radius along the
## stroke, the way raster brush engines work. Every dab is the same texture, so
## Godot batches them, where an antialiased draw_circle() built a fresh polygon
## (and a GPU buffer) per call and exhausted them on big repaints.

const DABS_PER_FRAME := 20000  # a big repaint is spread over frames, not one

## What every painter spent working out dabs since main.gd last reported it (PENPERF).
static var perf_usec := 0
static var perf_dabs := 0

var budget := DABS_PER_FRAME
## A repaint painted out of sight is spread by time too: 20000 dabs are over 100 ms on the tablet.
## All the sliced painters share each frame's slice_usec.
var sliced := false
## The run before this one: it draws nothing while that one has strokes left, so the order holds.
var after: InkPainter
## With the pen down the slice leaves the frame its 60 fps. With it up nothing on screen moves
## while a view sharpens, so it takes most of two refreshes and is through far sooner.
const SLICE_PEN_USEC := 8000
const SLICE_IDLE_USEC := 24000
static var slice_usec := SLICE_IDLE_USEC  # main.gd sets it each frame
static var _slice_frame := -1
static var _slice_left := 0
## Stamps every stroke as it is, opacity aside: for painters that rasterize
## one stroke on its own (a stroke's bake, the wet layer). Otherwise a
## translucent stroke is laid down from its bake, at its opacity.
var raw := false
var _lift := false  # this job lays a mixing stroke's erase pass (Stroke.lift_at)
## Where a translucent stroke's bake comes from: s -> [texture, rect on the
## page, ready]. Unset, the stroke's own (page-resolution) bake; a sharp
## layer passes its own, at the screen's resolution (Layer.paint_sharp).
var bake_of: Callable
var bake_used: Callable  # told (stroke) once a bake from bake_of has been drawn: it may go
## Set while repainting a region (RegionRepaint): segments wholly outside it
## are skipped before a single dab is worked out (the region's clip would
## throw their ink away anyway). Erasing on a crowded page worked out over a
## hundred thousand dabs a frame for that, nearly all of them clipped.
var clip := Rect2()
## A pigment run lays one bake a frame: its shader reads the layer through the
## screen copy, made once a frame, so a second bake would read it stale.
var one_bake_a_frame := false
var _pending: Array = []
var _has_commands := false  # the last redraw drew something, still held by the canvas item
var _left_over := false  # the last frame's draw did not get through its queue
var _in_frame := false  # _draw is running inside a frame's own redraw  # [stroke, next sample to draw, last sample to draw, show samples]
var _dab: Texture2D
var _rng := RandomNumberGenerator.new()  # scatter's dice, seeded per stamp so a repaint repeats it
var _bakes: BakeDrawer  # lays bakes (premultiplied viewport textures) down as plain colour, on a plain run


func _ready() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED  # a ribbon's picture runs on along its strip
	_dab = dab_texture()
	_bakes = BakeDrawer.new()
	add_child(_bakes)
	_aliased = RenderingServer.canvas_item_create()
	RenderingServer.canvas_item_set_parent(_aliased, get_canvas_item())
	RenderingServer.canvas_item_set_default_texture_filter(_aliased, RenderingServer.CANVAS_ITEM_TEXTURE_FILTER_NEAREST)
	RenderingServer.canvas_item_set_use_parent_material(_aliased, true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _aliased.is_valid():
		RenderingServer.free_rid(_aliased)


static var _shared_dabs := {}
static var _hard_level := {}  # the shared hard dabs -> their anti-aliasing
static var _edge_dabs := {}  # Vector3i(antialias, size bucket, spacing in 20ths) -> [texture, rect radius / ink radius]
var _spacing := 0.0  # the dabs being laid: how far apart, in radii (0: not evenly)
const EDGE_PX := [0.0, 0.5, 1.0, 2.0]  # CSP's anti-aliasing: the edge's blur in page px, at any brush size
const EDGE_AT := 0.988  # where the hard dab's edge has always been, in radii: line widths stay as fitted
const SPECK_PX := 2.5  # a spray's speck smaller than this radius, in px, is drawn as a circle


## The hard dab for radius r, its edge EDGE_PX[antialias] px wide at any size (a share of the radius
## was a third of a pixel on a 10 px pen: jagged). [texture, size over r].
static func _edge_dab(antialias: int, r: float, spacing := 0.0) -> Array:
	var band: float = EDGE_PX[antialias]
	var bucket := roundi(log(band / maxf(r, 0.05)) / log(2.0) * 4.0)
	var key := Vector3i(antialias, bucket, roundi(spacing * 20.0))
	if not _edge_dabs.has(key):
		var rb := band / pow(2.0, bucket / 4.0)
		var profile := _edge_profile(rb, band, roundi(spacing * 20.0) / 20.0)
		var reach: float = profile[1]
		var table: PackedFloat32Array = profile[0]
		var grow := reach / rb + band * 0.25 / rb
		var size := clampi(nearest_po2(ceili(8.0 * grow * rb / band)), 16, 512)
		# Made by the engine: pixel by pixel here, a big brush's first stroke stalled for 0.1 s.
		var ramp := Gradient.new()
		var offsets := PackedFloat32Array()
		var colors := PackedColorArray()
		for k in table.size():
			offsets.append(reach * k / (table.size() - 1) / (grow * rb))
			colors.append(Color(1, 1, 1, table[k]))
		offsets.append(1.0)
		colors.append(Color(1, 1, 1, 0))
		ramp.offsets = offsets
		ramp.colors = colors
		var tex := GradientTexture2D.new()
		tex.gradient = ramp
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = size
		tex.height = size
		_edge_dabs[key] = [tex, grow]
	return _edge_dabs[key]


## A hard dab's opacity by distance, [table, reach]: the blur mostly inside the radius, as CSP's, and solved
## so that dabs `spacing` radii apart add up to that edge (laid over each other they hardened it).
static func _edge_profile(r: float, band: float, spacing: float) -> Array:
	const N := 96
	var c := maxf(EDGE_AT * r - 0.3 * band, EDGE_AT * r * 0.3)
	var reach := c + 0.5 * band
	var table := PackedFloat32Array()
	table.resize(N)
	for k in N:
		table[k] = clampf((c - reach * k / (N - 1)) / band + 0.5, 0.0, 1.0)
	var step := maxf(r * spacing, 0.5)
	if spacing <= 0.0 or step >= 2.0 * sqrt(2.0 * r * band):
		return [table, reach]  # too far apart to overlap at the edge
	var h0 := maxf(c - band, 0.0)
	var hs := PackedFloat32Array()
	for n in 16:
		hs.append(lerpf(h0, reach, n / 15.0))
	for it in 8:
		var fix := PackedFloat32Array()
		for h in hs:
			var got := 0.0
			for ph in 4:
				var clear := 1.0
				var u := -floorf(reach / step) * step + step * ph / 4.0
				while u < reach:
					var d := sqrt(h * h + u * u)
					if d < reach:
						var at := d / reach * (N - 1)
						var j := mini(floori(at), N - 2)
						clear *= 1.0 - lerpf(table[j], table[j + 1], at - j)
					u += step
				got += (1.0 - clear) / 4.0
			var want := clampf((c - h) / band + 0.5, 0.0, 1.0)
			var dw := -log(clampf(1.0 - want, 0.0001, 1.0))
			var dg := -log(clampf(1.0 - got, 0.0001, 1.0))
			fix.append(clampf(dw / dg, 0.5, 2.0) if dg > 0.000001 else 1.0)
		for k in N:
			var d := reach * k / (N - 1)
			if d < h0:
				continue
			var f := fix[mini(floori((d - h0) / (reach - h0) * 15.0), 15)]
			table[k] = 1.0 - exp(log(clampf(1.0 - table[k], 0.0001, 1.0)) * f)
	return [table, reach]
## Anti-aliasing "none": its dabs sampled pixel by pixel, never blended. A bare canvas item: as a
## node the engine redrew it when the layer grew, and the dabs laid in that frame were lost.
var _aliased: RID
var _frame_aliased := -1  # what this frame has drawn: -1 nothing yet, 0 blended dabs, 1 aliased ones


## The round dab every brush stamps, shared by all painters and previews, by CSP's
## anti-aliasing: 2 the edge it always had, 1 half as wide, 3 twice, 0 none (a solid disc).
static func dab_texture(antialias := 2) -> Texture2D:
	if not _shared_dabs.has(antialias):
		var size := 64 if antialias != 0 else 256
		var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
		var c := (size - 1) / 2.0
		var sharp: float = [0.0, 1.0, 0.5, 0.25][antialias] * c
		for y in size:
			for x in size:
				var d := Vector2(x - c, y - c).length() / c
				var a := (1.0 if d <= 1.0 else 0.0) if antialias == 0 else clampf((1.0 - d) * sharp, 0.0, 1.0)
				img.set_pixel(x, y, Color(1, 1, 1, a))
		_shared_dabs[antialias] = ImageTexture.create_from_image(img)
		_hard_level[_shared_dabs[antialias]] = antialias
	return _shared_dabs[antialias]


func paint(stroke: Stroke, from: int, to: int, samples := false, lift := false) -> void:
	_pending.append([stroke, from, to, samples, lift])


## Drops everything not yet drawn, for a repaint that starts over.
func clear() -> void:
	_pending.clear()
	_left_over = false


func is_busy() -> bool:
	return not _pending.is_empty()


## Whether work from an earlier frame is still queued (unlike is_busy, not true for jobs
## that arrived this frame and will go out with it).
func backlog() -> bool:
	return _left_over


## The translucent stroke first in line when its bake is gone (freed before it was ready): the queue
## waits on it for good unless its layer makes it again (Layer.tick). null otherwise.
func missing_bake() -> Stroke:
	if _pending.is_empty() or raw or bake_of.is_valid():
		return null
	var s: Stroke = _pending[0][0]
	return s if s.translucent() and not is_instance_valid(s.bake) else null


## Whether this frame's draw lays stroke s from its bake: first in line, its bake ready.
func lays_now(s: Stroke) -> bool:
	if _pending.is_empty() or _pending[0][0] != s:
		return false
	return bake_of.call(s)[2] if bake_of.is_valid() else s.bake_ready and is_instance_valid(s.bake)


func _process(_delta: float) -> void:
	# The frame after the last ink an empty redraw drops that frame's commands, which would
	# otherwise be drawn again on top; after that an idle painter has nothing to redraw.
	if _pending.is_empty() and not _has_commands:
		return
	_in_frame = true
	queue_redraw()


func _draw() -> void:
	# A draw outside the frame's own (the one a node gets on entering the
	# tree, say) would hand its ink to commands the next frame replaces before
	# they are ever rendered: keep the queue for the frame's draw instead.
	if not _in_frame:
		return
	_in_frame = false
	if _pending.is_empty():
		RenderingServer.canvas_item_clear(_aliased)
		_has_commands = false
		_left_over = false
		return
	_has_commands = true
	var began := Time.get_ticks_usec()
	var before := perf_dabs
	_draw_queue()
	var took := Time.get_ticks_usec() - began
	perf_usec += took
	if took > 30000:  # one painter holding a frame: which, and how much it drew
		print("PENDRAW ms=%.0f dabs=%d region=%s clip=%dx%d sliced=%s in=%s" % [took / 1000.0, perf_dabs - before, clip.has_area() and not sliced, clip.size.x, clip.size.y, sliced, _where()])


func _draw_queue() -> void:
	RenderingServer.canvas_item_clear(_aliased)
	_frame_aliased = -1
	var left := budget
	var until := 0
	# A run before this one with strokes left (a bake laid one a frame, one not ready yet, its
	# budget spent) holds this one: drawn now, these would land under those (old textures over
	# newer lines in a repainted part).
	var before := after
	while before != null:
		if not before._pending.is_empty():
			_left_over = true
			return
		before = before.after
	if sliced:
		if _slice_frame != Engine.get_process_frames():
			_slice_frame = Engine.get_process_frames()
			_slice_left = slice_usec
		if _slice_left <= 0:
			_left_over = true
			return
		until = Time.get_ticks_usec() + _slice_left
	while not _pending.is_empty() and left > 0 and (until == 0 or Time.get_ticks_usec() < until):
		var job: Array = _pending[0]
		var s: Stroke = job[0]
		# The aliased dabs draw after this node's own: a frame keeps to one kind, so order holds.
		var kind := 1 if s.antialias == 0 and s.ribbon == "" and not s.scatters() and not (s is Fill or s is TextItem or s is Balloon \
				or s is Gradient2DItem) and (raw or not s.translucent()) else 0
		if _frame_aliased >= 0 and kind != _frame_aliased:
			break
		_frame_aliased = kind
		if s is Fill and s.kept:
			s.draw_kept(self, Rect2(Vector2.ZERO, Vector2(get_viewport().size)))  # an image layer covers the page
			left -= 64
			_pending.pop_front()
			continue
		if s is Fill:
			if job[1] < 0:
				draw_rect(Rect2(s.origin, s.image.get_size()), Color.WHITE)  # cleared by the erase material
			else:
				draw_texture(s.texture, s.origin)
			left -= 64
			_pending.pop_front()
			continue
		if s is TextItem or s is Balloon or s is Gradient2DItem:
			s.draw_on(self)
			left -= 64
			_pending.pop_front()
			continue
		if not raw and s.translucent():
			var baked: Array = bake_of.call(s) if bake_of.is_valid() else \
					[s.bake.get_texture() if is_instance_valid(s.bake) else null, Rect2(s.bake_origin, Vector2(s.bake.size) if is_instance_valid(s.bake) else Vector2.ZERO), s.bake_ready and is_instance_valid(s.bake)]
			if not baked[2] or baked[0] == null:
				break  # wait for it: what comes after must stay on top of it
			if material == null:
				# A plain run: the bake goes down through the drawer (drawn after
				# this node's dabs this frame), and nothing more this frame, so
				# what comes after it stays on top.
				_bakes.lay(baked[0], baked[1], s.opacity, s.blend)
				_pending.pop_front()
				if bake_used.is_valid():
					bake_used.call(s)
				break
			var tint := Color(s.color, s.opacity) if (s.texture_pressure and s.grain > 0.02) or s.flat_wash else Color(1, 1, 1, s.opacity)
			draw_texture_rect(baked[0], baked[1], false, tint)  # the run's shader unpremultiplies
			left -= 64
			_pending.pop_front()
			if bake_used.is_valid():
				bake_used.call(s)
			if one_bake_a_frame:
				break
			continue
		job[2] = mini(job[2], s.points.size() - 1)  # a stroke redrawn in place since (Smart Shape) may have fewer samples
		_lift = job[4]
		while job[1] <= job[2] and left > 0 and (until == 0 or Time.get_ticks_usec() < until):
			var i: int = job[1]
			var dabs := _stamp_to(s, i)
			perf_dabs += dabs
			left -= dabs
			if job[3]:
				draw_circle(s.points[i], 2.0, Color(0.9, 0.15, 0.1))
			job[1] = i + 1
		if job[1] > job[2]:
			_pending.pop_front()
	if until != 0:
		_slice_left = until - Time.get_ticks_usec()
	_left_over = not _pending.is_empty()


## Stamps from the previous sample up to sample i; returns the dabs drawn.
## The tip, spacing and each dab's opacity come from the stroke's paint
## settings; between samples, radius and opacity are interpolated.
func _stamp_to(s: Stroke, i: int) -> int:
	if clip.has_area() and i > 0 and not _segment_box(s, i).intersects(clip):
		return 1
	if s.ribbon != "":
		return _ribbon_to(s, i)
	if s.scatters():
		return _scatter_to(s, i)
	if s.spacing > 1.0:
		return _spaced_to(s, i)
	var tip := BrushTip.texture(s.hardness, s.antialias)
	if s.even_spacing or (_hard_level.has(tip) and not s.translucent()):
		return _even_to(s, i)  # its edge is shaped for dabs this far apart, at any speed
	var b := s.points[i]
	var rb := s.radius(i)
	var cb := _dab_color(s, i)
	cb.a *= _dab_alpha(s, i)
	if i == 0:
		_dab_at(tip, b, rb, cb)
		return 1
	var a := s.points[i - 1]
	var ra := s.radius(i - 1)
	var ca := _dab_color(s, i - 1)
	ca.a *= _dab_alpha(s, i - 1)
	var seg := s.segment(i)
	var dist := a.distance_to(b)
	var steps := maxi(1, ceili(dist / maxf(minf(ra, rb) * s.spacing, 0.5)))
	var jitter := s.hue_jitter > 0.0 or s.sat_jitter > 0.0 or s.val_jitter > 0.0
	for k in range(1, steps + 1):
		var t := float(k) / steps
		var c := ca.lerp(cb, t)
		if jitter:
			_rng.seed = hash(Vector2i(i, k)) ^ s.born
			c = _jittered(s, c)
		_dab_at(tip, Stroke.curve_at(seg, t), lerpf(ra, rb, t), c)
	return steps


## CSP's colour jitter of the tip: this dab's hue, saturation and brightness moved at random by
## up to the stroke's amounts (from _rng, seeded for the dab: a repaint gives the same).
func _jittered(s: Stroke, c: Color) -> Color:
	if s.hue_jitter <= 0.0 and s.sat_jitter <= 0.0 and s.val_jitter <= 0.0:
		return c
	var h := fposmod(c.h + (_rng.randf() - 0.5) * s.hue_jitter, 1.0)
	var sat := clampf(c.s + (_rng.randf() - 0.5) * 2.0 * s.sat_jitter, 0.0, 1.0)
	var val := clampf(c.v + (_rng.randf() - 0.5) * 2.0 * s.val_jitter, 0.0, 1.0)
	return Color.from_hsv(h, sat, val, c.a)


## A ribbon brush's strip from sample i - 1 to i: one quad, the picture
## along it by the length drawn. Each sample's edge across the strip is
## worked out from it and the samples before it only, so the quad either
## side of it shares that edge exactly: drawn sample by sample as the pen
## moves, or all at once in a repaint, the strip is the same, without seams.
func _ribbon_to(s: Stroke, i: int) -> int:
	if i == 0:
		return 1
	var tex := Ribbons.texture(s.ribbon)
	var lengths := s._length_table()
	var tile := Ribbons.tile_length(s.ribbon, s.width)
	var c := s.color if Ribbons.tinted(s.ribbon) else Color(1, 1, 1, s.color.a)
	var e0 := _ribbon_edge(s, i - 1)
	var e1 := _ribbon_edge(s, i)
	var u0 := lengths[i - 1] / tile
	var u1 := lengths[i] / tile
	draw_primitive(PackedVector2Array([e0[0], e1[0], e1[1], e0[1]]), PackedColorArray([c, c, c, c]),
			PackedVector2Array([Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, 1), Vector2(u0, 1)]), tex)
	return 4


## Sample k's edge across a ribbon: [left, right], its direction from the
## sample two back (the first sample: towards the next).
func _ribbon_edge(s: Stroke, k: int) -> Array:
	var p := s.points[k]
	var d := (p - s.points[maxi(k - 2, 0)]) if k > 0 else (s.points[1] - p)
	if d.length_squared() < 0.0001:
		d = Vector2.RIGHT
	var n := Vector2(-d.y, d.x).normalized() * s.width * 0.5
	return [p + n, p - n]


## What the segment ending at sample i can ink: its ends, the curve's bulge
## and the line's half-width (scatter reaches further).
func _segment_box(s: Stroke, i: int) -> Rect2:
	var a := s.points[i - 1]
	var b := s.points[i]
	var dab := maxf(1.0, s.particle * (1.0 + s.size_jitter)) if s.scatters() else 1.0
	var reach := maxf(s.radius(i - 1), s.radius(i)) * (dab + 2.0 * s.scatter) + a.distance_to(b) * 0.25 + 2.0
	return Rect2(a, Vector2.ZERO).expand(b).grow(reach)


## A dab's colour; baking a stroke whose texture follows pressure, its pressure there instead
## (the grain shader reads it back, the colour coming through the tint).
## A dab's opacity: its own, but full in a flat wash's bake (its density is in its colour).
func _dab_alpha(s: Stroke, i: int) -> float:
	return 1.0 if raw and s.flat_wash else s.dab_alpha(i)


func _dab_color(s: Stroke, i: int) -> Color:
	if _lift:
		return Color(1, 1, 1, s.lift_at(i))
	if raw and s.flat_wash:
		var k := s.dab_alpha(i)
		return Color(k, k, k, 1.0)
	if raw and s.texture_pressure and s.grain > 0.02 and not s.pressures.is_empty():
		var p := clampf(s.pressures[clampi(i, 0, s.pressures.size() - 1)], 0.0, 1.0)
		return Color(p, p, p, s.color.a)
	return s.color_at(i)


func _dab_at(tip: Texture2D, p: Vector2, r: float, color: Color) -> void:
	var aa: int = _hard_level.get(tip, 0)
	if aa > 0 and _frame_aliased != 1:
		var fit := _edge_dab(aa, r, _spacing)
		r *= fit[1]
		tip = fit[0]
	if _frame_aliased == 1:
		RenderingServer.canvas_item_add_texture_rect(_aliased, Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), tip.get_rid(), false, color)
		return
	draw_texture_rect(tip, Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), false, color)


## Like _stamp_to, the dabs evenly spaced along the line (Stroke.even_dabs), radius and opacity
## between the samples either side.
func _even_to(s: Stroke, i: int) -> int:
	var tip := BrushTip.texture(s.hardness, s.antialias)
	var dabs := s.even_dabs(i)
	var cb := _dab_color(s, i)
	cb.a *= _dab_alpha(s, i)
	if i == 0:
		_dab_at(tip, s.points[0], s.radius(0), cb)
		return 1
	var ca := _dab_color(s, i - 1)
	ca.a *= _dab_alpha(s, i - 1)
	var seg := s.segment(i)
	var ra := s.radius(i - 1)
	var rb := s.radius(i)
	_spacing = s.spacing if not s.translucent() and not raw else 0.0
	for d in dabs:
		_dab_at(tip, Stroke.curve_at(seg, d[0]), lerpf(ra, rb, d[0]), ca.lerp(cb, d[0]))
	_spacing = 0.0
	return maxi(dabs.size(), 1)


## Like _stamp_to, for dabs spaced wider than a radius (Stroke.spaced_dabs).
func _spaced_to(s: Stroke, i: int) -> int:
	var tip := BrushTip.texture(s.hardness, s.antialias)
	var a := s.points[i - 1] if i > 0 else s.points[0]
	var ra := s.radius(i - 1) if i > 0 else s.radius(0)
	var dabs := s.spaced_dabs(i)
	var seg := s.segment(i) if i > 0 else [a, Vector2.ZERO, a, Vector2.ZERO]
	for d in dabs:
		var c := _dab_color(s, i)
		c.a *= _dab_alpha(s, i)
		_dab_at(tip, Stroke.curve_at(seg, d[0]), lerpf(ra, s.radius(i), d[0]), c)
	return maxi(dabs.size(), 1)


## Like _stamp_to, for a scatter brush: at each stamp along the line,
## `density` dabs thrown about it, sized, turned, faded and tinted at random.
func _scatter_to(s: Stroke, i: int) -> int:
	var tip := TipShapes.texture(s.tip) if s.tip != "" else BrushTip.texture(s.hardness, s.antialias)
	var b := s.points[i]
	var rb := s.radius(i)
	var a := s.points[i - 1] if i > 0 else b
	var ra := s.radius(i - 1) if i > 0 else rb
	# By length along the line: a stamp per sample made the density follow the pen's
	# sample rate (the tablet's 250 a second threw five times CSP's sparkles).
	var stamps := []  # [t, dice]
	for d in (s.even_dabs(i) if s.even_spacing else s.spaced_dabs(i)):  # even: as close as the radius there, so thin ends stay solid
		stamps.append([d[0], Vector3i(s.born, -1, d[1])])
	var drawn := 0
	var seg := s.segment(i) if i > 0 else [a, Vector2.ZERO, b, Vector2.ZERO]
	for stamp in stamps:
		var t: float = stamp[0]
		var p := Stroke.curve_at(seg, t)
		var r := lerpf(ra, rb, t)
		var alpha := _dab_alpha(s, i)
		var load := s.paint_load(i, t)
		if load <= 0.0:
			continue  # run dry
		var thin := clampf((r - 8.0) / 6.0, 0.0, 1.0) if s.tip == "" else 1.0  # a small round tip's streaks alias into dots: it fades instead
		var dry := roundi((TipShapes.DRY_LEVELS - load * TipShapes.DRY_LEVELS) * thin)
		_rng.seed = hash(stamp[1])
		var spread := s.scatter * s.curve_value(s.scatter_curve, i)  # pressure's share of the scatter
		var count := maxi(1, roundi(s.density * s.curve_value(s.density_curve, i)))
		var base := s.tip_turn_at(i)
		for n in count:
			var off := Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * r * spread * 2.0
			var rr := maxf(r * s.particle * (1.0 - s.size_jitter * _rng.randf()), 0.6)
			var c := _jittered(s, _dab_color(s, i))
			var jit := 1.0 - s.opacity_jitter * _rng.randf()
			if raw and s.flat_wash:  # a flat wash's density is in the colour: each dab its own, laid whole
				c = Color(c.r * jit, c.g * jit, c.b * jit, c.a * alpha)
			else:
				c.a *= alpha * jit
			var turn := base + (_rng.randf() - 0.5) * TAU * s.angle_jitter
			if s.tip_follow and i > 0:
				turn += (b - a).angle()
			var shape := tip
			var squash := Vector2.ONE
			if not s.tip_opts.is_empty():  # CSP's several tips in turn, flipped, thinner one way
				var tips: Array = s.tip_opts.get("tips", [])
				if not tips.is_empty():
					shape = TipShapes.texture(tips[posmod(int(stamp[1].z) * count + n, tips.size())])
				var flip: String = s.tip_opts.get("flip", "")
				if flip == "x" or (flip == "random" and _rng.randf() < 0.5):
					squash.x = -1.0
				elif flip == "y":
					squash.y = -1.0
				var thick := clampf(float(s.tip_opts.get("thickness", 1.0)), 0.05, 2.0)
				squash *= Vector2(thick, 1.0) if s.tip_opts.get("across", false) else Vector2(1.0, thick)
			if dry > 0:
				shape = TipShapes.dried(shape, dry)
			if load < 1.0:
				c.a *= lerpf(load * load, lerpf(0.6, 1.0, load), thin)
			draw_set_transform(p + off, turn, squash)
			if rr < SPECK_PX and count > 1 and shape == tip:  # a few texels of the tip, sampled apart by each GPU: a round speck alike everywhere
				draw_circle(Vector2.ZERO, rr, c, true, -1.0, true)
			else:
				draw_texture_rect(shape, Rect2(-Vector2(rr, rr), Vector2(rr, rr) * 2.0), false, c)
			drawn += 1
	draw_set_transform(Vector2.ZERO, 0.0)
	return maxi(drawn, 1)


## The viewport this painter draws into and its parent, for the log.
func _where() -> String:
	var vp := get_viewport()
	if vp == null:
		return "?"
	var up := vp.get_parent()
	return "%s>%s(%dx%d)" % [up.get_class() if up else "?", vp.name, vp.size.x, vp.size.y] if vp is SubViewport else "root"

