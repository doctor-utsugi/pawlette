class_name Moodboard
extends RefCounted

## A moodboard: pictures, notes, palettes and snapshots of the drawing laid out on a board, kept in
## a .moo file of its own that drawings link to (never inside the .paw). The file is a zip:
## mimetype, board.json (the items, back to front, and the view), images/ (each picture's bytes as
## imported, named by their hash so a picture is kept once) and thumbnail.png.

const EXT := "moo"
const MIME := "application/x-pawlette-moodboard"
const FORMAT := "pawlette-moodboard"
const VERSION := 1
const SHOWN_MAX := 2048  # a picture's longest side on screen; the file keeps it whole
const GAP := 8.0  # between things placed side by side, in board units
const ROW_MIN := 1400.0  # the narrowest row a board fills before starting the next: four pictures or so
const SHAPE := 2.6  # the row width from the area: rows leave gaps, so the tidied group ends about as wide as a screen
const THUMB := 512
const NOTE_TINTS := ["#fff2a8", "#ffd6e0", "#d4f0dc", "#d6e6ff", "#ead9ff", "#ffe2c4"]

var id := ""
var title := ""
var path := ""
var items: Array = []  # [{"id", "kind": "picture"|"note"|"palette"|"snapshot", "x", "y", "w", "h", ...}]
var view := {}  # {"zoom", "x", "y"}: where the board was looked at last
var images := {}  # "images/<hash>.<ext>" -> PackedByteArray
var _shown := {}  # the same keys -> Image, decoded once and capped at SHOWN_MAX


static func is_board(name: String) -> bool:
	return name.get_extension().to_lower() == EXT


static func new_id() -> String:
	var b := Crypto.new().generate_random_bytes(16)
	return b.hex_encode()


func _init() -> void:
	id = new_id()


## The board in the file at `p`, or null when it cannot be read.
static func read(p: String) -> Moodboard:
	var zip := ZIPReader.new()
	if zip.open(p) != OK:
		return null
	var data: Variant = JSON.parse_string(zip.read_file("board.json").get_string_from_utf8())
	if not data is Dictionary or data.get("format", "") != FORMAT:
		zip.close()
		return null
	var mb := Moodboard.new()
	mb.path = p
	mb.id = str(data.get("id", mb.id))
	mb.title = str(data.get("title", p.get_file().get_basename()))
	mb.view = data.get("view", {})
	for it: Variant in data.get("items", []):
		if it is Dictionary:
			mb.items.append(it)
	for f: String in zip.get_files():
		if f.begins_with("images/") and not f.ends_with("/"):
			mb.images[f] = zip.read_file(f)
	zip.close()
	return mb


## The id in the board at `p` without reading its pictures, or "" when it is no board.
static func read_id(p: String) -> String:
	var zip := ZIPReader.new()
	if zip.open(p) != OK:
		return ""
	var data: Variant = JSON.parse_string(zip.read_file("board.json").get_string_from_utf8())
	zip.close()
	return str(data.get("id", "")) if data is Dictionary and data.get("format", "") == FORMAT else ""


## The board's contents as they are now, for a save on another thread.
func packed() -> Dictionary:
	return {"id": id, "title": title, "items": items.duplicate(true), "view": view.duplicate(), "images": images.duplicate(), "thumb": thumbnail()}


## Writes a packed() board to `p` through a .tmp file, so a failed save leaves the old one whole.
static func write(p: String, pack: Dictionary) -> Error:
	var tmp := p + ".tmp"
	var zip := ZIPPacker.new()
	var err := zip.open(tmp)
	if err != OK:
		return err
	zip.compression_level = ZIPPacker.COMPRESSION_FAST
	var used := {}
	for it: Dictionary in pack["items"]:
		if it.has("file"):
			used[it["file"]] = true
	var doc := {"format": FORMAT, "version": VERSION, "id": pack["id"], "title": pack["title"], "items": pack["items"], "view": pack["view"]}
	var parts := [["mimetype", MIME.to_ascii_buffer()], ["board.json", JSON.stringify(doc, "\t").to_utf8_buffer()]]
	var thumb: Image = pack["thumb"]
	if thumb:
		parts.append(["thumbnail.png", thumb.save_png_to_buffer()])
	for key: String in pack["images"]:
		if used.has(key):
			parts.append([key, pack["images"][key]])
	for part: Array in parts:
		zip.start_file(part[0])
		zip.write_file(part[1])
		zip.close_file()
	zip.close()
	DirAccess.remove_absolute(p)
	return DirAccess.rename_absolute(tmp, p)


