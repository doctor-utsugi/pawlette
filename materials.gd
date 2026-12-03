class_name Materials
extends RefCounted

## CSP's material library, as far as pictures go: images the user keeps to
## drop onto a page again (a background, a prop, a logo) and patterns that
## tile over a selection or the page (brick, hatching, dots). Each is a PNG
## under user://materials/<category>/; a few patterns come built in, drawn
## here rather than shipped, and those cannot be deleted.

const DIR := "user://materials"
const CATEGORIES := ["images", "patterns", "templates", "3d", "brushes", "sets"]  # "templates": layers kept with their structure (.dgtemplate); "3d": a pose layer's objects and figures (.scene); "brushes": sub tools (.dgbrush); "sets": colour and gradient sets (.dgcolors, .dggradient)
const EXTENSIONS := {"templates": ["dgtemplate"], "3d": ["scene"], "brushes": ["dgbrush"], "sets": ["dgcolors", "dggradient"]}
const BUILTIN := ["Dots", "Fine dots", "Lines", "Cross-hatch", "Bricks", "Checks"]
const THUMB := 96
## CSP's framing templates, built in: each a page's panels as rectangles [x, y, w, h] (or, with
## eight numbers, a quad's corners) inside the page's margins, from 0 to 1.
const FRAME_LAYOUTS := {
	"Panels: one": [[0, 0, 1, 1]],
	"Panels: two tiers": [[0, 0, 1, 0.5], [0, 0.5, 1, 0.5]],
	"Panels: three tiers": [[0, 0, 1, 0.333], [0, 0.333, 1, 0.334], [0, 0.667, 1, 0.333]],
	"Panels: four-panel strip": [[0.2, 0, 0.6, 0.25], [0.2, 0.25, 0.6, 0.25], [0.2, 0.5, 0.6, 0.25], [0.2, 0.75, 0.6, 0.25]],
	"Panels: grid 2 x 3": [[0, 0, 0.5, 0.333], [0.5, 0, 0.5, 0.333], [0, 0.333, 0.5, 0.334], [0.5, 0.333, 0.5, 0.334], [0, 0.667, 0.5, 0.333], [0.5, 0.667, 0.5, 0.333]],
	"Panels: grid 3 x 3": [[0, 0, 0.333, 0.333], [0.333, 0, 0.334, 0.333], [0.667, 0, 0.333, 0.333], [0, 0.333, 0.333, 0.334], [0.333, 0.333, 0.334, 0.334], [0.667, 0.333, 0.333, 0.334], [0, 0.667, 0.333, 0.333], [0.333, 0.667, 0.334, 0.333], [0.667, 0.667, 0.333, 0.333]],
	"Panels: splash and strip": [[0, 0, 1, 0.65], [0, 0.65, 0.333, 0.35], [0.333, 0.65, 0.334, 0.35], [0.667, 0.65, 0.333, 0.35]],
	"Panels: manga five": [[0, 0, 0.6, 0.3], [0.6, 0, 0.4, 0.3], [0, 0.3, 1, 0.35], [0, 0.65, 0.4, 0.35], [0.4, 0.65, 0.6, 0.35]],
	"Panels: slanted three": [[0, 0, 1, 0, 1, 0.28, 0, 0.38], [0, 0.38, 1, 0.28, 1, 0.62, 0, 0.72], [0, 0.72, 1, 0.62, 1, 1, 0, 1]],
}

static var _thumbs := {}  # path (or builtin:name) -> [modified time, texture]
const META := DIR + "/meta.json"
const PASTE_MODES := ["adjust", "cover", "fit", "as_is"]  # CSP's scale up/down: adjust after pasting, expand in full, fit, as it is
static var _meta := {}  # key -> what the library knows of a material besides its file (see info)
static var _meta_read := false


## How a material is known in meta.json: its path, or builtin:<name>.
static func key(entry: Dictionary) -> String:
	return entry["path"] if entry["path"] != "" else "builtin:" + String(entry["name"])


## CSP's material properties and the palette's bookkeeping: user tags, favourite, when added, how
## often used, and for pictures how they paste (sizing, tiling, toning).
static func info(entry: Dictionary) -> Dictionary:
	_read_meta()
	var d: Dictionary = {"tags": [], "fav": false, "added": 0, "uses": 0, "paste": "adjust", "tile": false, "tone": false}
	d.merge(_meta.get(key(entry), {}).duplicate(true), true)
	if int(d["added"]) == 0 and entry["path"] != "":
		d["added"] = FileAccess.get_modified_time(entry["path"])
	return d


