class_name Ribbons
extends RefCounted

## CSP's ribbon brushes: a picture laid continuously along the line as a
## strip, as wide as the brush, repeating along it (film, washi tape, a
## vine, rail track, lace trim). Drawn here rather than shipped; each is a
## tile 4 units long to 1 across at TILE_H px. Tinted ones are white, to take
## the ink's colour; the others keep their own.

const TILE_H := 64
const HATCHES := ["hatch", "crosshatch", "hatch_fine", "hatch_across", "hatch_rough"]
const NAMES := ["film", "tape", "vine", "rail", "lace", "double", "triple", "wavy", "zigzag", "dotdash", "bricks", "fence", "grass"] + HATCHES
const TINTED := ["rail", "lace", "double", "triple", "wavy", "zigzag", "dotdash", "bricks", "fence", "grass"] + HATCHES

static var _cache := {}


static func tinted(name: String) -> bool:
	return name in TINTED


static func texture(name: String) -> Texture2D:
	if not _cache.has(name):
		_cache[name] = ImageTexture.create_from_image(_draw(name))
	return _cache[name]


## The tile's length along the line for a strip `across` wide.
static func tile_length(name: String, across: float) -> float:
	var img: Texture2D = texture(name)
	return across * float(img.get_width()) / float(img.get_height())


static func _draw(name: String) -> Image:
	var h := TILE_H
	var w := h * 2
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	match name:
		"film":
			img.fill(Color(0.1, 0.1, 0.11))
			for x in range(4, w, 16):  # the sprocket holes top and bottom
				_round_rect(img, Rect2(x, 4, 8, 7), Color(0.95, 0.94, 0.9, 0.0))
				_round_rect(img, Rect2(x, h - 11, 8, 7), Color(0.95, 0.94, 0.9, 0.0))
			_round_rect(img, Rect2(4, 15, w / 2 - 8, h - 30), Color(0.35, 0.33, 0.3))  # two frames
			_round_rect(img, Rect2(w / 2 + 4, 15, w / 2 - 8, h - 30), Color(0.35, 0.33, 0.3))
		"tape":
			for y in h:
				for x in w:
					var stripe := posmod(x + y, 32) < 14
					var c := Color(0.96, 0.72, 0.74, 0.72) if stripe else Color(0.99, 0.93, 0.9, 0.72)
					if y < 2 or y >= h - 2:
						c.a = 0.5  # torn-paper edges, a little thinner
					img.set_pixel(x, y, c)
		"vine":
			var green := Color(0.22, 0.5, 0.24)
			for x in w:
				var y := h * 0.5 + sin(x / float(w) * TAU) * h * 0.12
				_disc(img, Vector2(x, y), 2.6, green)
			for k in 4:  # leaves, alternating sides
				var x := w * (k + 0.5) / 4.0
				var y := h * 0.5 + sin(x / float(w) * TAU) * h * 0.12
				var side := -1.0 if k % 2 == 0 else 1.0
				for t in 12:
					var u := t / 11.0
					var c := Vector2(x + u * 10.0, y + side * u * h * 0.32)
					_disc(img, c, 5.5 * sin(PI * clampf(u * 0.9 + 0.08, 0.0, 1.0)), Color(0.3, 0.62, 0.3))
		"rail":
			var white := Color.WHITE
			for x in range(4, w, 16):  # sleepers
				img.fill_rect(Rect2i(x, 6, 9, h - 12), Color(1, 1, 1, 0.55))
			img.fill_rect(Rect2i(0, 14, w, 5), white)  # the rails
			img.fill_rect(Rect2i(0, h - 19, w, 5), white)
		"lace":
			var white := Color.WHITE
			img.fill_rect(Rect2i(0, 0, w, h / 3), white)  # the band
			for k in 4:  # scallops under it, a hole in each
				var c := Vector2(w * (k + 0.5) / 4.0, h / 3.0)
				_disc(img, c, w / 8.0, white)
				_disc(img, c + Vector2(0, 6), 5.0, Color(1, 1, 1, 0))
				_disc(img, Vector2(c.x, h / 6.0), 3.0, Color(1, 1, 1, 0))
		# CSP's ruled lines: lines along the stroke, in the ink's colour.
		"double", "triple":
			var rows := [0.32, 0.68] if name == "double" else [0.2, 0.5, 0.8]
			for y: float in rows:
				_line(img, Vector2(0, h * y), Vector2(w, h * y), 2.4)
		"wavy":
			var last := Vector2(0, h * 0.5)
			for x in range(1, w + 1):
				var p := Vector2(x, h * 0.5 + sin(x / float(w) * TAU * 2.0) * h * 0.26)
				_line(img, last, p, 2.4)
				last = p
		"zigzag":
			for k in 4:
				var a := Vector2(w * k / 4.0, h * (0.25 if k % 2 == 0 else 0.75))
				var b := Vector2(w * (k + 1) / 4.0, h * (0.75 if k % 2 == 0 else 0.25))
				_line(img, a, b, 2.4)
		"dotdash":
			_line(img, Vector2(8, h * 0.5), Vector2(72, h * 0.5), 3.0)
			_disc(img, Vector2(100, h * 0.5), 3.4, Color.WHITE)
		# Backgrounds along a line: a brick wall's courses, a picket fence, a grass verge.
		"bricks":
			for y: float in [3.0, h * 0.5, h - 4.0]:
				_line(img, Vector2(0, y), Vector2(w, y), 1.6)
			for x: float in [0.0, 64.0]:
				_line(img, Vector2(x, 3), Vector2(x, h * 0.5), 1.6)
			for x: float in [32.0, 96.0]:
				_line(img, Vector2(x, h * 0.5), Vector2(x, h - 4), 1.6)
		"fence":
			_line(img, Vector2(0, h * 0.38), Vector2(w, h * 0.38), 1.8)
			_line(img, Vector2(0, h * 0.72), Vector2(w, h * 0.72), 1.8)
			for x in range(8, w, 32):  # pickets with pointed tops
				var top := Vector2(x + 8, 4)
				_line(img, Vector2(x, 12), top, 1.6)
				_line(img, top, Vector2(x + 16, 12), 1.6)
				_line(img, Vector2(x, 12), Vector2(x, h - 3), 1.6)
				_line(img, Vector2(x + 16, 12), Vector2(x + 16, h - 3), 1.6)
		"grass":
			var rng := RandomNumberGenerator.new()
			rng.seed = 7  # the same verge each time
			_line(img, Vector2(0, h - 4), Vector2(w, h - 4), 1.4)
			for k in 26:
				var root := Vector2(w * (k + 0.5) / 26.0, h - 4)
				var tip := root + Vector2(rng.randf_range(-9, 9), -rng.randf_range(h * 0.35, h * 0.85))
				var mid := root.lerp(tip, 0.5) + Vector2(rng.randf_range(-3, 3), 0)
				_line(img, root, mid, 1.3)
				_line(img, mid, tip, 0.9)
		# CSP's Hatching decorations: strokes across the band, every 8 px so the tile repeats whole.
		"hatch", "crosshatch":
			for x in range(0, w, 8):
				_line(img, Vector2(x, h - 4), Vector2(x + 26, 4), 1.1)
				if name == "crosshatch":
					_line(img, Vector2(x, 4), Vector2(x + 26, h - 4), 1.1)
		"hatch_fine":
			for x in range(0, w, 4):
				_line(img, Vector2(x, h - 4), Vector2(x + 20, 4), 0.8)
		"hatch_across":
			for x in range(0, w, 8):
				_line(img, Vector2(x, 4), Vector2(x, h - 4), 1.1)
		"hatch_rough":  # a hand's hatching: each stroke its own length and lean
			var rng := RandomNumberGenerator.new()
			rng.seed = 11
			for x in range(0, w, 8):
				var lean := rng.randf_range(18.0, 30.0)
				var top := rng.randf_range(4.0, h * 0.35)
				var low := rng.randf_range(h * 0.65, h - 4.0)
				_line(img, Vector2(x, low), Vector2(x + lean * (low - top) / h, top), rng.randf_range(0.8, 1.3))
	if name in ["grass", "fence"]:
		img.flip_y()  # the strip lays the tile's last row on the stroke's left: blades and pickets point up on a stroke drawn rightwards
	# The picture repeats along the strip, which repeats it across too: its
	# first and last rows clear, or filtering brings one edge in at the other.
	img.fill_rect(Rect2i(0, 0, w, 1), Color(0, 0, 0, 0))
	img.fill_rect(Rect2i(0, h - 1, w, 1), Color(0, 0, 0, 0))
	return img


