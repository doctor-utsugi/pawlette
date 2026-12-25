class_name DavSync
extends RefCounted

## Recursive two-way sync of a WebDAV place with its local copy, which the gallery uses as
## a plain folder. Same rules as Sync: changes by size+mtime / ETag, conflicts and .trash.

signal finished(place_id: String)
signal progress(place_id: String)  # the server's list is known, or files arrived mid-sync
signal arrived(place_id: String, rel: String)  # one file downloaded

const PARALLEL := 4

static var _running := {}
static var _cancel := {}  # places taken off the list while syncing
static var _remote := {}  # id: {rel: {size, etag, mtime}}, the server's files at the last listing
static var _remote_dirs := {}  # id: {rel: true}
static var _told_at := 0
static var _want := {}  # id: rels the gallery shows, downloaded before the rest
static var _status := {}  # id: {"at": last good sync, "error"}
static var _events: DavSync = null
static var _saving := {}  # id: the worker task writing its state file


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


static func remote_of(id: String) -> Dictionary:
	_load_listing(id)
	return _remote.get(id, {})


static func remote_dirs_of(id: String) -> Dictionary:
	_load_listing(id)
	return _remote_dirs.get(id, {})


## The server's list as the last finished sync left it, in the system's cache folder:
## clearing the app's cache drops it, and the next sync lists the server again.
static func listing_path(id: String) -> String:
	return OS.get_cache_dir().path_join("dav-%s-listing.json" % id)


static func _load_listing(id: String) -> void:
	if _remote.has(id) or not FileAccess.file_exists(listing_path(id)):
		return
	_keep_listing(id, _read_listing(listing_path(id)))


## As _load_listing, the file read and parsed on a worker thread.
static func _load_listing_off(id: String) -> void:
	if _remote.has(id) or not FileAccess.file_exists(listing_path(id)):
		return
	var path := listing_path(id)
	var job := {}
	await _off_thread(func() -> void: job["read"] = _read_listing(path))
	if not _remote.has(id):  # the gallery may have read it meanwhile
		_keep_listing(id, job["read"])


## Touches no shared state: safe on a worker thread.
static func _read_listing(path: String) -> Dictionary:
	var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if read is Dictionary and read.get("files") is Dictionary and read.get("dirs") is Dictionary:
		for rel: String in read["files"]:  # JSON numbers come back as floats
			var r: Dictionary = read["files"][rel]
			r["size"] = int(r.get("size", 0))
			r["mtime"] = int(r.get("mtime", 0))
		return read
	return {}


static func _keep_listing(id: String, read: Dictionary) -> void:
	if not read.is_empty():
		_remote[id] = read["files"]
		_remote_dirs[id] = read["dirs"]


## Written on a worker thread; nothing changes the lists once the server's listing is done.
static func _save_listing(id: String, files: Dictionary, dirs: Dictionary) -> void:
	var path := listing_path(id)
	await _off_thread(func() -> void:
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f:
			f.store_string(JSON.stringify({"files": files, "dirs": dirs})))


## Runs `work` on a worker thread, the frames going on meanwhile.
static func _off_thread(work: Callable) -> void:
	var task := WorkerThreadPool.add_task(work)
	var tree := Engine.get_main_loop() as SceneTree
	while not WorkerThreadPool.is_task_completed(task):
		await tree.process_frame
	WorkerThreadPool.wait_for_task_completion(task)


