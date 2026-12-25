class_name PaperTextures
extends RefCounted

## The textures a brush can paint through (CSP's paper texture, Krita's
## brush texture): seamless greyscale tiles fixed to the page, light where
## paint gets through. Made once in code, or a picture of the user's own
## (user://textures, "file:<name>").

const SIZE := 256
const DIR := "user://textures"
static var _cache := {}
static var _making := {}  # name: [worker task, {"img": Image}], a tile being made off the UI thread


static func names() -> Array:
	return ["paper", "canvas", "rough", "crosshatch", "watercolor", "pencil", "charcoal", "fibre"]


static func texture(name: String) -> Texture2D:
	if name == "":
		name = "paper"
	if not _cache.has(name):
		var img: Image
		if _making.has(name):  # already being made: waited for, not made twice
			WorkerThreadPool.wait_for_task_completion(_making[name][0])
			img = _making[name][1]["img"]
			_making.erase(name)
		else:
			img = _image(name)
		_cache[name] = ImageTexture.create_from_image(img)  # (the texture on the main thread)
	return _cache[name]


## Starts making these tiles on worker threads (each is a few hundred thousand pixels set one by one).
static func warm(names: Array) -> void:
	for name: String in names:
		if name == "":
			name = "paper"
		if _cache.has(name) or _making.has(name):
			continue
		var job := {}
		_making[name] = [WorkerThreadPool.add_task(func() -> void: job["img"] = _image(name)), job]


## Whether texture(name) returns at once, without making the tile here.
static func is_ready(name: String) -> bool:
	if name == "":
		name = "paper"
	return _cache.has(name) or (_making.has(name) and WorkerThreadPool.is_task_completed(_making[name][0]))


## Touches no shared state: a worker thread can make it.
static func _image(name: String) -> Image:
	var img := _load_file(name.trim_prefix("file:")) if name.begins_with("file:") else _make(name)
	return img if img else _make("paper")


