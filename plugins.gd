class_name Plugins
extends RefCounted

## Bundled and installed plugins: data only (plugin.json plus files), run by the app's engines.
## See docs/plugin-system.md.

const BUNDLED := "res://plugins_bundled"
const INSTALLED := "user://plugins"
const REMOVED := "user://plugins/removed.json"  # bundled ones deleted here
const DISABLED := "user://plugins/disabled.json"  # installed but switched off
const TRUSTED := "user://plugins/trusted.json"  # "script" plugins allowed to run: id -> their code's SHA-256
const ENGINES := ["tiled_image", "flats", "matte", "pose_library", "model_pack", "brush_pack", "local_ai", "line_art", "palette", "script"]


## The manifest in `dir`, with its "dir" and "bundled"; {} if it is not a plugin this app
## can use.
static func read(dir: String) -> Dictionary:
	var path := dir.path_join("plugin.json")
	if not FileAccess.file_exists(path):
		return {}
	var m: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (m is Dictionary and valid(m)):
		print("PENPLUGIN refused dir=%s" % dir)
		return {}
	for file: String in m["files"]:
		if not FileAccess.file_exists(dir.path_join(file)):
			print("PENPLUGIN missing %s in %s" % [file, dir])
			return {}
	m["dir"] = dir
	m["bundled"] = dir.begins_with(BUNDLED)
	return m


## Whether a manifest is whole and safe: it comes from outside the app.
static func valid(m: Dictionary) -> bool:
	return _engine_ok(m) and _panels_ok(m)


static func _engine_ok(m: Dictionary) -> bool:
	if not (safe_id(str(m.get("id", ""))) and m.get("name") is String and m.get("files") is Array and m.get("actions") is Array):
		return false
	var picture := str(m.get("icon", ""))
	if picture != "" and not (safe_file(picture) and picture.ends_with(".png")):
		return false
	if not m.get("engine") in ENGINES or not m["files"].all(func(f: Variant) -> bool: return f is String and safe_file(f)):
		return false
	if m["engine"] == "pose_library":  # figures and poses: data the pose tools read, nothing to run
		return "models.json" in m["files"] and m["actions"].is_empty()
	if m["engine"] == "model_pack":  # more figures and hairstyles, listed beside the app's own
		return ["models.json", "hair.json", "props.json"].any(func(f: String) -> bool: return f in m["files"]) and m["actions"].is_empty()
	if m["engine"] == "brush_pack":  # more brushes, listed under their own tab
		return "brushes.json" in m["files"] and m["actions"].is_empty()
	if m["engine"] == "local_ai":  # the plugin's eraser model
		var weights: Variant = m.get("model")
		m["actions"] = m["actions"].filter(func(x: Variant) -> bool:  # an older version's other actions are left out
				return x is Dictionary and x.get("kind") == "erase")
		return weights is Dictionary and weights.get("file") in m["files"] and not m["actions"].is_empty() \
				and m["actions"].all(func(x: Dictionary) -> bool:
					return safe_id(str(x.get("id", ""))) and x.get("name") is String and x.get("input") == "selection")
	if m["engine"] == "script":  # brings its own code
		var code: Variant = m.get("script")
		return code is String and code.ends_with(".gd") and code in m["files"] and not m["actions"].is_empty() \
				and m["actions"].all(func(x: Variant) -> bool:
					return x is Dictionary and safe_id(str(x.get("id", ""))) and x.get("name") is String \
							and x.get("input") in ["layer", "page", "selection"] and x.get("params", {}) is Dictionary)
	if m["engine"] == "line_art":  # takes over Extract line art's reading of the picture
		var lines: Variant = m.get("model")
		return lines is Dictionary and lines.get("file") in m["files"] and int(lines.get("side", 0)) >= 256 \
				and int(lines["side"]) <= 4096 and m["actions"].is_empty()
	if m["engine"] == "palette":  # colours worked out here, from the colour in use
		return not m["actions"].is_empty() and m["actions"].all(func(x: Variant) -> bool:
				return x is Dictionary and safe_id(str(x.get("id", ""))) and x.get("name") is String \
						and x.get("input", "none") == "none" and _palette_params_ok(x.get("params", {})))
	if m["engine"] == "flats":  # no model file: the app's own filling
		return m["actions"].all(_action_ok.bind(1))
	var model: Variant = m.get("model")
	if not (model is Dictionary and model.get("file") in m["files"]):
		return false
	if m["engine"] == "matte":
		var side := int(model.get("tile", 0))
		var three := func(v: Variant) -> bool: return v is Array and v.size() == 3 and v.all(func(n: Variant) -> bool: return n is float)
		return side >= 32 and side <= 1024 and three.call(model.get("mean")) and three.call(model.get("std")) \
				and model["std"].all(func(n: float) -> bool: return n > 0.0) and m["actions"].all(_action_ok.bind(1))
	# tiled_image: an action may bring its own model (a gentler or slower one), else the plugin's.
	return m["actions"].all(func(a: Variant) -> bool:
		var own: Variant = a.get("model", model) if a is Dictionary else null
		return own is Dictionary and own.get("file") in m["files"] and _tiles_ok(own) and _action_ok(a, int(own["scale"])))