## Keeps a picture's bytes (PNG, JPEG or WebP) and returns their key, or "" for bytes that are no picture.
func add_bytes(bytes: PackedByteArray) -> String:
	var ext := _kind_of(bytes)
	if ext == "":
		return ""
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA1)
	h.update(bytes)
	var key := "images/%s.%s" % [h.finish().hex_encode(), ext]
	images[key] = bytes
	return key


## Keeps a picture that has no file (pasted, a snapshot) as PNG.
func add_image(img: Image) -> String:
	var copy := img.duplicate() as Image
	copy.convert(Image.FORMAT_RGBA8)
	var key := add_bytes(copy.save_png_to_buffer())
	if key != "":
		_shown[key] = _capped(copy)
	return key


static func _kind_of(b: PackedByteArray) -> String:
	if b.size() >= 8 and b[0] == 0x89 and b[1] == 0x50 and b[2] == 0x4E and b[3] == 0x47:
		return "png"
	if b.size() >= 3 and b[0] == 0xFF and b[1] == 0xD8 and b[2] == 0xFF:
		return "jpg"
	if b.size() >= 12 and b.slice(0, 4).get_string_from_ascii() == "RIFF" and b.slice(8, 12).get_string_from_ascii() == "WEBP":
		return "webp"
	return ""


## The picture under `key` as shown on the board, or null.
func shown(key: String) -> Image:
	if _shown.has(key):
		return _shown[key]
	var b: PackedByteArray = images.get(key, PackedByteArray())
	var img := Image.new()
	var err := ERR_FILE_UNRECOGNIZED
	match key.get_extension():
		"png": err = img.load_png_from_buffer(b)
		"jpg": err = img.load_jpg_from_buffer(b)
		"webp": err = img.load_webp_from_buffer(b)
	if err != OK or img.is_empty():
		return null
	img.convert(Image.FORMAT_RGBA8)
	img = _capped(img)
	_shown[key] = img
	return img


static func _capped(img: Image) -> Image:
	var side := maxi(img.get_width(), img.get_height())
	if side <= SHOWN_MAX:
		return img
	var k := float(SHOWN_MAX) / side
	var copy := img.duplicate() as Image
	copy.resize(maxi(1, roundi(img.get_width() * k)), maxi(1, roundi(img.get_height() * k)), Image.INTERPOLATE_LANCZOS)
	return copy


func item(item_id: String) -> Dictionary:
	for it: Dictionary in items:
		if it["id"] == item_id:
			return it
	return {}


## A new item of `kind`, `w` by `h`, at the first free spot touching what is already there.
func add_item(kind: String, w: float, h: float, more := {}) -> Dictionary:
	var at := place(w, h, items)
	var it := {"id": new_id().left(12), "kind": kind, "x": at.x, "y": at.y, "w": w, "h": h}
	it.merge(more)
	items.append(it)
	return it


## What hangs under a thing: a snapshot's time.
static func foot(it: Dictionary) -> float:
	return 28.0 if it.get("kind", "") == "snapshot" else 0.0


func bounds(of: Array = items) -> Rect2:
	var r := Rect2()
	var first := true
	for it: Dictionary in of:
		var b := Rect2(it["x"], it["y"], it["w"], it["h"] + foot(it))
		r = b if first else r.merge(b)
		first = false
	return r


## The first free spot in reading order for a `w` by `h` thing, right of or below one of `among`,
## inside a row as wide as the group (at least ROW_MIN); the board's corner when it is empty.
static func place(w: float, h: float, among: Array, row := ROW_MIN) -> Vector2:
	if among.is_empty():
		return Vector2.ZERO
	var group := Rect2(among[0]["x"], among[0]["y"], among[0]["w"], among[0]["h"])
	for it: Dictionary in among:
		group = group.merge(Rect2(it["x"], it["y"], it["w"], it["h"]))
	var right := group.position.x + maxf(row, group.size.x)
	var spots: Array[Vector2] = []
	for it: Dictionary in among:
		spots.append(Vector2(it["x"] + it["w"] + GAP, it["y"]))
		spots.append(Vector2(it["x"], it["y"] + it["h"] + GAP))
	spots.append(Vector2(group.position.x, group.end.y + GAP))
	spots.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	for s: Vector2 in spots:
		if s.x + w > right + 0.5 and s.x > group.position.x + 0.5:
			continue  # past the row's end (a thing wider than the row still starts one)
		var room := Rect2(s, Vector2(w, h)).grow(GAP * 0.5 - 0.01)
		var free := true
		for it: Dictionary in among:
			if room.intersects(Rect2(it["x"], it["y"], it["w"], it["h"])):
				free = false
				break
		if free:
			return s
	return Vector2(group.position.x, group.end.y + GAP)


