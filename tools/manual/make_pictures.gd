extends SceneTree

## Draws the manual's effect pictures (manual/img/fx-*.png) with the app's own filter, layer
## and brush code. Needs a renderer: see tools/manual/make_pictures.sh.

const OUT := "res://manual/img/"
const CELL := Vector2i(152, 112)
const INK := Color(0.08, 0.08, 0.11)

var _only := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		_only = a
	_run()


func _run() -> void:
	await process_frame
	for job: String in ["filters", "adjust", "blend", "layers", "tones", "gradients", "tools", "brushes", "settings"]:
		if _only == "" or _only == job:
			await call("_make_" + job)
	quit()


# --- Sample art: abstract shapes and a plain landscape -----------------------------------

func _blank(size := CELL, color := Color(0, 0, 0, 0)) -> Image:
	var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	img.fill(color)
	return img


func _over(img: Image, x: int, y: int, c: Color, cover := 1.0) -> void:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height() or cover <= 0.0:
		return
	var under := img.get_pixel(x, y)
	img.set_pixel(x, y, under.blend(Color(c, c.a * minf(cover, 1.0))))


func _disc(img: Image, at: Vector2, r: float, c: Color) -> void:
	for y in range(int(at.y - r - 1), int(at.y + r + 2)):
		for x in range(int(at.x - r - 1), int(at.x + r + 2)):
			_over(img, x, y, c, r + 0.5 - Vector2(x + 0.5, y + 0.5).distance_to(at))


func _line(img: Image, a: Vector2, b: Vector2, width: float, c: Color) -> void:
	var box := Rect2(a, Vector2.ZERO).expand(b).grow(width)
	for y in range(int(box.position.y), int(box.end.y) + 1):
		for x in range(int(box.position.x), int(box.end.x) + 1):
			var p := Vector2(x + 0.5, y + 0.5)
			_over(img, x, y, c, width * 0.5 + 0.5 - p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)))


## A sky, a sun, two hills with ink edges and a striped post.
func _scene(size := CELL) -> Image:
	var img := _blank(size)
	var w := float(size.x)
	var h := float(size.y)
	for y in size.y:
		var sky := Color(0.25, 0.5, 0.85).lerp(Color(0.98, 0.86, 0.66), clampf(y / (h * 0.7), 0.0, 1.0))
		for x in size.x:
			var far := h * (0.56 + 0.11 * sin(x / w * 5.2 + 0.6))
			var near := h * (0.76 + 0.09 * sin(x / w * 8.0 + 3.4))
			var c := sky
			if y > far:
				c = Color(0.36, 0.6, 0.45)
			if y > near:
				c = Color(0.2, 0.38, 0.28)
			if absf(y - far) < 1.2 or absf(y - near) < 1.2:
				c = INK
			img.set_pixel(x, y, c)
	_disc(img, Vector2(w * 0.7, h * 0.27), h * 0.15, INK)
	_disc(img, Vector2(w * 0.7, h * 0.27), h * 0.15 - 2.0, Color(1.0, 0.82, 0.2))
	for k in 6:
		img.fill_rect(Rect2i(int(w * 0.16), int(h * (0.3 + 0.1 * k)), int(w * 0.07), int(h * 0.05)), Color(0.86, 0.25, 0.22))
		img.fill_rect(Rect2i(int(w * 0.16), int(h * (0.35 + 0.1 * k)), int(w * 0.07), int(h * 0.05)), Color(0.96, 0.94, 0.9))
	return img


