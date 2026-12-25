class_name TipShapes
extends RefCounted

## The shaped tips scatter and decoration brushes stamp (CSP's decoration
## brushes): sparkle, star, heart, droplet, petal, leaf, dot. White on
## transparent, drawn once at twice their size and shrunk for smooth edges,
## shared by every painter.

const SIZE := 128
const MAX_SIDE := 256  # imported tips are shrunk to this: a dab bigger than that gains nothing
static var _cache := {}
static var _dried := {}  # "tip rid/level": the tip with its weaker streaks gone
static var _making := {}  # name: [worker task, {"img": Image}], a tip's picture being made off the UI thread
const DRY_LEVELS := 8


const DIR := "user://tips"  # the user's own tips: from pictures and imported .abr brushes


static func texture(name: String) -> Texture2D:
	if not _cache.has(name):
		var tip: Image
		if _making.has(name):  # already being made: waited for, not made twice
			WorkerThreadPool.wait_for_task_completion(_making[name][0])
			tip = _making[name][1]["img"]
			_making.erase(name)
		else:
			tip = _image(name)
		_cache[name] = ImageTexture.create_from_image(tip)  # (the texture on the main thread)
	return _cache[name]


## Starts making these tips' pictures on worker threads, so texture() later only uploads them.
static func warm(names: Array) -> void:
	for name: String in names:
		if name == "" or _cache.has(name) or _making.has(name):
			continue
		var job := {}
		if _is_polygon(name):
			var mask := _polygon_mask(name)  # here: the rest, the slow part, on the worker
			_making[name] = [WorkerThreadPool.add_task(func() -> void: job["img"] = _mipmapped(_from_mask(mask))), job]
		else:
			_making[name] = [WorkerThreadPool.add_task(func() -> void: job["img"] = _image(name)), job]


## Whether texture(name) returns at once, without making the picture here.
static func is_ready(name: String) -> bool:
	return _cache.has(name) or (_making.has(name) and WorkerThreadPool.is_task_completed(_making[name][0]))


## The tip's picture, mipmapped; touches no shared state, so a worker thread can make it.
static func _image(name: String) -> Image:
	var img: Image
	if name.begins_with("plugin:"):
		img = _load_pack(name.trim_prefix("plugin:"))
	else:
		img = _load_file(name.trim_prefix("file:")) if name.begins_with("file:") else _make(name)
	return _mipmapped(img if img else _plain_dot())


