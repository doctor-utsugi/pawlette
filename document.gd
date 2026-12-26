class_name Document
extends RefCounted

## The .dgc file: a zstd-compressed Godot Variant holding the page size and
## each layer's strokes as vector data. Writes go to a temporary file renamed
## over the old one, so a write cut short (the app killed mid-save) leaves the
## previous drawing intact rather than half a file.
##
## Version 1 had a single list of strokes; it loads as one layer. Version 2
## had one page; version 3 holds a list of pages, and either loads as pages.
## Version 4 packs raster patches as zstd-compressed pixels instead of PNG.
##
## The .paw file (.can until 0.4.12, the same inside), Pawlette's own and what new drawings are kept in, holds
## the same drawing in a zip anyone can look inside:
##   mimetype        "application/x-pawlette"
##   manifest.json   what it is, readable: format, version, the app, and
##                   each page's size and layers (title, kind, visible,
##                   opacity, blend); for tools and people, not for loading
##   thumbnail.png   the gallery's picture of it, when there is one
##   document.bin    the drawing whole: the .dgc's Variant (var_to_bytes)
## Which a file is goes by its bytes, not its name (a zip starts "PK").

const EXT := "paw"  # new drawings'; .can (its name until 0.4.12) and .dgc still open

const FORMAT := "pawlette"
const OLD_FORMAT := "digicanva"  # what files saved before the rename carry
const VERSION := 4  # 4: raster patches packed with zstd, not PNG (an older app refuses the file, not drops them)
const CAN_MIME := "application/x-pawlette"
const CAN_VERSION := 1


static var place_roots := PackedStringArray()  # the gallery's added folders (Settings "places")


## When the file's contents last changed: FileAccess.get_modified_time is reset by a move on Android.
static func modified(path: String) -> int:
	var t: int = Formats.mtime(ProjectSettings.globalize_path(path))
	return t if t > 0 else FileAccess.get_modified_time(path)


## Whether `path` is one of the app's own drawings (in its folders too), not a file opened from elsewhere.
static func in_gallery(path: String) -> bool:
	return path.begins_with("user://drawings/")


## Whether `path` is inside one of the folders the user added to the gallery.
static func in_place(path: String) -> bool:
	for root in place_roots:
		if path.begins_with(root.trim_suffix("/") + "/"):
			return true
	return false


## Where a drawing's small picture is kept: beside it in the gallery and in its places (so
## another device syncing the folder sees it too), else in the app's own data, so nothing
## is written next to files opened from elsewhere.
static func thumbnail_of(path: String) -> String:
	return path.get_basename() + ".png" if in_gallery(path) or in_place(path) else "user://thumbs/%08x.png" % path.hash()