## Everything placed again in reading order, packed from the group's corner.
func tidy() -> void:
	if items.is_empty():
		return
	var start := bounds().position
	var order := items.duplicate()
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["y"] < b["y"] or (a["y"] == b["y"] and a["x"] < b["x"]))
	var area := 0.0
	var widest := 0.0
	for it: Dictionary in items:
		area += (it["w"] + GAP) * (it["h"] + foot(it) + GAP)
		widest = maxf(widest, it["w"])
	var row := maxf(widest, sqrt(area * SHAPE))
	# Rows in reading order, each as tall as its tallest thing.
	var x := 0.0
	var y := 0.0
	var tallest := 0.0
	for it: Dictionary in order:
		if x > 0.0 and x + it["w"] > row:
			x = 0.0
			y += tallest + GAP
			tallest = 0.0
		it["x"] = start.x + x
		it["y"] = start.y + y
		x += it["w"] + GAP
		tallest = maxf(tallest, it["h"] + foot(it))


## The `n` main colours of a picture, darkest first (k-means on a small copy).
static func palette_of(img: Image, n := 6) -> PackedColorArray:
	var small := img.duplicate() as Image
	small.convert(Image.FORMAT_RGBA8)
	var k := 64.0 / maxf(1.0, maxf(small.get_width(), small.get_height()))
	if k < 1.0:
		small.resize(maxi(1, roundi(small.get_width() * k)), maxi(1, roundi(small.get_height() * k)), Image.INTERPOLATE_BILINEAR)
	var px: Array[Vector3] = []
	for y in small.get_height():
		for x in small.get_width():
			var c := small.get_pixel(x, y)
			if c.a > 0.5:
				px.append(Vector3(c.r, c.g, c.b))
	var out := PackedColorArray()
	if px.is_empty():
		return out
	var centres: Array[Vector3] = []
	for i in n:
		centres.append(px[int(float(i) / n * px.size())])
	for _round in 12:
		var sums: Array[Vector3] = []
		var counts: Array[int] = []
		for i in n:
			sums.append(Vector3.ZERO)
			counts.append(0)
		for p: Vector3 in px:
			var best := 0
			var best_d := INF
			for i in n:
				var d := p.distance_squared_to(centres[i])
				if d < best_d:
					best_d = d
					best = i
			sums[best] += p
			counts[best] += 1
		for i in n:
			if counts[i] > 0:
				centres[i] = sums[i] / counts[i]
	for c: Vector3 in centres:
		out.append(Color(c.x, c.y, c.z))
	var sorted := Array(out)
	sorted.sort_custom(func(a: Color, b: Color) -> bool: return a.get_luminance() < b.get_luminance())
	return PackedColorArray(sorted)


## The board drawn small: each picture in its place, notes and palettes as their colours.
func thumbnail() -> Image:
	if items.is_empty():
		return null
	var r := bounds().grow(GAP * 2.0)
	var k := float(THUMB) / maxf(r.size.x, r.size.y)
	var size := Vector2i(maxi(1, roundi(r.size.x * k)), maxi(1, roundi(r.size.y * k)))
	var out := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	out.fill(Color("#ebe8e2"))
	for it: Dictionary in items:
		var box := Rect2i(Vector2i(((Vector2(it["x"], it["y"]) - r.position) * k).round()), Vector2i(maxi(1, roundi(it["w"] * k)), maxi(1, roundi(it["h"] * k))))
		match it["kind"]:
			"picture", "snapshot":
				var img := shown(it.get("file", ""))
				if img:
					var copy := img.duplicate() as Image
					copy.resize(box.size.x, box.size.y, Image.INTERPOLATE_BILINEAR)
					out.blend_rect(copy, Rect2i(Vector2i.ZERO, box.size), box.position)
			"note":
				out.fill_rect(box, Color(it.get("tint", NOTE_TINTS[0])))
			"palette":
				var cols: Array = it.get("colours", [])
				for i in cols.size():
					var x0 := box.position.x + box.size.x * i / cols.size()
					var x1 := box.position.x + box.size.x * (i + 1) / cols.size()
					out.fill_rect(Rect2i(x0, box.position.y, maxi(1, x1 - x0), box.size.y), Color(cols[i]))
	return out