## Ink lines and shapes on clear ground, with a few specks.
func _inks(size := CELL, specks := false) -> Image:
	var img := _blank(size)
	var w := float(size.x)
	var h := float(size.y)
	var last := Vector2(w * 0.08, h * 0.6)
	for i in range(1, 41):
		var t := i / 40.0
		var p := Vector2(w * (0.08 + 0.84 * t), h * (0.6 + 0.24 * sin(t * TAU)))
		_line(img, last, p, 3.0, INK)
		last = p
	_line(img, Vector2(w * 0.15, h * 0.15), Vector2(w * 0.5, h * 0.4), 2.0, INK)
	_line(img, Vector2(w * 0.15, h * 0.4), Vector2(w * 0.5, h * 0.15), 2.0, INK)
	_disc(img, Vector2(w * 0.72, h * 0.28), h * 0.17, INK)
	if specks:
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		for i in 60:
			_disc(img, Vector2(rng.randf() * w, rng.randf() * h), rng.randf_range(0.6, 1.7), INK)
	return img


## Flat colour shapes on clear ground.
func _shapes(size := CELL) -> Image:
	var img := _blank(size)
	var w := float(size.x)
	var h := float(size.y)
	_disc(img, Vector2(w * 0.38, h * 0.44), h * 0.28, Color(0.9, 0.35, 0.3))
	_disc(img, Vector2(w * 0.62, h * 0.56), h * 0.25, Color(0.25, 0.55, 0.9))
	img.fill_rect(Rect2i(int(w * 0.16), int(h * 0.66), int(w * 0.34), int(h * 0.18)), Color(0.98, 0.8, 0.25))
	return img


# --- Putting pictures together -----------------------------------------------------------

## `c` on white, as the paper shows it.
func _on_paper(c: Image, paper := Color.WHITE) -> Image:
	var out := _blank(c.get_size(), paper)
	out.blend_rect(c, Rect2i(Vector2i.ZERO, c.get_size()), Vector2i.ZERO)
	return out


## A labelled grid of equal pictures, saved as manual/img/<name>.png.
func _sheet(name: String, cells: Array, columns: int) -> void:
	var size: Vector2i = cells[0][1].get_size()
	var gap := 6
	var label := 18
	var rows := ceili(cells.size() / float(columns))
	var vp := SubViewport.new()
	vp.size = Vector2i(columns * (size.x + gap) + gap, rows * (size.y + label + gap) + gap)
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var back := ColorRect.new()
	back.color = Color(0.9, 0.9, 0.91)
	back.size = vp.size
	vp.add_child(back)
	for k in cells.size():
		var at := Vector2(gap + (k % columns) * (size.x + gap), gap + (k / columns) * (size.y + label + gap))
		var text := Label.new()
		text.text = cells[k][0]
		text.position = at - Vector2(0, 2)
		text.size = Vector2(size.x, label)
		text.clip_text = true
		text.add_theme_font_size_override("font_size", 12)
		text.add_theme_color_override("font_color", INK)
		vp.add_child(text)
		var pic := TextureRect.new()
		pic.texture = ImageTexture.create_from_image(cells[k][1])
		pic.position = at + Vector2(0, label)
		vp.add_child(pic)
	await _frames(3)
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_png(OUT + name + ".png")
	print("wrote %s %dx%d" % [name, img.get_width(), img.get_height()])
	vp.queue_free()


func _frames(n: int) -> void:
	for i in n:
		await process_frame
		await RenderingServer.frame_post_draw


## The page as the app composes these layers, bottom first, over `paper`.
func _compose(layers: Array, size: Vector2i, paper := Color.WHITE, setup := Callable()) -> Image:
	var vp := SubViewport.new()
	vp.size = size
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var host := Node.new()
	root.add_child(host)
	var back := ColorRect.new()
	back.color = paper
	back.size = size
	vp.add_child(back)
	var page := Node2D.new()
	vp.add_child(page)
	for l: Layer in layers:
		l.attach(host, page)
	for i in 40:
		await _frames(1)
		for l: Layer in layers:
			l.tick()
			l.flush()
	if setup.is_valid():
		setup.call()
		await _frames(4)
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	for l: Layer in layers:
		l.detach()
		l.sprite.queue_free()
		l.ink.queue_free()
	vp.queue_free()
	host.queue_free()
	return img


func _layer(img: Image) -> Layer:
	var l := Layer.new("l", Vector2(img.get_size()), "raster")
	var f := Fill.new()
	f.setup(img, Vector2.ZERO)
	var items: Array[Stroke] = [f]
	l.strokes = items
	return l