## Whether the picture at `path` may be written as a thumbnail: none there yet, or one of ours
## (THUMB_HIGH px high). A PNG of any other height beside a drawing is the user's (an export
## named as the drawing): never overwritten nor deleted with it.
static func is_own_thumbnail(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return true
	var head := f.get_buffer(24)
	if head.size() < 24 or head.slice(1, 4).get_string_from_ascii() != "PNG":
		return false
	head.reverse()  # the height: big-endian bytes 20..23
	return head.decode_u32(0) == THUMB_HIGH


const THUMB_HIGH := 300  # a drawing's thumbnail height


## The page at screen size, for the slideshow: the thumbnail is too small to fill a screen.
static func preview_of(path: String) -> String:
	return OS.get_cache_dir().path_join("previews/%08x.webp" % path.hash())


## The picture a .can carries inside, or null.
static func embedded_thumbnail(path: String) -> Image:
	var zip := ZIPReader.new()
	if zip.open(path) != OK:
		return null
	var img: Image = null
	for name in ["thumbnail.png", "Thumbnails/thumbnail.png"]:  # a .can's, an .ora's
		if zip.file_exists(name):
			img = Image.new()
			if img.load_png_from_buffer(zip.read_file(name)) != OK:
				img = null
			break
	zip.close()
	return img


## A drawing's file by its name: .paw, the .can it was called before, or the older .dgc.
static func is_drawing(name: String) -> bool:
	return name.get_extension().to_lower() in ["paw", "can", "dgc"]


## layers: [{"title": String, "visible": bool, "kind": "vector"|"raster", "strokes": Array[Stroke]}]
## A raster layer's fills are saved as PNG patches. An animated layer also
## has "cels": one list of strokes per frame, or null (held) or a frame's
## number (that frame's cel shown again) (see main.gd's animation).
## extra: page-level things beside the layers (the perspective ruler).
static func save(path: String, page_size: Vector2, layers: Array, extra := {}) -> Error:
	return save_pages(path, [{"page_size": page_size, "layers": layers, "extra": extra}])


## pages: [{"page_size", "layers", "extra"}], as save() takes for one.
static func save_pages(path: String, pages: Array) -> Error:
	var job: Variant = pack_pages(pages)
	if job is int:
		return job
	return write_packed(path, job)


## The drawing packed into plain data to write (on the main thread: it reads the strokes), or an
## error code. write_packed then writes it, and may do so on another thread.
static var _wrote_packed := false  # this packing put zstd patches in: the file says version 4


static func pack_pages(pages: Array) -> Variant:
	_wrote_packed = false
	var packed := []
	for page in pages:
		if not page is Dictionary or not page.has("page_size") or not page.has("layers"):
			return ERR_INVALID_DATA
		packed.append(_pack_page(page["page_size"], page["layers"], page.get("extra", {})))
		if not packed[-1].has("layers"):  # packing failed part way: the file on disk is kept as it was
			return ERR_INVALID_DATA
	var manifest := {"format": "can", "version": CAN_VERSION, "app": "Pawlette",
			"saved": Time.get_datetime_string_from_system(true), "pages": []}
	for page in pages:
		var listed := []
		for layer in page["layers"]:
			listed.append({"title": layer["title"], "kind": layer.get("kind", "vector"), "visible": layer["visible"],
					"opacity": layer.get("opacity", 1.0), "blend": layer.get("blend", "normal")})
		manifest["pages"].append({"size": [page["page_size"].x, page["page_size"].y], "layers": listed})
	return {"doc": {"format": FORMAT, "version": VERSION if _wrote_packed else 3, "pages": packed}, "manifest": manifest}


## A packed drawing (pack_pages) written to `path`: plain data and files only, so a worker
## thread can do it while drawing goes on.
static func write_packed(path: String, job: Dictionary) -> Error:
	_keep_previous(path)
	var doc: Dictionary = job["doc"]
	if path.get_extension().to_lower() in ["paw", "can"]:
		return _save_can(path, doc, job["manifest"])
	var tmp := path + ".tmp"
	var f := FileAccess.open_compressed(tmp, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return FileAccess.get_open_error()
	f.store_var(doc)
	f.close()
	return DirAccess.rename_absolute(tmp, path)


static func _save_can(path: String, doc: Dictionary, manifest: Dictionary) -> Error:
	var tmp := path + ".tmp"
	var zip := ZIPPacker.new()
	var err := zip.open(tmp)
	if err != OK:
		return err
	zip.compression_level = ZIPPacker.COMPRESSION_FAST  # the pixels in it are compressed already
	var parts := [["mimetype", CAN_MIME.to_ascii_buffer()], ["manifest.json", JSON.stringify(manifest, "\t").to_utf8_buffer()]]
	var thumb := thumbnail_of(path.trim_suffix(".tmp"))
	if FileAccess.file_exists(thumb) and is_own_thumbnail(thumb):
		parts.append(["thumbnail.png", FileAccess.get_file_as_bytes(thumb)])
	parts.append(["document.bin", var_to_bytes(doc)])
	for part in parts:
		zip.start_file(part[0])
		zip.write_file(part[1])
		zip.close_file()
	err = zip.close()
	if err != OK:
		return err
	return DirAccess.rename_absolute(tmp, path)


const PREVIOUS := "user://previous"  # each drawing as it was before its last save


## Where the drawing at `path` is kept as it was before its last save.
static func previous_of(path: String) -> String:
	return PREVIOUS.path_join("%08x.%s" % [path.hash(), path.get_extension()])


## Before a drawing is written over, the file as it is (if it reads) is kept in the app's data:
## a reboot right after a save could leave the new file unreadable, and the old one gone with it.
## Drafts and recovery copies are copies already.
static func _keep_previous(path: String) -> void:
	if path.begins_with("user://unsaved") or path.begins_with("user://recovery") or not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() < 8:
		return
	var head := f.get_buffer(4)
	f = null
	if head.count(0) == 4:  # zeros: nothing worth keeping (and a good copy may be there already)
		return
	DirAccess.make_dir_recursive_absolute(PREVIOUS)
	var keep := previous_of(path)
	if DirAccess.copy_absolute(path, keep + ".tmp") == OK:
		DirAccess.rename_absolute(keep + ".tmp", keep)


## Every raster patch's pixels in `doc` decoded at once on all cores, each Image left beside its
## bytes as "fill_img": a painted drawing holds a thousand or more, and one after another on
## the main thread they were most of a second on a desktop, seconds on a tablet.
static func _decode_pictures(doc: Variant) -> void:
	var found: Array[Dictionary] = []
	_find_pictures(doc, found)
	if found.size() < 4:
		return
	var task := WorkerThreadPool.add_group_task(func(k: int) -> void:
		var img := _picture(found[k])
		if img:
			found[k]["fill_img"] = img, found.size())
	WorkerThreadPool.wait_for_group_task_completion(task)


## A raster patch's pixels from its file entry: packed (version 4 on) or PNG; null if damaged.
static func _picture(d: Dictionary) -> Image:
	if d.has("fill_zst"):
		return Fill.unpack(d["fill_zst"], d["fill_size"])
	var img := Image.new()
	return img if img.load_png_from_buffer(d["fill_png"]) == OK else null


static func _find_pictures(v: Variant, found: Array[Dictionary]) -> void:
	if v is Dictionary:
		if v.has("fill_png") or v.has("fill_zst"):
			found.append(v)
			return
		for k in v:
			var x: Variant = v[k]
			if x is Dictionary or x is Array:
				_find_pictures(x, found)
	elif v is Array:
		for x in v:
			if x is Dictionary or x is Array:
				_find_pictures(x, found)


## A .can file's drawing, as the .dgc's Variant, or null.
static func _read_can(path: String) -> Variant:
	var zip := ZIPReader.new()
	if zip.open(path) != OK:
		return null
	var doc: Variant = null
	if zip.file_exists("document.bin"):
		doc = bytes_to_var(zip.read_file("document.bin"))
	zip.close()
	return doc


## Whether `path` looks like a drawing, from its header alone (opening it reads it once, later).
static func looks_like(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() < 4:
		return false
	var magic := f.get_buffer(4).get_string_from_ascii()
	f.close()
	if magic == "GCPF":  # Godot's compressed file: the old single-file drawing
		return true
	if not magic.begins_with("PK"):
		return false
	var zip := ZIPReader.new()
	if zip.open(path) != OK:
		return false
	var ok := zip.file_exists("document.bin")
	zip.close()
	return ok


## The .can's manifest (see above), or {}: what is in it without loading it.
static func manifest(path: String) -> Dictionary:
	var zip := ZIPReader.new()
	if zip.open(path) != OK or not zip.file_exists("manifest.json"):
		return {}
	var got: Variant = JSON.parse_string(zip.read_file("manifest.json").get_string_from_utf8())
	zip.close()
	return got if got is Dictionary else {}


static func _pack_page(page_size: Vector2, layers: Array, extra: Dictionary) -> Dictionary:
	var out := []
	for layer in layers:
		var mask := []
		for s in (layer["mask"] if layer.get("mask") != null else []):  # a page never shown keeps "mask": null
			mask.append({"points": s.points, "pressures": s.pressures, "width": s.width, "color": s.color,
					"min_size": s.min_size, "gamma": s.gamma, "curve": s.curve, "erase": s.erase,
					"hardness": s.hardness, "flow": s.flow, "spacing": s.spacing, "pressure_flow": s.pressure_flow})
		var cels := []
		for cel in layer.get("cels", []):
			cels.append(null if cel == null else cel if cel is int else _pack_strokes(cel))  # null: held; an int: frame k's cel shown again
		out.append({"title": layer["title"], "visible": layer["visible"], "kind": layer.get("kind", "vector"), "mask": mask,
				"opacity": layer.get("opacity", 1.0), "blend": layer.get("blend", "normal"), "tone": layer.get("tone", 0),
				"clipped": layer.get("clipped", false), "locked": layer.get("locked", false),
				"tone_pattern": layer.get("tone_pattern", "dots"), "tone_angle": layer.get("tone_angle", 45), "tone_by_opacity": layer.get("tone_by_opacity", false), "tone_offset": layer.get("tone_offset", Vector2.ZERO), "mask_on": layer.get("mask_on", true), "mask_linked": layer.get("mask_linked", true), "cel_names": layer.get("cel_names", {}),
				"adjust": layer.get("adjust", {}), "cels": cels, "strokes": _pack_strokes(layer["strokes"]),
				"alpha_lock": layer.get("alpha_lock", false), "reference": layer.get("reference", false),
				"draft": layer.get("draft", false), "folder": layer.get("folder", -1), "collapsed": layer.get("collapsed", false),
				"tint": layer.get("tint", Color(0, 0, 0, 0)), "border": layer.get("border", 0.0), "watercolor": layer.get("watercolor", 0.0), "watercolor_opts": layer.get("watercolor_opts", {}),
				"border_color": layer.get("border_color", Color.WHITE), "expression": layer.get("expression", "color"),
				"panel": layer.get("panel", -1), "anim_folder": layer.get("anim_folder", false), "group": layer.get("group", false),
				"keys": layer.get("keys", {}), "mask_keys": layer.get("mask_keys", {}), "uid": layer.get("uid", 0), "linked": layer.get("linked", ""),
				"linked_time": layer.get("linked_time", 0)})
	return {"page_size": page_size, "layers": out, "extra": extra}


static func _pack_strokes(list: Array) -> Array:
	var strokes := []
	for s in list:
		if s is PoseItem:
			strokes.append({"pose": s.pose, "born": s.born})
			continue
		if s is Fill:
			var entry := {"origin": s.origin, "replace": s.replace, "erase": s.erase, "born": s.born,
					"kept": s.kept, "place": s.place, "tile": s.tile}
			if s.kept:
				entry["fill_png"] = s.png()
			else:
				var p: Array = s.packed()
				entry["fill_zst"] = p[0]
				entry["fill_size"] = p[1]
				_wrote_packed = true
			strokes.append(entry)
			continue
		if s is Frame:
			strokes.append({"frame": s.polygon, "border": s.border, "born": s.born, "rough": s.rough})
			continue
		if s is TextItem:
			strokes.append({"text": s.text, "points": s.points, "color": s.color, "opacity": s.opacity, "born": s.born,
					"font": s.font_id, "outline": s.outline, "outline_color": s.outline_color, "vertical": s.vertical,
					"line_gap": s.line_gap, "letter_gap": s.letter_gap, "align": s.align, "spans": s.spans, "turn": s.turn, "wrap": s.wrap,
					"squeeze": s.squeeze, "arc": s.arc, "across": s.across, "background": s.background, "mirror": s.mirror, "box_h": s.box_h, "valign": s.valign})
			continue
		if s is Gradient2DItem:
			strokes.append({"gradient": s.points, "color": s.color, "opacity": s.opacity, "born": s.born, "shape": s.shape, "to_clear": s.to_clear, "end_color": s.end_color,
					"stops": s.stops, "repeat": s.repeat, "dither": s.dither, "free_colors": s.free_colors, "perceptual": s.perceptual})
			continue
		if s is Balloon:
			strokes.append({"balloon": s.points, "tips": s.pressures, "line_on": s.line_on, "fill_on": s.fill_on, "tail_width": s.tail_width, "tail_round": s.tail_round, "tone": s.tone,
					"width": s.width, "color": s.color, "opacity": s.opacity, "born": s.born, "free": s.free_outline,
					"shape": s.shape, "bend": s.bend, "fill": s.fill})
			continue
		strokes.append({"points": s.points, "pressures": s.pressures, "width": s.width, "color": s.color,
				"min_size": s.min_size, "gamma": s.gamma, "curve": s.curve,
				"taper_in": s.taper_in, "taper_out": s.taper_out, "erase": s.erase,
				"hardness": s.hardness, "flow": s.flow, "spacing": s.spacing, "even_spacing": s.even_spacing, "grain": s.grain,
				"pressure_flow": s.pressure_flow, "opacity": s.opacity, "watercolor": s.watercolor, "born": s.born,
				"scatter": s.scatter, "density": s.density, "size_jitter": s.size_jitter, "angle_jitter": s.angle_jitter,
				"opacity_jitter": s.opacity_jitter, "hue_jitter": s.hue_jitter, "sat_jitter": s.sat_jitter, "val_jitter": s.val_jitter, "tip": s.tip, "particle": s.particle,
				"tip_follow": s.tip_follow, "ribbon": s.ribbon, "paper": s.paper, "paper_scale": s.paper_scale, "pigment": s.pigment, "dual": s.dual,
				"flow_curve": s.flow_curve, "watercolor_edge": s.watercolor_edge, "watercolor_vivid": s.watercolor_vivid, "antialias": s.antialias, "taper_affects": s.taper_affects, "sub_color": s.sub_color, "sub_mix": s.sub_mix, "brush_blend": s.blend, "texture_pressure": s.texture_pressure, "flat_wash": s.flat_wash, "crisp_wash": s.crisp_wash, "replaces": s.replaces, "mix_lift": s.mix_lift, "sprays": s.sprays, "texture_opts": s.texture_opts, "scatter_curve": s.scatter_curve,
				"density_curve": s.density_curve, "tip_angle": s.tip_angle, "tip_opts": s.tip_opts, "azimuths": s.azimuths, "pins": s.pins, "widths": s.widths, "mixed": s.mixed, "alphas": s.alphas,
				"effect_id": s.effect_id, "effect": s.effect})
		if s.keep_mask:
			strokes[-1]["keep_png"] = s.keep_png()
			strokes[-1]["keep_origin"] = s.keep_origin
	return strokes


## The first page's {"page_size", "layers", "extra"} (as save() takes),
## and "pages": every page in that shape; or {} if the file is missing or
## not a drawing this version can read.
static func load(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var doc: Variant = null
	var probe := FileAccess.open(path, FileAccess.READ)
	var zipped := probe != null and probe.get_length() > 4 and probe.get_buffer(2).get_string_from_ascii() == "PK"
	probe = null
	if zipped:
		doc = _read_can(path)
	else:
		var f := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
		if f == null:
			return {}
		doc = f.get_var()
	if not doc is Dictionary or not doc.get("format") in [FORMAT, OLD_FORMAT] or int(doc.get("version", 0)) > VERSION:
		return {}
	_decode_pictures(doc)
	var pages := []
	for page in (doc["pages"] if doc.has("pages") else [doc]):
		if page is Dictionary and (page.has("layers") or page.has("strokes")):  # a damaged page is left out, the rest kept
			pages.append(_unpack_page(page))
	if pages.is_empty():
		return {}
	var first: Dictionary = pages[0].duplicate()
	first["pages"] = pages
	return first


static func _unpack_page(doc: Dictionary) -> Dictionary:
	var saved: Array = doc["layers"] if doc.has("layers") else [{"title": "Layer 1", "visible": true, "strokes": doc["strokes"]}]
	var layers := []
	for layer in saved:
		var strokes := _unpack_strokes(layer["strokes"])
		var cels := []
		for cel in layer.get("cels", []):
			cels.append(null if cel == null else int(cel) if cel is int or cel is float else _unpack_strokes(cel))
		var mask: Array[Stroke] = []
		for d in layer.get("mask", []):
			var m := Stroke.new()
			m.width = d["width"]
			m.color = d["color"]
			m.min_size = d["min_size"]
			m.gamma = d["gamma"]
			m.curve = d["curve"]
			m.erase = d["erase"]
			m.hardness = d["hardness"]
			m.flow = d["flow"]
			m.spacing = d["spacing"]
			m.pressure_flow = d["pressure_flow"]
			var pts: PackedVector2Array = d["points"]
			var prs: PackedFloat32Array = d["pressures"]
			for i in pts.size():
				m.add_sample(pts[i], prs[i])
			mask.append(m)
		layers.append({"title": layer["title"], "visible": layer["visible"], "kind": layer.get("kind", "vector"),
				"mask": mask if layer.has("mask") and not layer["mask"].is_empty() else null,
				"opacity": layer.get("opacity", 1.0), "blend": layer.get("blend", "normal"), "tone": layer.get("tone", 0),
				"clipped": layer.get("clipped", false), "locked": layer.get("locked", false),
				"tone_pattern": layer.get("tone_pattern", "dots"), "tone_angle": layer.get("tone_angle", 45), "tone_by_opacity": layer.get("tone_by_opacity", false), "tone_offset": layer.get("tone_offset", Vector2.ZERO), "mask_on": layer.get("mask_on", true), "mask_linked": layer.get("mask_linked", true), "cel_names": layer.get("cel_names", {}),
				"adjust": layer.get("adjust", {}), "cels": cels, "strokes": strokes,
				"alpha_lock": layer.get("alpha_lock", false), "reference": layer.get("reference", false),
				"draft": layer.get("draft", false), "folder": layer.get("folder", -1), "collapsed": layer.get("collapsed", false),
				"tint": layer.get("tint", Color(0, 0, 0, 0)), "border": layer.get("border", 0.0), "watercolor": layer.get("watercolor", 0.0), "watercolor_opts": layer.get("watercolor_opts", {}),
				"border_color": layer.get("border_color", Color.WHITE), "expression": layer.get("expression", "color"),
				"panel": layer.get("panel", -1), "anim_folder": layer.get("anim_folder", false), "group": layer.get("group", false),
				"keys": layer.get("keys", {}), "mask_keys": layer.get("mask_keys", {}), "uid": layer.get("uid", 0), "linked": layer.get("linked", ""),
				"linked_time": layer.get("linked_time", 0)})
	return {"page_size": doc["page_size"], "layers": layers, "extra": doc.get("extra", {})}


static func _unpack_strokes(list: Array) -> Array[Stroke]:
	var strokes: Array[Stroke] = []
	for d in list:
		if d.has("pose"):
			strokes.append(PoseItem.make(d["pose"]))
			continue
		if d.has("frame"):
			var fr := Frame.new().setup(d["frame"], d["border"])
			fr.rough = d.get("rough", false)
			strokes.append(fr)
			continue
		if d.has("gradient"):
			var g: Gradient2DItem
			if d.get("shape", "") == "free":
				var at: PackedVector2Array = d["gradient"]
				g = Gradient2DItem.make_free(at[0], d["color"])
				var prs := PackedFloat32Array()
				prs.resize(at.size())
				prs.fill(1.0)
				g._take_samples(at, prs)
				g.free_colors = d.get("free_colors", PackedColorArray())
			else:
				g = Gradient2DItem.make(d["gradient"][0], d["gradient"][1], d["color"], d.get("shape", "linear"),
						null if d.get("to_clear", true) else d.get("end_color", Color.WHITE), d.get("stops", []), d.get("repeat", "none"))
			g.opacity = d.get("opacity", 1.0)
			g.dither = d.get("dither", false)
			g.perceptual = d.get("perceptual", false)
			strokes.append(g)
			continue
		if d.has("text") or d.has("balloon"):
			var item: Stroke = TextItem.new() if d.has("text") else Balloon.new()
			if item is TextItem:
				item.text = d["text"]
				item.font_id = d.get("font", "")
				item.outline = d.get("outline", 0.0)
				item.outline_color = d.get("outline_color", Color.WHITE)
				item.vertical = d.get("vertical", false)
				item.line_gap = d.get("line_gap", TextItem.LINE)
				item.letter_gap = d.get("letter_gap", 0.0)
				item.align = d.get("align", "left")
				item.wrap = float(d.get("wrap", 0.0))
				item.squeeze = float(d.get("squeeze", 1.0))
				item.arc = float(d.get("arc", 0.0))
				item.across = int(d.get("across", 0))
				item.background = d.get("background", Color(0, 0, 0, 0))
				item.mirror = d.get("mirror", Vector2.ONE)
				item.box_h = float(d.get("box_h", 0.0))
				item.valign = d.get("valign", "top")
				item.spans = d.get("spans", [])
				item.turn = d.get("turn", 0.0)
			else:
				item.width = d["width"]
				item.shape = d.get("shape", "ellipse")
				item.bend = d.get("bend", 0.0)
				item.fill = d.get("fill", Balloon.PAPER)
				item.free_outline = d.get("free", PackedVector2Array())
				item.line_on = d.get("line_on", true)
				item.fill_on = d.get("fill_on", true)
				item.tail_width = float(d.get("tail_width", 0.22))
				item.tail_round = d.get("tail_round", false)
				item.tone = float(d.get("tone", 0.0))
			item.color = d["color"]
			item.opacity = d.get("opacity", 1.0)
			var marks: PackedFloat32Array = d.get("tips", PackedFloat32Array())  # which samples are tails of joined balloons
			var at := 0
			for p in (d["points"] if d.has("text") else d["balloon"]):
				item.add_sample(p, marks[at] if at < marks.size() else 1.0)
				at += 1
			strokes.append(item)
			continue
		if d.has("fill_png") or d.has("fill_zst"):
			var img: Image = d["fill_img"] if d.has("fill_img") else _picture(d)
			if img == null:
				continue  # a damaged patch is left out, the rest kept
			var fill := Fill.new()
			if d.get("kept", false):
				fill.setup_kept(img, d.get("place", Transform2D.IDENTITY), d.get("tile", false))
			else:
				fill.setup(img, d["origin"])
			fill.replace = d.get("replace", false)
			fill.erase = d.get("erase", false)
			if d.has("fill_zst"):  # as read: saved again without packing it again
				fill.keep_packed(d["fill_zst"], d["fill_size"])
			elif fill.kept:
				fill.keep_kept_png(d["fill_png"])
			strokes.append(fill)
			continue
		var s := Stroke.new()
		s.width = d["width"]
		s.color = d["color"]
		s.min_size = d.get("min_size", 0.05)  # drawings from before brushes
		s.gamma = d.get("gamma", 1.0)
		s.curve = d.get("curve", "")
		s.taper_in = d.get("taper_in", 0.0)
		s.taper_out = d.get("taper_out", 0.0)
		s.erase = d.get("erase", false)
		s.hardness = d.get("hardness", 1.0)
		s.flow = d.get("flow", 1.0)
		s.spacing = d.get("spacing", 0.3)
		s.even_spacing = d.get("even_spacing", false)
		s.grain = d.get("grain", 0.0)
		s.pressure_flow = d.get("pressure_flow", false)
		s.opacity = d.get("opacity", 1.0)
		s.watercolor = d.get("watercolor", false)
		s.scatter = d.get("scatter", 0.0)
		s.density = d.get("density", 1)
		s.size_jitter = d.get("size_jitter", 0.0)
		s.angle_jitter = d.get("angle_jitter", 0.0)
		s.opacity_jitter = d.get("opacity_jitter", 0.0)
		s.hue_jitter = d.get("hue_jitter", 0.0)
		s.sat_jitter = d.get("sat_jitter", 0.0)
		s.val_jitter = d.get("val_jitter", 0.0)
		s.tip = d.get("tip", "")
		s.particle = d.get("particle", 1.0)
		s.tip_follow = d.get("tip_follow", false)
		s.ribbon = d.get("ribbon", "")
		s.effect_id = d.get("effect_id", 0)
		s.effect = d.get("effect", {})
		s.paper = d.get("paper", "")
		s.paper_scale = d.get("paper_scale", 1.0)
		s.pigment = d.get("pigment", false)
		s.dual = d.get("dual", {}).duplicate()
		s.flow_curve = d.get("flow_curve", "")
		s.watercolor_edge = d.get("watercolor_edge", 0.5)
		s.watercolor_vivid = d.get("watercolor_vivid", false)
		s.antialias = int(d.get("antialias", 2))
		s.taper_affects = int(d.get("taper_affects", 0))
		s.sub_color = d.get("sub_color", Color.WHITE)
		s.sub_mix = float(d.get("sub_mix", 0.0))
		s.blend = d.get("brush_blend", "normal")
		s.texture_pressure = d.get("texture_pressure", false)
		s.flat_wash = d.get("flat_wash", false)
		s.crisp_wash = d.get("crisp_wash", false)
		s.replaces = d.get("replaces", false)
		s.mix_lift = float(d.get("mix_lift", 0.0))
		s.sprays = d.get("sprays", false)
		s.texture_opts = d.get("texture_opts", {})
		s.scatter_curve = d.get("scatter_curve", "")
		s.density_curve = d.get("density_curve", "")
		s.tip_angle = d.get("tip_angle", "")
		s.tip_opts = d.get("tip_opts", {})
		var pts: PackedVector2Array = d["points"]
		var prs: PackedFloat32Array = d["pressures"]
		s.set_samples(pts, prs, d.get("azimuths", PackedFloat32Array()))
		s.pins = d.get("pins", PackedInt32Array())
		s.widths = d.get("widths", PackedFloat32Array())
		s.mixed = d.get("mixed", PackedColorArray())
		s.alphas = d.get("alphas", PackedFloat32Array())
		if d.has("keep_png"):  # colouring inside the lines: the cut it keeps to
			var km := Image.new()
			if km.load_png_from_buffer(d["keep_png"]) == OK:
				s.keep_mask = km
				s.keep_origin = d.get("keep_origin", Vector2.ZERO)
				s._keep_png = d["keep_png"]
		strokes.append(s)
	# One item per entry, in order: each takes back its place in the making order.
	for i in strokes.size():
		var born: int = list[i].get("born", 0)
		if born > 0:
			strokes[i].set_born(born)
	return strokes
