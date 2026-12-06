class_name Plugins
extends RefCounted

## Bundled and installed plugins: data only (plugin.json plus files), run by the app's engines.
## See docs/plugin-system.md.

const BUNDLED := "res://plugins_bundled"
const INSTALLED := "user://plugins"
const REMOVED := "user://plugins/removed.json"  # bundled ones deleted here
const DISABLED := "user://plugins/disabled.json"  # installed but switched off
const ENGINES := ["tiled_image", "flats", "matte", "cloud_image", "pose_library", "model_pack", "brush_pack", "local_ai", "line_art"]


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
	if m["engine"] == "local_ai":  # on the selection: the user's own server, or the plugin's eraser model
		var weights: Variant = m.get("model")
		var has_model: bool = weights is Dictionary and weights.get("file") in m["files"]
		return not m["actions"].is_empty() and m["actions"].all(func(x: Variant) -> bool:
				return x is Dictionary and safe_id(str(x.get("id", ""))) and x.get("name") is String \
						and x.get("input") == "selection" \
						and (x.get("kind") == "redraw" or (x.get("kind") == "erase" and has_model)))
	if m["engine"] == "line_art":  # takes over Extract line art's reading of the picture
		var lines: Variant = m.get("model")
		return lines is Dictionary and lines.get("file") in m["files"] and int(lines.get("side", 0)) >= 256 \
				and int(lines["side"]) <= 4096 and m["actions"].is_empty()
	if m["engine"] in ["flats", "cloud_image"]:  # no model file: the app's filling, or a service's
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


## The badge shown before a plugin's name when an AI model does its work: "AI" on the device,
## "Online AI" for a service the picture is sent to; "" for the rest.
static func ai_badge(engine: String) -> String:
	if engine == "cloud_image":
		return "Online AI"
	return "AI" if engine in ["tiled_image", "matte", "line_art", "local_ai"] else ""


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
	return installed().filter(func(m: Dictionary) -> bool: return not m["id"] in off)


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