## A round tip for a file that did not load, made without Masks (this may run on a worker).
static func _plain_dot() -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var c := Vector2(SIZE, SIZE) * 0.5
	for y in SIZE:
		for x in SIZE:
			var a := clampf(SIZE * 0.46 - Vector2(x + 0.5, y + 0.5).distance_to(c), 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return img


static func _mipmapped(tip: Image) -> Image:
	tip.generate_mipmaps()  # previews and small dabs shrink it a lot
	return tip


## `tip` as a brush running out of paint leaves it, `level` of DRY_LEVELS towards dry: its
## weaker streaks gone first, the edges before the middle. The streaks lie along +x, the line's way.
static func dried(tip: Texture2D, level: int) -> Texture2D:
	var key := "%d/%d" % [tip.get_rid().get_id(), level]
	if not _dried.has(key):
		var img := tip.get_image()
		if img.is_compressed():
			img.decompress()
		img.clear_mipmaps()
		img.convert(Image.FORMAT_RGBA8)
		var dry := float(level) / DRY_LEVELS
		for y in img.get_height():
			var v := (y + 0.5) / img.get_height() * 2.0 - 1.0
			var keep := smoothstep(dry - 0.1, dry + 0.05, streak(v) * (1.0 - 0.35 * v * v))
			for x in img.get_width():
				var c := img.get_pixel(x, y)
				c.a *= keep
				img.set_pixel(x, y, c)
		img.generate_mipmaps()
		_dried[key] = ImageTexture.create_from_image(img)
	return _dried[key]


## How much paint a bristle holds across a tip, `v` -1..1 edge to edge: uneven, 0..1.
static func streak(v: float) -> float:
	return clampf(0.5 + 0.3 * sin(v * 19.0 + 1.3) * sin(v * 7.0) + 0.17 * sin(v * 37.0 + 4.0) + 0.12 * sin(v * 53.0 + 2.1) * sin(v * 3.0 + 0.7), 0.0, 1.0)


## A flat brush of bristles, narrow along the line (+x) and wide across it, each bristle
## holding its own share of paint and gaps between some, so dragged it leaves streaks.
static func _bristles() -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		var v := (y + 0.5) / SIZE * 2.0 - 1.0
		var across := clampf((0.92 - absf(v)) * SIZE * 0.2, 0.0, 1.0) * smoothstep(0.06, 0.13, streak(v))  # gaps between bristles
		for x in SIZE:
			var u := (x + 0.5) / SIZE * 2.0 - 1.0
			img.set_pixel(x, y, Color(1, 1, 1, across * clampf((0.3 - absf(u)) * SIZE * 0.15, 0.0, 1.0)))
	return img


## "<plugin id>/<file>.png", a tip that came with a brush pack.
static func _load_pack(where: String) -> Image:
	var parts := where.split("/")
	if parts.size() != 2 or not (Plugins.safe_id(parts[0]) and Plugins.safe_file(parts[1])):
		return null
	var path := Plugins.INSTALLED.path_join(where)
	return Image.load_from_file(path) if FileAccess.file_exists(path) else null


## Pack tips read again: a plugin was installed, updated or removed.
static func forget_packs() -> void:
	for name: String in _cache.keys():
		if name.begins_with("plugin:"):
			_cache.erase(name)
	for name: String in _making.keys():
		if name.begins_with("plugin:"):
			WorkerThreadPool.wait_for_task_completion(_making[name][0])
			_making.erase(name)


static func _load_file(id: String) -> Image:
	var path := DIR + "/" + id + ".png"
	return Image.load_from_file(path) if FileAccess.file_exists(path) else null


## A tip of the user's own from a greyscale mask (255 paints), white with
## that alpha, at most MAX_SIDE across; returns its name ("file:<id>").
static func save_tip(alpha: PackedByteArray, w: int, h: int, id: String) -> String:
	var rgba := PackedByteArray()
	rgba.resize(w * h * 4)
	for i in w * h:
		rgba[i * 4] = 255
		rgba[i * 4 + 1] = 255
		rgba[i * 4 + 2] = 255
		rgba[i * 4 + 3] = alpha[i]
	var img := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, rgba)
	var side := maxi(w, h)
	if side > MAX_SIDE:
		var k := float(MAX_SIDE) / side
		img.resize(maxi(1, roundi(w * k)), maxi(1, roundi(h * k)), Image.INTERPOLATE_LANCZOS)
	# Square, centred: dabs are drawn into square rects.
	var sq := maxi(img.get_width(), img.get_height())
	var out := Image.create(sq, sq, false, Image.FORMAT_RGBA8)
	out.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), (Vector2i(sq, sq) - img.get_size()) / 2)
	DirAccess.make_dir_recursive_absolute(DIR)
	out.save_png(DIR + "/" + id + ".png")
	_cache.erase("file:" + id)
	if _making.has("file:" + id):
		WorkerThreadPool.wait_for_task_completion(_making["file:" + id][0])
		_making.erase("file:" + id)
	return "file:" + id


## A picture made a tip: its darkness (or, if it has transparency, its alpha) paints.
static func import_image(path: String) -> String:
	var img := Image.new()
	var bytes := FileAccess.get_file_as_bytes(path)
	if (img.load_png_from_buffer(bytes) if bytes.size() > 0 and bytes[0] == 0x89 else img.load_jpg_from_buffer(bytes)) != OK:
		return ""
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	var data := img.get_data()
	var has_alpha := false
	for i in range(3, data.size(), 4 * 97):
		if data[i] < 250:
			has_alpha = true
			break
	var alpha := PackedByteArray()
	alpha.resize(w * h)
	for i in w * h:
		var lum := 0.299 * data[i * 4] + 0.587 * data[i * 4 + 1] + 0.114 * data[i * 4 + 2]
		alpha[i] = data[i * 4 + 3] if has_alpha else int(255.0 - lum)
	return save_tip(alpha, w, h, "tip_%d" % Time.get_unix_time_from_system())