static func _tiles_ok(model: Dictionary) -> bool:
	var scale := int(model.get("scale", 0))
	var tile := int(model.get("tile", 0))
	return scale >= 1 and scale <= 8 and tile >= 32 and tile <= 1024 and int(model.get("overlap", -1)) >= 0 \
			and 2 * int(model["overlap"]) < tile


static func _action_ok(a: Variant, scale: int) -> bool:
	if not (a is Dictionary and safe_id(str(a.get("id", ""))) and a.get("name") is String and a.get("input") in ["layer", "page"]):
		return false
	var out := int(a.get("params", {}).get("out_scale", 1))
	return out >= 1 and scale % out == 0


static func _palette_params_ok(p: Variant) -> bool:
	if not p is Dictionary:
		return false
	var count: Variant = p.get("count", 5)
	var spread: Variant = p.get("spread", 30)
	return _is_num(count) and count >= 2 and count <= 16 and p.get("harmony", "random") in HARMONIES \
			and _is_num(spread) and spread >= 0 and spread <= 180 and p.get("keep_base", true) is bool \
			and (not p.has("seed") or _is_num(p["seed"]))


static func _num(d: Dictionary, key: String, default: float) -> float:
	return float(d[key]) if _is_num(d.get(key)) else default


static func _is_num(v: Variant) -> bool:
	return (v is float or v is int) and is_finite(float(v)) and absf(float(v)) <= 1e6


# Panels: buttons for the plugin's own actions, widgets bound to keys of their own, colour rows.

const PANEL_KINDS := ["action", "slider", "toggle", "choice", "colors"]
const WIDGET_KINDS := ["slider", "toggle", "choice"]
const UNBOUND_KEYS := ["out_scale", "model", "prompt"]  # never set from a panel
const HARMONIES := ["analogous", "complementary", "triad", "split", "random"]


static func _panels_ok(m: Dictionary) -> bool:
	var panels: Variant = m.get("panels", [])
	if not (panels is Array and panels.size() <= 8):
		return false
	var own := {}
	for a: Variant in m["actions"]:
		if a is Dictionary:
			own[str(a.get("id", ""))] = true
	var ids := {}
	var keys := {}
	for panel: Variant in panels:
		if not (panel is Dictionary and safe_id(str(panel.get("id", ""))) and not ids.has(panel["id"])):
			return false
		ids[panel["id"]] = true
		var title: Variant = panel.get("title")
		var items: Variant = panel.get("items")
		if not (title is String and title != "" and title.length() <= 48 \
				and (not panel.has("icon") or safe_id(str(panel["icon"]))) and items is Array and not items.is_empty() and items.size() <= 32):
			return false
		for item: Variant in items:
			if not (item is Dictionary and _item_ok(item, own, m["engine"] == "palette")):
				return false
			if item["kind"] in WIDGET_KINDS:
				if keys.has(item["key"]):
					return false  # one key, one widget: else two would fight over its value
				keys[item["key"]] = true
	return true