static func set_info(entry: Dictionary, d: Dictionary) -> void:
	_read_meta()
	_meta[key(entry)] = d
	_write_meta()


static func count_use(entry: Dictionary) -> void:
	var d := info(entry)
	d["uses"] = int(d["uses"]) + 1
	set_info(entry, d)


## Every user tag on any material, sorted.
static func all_tags() -> Array:
	_read_meta()
	var seen := {}
	for d: Dictionary in _meta.values():
		for t in d.get("tags", []):
			seen[t] = true
	var out := seen.keys()
	out.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	return out


## CSP's default tags: the kind of material, for the tag row beside the user's own.
static func kind_tag(path: String) -> String:
	return {"scene": "3D", "dgbrush": "Brush", "dgtemplate": "Template", "dgcolors": "Colour set", "dggradient": "Gradient set"}.get(path.get_extension(), "Image")


static func _read_meta() -> void:
	if _meta_read:
		return
	_meta_read = true
	if FileAccess.file_exists(META):
		var got: Variant = JSON.parse_string(FileAccess.get_file_as_string(META))
		_meta = got if got is Dictionary else {}


static func _write_meta() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	var f := FileAccess.open(META, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_meta, "\t"))


## A material renamed (made unique beside the others) or moved to another category or folder: its
## file, picture and properties go along. Returns the entry as it is now ({} if it could not).
static func relocate(entry: Dictionary, to_folder: String, title: String) -> Dictionary:
	if entry["path"] == "":
		return {}
	var ext: String = entry["path"].get_extension()
	var dir := DIR.path_join(to_folder)
	DirAccess.make_dir_recursive_absolute(dir)
	var base := title.strip_edges().validate_filename()
	if base == "":
		base = "Material"
	var path := dir.path_join(base + "." + ext)
	var n := 2
	while FileAccess.file_exists(path) and path != entry["path"]:
		path = dir.path_join("%s %d.%s" % [base, n, ext])
		n += 1
	if path == entry["path"]:
		return entry
	if DirAccess.rename_absolute(entry["path"], path) != OK:
		return {}
	var old_thumb := thumb_path(entry["path"])
	if FileAccess.file_exists(old_thumb):
		DirAccess.rename_absolute(old_thumb, thumb_path(path))
	_thumbs.erase(entry["path"])
	_read_meta()
	if _meta.has(entry["path"]):
		_meta[path] = _meta[entry["path"]]
		_meta.erase(entry["path"])
		_write_meta()
	return {"name": path.get_file().get_basename(), "path": path}


## The folder (category or the user's own) a kept material is in.
static func folder_of(entry: Dictionary) -> String:
	return String(entry["path"]).get_base_dir().get_file()


## The user's own folders of materials beside Images and Patterns (CSP's
## material palette lets the user sort them so): each a directory under
## DIR, its materials used as images are.
static func folders() -> Array[String]:
	var out: Array[String] = []
	if DirAccess.dir_exists_absolute(DIR):
		for d in DirAccess.get_directories_at(DIR):
			if d not in CATEGORIES and not d.begins_with("."):
				out.append(d)
	out.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	return out


## A new folder by that name (made unique); returns it, or "" if it cannot.
static func make_folder(title: String) -> String:
	var base := title.strip_edges().validate_filename()
	if base == "" or base in CATEGORIES:
		base = "Folder"
	var name := base
	var n := 2
	while DirAccess.dir_exists_absolute(DIR.path_join(name)):
		name = "%s %d" % [base, n]
		n += 1
	return name if DirAccess.make_dir_recursive_absolute(DIR.path_join(name)) == OK else ""