# --- Filters -----------------------------------------------------------------------------

## The filter panel's own parameters (defaults, then `set`) run through its own code.
func _filter(img: Image, kind: String, set_to := {}) -> Image:
	var p := {"seed": 5.0, "main": Color(0.2, 0.3, 0.8)}
	for f: Array in FilterPanel.FILTERS:
		if f[1] == kind:
			for q: Array in f[3]:
				p[q[0]] = q[4]
	p.merge(set_to, true)
	if kind == "desaturate":
		return FilterPanel.desaturated(img, p)
	var a := FilterPanel.args_for(kind, p, 1.0)
	var id: int = Jobs.start(a[0], img.get_data(), img.get_width(), img.get_height(), PackedFloat32Array(a[1]))
	var got: PackedByteArray = Jobs.take(id)
	if got.size() != img.get_width() * img.get_height() * 4:
		push_error("filter failed: " + kind)
		return img
	return Image.create_from_data(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8, got)


## [label, kind, settings] each applied to `source`, the untouched picture first.
func _filter_sheet(name: String, source: Image, list: Array) -> void:
	var cells := [["Before", _on_paper(source)]]
	for f: Array in list:
		cells.append([f[0], _on_paper(_filter(source, f[1], f[2]))])
	await _sheet(name, cells, 4)


func _make_filters() -> void:
	var scene := _scene()
	await _filter_sheet("fx-filters-blur", scene, [
		["Gaussian blur", "blur", {"radius": 4.0}], ["Blur (stronger)", "blur_strong", {"radius": 12.0}],
		["Lens blur", "lens_blur", {"radius": 5.0}], ["Motion blur", "motion_blur", {"length": 20.0}],
		["Zoom blur", "zoom_blur", {"amount": 60.0}], ["Spin blur", "spin_blur", {"degrees": 12.0}],
		["Glow", "glow", {"radius": 8.0, "amount": 90.0}]])
	var soft := _filter(scene, "blur", {"radius": 1.6})
	await _filter_sheet("fx-filters-sharpen", soft, [
		["Sharpen", "sharpen", {"amount": 60.0}], ["Sharpen more", "sharpen_more", {}],
		["Unsharp mask", "unsharp", {"radius": 4.0, "amount": 200.0}]])
	await _filter_sheet("fx-filters-distort", scene, [
		["Wave", "wave", {"amplitude": 5.0, "wavelength": 40.0}], ["Ripple", "ripple", {"amplitude": 5.0, "wavelength": 30.0}],
		["Zigzag", "zigzag", {"degrees": 30.0, "ridges": 5.0}], ["Whirlpool", "whirl", {"degrees": 200.0, "reach": 70.0}],
		["Fish-eye", "fisheye", {"amount": 60.0}], ["Pinch", "pinch", {"amount": 60.0}],
		["Polar coordinates", "polar", {}], ["Curved surface", "curved", {"amount": 90.0}],
		["Geometric distortion", "geometric", {"amount": 50.0}], ["Chromatic aberration", "chromatic", {"offset": 6.0}]])
	await _filter_sheet("fx-filters-style", scene, [
		["Desaturate", "desaturate", {}], ["Posterize, 3 levels", "posterize", {"levels": 3.0}],
		["Mosaic", "mosaic", {"cell": 9.0}], ["Crystallize", "crystallize", {"cell": 10.0}],
		["Noise", "noise", {"amount": 50.0}], ["Perlin noise", "perlin", {"cell": 60.0, "contrast": 150.0}],
		["Artistic", "artistic", {"levels": 4.0}], ["Pencil drawing", "pencil", {}],
		["Retro film", "retro_film", {"vignette": 80.0, "grain": 40.0}], ["Normal map", "normal_map", {"depth": 6.0}]])
	var looks := [["Before", scene]]
	var names := ["Warm", "Cool", "Vivid", "Faded", "Black and white", "Sepia", "Night"]
	for k in names.size():
		looks.append(["%d  %s" % [k, names[k]], _filter(scene, "quick", {"look": float(k)})])
	await _sheet("fx-filters-quick", looks, 4)
	await _filter_sheet("fx-filters-shape", _shapes(), [
		["Drop shadow", "drop_shadow", {"dx": 9.0, "dy": 9.0, "blur": 6.0}], ["Inflate", "inflate", {"size": 24.0}],
		["Normal map", "normal_map", {"depth": 8.0}]])
	var inks := _inks()
	var dotted := _inks(CELL, true)
	var toned := _toned(0.65, "dots", 45, 25)
	var toned_img: Image = await _compose([toned], CELL)
	_line(toned_img, Vector2(CELL) * Vector2(0.1, 0.8), Vector2(CELL) * Vector2(0.9, 0.2), 2.0, INK)
	_line(toned_img, Vector2(CELL) * Vector2(0.1, 0.3), Vector2(CELL) * Vector2(0.9, 0.7), 1.5, INK)
	var noisy := _on_paper(_scene())
	var jpg := Image.new()
	jpg.load_jpg_from_buffer(noisy.save_jpg_to_buffer(0.12))
	jpg.convert(Image.FORMAT_RGBA8)
	var grain := _filter(scene, "noise", {"amount": 45.0})
	await _sheet("fx-filters-clean", [
		["Lines", _on_paper(inks)], ["Line width +3", _on_paper(_filter(inks, "line_width", {"by": 3.0}))],
		["Line width -1", _on_paper(_filter(inks, "line_width", {"by": -1.0}))], ["Pencil drawing", _filter(_on_paper(inks), "pencil", {})],
		["Lines with specks", _on_paper(dotted)], ["Remove dust", _on_paper(_filter(dotted, "dust", {"size": 6.0}))],
		["A screentone", toned_img], ["Remove tone", _filter(toned_img, "descreen", {"cell": 12.0})],
		["Grain", grain], ["Smoothing, radius 2", _filter(grain, "median", {"radius": 2.0})],
		["JPEG blocks", jpg], ["Remove JPEG noise", _filter(jpg, "jpeg_noise", {"tolerance": 40.0})]], 4)


