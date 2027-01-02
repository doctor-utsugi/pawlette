class_name BrushPreview
extends Control

## A brush's thumbnail, as Krita shows its presets: a sample S-stroke whose
## pressure rises and falls, stamped the way the ink is, so what the preview
## shows is what the brush draws.

var brush: Brush
var color := UiTheme.TEXT  # ink-dark on the pearl buttons
var aspect := ASPECT  # width over height of the sample stroke's box (a round slot wants it squarer)
var _waiting := false  # for its tips or paper, made on worker threads


func _init(b: Brush = null) -> void:
	brush = b
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## A brush's thumbnail is drawn once at three times its size, offscreen,
## and shrunk (Lanczos): dabs and edges a few px wide are jagged drawn
## straight at thumbnail size, whatever the renderer. Until that is ready,
## and if it cannot be, it is drawn as it is.
const SUPERSAMPLE := 3
static var _cache := {}  # the brush's look, size and ink -> its thumbnail
static var _pending := {}


## The thumbnail is made for the row's height alone, ASPECT times as wide,
## and laid in the space it gets (shrunk to fit a narrower one): keyed by
## the exact size, every step of a dock's edge dragged made each brush's
## again, offscreen and read back, frame after frame.
const ASPECT := 3.6


func _draw() -> void:
	if brush == null or size.x < 4.0 or size.y < 4.0:
		return
	var area := Vector2(roundf(size.y * aspect), roundf(size.y))
	var key := "%d|%dx%d|%s" % [hash(brush.to_dict()), int(area.x), int(area.y), color.to_html()]
	var k := minf(1.0, size.x / area.x)
	var shown := Rect2(Vector2(0.0, (size.y - area.y * k) * 0.5), area * k)
	if _cache.has(key):
		draw_texture_rect(_cache[key], shown, false)
		return
	if not _pictures_ready():
		return
	draw_set_transform(shown.position, 0.0, Vector2(k, k))
	_paint(self, area)
	draw_set_transform(Vector2.ZERO)
	if not _pending.has(key):
		_pending[key] = true
		_render.call_deferred(key, area)


## The tips and paper the brush paints with, made on worker threads first; drawn again once they are.
func _pictures_ready() -> bool:
	var tips: Array = [brush.tip, String(brush.dual.get("tip", ""))] + Array(brush.tip_opts.get("tips", []))
	var papers: Array = [brush.paper] if brush.grain > 0.0 else []
	if brush.texture_opts.get("tooth", false) is String:
		papers.append("pencil")
	TipShapes.warm(tips)
	PaperTextures.warm(papers)
	if tips.all(func(t: String) -> bool: return t == "" or TipShapes.is_ready(t)) and papers.all(PaperTextures.is_ready):
		return true
	if not _waiting:
		_waiting = true
		_redraw_when_ready.call_deferred(tips, papers)
	return false


func _redraw_when_ready(tips: Array, papers: Array) -> void:
	while is_inside_tree() and not (tips.all(func(t: String) -> bool: return t == "" or TipShapes.is_ready(t)) and papers.all(PaperTextures.is_ready)):
		await get_tree().process_frame
	_waiting = false
	queue_redraw()


func _render(key: String, area: Vector2) -> void:
	if not is_inside_tree():
		_pending.erase(key)
		return
	var vp := SubViewport.new()
	vp.size = Vector2i((area * SUPERSAMPLE).ceil())
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var painter := _Painter.new()
	painter.preview = self
	painter.area = area
	vp.add_child(painter)
	add_child(vp)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if not is_instance_valid(vp):
		_pending.erase(key)
		return
	var img := vp.get_texture().get_image()
	vp.queue_free()
	img.resize(int(area.x), int(area.y), Image.INTERPOLATE_LANCZOS)
	img.generate_mipmaps()
	_cache[key] = ImageTexture.create_from_image(img)
	_pending.erase(key)
	queue_redraw()


class _Painter extends Node2D:
	var preview: BrushPreview
	var area := Vector2.ONE

	func _draw() -> void:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * BrushPreview.SUPERSAMPLE)
		preview._paint(self, area)