static func names() -> Array:
	return ["sparkle", "star", "heart", "droplet", "petal", "feather", "leaf", "dot", "flat", "oval", "chain", "stitch", "rope", "scallop", "dash", "zipper",
			"cloud", "stone", "tuft", "bush", "charcoal", "chalk", "crayon", "bloom", "splat", "chisel", "teardrop", "slab", "spatter", "blot", "bristles"]


static func _make(name: String) -> Image:
	if name in ["charcoal", "chalk"]:
		return _stick(name)
	if name == "crayon":
		return _crayon()
	if name == "bloom":
		return _bloom()
	if name == "blot":
		return _bloom(true)
	if name == "splat":
		return _splat()
	if name == "spatter":
		return _spatter()
	if name == "teardrop":
		return _teardrop()
	if name == "bristles":
		return _bristles()
	return _from_mask(_polygon_mask(name))


const DRAWN := ["charcoal", "chalk", "crayon", "bloom", "blot", "splat", "spatter", "teardrop", "bristles"]


## Whether the tip is a polygon cut by Masks (native: main thread only).
static func _is_polygon(name: String) -> bool:
	return not (name.begins_with("plugin:") or name.begins_with("file:") or name in DRAWN)


## A polygon tip's coverage at twice SIZE. Masks is native and may only run on the main thread.
static func _polygon_mask(name: String) -> PackedByteArray:
	var big := SIZE * 2
	var c := Vector2(big, big) * 0.5
	var pts := PackedVector2Array()
	var hole := PackedVector2Array()  # cut out of the shape (a chain link's middle)
	var more: Array[PackedVector2Array] = []  # further pieces joined to it (a cloud's puffs, a tuft's blades)
	# The pattern tips lie along +x: a brush that turns its tip with the line
	# (tip_follow) and spaces dabs a tip apart strings them into a pattern.
	match name:
		"chain":  # an oval link, open in the middle
			for i in 48:
				var t := TAU * i / 48.0
				pts.append(c + Vector2(cos(t) * big * 0.48, sin(t) * big * 0.25))
				hole.append(c + Vector2(cos(t) * big * 0.32, sin(t) * big * 0.11))
		"stitch":  # a short rounded dash, the gap after it
			for i in 32:
				var t := TAU * i / 32.0
				pts.append(c + Vector2(-big * 0.08, 0) + Vector2(cos(t) * big * 0.3, sin(t) * big * 0.07))
		"rope":  # a strand leaning across: overlapping, they twist
			for i in 40:
				var t := TAU * i / 40.0
				pts.append(c + Vector2(cos(t) * big * 0.42, sin(t) * big * 0.14).rotated(-0.6))
		"scallop":  # half a ring below the line: lace's edge
			for i in 25:
				pts.append(c + Vector2.from_angle(PI * i / 24.0) * big * 0.47)
			for i in 25:
				pts.append(c + Vector2.from_angle(PI - PI * i / 24.0) * big * 0.33)
		"flat":  # a calligraphy nib: a long thin ellipse along x (as thin as CSP's: a tap's stamp the same)
			for i in 48:
				var t := TAU * i / 48.0
				pts.append(c + Vector2(cos(t) * big * 0.48, sin(t) * big * 0.075))
		"chisel":  # CSP's flat marker: a broad flat tip along x (measured: 43 px drawn down, 13 across, at 50)
			for i in 48:
				var t := TAU * i / 48.0
				pts.append(c + Vector2(cos(t) * big * 0.45, sin(t) * big * 0.11))
		"slab":  # CSP's flat watercolour brush: a flat brush's square end along x, its line's ends cut square
			pts = PackedVector2Array([c + Vector2(-0.46, -0.06) * big, c + Vector2(0.46, -0.06) * big, c + Vector2(0.46, 0.06) * big, c + Vector2(-0.46, 0.06) * big])
		"oval":  # a felt pen's tip: a broad round oval along x
			for i in 48:
				var t := TAU * i / 48.0
				pts.append(c + Vector2(cos(t) * big * 0.48, sin(t) * big * 0.35))
		"dash":
			pts = PackedVector2Array([c + Vector2(-0.42, -0.06) * big, c + Vector2(0.42, -0.06) * big, c + Vector2(0.42, 0.06) * big, c + Vector2(-0.42, 0.06) * big])
		"zipper":  # CSP 2.0's zipper: two teeth, one each side of the line, staggered
			pts = PackedVector2Array([c + Vector2(-0.46, -0.4) * big, c + Vector2(-0.06, -0.4) * big, c + Vector2(-0.06, 0.04) * big, c + Vector2(-0.46, 0.04) * big])
			more.append(PackedVector2Array([c + Vector2(0.04, -0.04) * big, c + Vector2(0.44, -0.04) * big, c + Vector2(0.44, 0.4) * big, c + Vector2(0.04, 0.4) * big]))
		"sparkle":  # four long thin rays
			for i in 16:
				var a := TAU * i / 16.0 - PI / 2.0
				var r := big * (0.48 if i % 4 == 0 else (0.09 if i % 2 == 0 else 0.06))
				pts.append(c + Vector2.from_angle(a) * r)
		"star":
			for i in 10:
				pts.append(c + Vector2.from_angle(TAU * i / 10.0 - PI / 2.0) * big * (0.47 if i % 2 == 0 else 0.2))
		"heart":
			for i in 64:
				var t := TAU * i / 64.0
				var x := 16.0 * pow(sin(t), 3)
				var y := -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))
				pts.append(c + Vector2(x, y) * big / 36.0)
		"droplet":  # a round drop with a pointed top
			for i in 48:
				var t := TAU * i / 48.0
				var r := big * 0.3
				var p := Vector2(sin(t) * r, -cos(t) * r * (1.0 + 0.55 * maxf(0.0, cos(t))))
				pts.append(c + p + Vector2(0, big * 0.1))
		"petal":
			for i in 48:
				var t := TAU * i / 48.0
				pts.append(c + Vector2(sin(t) * big * 0.3 * absf(sin(t)) ** 0.3 * (1.0 - 0.4 * maxf(0.0, -cos(t))), -cos(t) * big * 0.42))  # (a second sign folded it onto itself: no area, nothing drawn)
		"feather":  # a long vane, a little curved, its quill out at the base
			for i in 48:
				var t := TAU * i / 48.0
				var along := -cos(t) * big * 0.44
				var wide := sin(t) * big * 0.2 * (1.0 - absf(cos(t)) * 0.45) * (0.35 if cos(t) > 0.55 else 1.0)  # the quill: narrow at the base
				pts.append(c + Vector2(wide + along * along / (big * 3.0), along))
			hole = PackedVector2Array()
		"cloud", "bush":  # puffs of a cloud (a bush's sit on a flat base)
			var puffs := [[0.0, 0.05, 0.3], [-0.24, 0.12, 0.2], [0.24, 0.1, 0.22], [-0.12, -0.1, 0.22], [0.13, -0.12, 0.2]] if name == "cloud" \
					else [[0.0, -0.05, 0.28], [-0.25, 0.08, 0.2], [0.25, 0.06, 0.21], [-0.1, -0.2, 0.17], [0.15, -0.18, 0.18]]
			for p: Array in puffs:
				var ring := PackedVector2Array()
				for i in 40:
					ring.append(c + Vector2(p[0], p[1]) * big + Vector2.from_angle(TAU * i / 40.0) * big * float(p[2]))
				more.append(ring)
			if name == "bush":
				pts = PackedVector2Array([c + Vector2(-0.42, 0.08) * big, c + Vector2(0.42, 0.08) * big, c + Vector2(0.38, 0.3) * big, c + Vector2(-0.38, 0.3) * big])
			else:
				pts = PackedVector2Array([c + Vector2(-0.4, 0.12) * big, c + Vector2(0.4, 0.12) * big, c + Vector2(0.36, 0.28) * big, c + Vector2(-0.36, 0.28) * big])
		"stone":  # a pebble: an uneven rounded outline
			for i in 32:
				var t := TAU * i / 32.0
				var wobble := 1.0 + 0.12 * sin(t * 3.0 + 0.7) + 0.07 * sin(t * 5.0 + 2.1)
				pts.append(c + Vector2(cos(t) * 0.44, sin(t) * 0.3) * big * wobble)
		"tuft":  # blades of grass from one root, leaning out
			for k in 7:
				var lean := (k - 3) * 0.13
				var tall := 0.42 - absf(k - 3) * 0.05
				var root := c + Vector2((k - 3) * 0.035, 0.42) * big
				var tip := root + Vector2(lean * 0.9, -tall * 2.0) * big * 0.5
				var side := Vector2(0.025, 0) * big
				more.append(PackedVector2Array([root - side, root.lerp(tip, 0.5) + Vector2(lean * 0.12, 0) * big, tip, root + side]))
			pts = more.pop_back()
		"leaf":
			for i in 48:
				var t := TAU * i / 48.0
				pts.append(c + Vector2(sin(t) * big * 0.24 * (1.0 - absf(cos(t)) * 0.35), -cos(t) * big * 0.46))
		_:  # dot: a hard round
			for i in 48:
				pts.append(c + Vector2.from_angle(TAU * i / 48.0) * big * 0.46)
	var mask := Masks.polygon(pts, big, big)
	for piece in more:
		var part := Masks.polygon(piece, big, big)
		for i in mask.size():
			mask[i] = maxi(mask[i], part[i])
	if not hole.is_empty():
		var cut := Masks.polygon(hole, big, big)
		for i in mask.size():
			mask[i] = maxi(0, mask[i] - cut[i])
	return mask