# --- Adjustment layers -------------------------------------------------------------------

func _make_adjust() -> void:
	var scene := _scene()
	var cells := [["Before", scene]]
	for a: Array in [["Levels", {"kind": "levels", "lo": 0.2, "hi": 0.8, "gamma": 1.0}],
			["Hue/Sat: hue +90", {"kind": "hsv", "hue": 0.25}], ["Curves: S shape", {"kind": "curves", "curve": "0,0;0.25,0.1;0.75,0.9;1,1;"}],
			["Brightness/contrast", {"kind": "bc", "bright": 0.15, "contrast": 1.4}], ["Balance: to red", {"kind": "balance", "cr": 0.3, "yb": -0.2}],
			["Binarize", {"kind": "threshold", "thresh": 0.5}], ["Posterize", {"kind": "posterize", "steps": 3.0}],
			["Gradient map", {"kind": "gradient_map", "map_stops": Gradient2DItem.PRESETS["Sunset"]}], ["Invert", {"kind": "invert"}]]:
		var adj := Layer.new("a", Vector2(CELL), "adjust")
		adj.set_adjust(a[1])
		cells.append([a[0], await _compose([_layer(scene), adj], CELL)])
	await _sheet("fx-adjust", cells, 4)


# --- Blend modes -------------------------------------------------------------------------

