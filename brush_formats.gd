class_name BrushFormats
extends RefCounted

## Brushes from Krita and SAI, read into what a Pawlette brush needs.
##
## Krita: a preset (.kpp) is a PNG (its thumbnail) carrying the preset as XML
## in a text chunk named "preset": the paint op's params, among them
## brush_definition (the tip: an auto brush's diameter, roundness and fade,
## or a .gbr/.png tip by file name), OpacityValue, FlowValue, and the
## pressure sensors with their curves, written "x,y;x,y;" as Pawlette's own.
## A bundle (.bundle) is a zip of presets (paintoppresets/) and tips
## (brushes/: GIMP .gbr or .png).
## SAI: its brush shapes (elemap, blotmap) and textures (brushtex, papertex)
## are grey .bmp files, dark where paint goes.


## The text chunks of a PNG, keyword -> text (tEXt, zTXt and iTXt).
static func png_texts(bytes: PackedByteArray) -> Dictionary:
	var out := {}
	if bytes.size() < 8 or bytes.slice(1, 4).get_string_from_ascii() != "PNG":
		return out
	var at := 8
	while at + 8 <= bytes.size():
		var n := (bytes[at] << 24) | (bytes[at + 1] << 16) | (bytes[at + 2] << 8) | bytes[at + 3]
		var kind := bytes.slice(at + 4, at + 8).get_string_from_ascii()
		var body := bytes.slice(at + 8, at + 8 + n)
		at += 12 + n
		if kind not in ["tEXt", "zTXt", "iTXt"]:
			continue
		var zero := body.find(0)
		if zero < 0:
			continue
		var key := body.slice(0, zero).get_string_from_utf8()
		var rest := body.slice(zero + 1)
		var text := ""
		match kind:
			"tEXt":
				text = rest.get_string_from_utf8()
			"zTXt":
				text = rest.slice(1).decompress_dynamic(-1, FileAccess.COMPRESSION_DEFLATE).get_string_from_utf8()
			"iTXt":
				var compressed := rest[0] == 1
				var tail := rest.slice(2)
				for skip in 2:  # language tag, then the translated keyword
					var z := tail.find(0)
					tail = tail.slice(z + 1) if z >= 0 else PackedByteArray()
				text = (tail.decompress_dynamic(-1, FileAccess.COMPRESSION_DEFLATE) if compressed else tail).get_string_from_utf8()
		out[key] = text
	return out


## A Krita preset's settings: {"name", "size", "spacing", "opacity", "flow",
## "hardness", "ratio", "size_curve", "opacity_curve", "tip_file" ("" for an
## auto brush), "paintop"}; empty if it is not one.
static func kpp(bytes: PackedByteArray, fallback_name := "Krita brush") -> Dictionary:
	var xml: String = png_texts(bytes).get("preset", "")
	if xml == "":
		return {}
	var out := {"name": fallback_name, "size": 40.0, "spacing": 0.1, "opacity": 1.0, "flow": 1.0, "hardness": 0.5, "ratio": 1.0,
			"size_curve": "", "opacity_curve": "", "tip_file": "", "paintop": "", "erase": false}
	var params := {}
	var p := XMLParser.new()
	if p.open_buffer(xml.to_utf8_buffer()) != OK:
		return {}
	var current := ""
	while p.read() == OK:
		match p.get_node_type():
			XMLParser.NODE_ELEMENT:
				if p.get_node_name() == "Preset":
					if p.has_attribute("name"):
						out["name"] = p.get_named_attribute_value("name")
					if p.has_attribute("paintopid"):
						out["paintop"] = p.get_named_attribute_value("paintopid")
				elif p.get_node_name() == "param":
					current = p.get_named_attribute_value_safe("name")
					params[current] = ""
			XMLParser.NODE_TEXT:
				if current != "":
					params[current] = String(params[current]) + p.get_node_data()
			XMLParser.NODE_CDATA:  # Godot hands a CDATA section's text over as its "name"
				if current != "":
					params[current] = String(params[current]) + p.get_node_name()
			XMLParser.NODE_ELEMENT_END:
				if p.get_node_name() == "param":
					current = ""
	out["erase"] = String(params.get("CompositeOp", "")) == "erase"  # Krita's erasers: a brush that paints with "erase"
	out["opacity"] = clampf(String(params.get("OpacityValue", "1")).to_float(), 0.01, 1.0)
	out["flow"] = clampf(String(params.get("FlowValue", "1")).to_float(), 0.01, 1.0)
	var tip: String = params.get("brush_definition", "")
	if tip != "":
		out["spacing"] = clampf(_attr(tip, "spacing", 0.1), 0.02, 3.0)
		var scale := _attr(tip, "scale", 1.0)
		if tip.contains("auto_brush"):
			out["size"] = _attr(tip, "diameter", 40.0) * scale
			out["ratio"] = clampf(_attr(tip, "ratio", 1.0), 0.05, 1.0)
			out["hardness"] = clampf((_attr(tip, "hfade", 0.5) + _attr(tip, "vfade", 0.5)) * 0.5, 0.0, 1.0)
		else:
			out["tip_file"] = _attr_text(tip, "filename")
			out["size"] = _attr(tip, "diameter", 0.0) * scale  # 0: the tip's own size
	# Pressure<Option> says whether pressure drives it; <Option>Sensor holds
	# its curve (none written: a straight one).
	if String(params.get("PressureSize", "")) == "true":
		out["size_curve"] = _sensor_curve(String(params.get("SizeSensor", "")))
	if String(params.get("PressureOpacity", "")) == "true":
		out["opacity_curve"] = _sensor_curve(String(params.get("OpacitySensor", "")))
	return out


