class_name OpenRaster
extends RefCounted

## OpenRaster (.ora), the layered format Krita, GIMP and MyPaint share: a zip of PNGs and a
## stack.xml. `read` gives what main.gd's _open_layered takes; `write` takes _psd_parts' list.

const MAX_SIDE := 16384
const MAX_LAYERS := 500
const OPS := {"normal": "svg:src-over", "multiply": "svg:multiply", "screen": "svg:screen", "overlay": "svg:overlay",
		"add": "svg:plus", "darken": "svg:darken", "lighten": "svg:lighten", "color_dodge": "svg:color-dodge",
		"color_burn": "svg:color-burn", "hard_light": "svg:hard-light", "soft_light": "svg:soft-light",
		"difference": "svg:difference", "hue": "svg:hue", "saturation": "svg:saturation", "color": "svg:color",
		"luminosity": "svg:luminosity"}


static func read(path: String) -> Dictionary:
	var out := {"error": "", "width": 0, "height": 0, "layers": [], "notes": PackedStringArray()}
	var zip := ZIPReader.new()
	if zip.open(path) != OK or not zip.file_exists("stack.xml"):
		out["error"] = "no stack.xml inside"
		return out
	var xml := XMLParser.new()
	if xml.open_buffer(zip.read_file("stack.xml")) != OK:
		out["error"] = "stack.xml cannot be read"
		return out
	var top: Array = []  # the file's tree, topmost first
	var open: Array = [top]
	var count := 0
	var rooted := false  # the first stack is the picture itself
	var other_modes := false
	while xml.read() == OK:
		var kind := xml.get_node_type()
		if kind == XMLParser.NODE_ELEMENT_END and xml.get_node_name() == "stack" and open.size() > 1:
			open.pop_back()
		if kind != XMLParser.NODE_ELEMENT:
			continue
		var tag := xml.get_node_name()
		if tag == "image":
			out["width"] = int(xml.get_named_attribute_value_safe("w"))
			out["height"] = int(xml.get_named_attribute_value_safe("h"))
			continue
		if tag != "stack" and tag != "layer":
			continue
		if tag == "stack" and not rooted:
			rooted = true
			continue
		count += 1
		if count > MAX_LAYERS:
			break
		var op := xml.get_named_attribute_value_safe("composite-op")
		var mode: Variant = OPS.find_key(xml.get_named_attribute_value_safe("pawlette-blend") if op == "svg:src-atop" else op)
		if op != "" and mode == null and op != "svg:src-atop":
			other_modes = true
		var node := {"name": xml.get_named_attribute_value_safe("name"),
				"opacity": clampf(float(xml.get_named_attribute_value_safe("opacity")), 0.0, 1.0) if xml.has_attribute("opacity") else 1.0,
				"visible": xml.get_named_attribute_value_safe("visibility") != "hidden",
				"blend": mode if mode != null else "normal", "clipped": op == "svg:src-atop"}
		if tag == "layer":
			node["src"] = xml.get_named_attribute_value_safe("src")
			node["at"] = Vector2i(int(xml.get_named_attribute_value_safe("x")), int(xml.get_named_attribute_value_safe("y")))
			open[-1].append(node)
		else:
			node["children"] = []
			if xml.get_named_attribute_value_safe("isolation") != "isolate":
				node["blend"] = "pass_through"
			open[-1].append(node)
			if not xml.is_empty():
				open.append(node["children"])
	var w: int = out["width"]
	var h: int = out["height"]
	if w < 1 or h < 1 or w > MAX_SIDE or h > MAX_SIDE:
		out["error"] = "the picture's size is not one Pawlette can open"
		return out
	_flatten(zip, top, out["layers"], Rect2i(0, 0, w, h))
	if other_modes:
		out["notes"].append("blend modes Pawlette lacks are shown as normal")
	return out


## The tree bottom first, a folder after what it holds, each child pointing at its folder.
static func _flatten(zip: ZIPReader, nodes: Array, into: Array, page: Rect2i) -> Array:
	var mine := []  # the indices of these nodes' entries
	for k in range(nodes.size() - 1, -1, -1):
		var node: Dictionary = nodes[k]
		if node.has("children"):
			var inside := _flatten(zip, node["children"], into, page)
			for i: int in inside:
				into[i]["folder"] = into.size()
			node.erase("children")
			node["is_folder"] = true
			mine.append(into.size())
			into.append(node)
			continue
		var img := Image.new()
		if not zip.file_exists(node["src"]) or img.load_png_from_buffer(zip.read_file(node["src"])) != OK:
			continue
		img.convert(Image.FORMAT_RGBA8)
		var placed := Rect2i(node["at"], img.get_size())
		var kept := placed.intersection(page)
		if not kept.has_area():  # an empty layer is kept, one clear pixel
			kept = Rect2i(0, 0, 1, 1)
			img = Image.create(1, 1, false, Image.FORMAT_RGBA8)
		elif kept != placed:
			img = img.get_region(Rect2i(kept.position - placed.position, kept.size))
		node["rect"] = kept
		node["rgba"] = img.get_data()
		mine.append(into.size())
		into.append(node)
	return mine