func _make_blend() -> void:
	var under := _scene()
	var top := _blank()
	for x in range(20, CELL.x - 20):
		var t := (x - 20.0) / (CELL.x - 40.0)
		for y in range(14, 42):
			top.set_pixel(x, y, Color(t, t, t))
		for y in range(76, 100):
			top.set_pixel(x, y, Color.from_hsv(t * 0.85, 0.8, 0.9))
	_disc(top, Vector2(CELL.x * 0.5, CELL.y * 0.52), 17.0, Color(0.85, 0.3, 0.55))
	var cells := [["Layer below", under], ["Layer on top", _on_paper(top, Color(0.9, 0.9, 0.91))]]
	for mode: String in Layer.BLENDS:
		var l := _layer(top)
		l.blend = mode
		cells.append([mode.capitalize(), await _compose([_layer(under), l], CELL)])
	await _sheet("fx-blend-1", cells.slice(0, 16), 4)
	await _sheet("fx-blend-2", cells.slice(16), 4)


# --- Layer settings and effects ----------------------------------------------------------

func _effect(img: Image, set_up: Callable, under: Image = null) -> Image:
	var l := _layer(img)
	set_up.call(l)
	return await _compose([_layer(under), l] if under else [l], img.get_size())


func _make_layers() -> void:
	var art := _shapes()
	_line(art, Vector2(20, 20), Vector2(130, 96), 4.0, INK)
	var wash := _blank()
	_disc(wash, Vector2(60, 58), 42.0, Color(0.35, 0.65, 0.85, 0.65))
	_disc(wash, Vector2(100, 54), 34.0, Color(0.85, 0.45, 0.6, 0.65))
	var cells := [["No effect", await _effect(art, func(_l: Layer) -> void: pass)],
		["Layer colour", await _effect(art, func(l: Layer) -> void: l.tint = Color(0.25, 0.45, 1.0))],
		["Expression: grey", await _effect(art, func(l: Layer) -> void: l.expression = "grey")],
		["Expression: monochrome", await _effect(art, func(l: Layer) -> void: l.expression = "mono")],
		["Border effect, 6 px", await _effect(art, func(l: Layer) -> void:
			l.border_color = Color(0.1, 0.65, 0.55)
			l.border = 6.0)],
		["Opacity 40%", await _effect(art, func(l: Layer) -> void: l.opacity = 0.4)],
		["Watery paint", await _effect(wash, func(_l: Layer) -> void: pass)],
		["Watercolour edge, 8 px", await _effect(wash, func(l: Layer) -> void: l.watercolor = 8.0)]]
	await _sheet("fx-layer-effects", cells, 4)

	var base := _blank()
	_disc(base, Vector2(76, 56), 40.0, Color(0.75, 0.77, 0.8))
	var paint := _blank()
	_line(paint, Vector2(10, 30), Vector2(140, 60), 26.0, Color(0.9, 0.35, 0.3))
	_line(paint, Vector2(10, 90), Vector2(140, 70), 14.0, Color(0.25, 0.55, 0.9))
	var plain: Image = await _compose([_layer(base), _layer(paint)], CELL)
	var b := _layer(base)
	var top := _layer(paint)
	var clip: Image = await _compose([b, top], CELL, Color.WHITE, func() -> void:
		top.clip_base = b
		top.clipped = true
		top.sprite.material.set_shader_parameter("clip_rect", b.texture_rect()))
	var hide := _blank()
	_disc(hide, Vector2(76, 50), 28.0, Color.BLACK)
	var masked := _layer(art)
	var mask := _layer(hide)
	var host := Node.new()
	root.add_child(host)
	mask.attach_hidden(host)
	for i in 20:
		await _frames(1)
		mask.tick()
		mask.flush()
	masked.mask = mask
	var cut: Image = await _compose([masked], CELL, Color.WHITE, func() -> void: masked.restyle())
	host.queue_free()
	await _sheet("fx-layer-clip", [["Two layers", plain], ["Top one clipped", clip],
			["A mask's ink", _on_paper(hide)], ["Masked layer", cut]], 4)


func _toned(grey: float, pattern: String, angle: int, lpi: int, size := CELL) -> Layer:
	var img := _blank(size)
	img.fill(Color(grey, grey, grey))
	var l := _layer(img)
	l.tone_pattern = pattern
	l.tone_angle = angle
	l.tone_lpi = lpi
	return l