static func _item_ok(item: Dictionary, own: Dictionary, colours: bool) -> bool:
	var kind: Variant = item.get("kind")
	if not kind in PANEL_KINDS or (item.has("label") and not (item["label"] is String and item["label"].length() <= 48)):
		return false
	if kind == "action":
		return own.has(str(item.get("action", "")))
	if kind == "colors":
		return colours and own.has(str(item.get("from", "")))
	var key := str(item.get("key", ""))
	if not (item.get("label") is String and key.length() <= 32 and RegEx.create_from_string("^[a-z_][a-z0-9_]*$").search(key) != null \
			and not key in UNBOUND_KEYS):
		return false
	var d: Variant = item.get("default")
	match kind:
		"slider":
			var lo: Variant = item.get("min")
			var hi: Variant = item.get("max")
			var step: Variant = item.get("step")
			return _is_num(lo) and _is_num(hi) and _is_num(step) and _is_num(d) and lo < hi and step > 0 \
					and step <= hi - lo and d >= lo and d <= hi
		"toggle":
			return d is bool
	var options: Variant = item.get("options")
	return options is Array and not options.is_empty() and options.size() <= 32 \
			and options.all(func(o: Variant) -> bool: return o is String and o != "" and o.length() <= 48) \
			and options.size() == _unique(options).size() and d in options


static func _unique(list: Array) -> Array:
	var out := []
	for v: Variant in list:
		if not v in out:
			out.append(v)
	return out


static func panels_of(manifest: Dictionary) -> Array:
	var panels: Variant = manifest.get("panels", [])
	return panels if panels is Array else []


static func _widgets_of(manifest: Dictionary) -> Array:
	var out := []
	for panel: Dictionary in panels_of(manifest):
		for item: Dictionary in panel["items"]:
			if item["kind"] in WIDGET_KINDS:
				out.append(item)
	return out


## Every widget key of a plugin: what the user set ("plugin_settings"/<id>), else its default.
## Without `manifest`, the switched-on plugin of that id is read.
static func widget_values(settings, plugin_id: String, manifest := {}) -> Dictionary:
	if manifest.is_empty():
		for m: Dictionary in enabled():
			if m["id"] == plugin_id:
				manifest = m
	var stored: Variant = settings.get_value("plugin_settings", plugin_id) if settings and settings.has_value("plugin_settings", plugin_id) else null
	if not stored is Dictionary:
		stored = {}
	var out := {}
	for w: Dictionary in _widgets_of(manifest):
		out[w["key"]] = widget_value(w, stored.get(w["key"], w["default"]))
	return out


## `v` as widget `w` allows it: clamped and snapped to the step, or the default.
static func widget_value(w: Dictionary, v: Variant) -> Variant:
	match w["kind"]:
		"slider":
			if not _is_num(v):
				v = w["default"]
			var lo := float(w["min"])
			var step := float(w["step"])
			var x := clampf(lo + roundf((float(v) - lo) / step) * step, lo, float(w["max"]))
			var whole: bool = [w["min"], w["max"], w["step"]].all(func(n: Variant) -> bool: return float(n) == roundf(float(n)))
			if whole:
				return int(x)
			return x
		"toggle":
			return v if v is bool else w["default"]
	return v if v is String and v in w["options"] else w["default"]


## An action's fixed `params` with the panel widgets' values over them, and nothing else.
static func merged_params(manifest: Dictionary, plugin_id: String, params: Dictionary, settings) -> Dictionary:
	var out := params.duplicate(true)
	var values := widget_values(settings, plugin_id, manifest)
	for w: Dictionary in _widgets_of(manifest):
		if not w["key"] in UNBOUND_KEYS:
			out[w["key"]] = widget_value(w, values[w["key"]])
	return out