func _paint(c: CanvasItem, area: Vector2) -> void:
	var s := Stroke.new()
	s.color = color
	s.min_size = brush.min_size
	s.curve = brush.curve
	# The thumbnail's stroke is short: scale the tapers to it.
	s.taper_in = minf(brush.taper_in, 1.0) * area.x * 0.3
	s.taper_out = minf(brush.taper_out, 1.0) * area.x * 0.3
	# Width scaled to the thumbnail: thin brushes stay visibly thinner.
	s.width = clampf(brush.width / 24.0, 0.15, 1.0) * area.y * 0.42
	var n := 48
	for i in n + 1:
		var t := float(i) / n
		var p := Vector2(lerpf(0.12, 0.88, t) * area.x, (0.5 + sin(t * TAU) * 0.22) * area.y)
		s.add_sample(p, sin(t * PI))
	if brush.scatter > 0.0 or brush.tip != "" or brush.density > 1:
		_draw_scatter(c, area, s)
		return
	if brush.ribbon != "":
		_draw_ribbon(c, s)
		return
	var dab := BrushTip.texture(brush.hardness)
	# Faint flows would vanish at thumbnail size: shown stronger than they paint.
	var tint := Color(color, clampf(brush.flow * 5.0, 0.3, 1.0))
	if brush.hardness >= 0.75 and brush.grain <= 0.02 and brush.paper == "":
		_draw_solid(c, s, tint)
		return
	for i in s.points.size():
		var r := s.radius(i)
		if i > 0:
			var a := s.points[i - 1]
			var steps := maxi(1, ceili(a.distance_to(s.points[i]) / maxf(r * maxf(brush.spacing, 0.15), 0.5)))
			for k in range(1, steps + 1):
				var q := a.lerp(s.points[i], float(k) / steps)
				var rr := lerpf(s.radius(i - 1), r, float(k) / steps)
				c.draw_texture_rect(dab, Rect2(q - Vector2(rr, rr), Vector2(rr, rr) * 2.0), false, tint)


## A scatter brush's thumbnail: its shapes thrown along the sample stroke,
## with fixed dice so the thumbnail never changes.
func _draw_scatter(c: CanvasItem, area: Vector2, s: Stroke) -> void:
	var k := float(SUPERSAMPLE) if c != self else 1.0
	var tip := TipShapes.texture(brush.tip) if brush.tip != "" else BrushTip.texture(brush.hardness)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(brush.title)
	var step := maxi(1, int(maxf(brush.spacing, 0.3) * 4.0))
	for i in range(0, s.points.size(), step):
		var r := maxf(s.radius(i), area.y * 0.08)
		for n in mini(brush.density, 4):
			var off := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * r * brush.scatter
			var rr := maxf(r * brush.particle * (1.0 - brush.size_jitter * rng.randf()) * 0.8, 0.8)
			var ink := Color(color, 1.0 - brush.opacity_jitter * rng.randf() * 0.6)
			# Each shape turned in place; k keeps the supersampled painter's scale.
			c.draw_set_transform((s.points[i] + off) * k, (rng.randf() - 0.5) * TAU * brush.angle_jitter, Vector2(k, k))
			c.draw_texture_rect(tip, Rect2(-Vector2(rr, rr), Vector2(rr, rr) * 2.0), false, ink)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2(k, k))



## A hard round brush's thumbnail as one smooth shape: hard dabs a few px
## wide overlap into a scalloped, stepped edge at this size. Each stretch is
## filled as a quad, its two edges drawn antialiased, round ends and joints.
## A ribbon brush's thumbnail: its picture along the sample stroke, an even
## width (a ribbon does not thin with pressure).
func _draw_ribbon(c: CanvasItem, s: Stroke) -> void:
	c.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	var tex := Ribbons.texture(brush.ribbon)
	var w := s.width * 1.4
	var tile := Ribbons.tile_length(brush.ribbon, w)
	var tint := color if Ribbons.tinted(brush.ribbon) else Color.WHITE
	var along := 0.0
	var prev := []
	for i in s.points.size():
		var p := s.points[i]
		var d := (p - s.points[maxi(i - 2, 0)]) if i > 0 else (s.points[1] - p)
		var n := Vector2(-d.y, d.x).normalized() * w * 0.5
		if i > 0:
			along += p.distance_to(s.points[i - 1])
		var edge := [p + n, p - n, along / tile]
		if not prev.is_empty():
			c.draw_primitive(PackedVector2Array([prev[0], edge[0], edge[1], prev[1]]), PackedColorArray([tint, tint, tint, tint]),
					PackedVector2Array([Vector2(prev[2], 0), Vector2(edge[2], 0), Vector2(edge[2], 1), Vector2(prev[2], 1)]), tex)
		prev = edge


func _draw_solid(c: CanvasItem, s: Stroke, tint: Color) -> void:
	var n := s.points.size()
	if n < 2:
		return
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in n:
		var a := s.points[maxi(i - 1, 0)]
		var b := s.points[mini(i + 1, n - 1)]
		var normal := (b - a).normalized().orthogonal()
		var r := maxf(s.radius(i), 0.35)
		left.append(s.points[i] + normal * r)
		right.append(s.points[i] - normal * r)
	# Quads as primitives: where a wide stroke bends they cross, which a polygon cannot be filled from.
	var inks := PackedColorArray([tint, tint, tint, tint])
	for i in n - 1:
		c.draw_primitive(PackedVector2Array([left[i], left[i + 1], right[i + 1], right[i]]), inks, PackedVector2Array())
		if tint.a >= 1.0:  # the bend's gaps (see-through ink would show each circle)
			c.draw_circle(s.points[i], maxf(s.radius(i), 0.35), tint, true, -1.0, true)
	c.draw_polyline(left, tint, 1.0, true)
	c.draw_polyline(right, tint, 1.0, true)
	for i in [0, n - 1]:
		var r := maxf(s.radius(i), 0.35)
		if r > 0.6:
			c.draw_circle(s.points[i], r, tint, true, -1.0, true)