func _make_tones() -> void:
	var cells := []
	for pattern: String in Layer.TONE_PATTERNS:
		cells.append([pattern.capitalize(), await _compose([_toned(0.6, pattern, 45, 20)], CELL)])
	await _sheet("fx-tone-patterns", cells, 4)
	var ramp := _blank()
	for x in CELL.x:
		for y in CELL.y:
			ramp.set_pixel(x, y, Color(x / float(CELL.x), x / float(CELL.x), x / float(CELL.x)))
	cells = [["A grey layer", ramp]]
	for set_to: Array in [["Tone, coarse", 20, 45], ["Tone, finer", 40, 45], ["Angle 0", 20, 0]]:
		var l := _layer(ramp)
		l.tone_angle = set_to[2]
		l.tone_lpi = set_to[1]
		cells.append([set_to[0], await _compose([l], CELL)])
	await _sheet("fx-tone-ramp", cells, 4)


# --- Gradients ---------------------------------------------------------------------------

func _gradient(kind: String, repeats := "none", stops := [], flip := false) -> Image:
	var l := Layer.new("g", Vector2(CELL), "raster")
	var c := Vector2(CELL) * 0.5
	var a := Vector2(CELL.x * 0.3, CELL.y * 0.5) if kind == "linear" else c
	var b := Vector2(CELL.x * 0.7, CELL.y * 0.5) if kind == "linear" else c + Vector2(44, 28)
	var g := Gradient2DItem.make(a, b, Color(0.15, 0.25, 0.7), kind, Color(0.98, 0.75, 0.35), stops, repeats)
	var items: Array[Stroke] = [g.flipped(flip)]
	l.strokes = items
	return await _compose([l], CELL)


func _make_gradients() -> void:
	await _sheet("fx-gradients", [["Linear", await _gradient("linear")], ["Circular", await _gradient("circle")],
			["Elliptical", await _gradient("ellipse")], ["Flipped", await _gradient("linear", "none", [], true)],
			["Ends: repeat", await _gradient("linear", "repeat")], ["Ends: mirror", await _gradient("linear", "mirror")],
			["Ends: not drawn", await _gradient("linear", "clip")], ["A gradient set", await _gradient("linear", "none", Gradient2DItem.PRESETS["Rainbow"])]], 4)


# --- Tools that work on painted pixels ---------------------------------------------------

func _patched(img: Image, got: Dictionary) -> Image:
	var out := img.duplicate() as Image
	if got.is_empty():
		push_error("tool returned nothing")
		return out
	var r: Rect2i = got["rect"]
	out.blit_rect(Image.create_from_data(r.size.x, r.size.y, false, Image.FORMAT_RGBA8, got["rgba"]), Rect2i(Vector2i.ZERO, r.size), r.position)
	return out