## The `palette` engine: `count` colours in a `harmony` round `base`. Same `seed`, same colours.
static func run_palette(params: Dictionary, base: Color) -> Array:
	var count := clampi(int(_num(params, "count", 5)), 2, 16)
	var harmony := str(params.get("harmony", "random"))
	if not harmony in HARMONIES:
		harmony = "random"
	var spread := clampf(_num(params, "spread", 30), 0.0, 180.0) / 360.0
	var keep: bool = params.get("keep_base", true) != false
	var rng := RandomNumberGenerator.new()
	if _is_num(params.get("seed")):
		rng.seed = hash(int(params["seed"]))
	else:
		rng.randomize()
	var anchors: Array = {"complementary": [0.0, 0.5], "triad": [0.0, 1.0 / 3.0, 2.0 / 3.0],
			"split": [0.0, 0.5 - spread, 0.5 + spread]}.get(harmony, [0.0])
	var step := spread / maxf(1.0, ceilf((count - 1) / 2.0))
	var out := []
	for i in count:
		var h := base.h
		var s := base.s
		var v := base.v
		if harmony == "random":
			h = rng.randf()
			s = rng.randf_range(0.35, 0.9)
			v = rng.randf_range(0.35, 0.95)
		elif harmony == "analogous":  # 0, +1, -1, +2, -2... steps out from the base
			h += step * ceilf(i / 2.0) * (1.0 if i % 2 == 1 else -1.0)
			s = clampf(s + rng.randf_range(-0.12, 0.12), 0.05, 1.0)
			v = clampf(v + rng.randf_range(-0.15, 0.15), 0.1, 1.0)
		else:
			var tier := int(i / float(anchors.size()))  # round the anchors again, lighter or darker each time
			h += anchors[i % anchors.size()] + rng.randf_range(-0.02, 0.02)
			s = clampf(s + rng.randf_range(-0.1, 0.1), 0.05, 1.0)
			v = clampf(v + (0.18 * ceilf(tier / 2.0) * (1.0 if tier % 2 == 1 else -1.0)), 0.1, 1.0)
		out.append(Color.from_hsv(fposmod(h, 1.0), s, v))
	if keep:
		out[0] = Color(base, 1.0)
	return out


## A plugin's own icon, null if it has none or it is not a small PNG.
static func icon_at(path: String) -> Texture2D:
	if path.begins_with(BUNDLED):
		return load(path) if ResourceLoader.exists(path) else null
	if not FileAccess.file_exists(path):
		return null
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() < 24 or bytes.size() > 1 << 20:
		return null
	for at: int in [16, 20]:  # width and height in the header, checked before decoding
		var side := (bytes[at] << 24) | (bytes[at + 1] << 16) | (bytes[at + 2] << 8) | bytes[at + 3]
		if side < 1 or side > 1024:
			return null
	var img := Image.new()
	if img.load_png_from_buffer(bytes) != OK:
		return null
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Whether a plugin says it sends the picture to an online service.
static func online(m: Dictionary) -> bool:
	return m.get("online") is bool and m["online"]


## The badge shown before a plugin's name when an AI model does its work: "AI" on the device,
## "Online AI" for a service the picture is sent to; "" for the rest.
static func ai_badge(m: Dictionary) -> String:
	if online(m):
		return "Online AI"
	return "AI" if m.get("engine") in ["tiled_image", "matte", "line_art", "local_ai"] else ""


static func safe_id(id: String) -> bool:
	return id != "" and id.length() <= 64 and RegEx.create_from_string("^[a-z0-9][a-z0-9-]*$").search(id) != null


## A plain file name: nothing that leads out of the plugin's folder.
static func safe_file(file: String) -> bool:
	return file != "" and not file.begins_with(".") and not file.contains("/") and not file.contains("\\") and not file.contains(":")


static func bundled() -> Array:
	return _all(BUNDLED)