static func _disc(img: Image, c: Vector2, r: float, col: Color) -> void:
	var w := img.get_width()
	for y in range(maxi(0, floori(c.y - r - 1)), mini(img.get_height(), ceili(c.y + r + 1))):
		for x in range(floori(c.x - r - 1), ceili(c.x + r + 1)):
			var a := clampf(r + 0.5 - Vector2(x + 0.5, y + 0.5).distance_to(c), 0.0, 1.0)
			if a <= 0.0:
				continue
			var px := posmod(x, w)  # the tile repeats: what runs off one end comes in at the other
			var under := img.get_pixel(px, y)
			img.set_pixel(px, y, under.lerp(col, a) if col.a > 0.0 else Color(under, under.a * (1.0 - a)))


## A white line from a to b, `r` px either side of its middle (discs along it).
static func _line(img: Image, a: Vector2, b: Vector2, r: float) -> void:
	var n := maxi(1, ceili(a.distance_to(b) / maxf(r * 0.5, 0.5)))
	for i in n + 1:
		_disc(img, a.lerp(b, float(i) / n), r, Color.WHITE)


static func _round_rect(img: Image, r: Rect2, col: Color) -> void:
	for y in range(int(r.position.y), int(r.end.y)):
		for x in range(int(r.position.x), int(r.end.x)):
			var corner := (x == int(r.position.x) or x == int(r.end.x) - 1) and (y == int(r.position.y) or y == int(r.end.y) - 1)
			if not corner:
				img.set_pixel(x, y, col)