func _path(a: Vector2, b: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 31:
		out.append(a.lerp(b, i / 30.0))
	return out


func _make_tools() -> void:
	var s := _scene()
	var w := CELL.x
	var h := CELL.y
	var d := s.get_data()
	var across := _path(Vector2(45, 62), Vector2(125, 62))
	await _sheet("fx-paint-tools", [["Before", s],
		["Blur", _patched(s, PixelBrushes.blur_along(d, w, h, across, 22.0, 0.8))],
		["Smudge", _patched(s, PixelBrushes.smudge_along(d, w, h, _path(Vector2(106, 30), Vector2(40, 40)), 16.0, 0.75, false))],
		["Colour mixing", _patched(s, Ops.mix_along(d, w, h, across, 16.0, Color(0.85, 0.2, 0.5), 0.5, 0.6, false))],
		["Copy stamp: the sun", _patched(s, PixelBrushes.clone_along(d, w, h, _path(Vector2(62, 28), Vector2(66, 28)), 19.0, Vector2(42, 2), 1.0))]], 4)
	var cells := [["Before", s]]
	var names := ["Push", "Expand", "Pinch", "Twirl right", "Twirl left", "Push left", "Push right"]
	for k in names.size():
		var path := _path(Vector2(60, 55), Vector2(115, 55)) if k in [0, 5, 6] else _path(Vector2(106, 31), Vector2(108, 31))
		var out := s
		for pass_no in (1 if k in [0, 5, 6] else 4):
			out = _patched(out, Ops.liquify_mode(out.get_data(), w, h, path, 28.0, 0.9, k))
		cells.append([names[k], out])
	await _sheet("fx-liquify", cells, 4)

	# Scanned line art: grey pencil on off-white paper.
	var scan := _blank(CELL, Color(0.99, 0.99, 0.98))
	scan.blend_rect(_inks(), Rect2i(Vector2i.ZERO, CELL), Vector2i.ZERO)
	_line(scan, Vector2(20, 100), Vector2(130, 88), 8.0, Color(0.45, 0.45, 0.45))
	var blue := Color(0.55, 0.7, 0.9)
	var ink := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, Ops.brightness_to_opacity(scan.get_data(), INK))
	var extracted := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, Filters.extract_lines(s.get_data(), w, h, 2.0, 0.6, 0.15))
	var recolored := _inks()
	for y in h:
		for x in w:
			recolored.set_pixel(x, y, Color(0.8, 0.2, 0.25, recolored.get_pixel(x, y).a))
	var evening := _blank()
	for y in h:
		for x in w:
			evening.set_pixel(x, y, Color(0.25, 0.1, 0.35).lerp(Color(1.0, 0.55, 0.3), y / float(h)))
	await _sheet("fx-convert", [["A scanned drawing", scan], ["Brightness to opacity", _on_paper(ink, blue)],
		["Lines on a layer", _on_paper(_inks())], ["To drawing colour", _on_paper(recolored)],
		["A picture", s], ["Extract line", _on_paper(extracted)],
		["Colour match: with", evening], ["Colour match, 75%", Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, Ops.color_match(d, evening.get_data(), 0.75))]], 4)


# --- Brushes -----------------------------------------------------------------------------

const STROKE_FIELDS := ["min_size", "curve", "hardness", "flow", "spacing", "even_spacing", "grain", "scatter", "density", "size_jitter",
		"angle_jitter", "opacity_jitter", "hue_jitter", "sat_jitter", "val_jitter", "tip", "particle", "tip_follow", "ribbon", "paper",
		"paper_scale", "pigment", "dual", "flow_curve", "scatter_curve", "density_curve", "tip_angle", "tip_opts", "watercolor_edge",
		"watercolor_vivid", "antialias", "taper_affects", "blend", "texture_pressure", "flat_wash", "crisp_wash", "replaces",
		"texture_opts", "pressure_flow", "opacity", "watercolor"]


## A sample S stroke with brush `b`: pressure up and down, as wide as `width`.
func _stroke(b: Brush, size: Vector2i, width: float, color := INK) -> Stroke:
	var s := Stroke.new()
	for f: String in STROKE_FIELDS:
		var v: Variant = b.get(f)
		s.set(f, v.duplicate() if v is Dictionary else v)
	s.color = color
	s.width = width
	s.taper_in = minf(b.taper_in, size.x * 0.25)
	s.taper_out = minf(b.taper_out, size.x * 0.3)
	var n := int(size.x / 3.0)
	for i in n + 1:
		var t := float(i) / n
		s.add_sample(Vector2(lerpf(0.08, 0.92, t) * size.x, (0.5 + sin(t * TAU) * 0.2) * size.y), 0.08 + 0.92 * sin(t * PI))
	return s


func _brushed(b: Brush, size: Vector2i, width: float, color := INK, under: Image = null, erasing := false) -> Image:
	var l := Layer.new("b", Vector2(size), "raster")
	var items: Array[Stroke] = []
	if under:
		var f := Fill.new()
		f.setup(under, Vector2.ZERO)
		items.append(f)
	var s := _stroke(b, size, width, color)
	s.erase = erasing
	items.append(s)
	l.strokes = items
	return await _compose([l], size)