static func installed() -> Array:
	var gone := removed_ids()
	var found := {}
	for m: Dictionary in bundled():
		if not m["id"] in gone:
			found[m["id"]] = m
	for m: Dictionary in _all(INSTALLED):  # only a newer download stands for the bundled one
		var had: Dictionary = found.get(m["id"], {})
		if had.is_empty() or not had["bundled"] or int(m.get("version", 1)) > int(had.get("version", 1)):
			found[m["id"]] = m
	return found.values()


static func _all(root: String) -> Array:
	var out := []
	if not DirAccess.dir_exists_absolute(root):
		return out
	for name in DirAccess.get_directories_at(root):
		if name.begins_with("."):
			continue  # a download under way
		var m := read(root.path_join(name))
		if not m.is_empty() and m["id"] == name:
			out.append(m)
	return out


## The installed ones that are switched on: all the app uses.
static func enabled() -> Array:
	var off := disabled_ids()
	return installed().filter(func(m: Dictionary) -> bool: return not m["id"] in off and may_run(m))


static func _trusted() -> Dictionary:
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(TRUSTED)) if FileAccess.file_exists(TRUSTED) else null
	return v if v is Dictionary else {}


## A "script" plugin runs only the code the user agreed to: changed code asks again.
static func may_run(m: Dictionary) -> bool:
	return m["engine"] != "script" or _trusted().get(m["id"], "") == FileAccess.get_sha256(str(m["dir"]).path_join(m["script"]))


## A "script" plugin's class, null if its code does not compile.
static func code_of(m: Dictionary) -> GDScript:
	var code := GDScript.new()
	code.source_code = FileAccess.get_file_as_string(str(m["dir"]).path_join(m["script"]))
	return code if code.reload() == OK and code.can_instantiate() else null


static func trust(m: Dictionary) -> void:
	var all := _trusted()
	all[m["id"]] = FileAccess.get_sha256(str(m["dir"]).path_join(m["script"]))
	var f := FileAccess.open(TRUSTED, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(all))


static func disabled_ids() -> Array:
	var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(DISABLED)) if FileAccess.file_exists(DISABLED) else null
	return read if read is Array else []


static func set_enabled(id: String, on: bool) -> void:
	var ids := disabled_ids()
	ids.erase(id)
	if not on:
		ids.append(id)
	DirAccess.make_dir_recursive_absolute(INSTALLED)
	var f := FileAccess.open(DISABLED, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(ids))
	print("PENPLUGIN %s %s" % ["enabled" if on else "disabled", id])


## "plugin:<id>/<action>" -> {"plugin": manifest, "action": its entry}, of those switched on.
static func actions() -> Dictionary:
	var out := {}
	for m: Dictionary in enabled():
		for a: Dictionary in m["actions"]:
			out["plugin:%s/%s" % [m["id"], a["id"]]] = {"plugin": m, "action": a}
	return out


static func size_of(m: Dictionary) -> int:
	var total := 0
	for file: String in m["files"]:
		var f := FileAccess.open(str(m["dir"]).path_join(file), FileAccess.READ)
		if f:
			total += f.get_length()
	return total


static func readable_size(bytes: int) -> String:
	if bytes < 1024:
		return "%d bytes" % bytes
	if bytes < 104858:  # under 0.1 MB
		return "%d KB" % maxi(1, roundi(bytes / 1024.0))
	return "%.1f MB" % (bytes / 1048576.0)


static func removed_ids() -> Array:
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(REMOVED)) if FileAccess.file_exists(REMOVED) else null
	return v if v is Array else []


static func _keep_removed(ids: Array) -> void:
	DirAccess.make_dir_recursive_absolute(INSTALLED)
	var f := FileAccess.open(REMOVED, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(ids))