static func want(id: String, rels: Array) -> void:
	_want[id] = rels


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
		if SafeCfg.load(state, _state_path(id)) == OK:
			at = state.get_value("sync", "at", 0)
			if at > 0:
				s["at"] = at  # read once: the gallery asks on every refresh
				_status[id] = s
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
		_forget(id)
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
	var state_path := _state_path(dav["id"])
	await _off_thread(func() -> void: SafeCfg.load(state, state_path))
	var remote := {}
	var remote_dirs := {}
	await _load_listing_off(dav["id"])
	if not _remote.has(dav["id"]):  # nothing kept: the gallery shows the new list folder by folder
		_remote[dav["id"]] = remote
		_remote_dirs[dav["id"]] = remote_dirs
	var listed: String = await _walk_remote(dav, root, "", remote, remote_dirs)
	if listed != "":
		return listed
	if _cancel.has(dav["id"]):
		return "cancelled"
	_remote[dav["id"]] = remote
	_remote_dirs[dav["id"]] = remote_dirs
	await _save_listing(dav["id"], remote, remote_dirs)
	var here := {}
	var here_dirs := {}
	await _off_thread(func() -> void: _walk_local(local, "", here, here_dirs))
	var tree := Engine.get_main_loop() as SceneTree
	_real_times(state, here)
	for d: String in remote_dirs:
		DirAccess.make_dir_recursive_absolute(local.path_join(d))
	events().progress.emit(dav["id"])
	var shown_at := Time.get_ticks_msec()
	var dirs := here_dirs.keys()
	dirs.sort()
	var synced_dirs: Array = state.get_value("dirs", "all", [])
	var gone_dirs: Array[String] = []
	var made_dirs: Array[String] = []
	for d: String in dirs:
		if not remote_dirs.has(d):
			if synced_dirs.has(d) and not _has_new(d, here, state):  # deleted on the server: not made again
				gone_dirs.append(d)
				continue
			var made: Dictionary = await Dav.run("mkcol", dav, [_join(root, d)])
			if not made["ok"] and made["status"] != 405:  # 405: already exists
				return Dav.say(made)
			made_dirs.append(d)
	var names := {}
	for k: String in remote:
		names[k] = true
	for k: String in here:
		names[k] = true
	var order := names.keys()
	order.sort_custom(func(a: String, b: String) -> bool:  # newest first, as the gallery shows them
		return _stamp(remote.get(a, {}), here.get(a, {})) > _stamp(remote.get(b, {}), here.get(b, {})))
	var ctx := {"dav": dav, "root": root, "local": local, "here": here, "remote": remote, "state": state,
			"report": report, "active": 0, "error": ""}
	var queued := {}
	for rel: String in order:
		queued[rel] = true
	var at := 0
	while at < order.size() or ctx["active"] > 0:
		if _cancel.has(dav["id"]) and ctx["error"] == "":
			ctx["error"] = "cancelled"
		while ctx["active"] < PARALLEL and ctx["error"] == "":
			var rel := ""
			for w: String in _want.get(dav["id"], []):
				if queued.has(w):
					rel = w
					break
			while rel == "" and at < order.size():
				if queued.has(order[at]):
					rel = order[at]
				at += 1
			if rel == "":
				break
			queued.erase(rel)
			_start(rel, ctx)
		if ctx["error"] != "":
			at = order.size()  # let the ones running finish, start no more
		if Time.get_ticks_msec() - shown_at > 3000:
			shown_at = Time.get_ticks_msec()
			_save_state(state, dav["id"], false, false)
		await tree.process_frame
	if ctx["error"] != "":
		await _save_state(state, dav["id"], false)
		return ctx["error"]
	gone_dirs.reverse()  # the deepest first
	for d in gone_dirs:
		DirAccess.remove_absolute(local.path_join(d))  # only once its files went to the trash
	state.set_value("dirs", "all", remote_dirs.keys() + made_dirs)
	await _save_state(state, dav["id"], true)
	return ""


## Once: states written with Godot's file times, which on Android a move resets,
## take the real ones where the size still matches, so no file looks changed.
static func _real_times(state: ConfigFile, here: Dictionary) -> void:
	if state.get_value("sync", "real_times", false):
		return
	for rel: String in here:
		var last: Array = state.get_value("files", rel, [])
		if last.size() >= 3 and here[rel]["size"] == last[0]:
			state.set_value("files", rel, [last[0], here[rel]["mtime"], last[2]])
	state.set_value("sync", "real_times", true)


## Whether `dir` holds a file made or changed here since the last sync.
static func _has_new(dir: String, here: Dictionary, state: ConfigFile) -> bool:
	for rel: String in here:
		if rel.begins_with(dir + "/"):
			var last: Array = state.get_value("files", rel, [])
			if last.is_empty() or here[rel]["size"] != last[0] or here[rel]["mtime"] != last[1]:
				return true
	return false