func _bars(size: Vector2i) -> Image:
	var img := _blank(size)
	var colors := [Color(0.9, 0.35, 0.3), Color(0.98, 0.8, 0.25), Color(0.25, 0.55, 0.9), Color(0.3, 0.65, 0.45)]
	for k in 8:
		img.fill_rect(Rect2i(k * size.x / 8, 4, size.x / 8, size.y - 8), colors[k % 4])
	return img


func _make_brushes() -> void:
	var size := Vector2i(206, 60)
	var groups := {}
	for b: Brush in Brush.presets():
		if not groups.has(b.category):
			groups[b.category] = []
		groups[b.category].append(b)
	for group: String in groups:
		var cells := []
		for b: Brush in groups[group]:
			var mixes: bool = b.mix_mode != "" or b.erases
			var color := Color(0.2, 0.3, 0.7) if group in ["Paint", "Airbrush", "Decoration"] else INK
			var width := clampf(b.width, 1.0, 26.0 if group != "Airbrush" else 40.0)
			cells.append([b.title, await _brushed(b, size, width, color, _bars(size) if mixes else null)])
		await _sheet("fx-brush-" + group.to_lower(), cells, 3)
	var cells := []
	for e: Brush in Brush.erasers():
		if e.vector_erase != "" or e.title == "Snap eraser":
			continue
		var block := _blank(size)
		block.fill_rect(Rect2i(4, 4, size.x - 8, size.y - 8), Color(0.2, 0.3, 0.6))
		cells.append([e.title, await _brushed(e, size, clampf(e.width, 8.0, 30.0), INK, block, true)])
	await _sheet("fx-erasers", cells, 3)


func _make_settings() -> void:
	var size := Vector2i(206, 60)
	var cells := []
	var base := {"width": 22.0, "min_size": 0.1}
	for v: Array in [["Size at no pressure 0%", {"min_size": 0.0}], ["Size at no pressure 100%", {"min_size": 1.0}],
			["Taper at start and end", {"min_size": 1.0, "taper_in": 60.0, "taper_out": 60.0}],
			["Hardness 100%", {"paint": true, "hardness": 1.0, "spacing": 0.1}], ["Hardness 0%", {"paint": true, "hardness": 0.0, "spacing": 0.1}],
			["Flow 15%", {"paint": true, "flow": 0.15, "spacing": 0.1}],
			["Spacing 150%", {"spacing": 1.5, "min_size": 1.0, "paint": true}], ["Paper grain 90%", {"paint": true, "grain": 0.9, "paper": "paper", "spacing": 0.1}],
			["Opacity 40%", {"opacity": 0.4}], ["Anti-aliasing none", {"antialias": 0}],
			["Scatter 100%, 4 dabs", {"paint": true, "scatter": 1.0, "density": 4, "particle": 0.3, "spacing": 0.6}],
			["Size varies 90%", {"paint": true, "scatter": 0.4, "size_jitter": 0.9, "spacing": 1.0}],
			["Opacity varies 90%", {"paint": true, "scatter": 0.4, "opacity_jitter": 0.9, "spacing": 0.8}],
			["Hue varies", {"paint": true, "scatter": 0.5, "hue_jitter": 0.4, "spacing": 0.8}],
			["Shaped tip: star", {"paint": true, "tip": "star", "spacing": 1.6, "min_size": 0.6}],
			["Watercolour edges", {"paint": true, "watercolor": true, "watercolor_edge": 0.8, "opacity": 0.6, "hardness": 0.7, "spacing": 0.1}],
			["Texture: canvas", {"paint": true, "grain": 0.9, "paper": "canvas", "spacing": 0.1}],
			["Dual brush", {"paint": true, "dual": {"scatter": 0.8, "size": 0.6}, "spacing": 0.1}]]:
		var b := Brush.new("s", base["width"], base["min_size"], "0,0;1,1;")
		b.with_settings(v[1])
		cells.append([v[0], await _brushed(b, size, base["width"], Color(0.15, 0.25, 0.6))])
	await _sheet("fx-brush-settings", cells, 3)
