class_name DavSync
extends RefCounted

## Recursive two-way sync of a WebDAV place with its local copy, which the gallery uses as
## a plain folder. Same rules as Sync: changes by size+mtime / ETag, conflicts and .trash.

signal finished(place_id: String)
signal progress(place_id: String)  # files arrived mid-sync

static var _running := {}
static var _cancel := {}  # places taken off the list while syncing
static var _status := {}  # id: {"at": last good sync, "error"}
static var _events: DavSync = null


static func events() -> DavSync:
	if _events == null:
		_events = DavSync.new()
	return _events


static func is_dav(place: Dictionary) -> bool:
	return place.has("dav")


static func copy_dir(id: String) -> String:
	return ProjectSettings.globalize_path(Dav.DIR.path_join(id).path_join("files"))


static func _state_path(id: String) -> String:
	return Dav.DIR.path_join(id).path_join("state.cfg")


static func running(id: String) -> bool:
	return _running.has(id)


static func status_line(place: Dictionary) -> String:
	var id: String = place["dav"]["id"]
	var host := Dav.host_of(place["dav"]["url"])
	if _running.has(id):
		return "%s · syncing" % host
	var s: Dictionary = _status.get(id, {})
	if s.get("error", "") != "":
		return "%s · %s" % [host, s["error"]]
	var at: int = s.get("at", 0)
	if at == 0:
		var state := ConfigFile.new()
		if state.load(_state_path(id)) == OK:
			at = state.get_value("sync", "at", 0)
	if at == 0:
		return host
	return "%s · synced %s" % [host, _when(at)]


static func _when(at: int) -> String:
	var ago := int(Time.get_unix_time_from_system()) - at
	if ago < 60:
		return "just now"
	if ago < 3600:
		return "%d min ago" % (ago / 60)
	var d := Time.get_datetime_dict_from_unix_time(at + int(Time.get_time_zone_from_system()["bias"]) * 60)
	return "%02d:%02d" % [d["hour"], d["minute"]] if ago < 86400 else "%d/%d" % [d["day"], d["month"]]


## Returns {"up", "down", "conflicts", "deleted", "error"}.
static func run(place: Dictionary) -> Dictionary:
	var dav: Dictionary = place["dav"]
	var id: String = dav["id"]
	var report := {"up": [], "down": [], "conflicts": [], "deleted": [], "error": ""}
	if _running.has(id):
		report["error"] = "already syncing"
		return report
	_running[id] = true
	events().finished.emit(id)
	var err: String = await _sync(place, report)
	report["error"] = err
	_running.erase(id)
	var s: Dictionary = _status.get(id, {})
	s["error"] = err
	if err == "":
		s["at"] = int(Time.get_unix_time_from_system())
	_status[id] = s
	if _cancel.has(id):
		_cancel.erase(id)
		_remove_tree(Dav.DIR.path_join(id))
		_status.erase(id)
	print("PENDAV place=%s up=%d down=%d conflicts=%d deleted=%d error=%s" % [id, report["up"].size(),
			report["down"].size(), report["conflicts"].size(), report["deleted"].size(), err])
	events().finished.emit(id)
	return report


static func run_all(settings: Settings) -> void:
	for p: Dictionary in settings.get_value("files", "places"):
		if is_dav(p):
			await run(p)