## The tip's picture from its coverage: touches nothing native, so a worker thread can make it.
static func _from_mask(mask: PackedByteArray) -> Image:
	var big := SIZE * 2
	var rgba := PackedByteArray()
	rgba.resize(big * big * 4)
	for i in big * big:
		rgba[i * 4] = 255
		rgba[i * 4 + 1] = 255
		rgba[i * 4 + 2] = 255
		rgba[i * 4 + 3] = mask[i]
	var img := Image.create_from_data(big, big, false, Image.FORMAT_RGBA8, rgba)
	img.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
	return img


const WIDE := {"charcoal": 0.35, "chalk": 0.25}  # a stick's half width, of the tip's size (CSP's charcoal is the stouter)


## The end of a stick of charcoal or chalk, as CSP's tips are:
## dense against its upper edge and thinning out below it (charcoal over most of its height,
## chalk only in its lower part), its specks left to the paper's grain. The profile across is
## CSP's, measured on the tablet.
static func _stick(name: String) -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var top := 0.05
	var solid := 0.3 if name == "charcoal" else 0.55  # where the dense part gives way
	for y in SIZE:
		var v := (y + 0.5) / SIZE
		var a := 0.0
		if v >= top:
			a = 1.0
			if v > solid:
				var f := (v - solid) / (1.0 - solid)
				a = pow(1.0 - f, 1.4) if name == "charcoal" else lerpf(0.7, 0.35, f)
		for x in SIZE:
			# Narrow across, tall up and down, held so whichever way the line goes: across, a line
			# is the stick's height; down, its width (CSP's charcoal about 0.7 as wide as tall, its chalk 0.5).
			var u := (x + 0.5) / SIZE
			var q := Vector2(absf(u - 0.5) / WIDE[name], absf(v - 0.5) * 2.0)
			var side := clampf((1.0 - pow(pow(q.x, 2.5) + pow(q.y, 2.5), 0.4)) * 20.0, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * side))
	return img