static func _stamp(r: Dictionary, l: Dictionary) -> int:
	return r.get("mtime", l.get("mtime", 0))


static func _start(rel: String, ctx: Dictionary) -> void:
	ctx["active"] += 1
	var err: String = await _one(rel, ctx)
	ctx["active"] -= 1
	if err != "" and ctx["error"] == "":
		ctx["error"] = err


## One file's turn: up, down, both kept or moved to .trash. Returns "" or the error.
static func _one(rel: String, ctx: Dictionary) -> String:
	var dav: Dictionary = ctx["dav"]
	var root: String = ctx["root"]
	var local: String = ctx["local"]
	var state: ConfigFile = ctx["state"]
	var report: Dictionary = ctx["report"]
	var l: Dictionary = ctx["here"].get(rel, {})
	var r: Dictionary = ctx["remote"].get(rel, {})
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
			return ""
		failed = await _up(dav, lp, rp, rel, state, report)
	elif l.is_empty() and not r.is_empty():
		if not last.is_empty() and not r_changed:
			var moved: Dictionary = await _trash_remote(dav, root, rel)
			if not moved["ok"]:
				return Dav.say(moved)
			state.erase_section_key("files", rel)
			report["deleted"].append(rel)
			return ""
		failed = await _down(dav, rp, lp, rel, r, state, report)
		if failed == "":
			events().arrived.emit(dav["id"], rel)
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
			if failed == "":
				events().arrived.emit(dav["id"], rel)
	return failed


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
	state.set_value("files", rel, [FileAccess.get_size(lp), Document.modified(lp), etag])


## The text is taken here and written on a worker thread, one write per place at a time:
## a mid-sync save (`wait` false) is skipped while the last one is still being written.
static func _save_state(state: ConfigFile, id: String, whole: bool, wait := true) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if _saving.has(id) and not wait:
		return
	while _saving.has(id):
		await tree.process_frame
	if whole:
		state.set_value("sync", "at", int(Time.get_unix_time_from_system()))
	var path := _state_path(id)
	var text := state.encode_to_text()
	_saving[id] = true
	await _off_thread(func() -> void:
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		SafeCfg.save_text(text, path))
	_saving.erase(id)


## Returns "" or the error.
static func _walk_remote(dav: Dictionary, root: String, rel: String, files: Dictionary, dirs: Dictionary) -> String:
	var listed: Dictionary = await Dav.run("list", dav, [_join(root, rel)])
	if not listed["ok"]:
		return Dav.say(listed)
	var deeper_dirs: Array[String] = []
	for e: Dictionary in listed["entries"]:
		var path: String = e["path"]
		var mine := path.trim_prefix(root + "/") if root != "" else path
		if mine == path and root != "":
			continue
		if mine.get_file().begins_with("."):
			continue
		if e["dir"]:
			dirs[mine] = true
			deeper_dirs.append(mine)
		elif not mine.ends_with(".part"):
			files[mine] = {"size": e["size"], "mtime": e["mtime"],
					"etag": e["etag"] if e["etag"] != "" else "%d-%d" % [e["size"], e["mtime"]]}
	if Time.get_ticks_msec() - _told_at > 500:
		_told_at = Time.get_ticks_msec()
		events().progress.emit(dav["id"])
	for d in deeper_dirs:
		var deeper: String = await _walk_remote(dav, root, d, files, dirs)
		if deeper != "":
			return deeper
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
		files[path] = {"size": FileAccess.get_size(full), "mtime": Document.modified(full)}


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
	_forget(id)


static func _forget(id: String) -> void:
	_remove_tree(Dav.DIR.path_join(id))
	DirAccess.remove_absolute(listing_path(id))
	_remote.erase(id)
	_remote_dirs.erase(id)
	_want.erase(id)
	_status.erase(id)


static func _remove_tree(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.include_hidden = true  # the .trash too, or the folder stays
	for d in dir.get_directories():
		_remove_tree(path.path_join(d))
	for f in dir.get_files():
		DirAccess.remove_absolute(path.path_join(f))
	DirAccess.remove_absolute(path)