## The category's materials, built-in patterns first, then the user's by name:
## each {"name", "path"} ("" path for a built-in one).
static func list(category: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if category == "patterns":
		for name: String in BUILTIN:
			out.append({"name": name, "path": ""})
	if category == "templates":
		for name: String in FRAME_LAYOUTS:
			out.append({"name": name, "path": ""})
	var dir := DIR.path_join(category)
	var files := Array(DirAccess.get_files_at(dir)) if DirAccess.dir_exists_absolute(dir) else []
	files.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	for f: String in files:
		if f.get_extension().to_lower() in EXTENSIONS.get(category, ["png"]):
			out.append({"name": f.get_basename(), "path": dir.path_join(f)})
	return out


## A pose layer's objects and figures kept as a 3D material, with its
## picture for the library; returns its path, or "" if it could not be written.
static func save_scene(scene: Dictionary, picture: Image, title: String) -> String:
	var dir := DIR.path_join("3d")
	DirAccess.make_dir_recursive_absolute(dir)
	var base := title.strip_edges().validate_filename()
	if base == "":
		base = "Scene"
	var path := dir.path_join(base + ".scene")
	var n := 2
	while FileAccess.file_exists(path):
		path = dir.path_join("%s %d.scene" % [base, n])
		n += 1
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string(var_to_str(scene))  # var_to_str: Vector3 and Quaternion come back as themselves
	f.close()
	make_thumbnail(picture, "images").save_png(thumb_path(path))
	return path


## Any material kept as data (a template's layers, a set) with its picture; its path, or "".
static func save_data(category: String, ext: String, data: Variant, picture: Image, title: String) -> String:
	var dir := DIR.path_join(category)
	DirAccess.make_dir_recursive_absolute(dir)
	var base := title.strip_edges().validate_filename()
	if base == "":
		base = "Material"
	var path := dir.path_join(base + "." + ext)
	var n := 2
	while FileAccess.file_exists(path):
		path = dir.path_join("%s %d.%s" % [base, n, ext])
		n += 1
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_buffer(var_to_bytes(data))
	f.close()
	if picture:
		make_thumbnail(picture, "images").save_png(thumb_path(path))
	return path


static func data(entry: Dictionary) -> Variant:
	return bytes_to_var(FileAccess.get_file_as_bytes(entry["path"])) if FileAccess.file_exists(entry["path"]) else null


static func scene(entry: Dictionary) -> Dictionary:
	var f := FileAccess.open(entry["path"], FileAccess.READ)
	if f == null:
		return {}
	var got: Variant = str_to_var(f.get_as_text())
	return got if got is Dictionary else {}


static func image(entry: Dictionary) -> Image:
	if entry["path"] == "" and FRAME_LAYOUTS.has(entry["name"]):
		return _layout_picture(entry["name"])
	if entry["path"] == "":
		return pattern(entry["name"])
	if entry["path"].get_extension() != "png":  # a 3D, template or set material: its picture stands for it
		return Image.load_from_file(thumb_path(entry["path"]))
	var img := Image.load_from_file(entry["path"])
	if img:
		img.convert(Image.FORMAT_RGBA8)
	return img


## Kept as a PNG under the category, named after `title` (made unique);
## returns its path, or "" if it could not be written.
static func save(img: Image, category: String, title: String) -> String:
	var dir := DIR.path_join(category)
	DirAccess.make_dir_recursive_absolute(dir)
	var base := title.strip_edges().validate_filename()
	if base == "":
		base = "Material"
	var path := dir.path_join(base + ".png")
	var n := 2
	while FileAccess.file_exists(path):
		path = dir.path_join("%s %d.png" % [base, n])
		n += 1
	if img.save_png(path) != OK:
		return ""
	make_thumbnail(img, "images" if category != "patterns" else "patterns").save_png(thumb_path(path))
	return path


static func remove(entry: Dictionary) -> bool:
	if entry["path"] == "":
		return false  # built in
	_thumbs.erase(entry["path"])
	DirAccess.remove_absolute(thumb_path(entry["path"]))
	_read_meta()
	if _meta.erase(entry["path"]):
		_write_meta()
	return DirAccess.remove_absolute(entry["path"]) == OK


## Where a material's small picture is kept: beside it, in .thumbs.
static func thumb_path(path: String) -> String:
	var dir := path.get_base_dir().path_join(".thumbs")
	DirAccess.make_dir_recursive_absolute(dir)
	return dir.path_join(path.get_file() + (".png" if path.get_extension() != "png" else ""))


## Its small picture for the library's grid, if it can be had without
## decoding the material itself: built-in ones are drawn (they are tiny),
## kept ones read from .thumbs. Null means it has to be made (make_thumbnail,
## off the main thread: a page-sized PNG takes a third of a second to read
## on the tablet) and handed back through set_thumbnail.
static func thumbnail(entry: Dictionary, category: String) -> Texture2D:
	var key: String = entry["path"] if entry["path"] != "" else "builtin:" + entry["name"]
	var stamp := FileAccess.get_modified_time(entry["path"]) if entry["path"] != "" else 0
	if _thumbs.has(key) and _thumbs[key][0] == stamp:
		return _thumbs[key][1]
	var small: Image = null
	if entry["path"] == "":
		small = make_thumbnail(image(entry), category)
	else:
		var tp := thumb_path(entry["path"])
		if FileAccess.file_exists(tp) and FileAccess.get_modified_time(tp) >= stamp:
			small = Image.load_from_file(tp)
	if small == null or small.is_empty():
		return null
	return set_thumbnail(entry, small)


static func set_thumbnail(entry: Dictionary, small: Image) -> Texture2D:
	var key: String = entry["path"] if entry["path"] != "" else "builtin:" + entry["name"]
	var stamp := FileAccess.get_modified_time(entry["path"]) if entry["path"] != "" else 0
	var tex := ImageTexture.create_from_image(small)
	_thumbs[key] = [stamp, tex]
	return tex


## For any thread: the material read and drawn small, on light paper so a
## black pattern on clear shows; patterns tiled so their repeat reads. Kept
## ones are written to .thumbs for next time.
static func thumbnail_image(entry: Dictionary, category: String) -> Image:
	var img := image(entry)
	if img == null or img.is_empty():
		return null
	var small := make_thumbnail(img, category)
	if entry["path"] != "":
		small.save_png(thumb_path(entry["path"]))
	return small


static func make_thumbnail(img: Image, category: String) -> Image:
	var out := Image.create(THUMB, THUMB, false, Image.FORMAT_RGBA8)
	out.fill(Color(0.96, 0.95, 0.92))
	if category == "patterns":
		var tile := tiled(img, Vector2i(THUMB, THUMB) * 2)
		tile.resize(THUMB, THUMB, Image.INTERPOLATE_BILINEAR)
		out.blend_rect(tile, Rect2i(Vector2i.ZERO, tile.get_size()), Vector2i.ZERO)
	else:
		var k := float(THUMB) / maxi(img.get_width(), img.get_height())
		var small := img.duplicate() as Image
		# Halving first keeps a page-sized picture from costing a full Lanczos pass.
		while small.get_width() > THUMB * 4 and small.get_height() > THUMB * 4:
			small.shrink_x2()
		small.resize(maxi(1, roundi(img.get_width() * k)), maxi(1, roundi(img.get_height() * k)), Image.INTERPOLATE_LANCZOS)
		out.blend_rect(small, Rect2i(Vector2i.ZERO, small.get_size()), (Vector2i(THUMB, THUMB) - small.get_size()) / 2)
	return out


## `tile` repeated over an image of `size`, from its top-left corner.
static func tiled(tile: Image, size: Vector2i) -> Image:
	var out := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var w := tile.get_width()
	var h := tile.get_height()
	for y in range(0, size.y, h):
		for x in range(0, size.x, w):
			out.blit_rect(tile, Rect2i(0, 0, mini(w, size.x - x), mini(h, size.y - y)), Vector2i(x, y))
	return out


## A built-in pattern's tile: black on clear, sized for a 300 dpi page.
static func pattern(name: String) -> Image:
	var ink := Color.BLACK
	var img: Image
	match name:
		"Dots", "Fine dots":
			var step := 24 if name == "Dots" else 12
			var r := 5.0 if name == "Dots" else 2.2
			img = Image.create(step, step, false, Image.FORMAT_RGBA8)
			# Two dots to a tile, the second in the gap: a halftone's diagonal grid.
			for c: Vector2 in [Vector2(step, step) * 0.25, Vector2(step, step) * 0.75]:
				_disc(img, c, r, ink)
		"Lines":
			img = Image.create(16, 16, false, Image.FORMAT_RGBA8)
			for i in 16:
				for t in 3:
					img.set_pixel(i, (16 - i + t) % 16, ink)
		"Cross-hatch":
			img = Image.create(20, 20, false, Image.FORMAT_RGBA8)
			for i in 20:
				for t in 2:
					img.set_pixel(i, (i + t) % 20, ink)
					img.set_pixel(i, (20 - i + t) % 20, ink)
		"Bricks":
			img = Image.create(64, 32, false, Image.FORMAT_RGBA8)
			img.fill_rect(Rect2i(0, 0, 64, 3), ink)
			img.fill_rect(Rect2i(0, 16, 64, 3), ink)
			img.fill_rect(Rect2i(0, 0, 3, 16), ink)
			img.fill_rect(Rect2i(32, 16, 3, 16), ink)
		_:  # Checks
			img = Image.create(32, 32, false, Image.FORMAT_RGBA8)
			img.fill_rect(Rect2i(0, 0, 16, 16), ink)
			img.fill_rect(Rect2i(16, 16, 16, 16), ink)
	return img


static func _disc(img: Image, c: Vector2, r: float, ink: Color) -> void:
	var w := img.get_width()
	var h := img.get_height()
	for y in range(floori(c.y - r - 1), ceili(c.y + r + 1)):
		for x in range(floori(c.x - r - 1), ceili(c.x + r + 1)):
			# Coverage from the distance to the edge: a smooth rim at this size.
			var a := clampf(r + 0.5 - Vector2(x + 0.5, y + 0.5).distance_to(c), 0.0, 1.0)
			if a > 0.0:
				img.set_pixel(posmod(x, w), posmod(y, h), Color(ink, a))


## A framing template's panels as polygons on a page of `size`, inside `margin`, `gutter` apart.
static func layout_panels(name: String, size: Vector2, margin: Vector2, gutter: float) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var box := Rect2(margin, size - margin * 2.0)
	var half := gutter * 0.5
	for p: Array in FRAME_LAYOUTS.get(name, []):
		var corners: Array[Vector2] = []
		if p.size() == 4:
			corners = [Vector2(p[0], p[1]), Vector2(p[0] + p[2], p[1]), Vector2(p[0] + p[2], p[1] + p[3]), Vector2(p[0], p[1] + p[3])]
		else:
			corners = [Vector2(p[0], p[1]), Vector2(p[2], p[3]), Vector2(p[4], p[5]), Vector2(p[6], p[7])]
		var poly := PackedVector2Array()
		var mid := Vector2.ZERO
		for c in corners:
			mid += c * 0.25
		for c in corners:
			var at := box.position + c * box.size
			# Edges inside the page step back half a gutter; the page's own margin stays where it is.
			var inward := Vector2(0.0 if c.x <= 0.001 or c.x >= 0.999 else signf(mid.x - c.x),
					0.0 if c.y <= 0.001 or c.y >= 0.999 else signf(mid.y - c.y))
			poly.append(at + inward * half)
		out.append(poly)
	return out


static func _layout_picture(name: String) -> Image:
	var img := Image.create(150, 212, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	for poly in layout_panels(name, Vector2(150, 212), Vector2(10, 12), 6.0):
		var box := Rect2(poly[0], Vector2.ZERO)
		for q in poly:
			box = box.expand(q)
		for y in range(int(box.position.y), int(box.end.y)):
			for x in range(int(box.position.x), int(box.end.x)):
				var inside := Geometry2D.is_point_in_polygon(Vector2(x, y) + Vector2(0.5, 0.5), poly)
				if not inside:
					continue
				var edge := false
				for k in [Vector2(-2, 0), Vector2(2, 0), Vector2(0, -2), Vector2(0, 2)]:
					if not Geometry2D.is_point_in_polygon(Vector2(x, y) + Vector2(0.5, 0.5) + k, poly):
						edge = true
				img.set_pixel(x, y, Color(0.1, 0.1, 0.12) if edge else Color(0.97, 0.97, 0.97))
	return img


## CSP 5.1's edit user tags: a tag renamed on every material that has it, or with "" taken off them.
static func rename_tag(old: String, to: String) -> int:
	_read_meta()
	var n := 0
	for k: String in _meta:
		var tags: Array = _meta[k].get("tags", [])
		if old in tags:
			tags.erase(old)
			if to != "" and to not in tags:
				tags.append(to)
			_meta[k]["tags"] = tags
			n += 1
	_write_meta()
	return n


## A folder of the user's own renamed (its materials' properties follow), or "" if it cannot be.
static func rename_folder(old: String, title: String) -> String:
	var name := title.strip_edges().validate_filename()
	if name == "" or name in CATEGORIES or DirAccess.dir_exists_absolute(DIR.path_join(name)):
		return ""
	if DirAccess.rename_absolute(DIR.path_join(old), DIR.path_join(name)) != OK:
		return ""
	_read_meta()
	var from := DIR.path_join(old) + "/"
	for k: String in _meta.keys():
		if k.begins_with(from):
			_meta[DIR.path_join(name) + "/" + k.substr(from.length())] = _meta[k]
			_meta.erase(k)
	_write_meta()
	_thumbs.clear()
	return name


## A folder of the user's own deleted with every material in it (CSP asks first, and so does the app).
static func delete_folder(name: String) -> void:
	for e in list(name):
		remove(e)
	var thumbs := DIR.path_join(name).path_join(".thumbs")
	for f in DirAccess.get_files_at(thumbs) if DirAccess.dir_exists_absolute(thumbs) else PackedStringArray():
		DirAccess.remove_absolute(thumbs.path_join(f))
	DirAccess.remove_absolute(thumbs)
	DirAccess.remove_absolute(DIR.path_join(name))


## The material's picture in the library replaced by another (CSP's thumbnail from a file).
static func set_picture(entry: Dictionary, img: Image) -> void:
	make_thumbnail(img, "images").save_png(thumb_path(entry["path"]))
	_thumbs.erase(entry["path"])