static func remove(id: String) -> void:
	if not safe_id(id):
		return
	delete_dir(INSTALLED.path_join(id))
	if id in disabled_ids():
		set_enabled(id, true)  # a later install starts on
	if bundled().any(func(m: Dictionary) -> bool: return m["id"] == id):
		var ids := removed_ids()
		if not id in ids:
			ids.append(id)
		_keep_removed(ids)
	print("PENPLUGIN removed %s" % id)


## A bundled plugin deleted before, back without a download.
static func restore(id: String) -> void:
	var ids := removed_ids()
	ids.erase(id)
	_keep_removed(ids)


## A plugin's folder holds files only.
static func delete_dir(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for file in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)


## A plugin copied in from a folder, for its author to try it before publishing it; ""
## or what is wrong.
static func install_folder(from: String) -> String:
	var m := read(from)
	if m.is_empty():
		return "No plugin there this app can use (see the log)"
	var to := INSTALLED.path_join(m["id"])
	delete_dir(to)
	DirAccess.make_dir_recursive_absolute(to)
	for file: String in m["files"]:
		var err := DirAccess.copy_absolute(from.path_join(file), to.path_join(file))
		if err != OK:
			delete_dir(to)
			return "Could not copy %s" % file
	return ""


## A plugin out of a zip (plugin.json at its root or in its one folder); "" or what is wrong.
## `path` may be a picker's content:// address.
static func install_zip(path: String) -> String:
	var copy := "user://import-plugin.zip"  # ZIPReader opens a real file, and a picked content:// one is not
	var from := FileAccess.open(path, FileAccess.READ)
	var kept := FileAccess.open(copy, FileAccess.WRITE)
	if from == null or kept == null:
		return "The file could not be read"
	while true:
		var chunk := from.get_buffer(1 << 22)
		if chunk.is_empty():
			break
		if not kept.store_buffer(chunk):
			DirAccess.remove_absolute(copy)
			return "Not enough room on this device"
	kept.close()
	var error := _unpack(copy)
	DirAccess.remove_absolute(copy)
	return error


static func _unpack(zip_path: String) -> String:
	var zip := ZIPReader.new()
	if zip.open(zip_path) != OK:
		return "That is not a zip file"
	var manifest := ""
	for name in zip.get_files():
		if name.get_file() == "plugin.json" and name.count("/") <= 1 and (manifest == "" or name.length() < manifest.length()):
			manifest = name
	var m: Variant = JSON.parse_string(zip.read_file(manifest).get_string_from_utf8()) if manifest != "" else null
	if not (m is Dictionary and valid(m)):
		return "No plugin in that zip that this app can use"
	var prefix := manifest.trim_suffix("plugin.json")
	var id: String = m["id"]
	var tmp := INSTALLED.path_join("." + id)
	delete_dir(tmp)
	DirAccess.make_dir_recursive_absolute(tmp)
	var files: Array = m["files"].duplicate()
	if not "plugin.json" in files:
		files.append("plugin.json")
	for file: String in files:
		var out := FileAccess.open(tmp.path_join(file), FileAccess.WRITE)
		if not zip.file_exists(prefix + file) or out == null or not out.store_buffer(zip.read_file(prefix + file)):
			delete_dir(tmp)
			return "Could not unpack %s" % file
	if read(tmp).is_empty():
		delete_dir(tmp)
		return "The plugin is not whole"
	var to := INSTALLED.path_join(id)
	delete_dir(to)
	if DirAccess.rename_absolute(tmp, to) != OK:
		delete_dir(tmp)
		return "It could not be put in place"
	restore(id)
	print("PENPLUGIN installed %s from zip" % id)
	return ""


## The folders of every installed plugin of `engine`.
static func dirs_of(engine: String) -> Array:
	return enabled().filter(func(m: Dictionary) -> bool: return m["engine"] == engine) \
			.map(func(m: Dictionary) -> String: return m["dir"])


## The folder of the first installed plugin of `engine`, "" if none.
static func dir_of(engine: String) -> String:
	for m: Dictionary in enabled():
		if m["engine"] == engine:
			return m["dir"]
	return ""