## `parts` bottom first, as main.gd's _psd_parts lists them; `merged` is the whole page.
static func write(size: Vector2i, parts: Array, merged: Image, tmp := "user://export.ora") -> PackedByteArray:
	var zip := ZIPPacker.new()
	if zip.open(tmp) != OK:
		return PackedByteArray()
	_put(zip, "mimetype", "image/openraster".to_utf8_buffer())  # first, then stored below
	var lines: PackedStringArray = []  # bottom first, turned over at the end
	var n := 0
	for part: Dictionary in parts:
		var folder: int = part.get("divider", 0)
		if folder == 3:  # the end of a folder's contents, met first going up
			lines.append("</stack>")
			continue
		var op: String = "svg:src-atop" if part.get("clipped", false) else OPS.get(part.get("blend", "normal"), "svg:src-over")
		var common := 'name="%s" opacity="%.4f" visibility="%s"' % [str(part["name"]).xml_escape(true), part["opacity"],
				"visible" if part["visible"] else "hidden"]
		if folder == 1:
			var blend: String = part.get("blend", "pass_through")
			lines.append('<stack %s composite-op="%s" isolation="%s">' % [common, OPS.get(blend, "svg:src-over"),
					"auto" if blend == "pass_through" else "isolate"])
			continue
		var img := Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, part["rgba"])
		var used := img.get_used_rect()
		if not used.has_area():
			used = Rect2i(0, 0, 1, 1)
		var src := "data/layer%d.png" % n
		n += 1
		_put(zip, src, img.get_region(used).save_png_to_buffer())
		var mode: String = OPS.get(part.get("blend", "normal"), "svg:src-over")
		# Clipping takes the one composite-op: a clipped layer's blend rides in our own attribute.
		var own := ' pawlette-blend="%s"' % mode if op == "svg:src-atop" and mode != "svg:src-over" else ""
		lines.append('<layer %s composite-op="%s"%s src="%s" x="%d" y="%d"/>' % [common, op, own, src, used.position.x, used.position.y])
	lines.reverse()
	var xml := '<?xml version="1.0" encoding="UTF-8"?>\n<image version="0.0.3" w="%d" h="%d">\n<stack>\n%s\n</stack>\n</image>\n' % [size.x, size.y, "\n".join(lines)]
	_put(zip, "stack.xml", xml.to_utf8_buffer())
	_put(zip, "mergedimage.png", merged.save_png_to_buffer())
	var thumb := merged.duplicate() as Image
	var k := minf(1.0, 256.0 / maxi(thumb.get_width(), thumb.get_height()))
	thumb.resize(maxi(1, roundi(thumb.get_width() * k)), maxi(1, roundi(thumb.get_height() * k)), Image.INTERPOLATE_LANCZOS)
	_put(zip, "Thumbnails/thumbnail.png", thumb.save_png_to_buffer())
	zip.close()
	var data := FileAccess.get_file_as_bytes(tmp)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	return store_first(data, "image/openraster".to_utf8_buffer())


## The zip with its first entry, holding `raw`, rewritten uncompressed, as .ora and .epub
## ask: ZIPPacker deflates even at level 0.
static func store_first(zip: PackedByteArray, raw: PackedByteArray) -> PackedByteArray:
	if zip.size() < 52 or zip.decode_u16(8) == 0:
		return zip
	var head := 30 + zip.decode_u16(26) + zip.decode_u16(28)
	var packed := zip.decode_u32(18)
	var grown := raw.size() - packed
	var out := zip.slice(0, head)
	out.encode_u16(8, 0)
	out.encode_u32(18, raw.size())
	out.append_array(raw)
	out.append_array(zip.slice(head + packed))
	var end := out.size() - 22  # the end record, no comment after it
	var at := out.decode_u32(end + 16) + grown
	out.encode_u32(end + 16, at)
	for k in out.decode_u16(end + 10):  # the directory: where each entry now starts
		if k == 0:
			out.encode_u16(at + 10, 0)
			out.encode_u32(at + 20, raw.size())
		else:
			out.encode_u32(at + 42, out.decode_u32(at + 42) + grown)
		at += 46 + out.decode_u16(at + 28) + out.decode_u16(at + 30) + out.decode_u16(at + 32)
	return out


static func _put(zip: ZIPPacker, name: String, data: PackedByteArray) -> void:
	zip.start_file(name)
	zip.write_file(data)
	zip.close_file()