## A crayon's end, as CSP's is: wax in coarse clumps with a ragged rim. Stamped close along the
## line, each clump drags into a streak, and the rim's notches leave the edge rough.
static func _crayon() -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7171
	var rim := PackedFloat32Array()  # the rim's reach, by angle
	for k in 64:
		rim.append(0.4 + rng.randf() * 0.09)
	var block := 4  # texels a clump: about 2 px on a 60 px crayon
	var clumps := {}
	for y in SIZE:
		for x in SIZE:
			var d := Vector2(x + 0.5, y + 0.5) - Vector2(SIZE, SIZE) * 0.5
			var reach := rim[int(fposmod(d.angle() / TAU * 64.0, 64.0))] * SIZE
			var a := 0.0
			if d.length() < reach:
				var key := Vector2i(x / block, y / block)
				if not clumps.has(key):
					clumps[key] = (0.6 + rng.randf() * 0.4) if rng.randf() < 0.75 else 0.0
				a = clumps[key]
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return img


## A watercolour bloom, as CSP's splash leaves: a blot with a ragged, broken rim and the pigment
## uneven inside it, darker in specks where it pooled.
## soft: the rim fades out over a third of the way in, its middle deeper (CSP's splash blots).
static func _bloom(soft := false) -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var shape := FastNoiseLite.new()
	shape.seed = 811
	shape.frequency = 0.03
	shape.fractal_octaves = 4
	var grain := FastNoiseLite.new()
	grain.seed = 812
	grain.noise_type = FastNoiseLite.TYPE_CELLULAR
	grain.frequency = 0.12
	var c := Vector2(SIZE, SIZE) * 0.5
	for y in SIZE:
		for x in SIZE:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c) / (SIZE * 0.5)
			var edge := 0.72 + shape.get_noise_2d(x, y) * 0.45  # the rim wanders in and out
			var a := clampf((edge - d) * (3.5 if soft else 6.0), 0.0, 1.0)
			if soft:
				a = sqrt(a) * (0.85 + 0.15 * (1.0 - d))
			if a > 0.0:
				var g := grain.get_noise_2d(x, y)
				a *= clampf(0.72 + g * 0.28 + (0.3 if g > 0.55 else 0.0), 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return img


## CSP's brush pen: a drop, pointed at -x and round at +x, faintly streaked along its length by the
## bristles (the brush makes it see-through under a light hand, so a tap leaves a grey drop).
static func _teardrop() -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var c := Vector2(SIZE, SIZE) * 0.5
	for y in SIZE:
		for x in SIZE:
			var u := (x + 0.5 - c.x) / (SIZE * 0.5)  # -1 at the point, 1 at the round end
			var v := (y + 0.5 - c.y) / (SIZE * 0.5)
			var half := 0.0
			if absf(u) < 0.94:
				var along := (u + 0.94) / 1.88
				half = 0.76 * pow(along, 0.42) * sqrt(maxf(1.0 - pow(u / 0.94, 8.0), 0.0))
			var a := clampf((half - absf(v)) * SIZE * 0.25, 0.0, 1.0)
			a *= 0.97 + 0.03 * sin(v * 47.0 + sin(u * 5.0) * 3.0) * (0.6 + 0.4 * sin(v * 13.0 + u * 4.0))  # the bristles' streaks, faint and uneven
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return img


## A splat of sprayed paint, as CSP's running colour spray throws: a soft core with spikes
## running out from it, the paint thinner towards their tips.
## CSP's watercolour splash flicks: loose drops of every size, fewer far from the middle.
static func _spatter() -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4141
	var c := Vector2(SIZE, SIZE) * 0.5
	for k in 18:
		var at := c + Vector2.from_angle(rng.randf() * TAU) * pow(rng.randf(), 0.7) * SIZE * 0.46
		var r := SIZE * (0.008 + pow(rng.randf(), 3.0) * 0.04)
		var shade := 0.4 + rng.randf() * 0.4
		for y in range(maxi(0, int(at.y - r - 2)), mini(SIZE, int(at.y + r + 3))):
			for x in range(maxi(0, int(at.x - r - 2)), mini(SIZE, int(at.x + r + 3))):
				var a := clampf(r + 0.5 - Vector2(x + 0.5, y + 0.5).distance_to(at), 0.0, 1.0) * shade
				img.set_pixel(x, y, Color(1, 1, 1, maxf(img.get_pixel(x, y).a, a)))
	return img


static func _splat() -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 919
	var spikes := PackedFloat32Array()
	for k in 14:
		spikes.append(0.55 + rng.randf() * 0.45)
	var c := Vector2(SIZE, SIZE) * 0.5
	for y in SIZE:
		for x in SIZE:
			var d := Vector2(x + 0.5, y + 0.5) - c
			var r := d.length() / (SIZE * 0.5)
			var t := fposmod(d.angle() / TAU * 14.0, 14.0)
			var k := int(t)
			var f := t - k
			var reach := lerpf(spikes[k], spikes[(k + 1) % 14], f)
			reach = 0.45 + (reach - 0.45) * pow(absf(cos(f * PI)), 2.0)  # spikes between the gaps
			var a := clampf((reach - r) * 5.0, 0.0, 1.0) * clampf(1.15 - r, 0.0, 1.0)
			a *= 0.35 + rng.randf() * 0.65  # sprayed: grainy throughout
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return img