static func _sync(place: Dictionary, report: Dictionary) -> String:
	var dav: Dictionary = place["dav"]
	var local: String = place["path"]
	var root: String = String(dav["root"]).trim_suffix("/")
	DirAccess.make_dir_recursive_absolute(local)
	var state := ConfigFile.new()
	state.load(_state_path(dav["id"]))
	var remote := {}
	var remote_dirs := {}
	var listed: String = await _walk_remote(dav, root, "", remote, remote_dirs)
	if listed != "":
		return listed
	var here := {}
	var here_dirs := {}
	_walk_local(local, "", here, here_dirs)
	for d: String in remote_dirs:
		DirAccess.make_dir_recursive_absolute(local.path_join(d))
	events().progress.emit(dav["id"])
	var shown_at := Time.get_ticks_msec()
	var dirs := here_dirs.keys()
	dirs.sort()
	for d: String in dirs:
		if not remote_dirs.has(d):
			var made: Dictionary = await Dav.run("mkcol", dav, [_join(root, d)])
			if not made["ok"] and made["status"] != 405:  # 405: already exists
				return Dav.say(made)
	var names := {}
	for k: String in remote:
		names[k] = true
	for k: String in here:
		names[k] = true
	var order := names.keys()
	order.sort_custom(func(a: String, b: String) -> bool:  # pictures first: the gallery fills sooner
		var a_png := a.get_extension() == "png"
		var b_png := b.get_extension() == "png"
		if a_png != b_png:
			return a_png
		return a < b)
	for rel: String in order:
		if _cancel.has(dav["id"]):
			return "cancelled"
		if Time.get_ticks_msec() - shown_at > 3000:
			shown_at = Time.get_ticks_msec()
			_save_state(state, dav["id"], false)
			events().progress.emit(dav["id"])
		var l: Dictionary = here.get(rel, {})
		var r: Dictionary = remote.get(rel, {})
		var last: Array = state.get_value("files", rel, [])  # [local size, local mtime, remote etag]
		var l_changed: bool = last.is_empty() or l.is_empty() or l["size"] != last[0] or l["mtime"] != last[1]
		var r_changed: bool = last.is_empty() or r.is_empty() or r["etag"] != last[2]
		var lp := local.path_join(rel)
		var rp := _join(root, rel)
		var failed := ""
		if not l.is_empty() and r.is_empty():
			if not last.is_empty() and not l_changed:
				_trash_local(local, rel)
				state.erase_section_key("files", rel)
				report["deleted"].append(rel)
				continue
			failed = await _up(dav, lp, rp, rel, state, report)
		elif l.is_empty() and not r.is_empty():
			if not last.is_empty() and not r_changed:
				var moved: Dictionary = await _trash_remote(dav, root, rel)
				if not moved["ok"]:
					return Dav.say(moved)
				state.erase_section_key("files", rel)
				report["deleted"].append(rel)
				continue
			failed = await _down(dav, rp, lp, rel, r, state, report)
		elif not l.is_empty() and not r.is_empty():
			if last.is_empty() and l["size"] == r["size"]:
				_remember(state, rel, lp, r["etag"])  # first sync, same size on both sides: same file
			elif l_changed and r_changed:
				var copy := _conflict_name(rel)
				var got: Dictionary = await Dav.run("get", dav, [rp, local.path_join(copy)])
				if not got["ok"]:
					return Dav.say(got)
				report["conflicts"].append(rel)
				failed = await _up(dav, lp, rp, rel, state, report)
				if failed == "":
					failed = await _up(dav, local.path_join(copy), _join(root, copy), copy, state, report)
			elif l_changed:
				failed = await _up(dav, lp, rp, rel, state, report)
			elif r_changed:
				failed = await _down(dav, rp, lp, rel, r, state, report)
		if failed != "":
			_save_state(state, dav["id"], false)
			return failed
	_save_state(state, dav["id"], true)
	return ""


static func _up(dav: Dictionary, lp: String, rp: String, rel: String, state: ConfigFile, report: Dictionary) -> String:
	var put: Dictionary = await Dav.run("put", dav, [lp, rp])
	if not put["ok"]:
		return Dav.say(put)
	var etag: String = put["etag"]
	if etag == "":  # some servers send none on PUT: ask
		var looked: Dictionary = await Dav.run("check", dav, [rp])
		if looked["ok"] and not looked["entries"].is_empty():
			etag = looked["entries"][0]["etag"]
	_remember(state, rel, lp, etag)
	report["up"].append(rel)
	return ""