## A sensor's pressure curve, "0,0;1,1;" when it has none of its own.
static func _sensor_curve(xml: String) -> String:
	var a := xml.find("<curve>")
	var b := xml.find("</curve>")
	if a >= 0 and b > a:
		var c := xml.substr(a + 7, b - a - 7).strip_edges()
		if c.contains(","):
			return c
	return "0,0;1,1;"


static func _attr_text(xml: String, name: String) -> String:
	var key := name + "=\""
	var at := xml.find(key)
	if at < 0:
		return ""
	var start := at + key.length()
	return xml.substr(start, xml.find("\"", start) - start)


static func _attr(xml: String, name: String, fallback: float) -> float:
	var t := _attr_text(xml, name)
	return t.to_float() if t.is_valid_float() else fallback


## A GIMP brush (.gbr) as a mask (255 paints): {"width", "height", "alpha",
## "spacing" (a fraction of the width)}; empty if it is not one.
static func gbr(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 28:
		return {}
	var be := func(o: int) -> int: return (bytes[o] << 24) | (bytes[o + 1] << 16) | (bytes[o + 2] << 8) | bytes[o + 3]
	var header: int = be.call(0)
	var w: int = be.call(8)
	var h: int = be.call(12)
	var depth: int = be.call(16)
	if bytes.slice(20, 24).get_string_from_ascii() != "GIMP" or w <= 0 or h <= 0 or bytes.size() < header + w * h * depth:
		return {}
	var alpha := PackedByteArray()
	alpha.resize(w * h)
	for i in w * h:
		# Grey: the value is how much paint; colour (4 bytes): its alpha.
		alpha[i] = bytes[header + i] if depth == 1 else bytes[header + i * 4 + 3]
	return {"width": w, "height": h, "alpha": alpha, "spacing": be.call(24) / 100.0}


## Any picture as a tip mask: dark and opaque paints (a PNG tip, a SAI .bmp).
static func picture_mask(img: Image) -> Dictionary:
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	var alpha := PackedByteArray()
	alpha.resize(w * h)
	var data := img.get_data()
	for i in w * h:
		var lum := (data[i * 4] * 0.299 + data[i * 4 + 1] * 0.587 + data[i * 4 + 2] * 0.114) / 255.0
		alpha[i] = int(clampf((1.0 - lum) * data[i * 4 + 3], 0.0, 255.0))
	return {"width": w, "height": h, "alpha": alpha, "spacing": 0.1}


## A Krita bundle's presets and tips: {"presets": [[name, bytes]], "tips": {file name: mask}}.
static func bundle(path: String) -> Dictionary:
	var out := {"presets": [], "tips": {}}
	var z := ZIPReader.new()
	if z.open(path) != OK:
		return out
	for f: String in z.get_files():
		var low := f.to_lower()
		if low.begins_with("paintoppresets/") and low.ends_with(".kpp"):
			out["presets"].append([f.get_file().get_basename(), z.read_file(f)])
		elif low.begins_with("brushes/") and (low.ends_with(".gbr") or low.ends_with(".png")):
			var bytes := z.read_file(f)
			var mask := {}
			if low.ends_with(".gbr"):
				mask = gbr(bytes)
			else:
				var img := Image.new()
				if img.load_png_from_buffer(bytes) == OK:
					mask = picture_mask(img)
			if not mask.is_empty():
				out["tips"][f.get_file()] = mask
	z.close()
	return out