static func _make(name: String) -> Image:
	var noise := FastNoiseLite.new()
	match name:
		"canvas":  # a woven weave, lightly irregular
			var img := Image.create(SIZE, SIZE, false, Image.FORMAT_L8)
			noise.frequency = 0.2
			for y in SIZE:
				for x in SIZE:
					# Threads across and down, over and under in turn.
					var over := (int(x / 8.0) + int(y / 8.0)) % 2 == 0
					var thread := absf(sin(x * TAU / 16.0)) if over else absf(sin(y * TAU / 16.0))
					var v := clampf(thread * 1.1 - 0.05 + noise.get_noise_2d(x, y) * 0.2, 0.0, 1.0)
					img.set_pixel(x, y, Color(v, v, v))
			return img
		"rough":
			noise.noise_type = FastNoiseLite.TYPE_VALUE
			noise.frequency = 0.35
			noise.fractal_octaves = 2
		"crosshatch":
			var img := Image.create(SIZE, SIZE, false, Image.FORMAT_L8)
			for y in SIZE:
				for x in SIZE:
					var a := absf(fposmod(x + y, 12.0) - 6.0) / 6.0
					var b := absf(fposmod(x - y, 12.0) - 6.0) / 6.0
					var v := clampf(minf(a, b) * 2.2 - 0.3, 0.0, 1.0)  # thin dark lines on white
					img.set_pixel(x, y, Color(v, v, v))
			return img
		"pencil":  # CSP's pencil tooth: about every pixel its own (at a texel a page px), a faint fibre under it
			noise.noise_type = FastNoiseLite.TYPE_VALUE
			noise.frequency = 0.2
			var fibre := noise.get_seamless_image(SIZE, SIZE)
			var rng := RandomNumberGenerator.new()
			rng.seed = 1919
			var img := Image.create(SIZE, SIZE, false, Image.FORMAT_L8)
			for y in SIZE:
				for x in SIZE:
					var v := rng.randf() * 0.75 + fibre.get_pixel(x, y).r * 0.25
					img.set_pixel(x, y, Color(v, v, v))
			return img
		"charcoal":  # CSP's charcoal crumbles in small clumps, not an even speckle
			noise.noise_type = FastNoiseLite.TYPE_VALUE_CUBIC
			noise.frequency = 0.25
			noise.fractal_octaves = 2
			var clumps := noise.get_seamless_image(SIZE, SIZE)
			var dice := RandomNumberGenerator.new()
			dice.seed = 2323
			var img := Image.create(SIZE, SIZE, false, Image.FORMAT_L8)
			for y in SIZE:
				for x in SIZE:
					var v := clumps.get_pixel(x, y).r * 0.45 + dice.randf() * 0.55
					img.set_pixel(x, y, Color(v, v, v))
			return img
		"fibre":  # CSP's watercolour splash: short dark fibres lying across, a texel a page px
			var dice := RandomNumberGenerator.new()
			dice.seed = 6161
			var base := PackedFloat32Array()
			base.resize(SIZE * SIZE)
			for k in base.size():
				base[k] = dice.randf()
			var img := Image.create(SIZE, SIZE, false, Image.FORMAT_L8)
			for y in SIZE:
				for x in SIZE:
					var sum := 0.0
					for k in 7:  # along x, wrapping so it still tiles
						sum += base[y * SIZE + (x + k) % SIZE]
					var v := clampf((sum / 7.0 - 0.5) * 3.2 + 0.55, 0.0, 1.0)
					img.set_pixel(x, y, Color(v, v, v))
			return img
		"watercolor":
			noise.noise_type = FastNoiseLite.TYPE_CELLULAR
			noise.frequency = 0.035
			noise.fractal_type = FastNoiseLite.FRACTAL_FBM
			noise.fractal_octaves = 4
		_:  # paper: the cellular grain brushes always had
			noise.noise_type = FastNoiseLite.TYPE_CELLULAR
			noise.frequency = 0.09
			noise.fractal_type = FastNoiseLite.FRACTAL_FBM
			noise.fractal_octaves = 3
	return noise.get_seamless_image(SIZE, SIZE)


## A picture made a texture: its brightness, tiled.
static func import_image(path: String) -> String:
	var img := Image.new()
	var bytes := FileAccess.get_file_as_bytes(path)
	if (img.load_png_from_buffer(bytes) if bytes.size() > 0 and bytes[0] == 0x89 else img.load_jpg_from_buffer(bytes)) != OK:
		return ""
	img.convert(Image.FORMAT_L8)
	var side := mini(512, mini(img.get_width(), img.get_height()))
	img = img.get_region(Rect2i(Vector2i.ZERO, Vector2i(side, side)))
	DirAccess.make_dir_recursive_absolute(DIR)
	var id := "tex_%d" % Time.get_unix_time_from_system()
	img.save_png(DIR + "/" + id + ".png")
	return "file:" + id


## A texture from greyscale brightness (light lets paint through), kept
## whole so it still tiles: shrunk to at most 512 across. Returns "file:<id>".
static func save_texture(pixels: PackedByteArray, w: int, h: int, id: String) -> String:
	var img := Image.create_from_data(w, h, false, Image.FORMAT_L8, pixels)
	if maxi(w, h) > 512:
		var k := 512.0 / maxi(w, h)
		img.resize(maxi(1, roundi(w * k)), maxi(1, roundi(h * k)), Image.INTERPOLATE_LANCZOS)
	DirAccess.make_dir_recursive_absolute(DIR)
	img.save_png(DIR + "/" + id + ".png")
	_cache.erase("file:" + id)
	if _making.has("file:" + id):
		WorkerThreadPool.wait_for_task_completion(_making["file:" + id][0])
		_making.erase("file:" + id)
	return "file:" + id


static func _load_file(id: String) -> Image:
	var path := DIR + "/" + id + ".png"
	if not FileAccess.file_exists(path):
		return null
	return Image.load_from_file(path)