static func _down(dav: Dictionary, rp: String, lp: String, rel: String, r: Dictionary, state: ConfigFile, report: Dictionary) -> String:
	var got: Dictionary = await Dav.run("get", dav, [rp, lp])
	if not got["ok"]:
		return Dav.say(got)
	_remember(state, rel, lp, r["etag"])
	report["down"].append(rel)
	return ""


static func _remember(state: ConfigFile, rel: String, lp: String, etag: String) -> void:
	state.set_value("files", rel, [FileAccess.get_size(lp), FileAccess.get_modified_time(lp), etag])


static func _save_state(state: ConfigFile, id: String, whole: bool) -> void:
	if whole:
		state.set_value("sync", "at", int(Time.get_unix_time_from_system()))
	DirAccess.make_dir_recursive_absolute(_state_path(id).get_base_dir())
	state.save(_state_path(id))


## Returns "" or the error.
static func _walk_remote(dav: Dictionary, root: String, rel: String, files: Dictionary, dirs: Dictionary) -> String:
	var listed: Dictionary = await Dav.run("list", dav, [_join(root, rel)])
	if not listed["ok"]:
		return Dav.say(listed)
	for e: Dictionary in listed["entries"]:
		var path: String = e["path"]
		var mine := path.trim_prefix(root + "/") if root != "" else path
		if mine == path and root != "":
			continue
		if mine.get_file().begins_with("."):
			continue
		if e["dir"]:
			dirs[mine] = true
			var deeper: String = await _walk_remote(dav, root, mine, files, dirs)
			if deeper != "":
				return deeper
		elif not mine.ends_with(".part"):
			files[mine] = {"size": e["size"], "etag": e["etag"] if e["etag"] != "" else "%d-%d" % [e["size"], e["mtime"]]}
	return ""


static func _walk_local(local: String, rel: String, files: Dictionary, dirs: Dictionary) -> void:
	var at := local.path_join(rel)
	for d in DirAccess.get_directories_at(at):
		if d.begins_with("."):
			continue
		var sub := d if rel == "" else rel.path_join(d)
		dirs[sub] = true
		_walk_local(local, sub, files, dirs)
	for f in DirAccess.get_files_at(at):
		if f.begins_with(".") or f.ends_with(".part"):
			continue
		var path := f if rel == "" else rel.path_join(f)
		var full := local.path_join(path)
		files[path] = {"size": FileAccess.get_size(full), "mtime": FileAccess.get_modified_time(full)}


static func _join(root: String, rel: String) -> String:
	return rel if root == "" else root if rel == "" else root + "/" + rel


static func _conflict_name(rel: String) -> String:
	var stamp := Time.get_datetime_string_from_system().replace("T", " ").replace(":", "-")
	return "%s (server copy %s).%s" % [rel.get_basename(), stamp, rel.get_extension()]


static func _trash_local(local: String, rel: String) -> void:
	var trash := local.path_join(".trash")
	DirAccess.make_dir_recursive_absolute(trash)
	var to := trash.path_join(rel.get_file())
	var n := 1
	while FileAccess.file_exists(to):
		n += 1
		to = trash.path_join("%s %d.%s" % [rel.get_file().get_basename(), n, rel.get_extension()])
	DirAccess.rename_absolute(local.path_join(rel), to)


static func _trash_remote(dav: Dictionary, root: String, rel: String) -> Dictionary:
	await Dav.run("mkcol", dav, [_join(root, ".trash")])
	var stamp := str(int(Time.get_unix_time_from_system()))
	return await Dav.run("move", dav, [_join(root, rel), _join(root, ".trash/%s %s" % [stamp, rel.get_file()])])


static func drop_copy(id: String) -> void:
	if _running.has(id):
		_cancel[id] = true  # run() deletes the copy once the sync stops
		return
	_remove_tree(Dav.DIR.path_join(id))
	_status.erase(id)


static func _remove_tree(path: String) -> void:
	for d in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(d))
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	DirAccess.remove_absolute(path)
