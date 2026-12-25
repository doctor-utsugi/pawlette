class_name Sync
extends RefCounted

## Two-way sync of the drawings with a folder that something else carries
## to other devices (Syncthing, Nextcloud, Dropbox, Drive's desktop app):
## Pawlette needs no account or server of its own.
##
## Each drawing (.can or .dgc, its .png thumbnail beside it), in the gallery's folders too,
## goes the way it changed
## since the last sync, which a state file remembers by modification time,
## and by content where the time cannot tell (it has one-second steps, and a
## copy can land in the second the last sync was recorded).
## Changed on both sides: the other side's copy is kept beside it as a
## conflict copy, nothing is overwritten unseen. Deleted on one side and
## unchanged on the other: the deletion follows, into a .trash folder
## rather than gone.

const STATE := "user://sync.cfg"


## {"up": [names], "down": [names], "conflicts": [names], "deleted": [names], "error": String}
static func run(local_dir: String, remote_dir: String, state_path := STATE) -> Dictionary:
	var report := {"up": [], "down": [], "conflicts": [], "deleted": [], "error": ""}
	if remote_dir == "":
		report["error"] = "no folder"
		return report
	if DirAccess.make_dir_recursive_absolute(remote_dir) != OK and not DirAccess.dir_exists_absolute(remote_dir):
		report["error"] = "cannot open %s" % remote_dir
		return report
	DirAccess.make_dir_recursive_absolute(local_dir)
	var state := ConfigFile.new()
	SafeCfg.load(state, state_path)
	var synced_at: int = state.get_value("sync", "at", 0)
	var names := {}  # paths inside the two folders: a drawing moved to a folder moves over there too
	for dir in [local_dir, remote_dir]:
		_drawings(dir, "", names)
	for name: String in names:
		var lp := local_dir.path_join(name)
		var rp := remote_dir.path_join(name)
		var l := Document.modified(lp) if FileAccess.file_exists(lp) else 0
		var r := Document.modified(rp) if FileAccess.file_exists(rp) else 0
		var last: Array = state.get_value("files", name, [])
		if last.size() < 4:
			last = []  # from before content was remembered: as never synced
		var l_changed: bool = last.is_empty() or _changed(lp, l, last[0], last[2], synced_at)
		var r_changed: bool = last.is_empty() or _changed(rp, r, last[1], last[3], synced_at)
		if Document.modified(lp) != l if FileAccess.file_exists(lp) else l != 0:
			continue  # saved here while this sync ran (it runs off the UI thread): left for the next one
		if l > 0 and r == 0:
			if not last.is_empty() and not l_changed:
				_trash(lp, local_dir)  # deleted over there, untouched here
				state.erase_section_key("files", name)
				report["deleted"].append(name)
				continue
			_copy(lp, rp)
			report["up"].append(name)
		elif r > 0 and l == 0:
			if not last.is_empty() and not r_changed:
				_trash(rp, remote_dir)
				state.erase_section_key("files", name)
				report["deleted"].append(name)
				continue
			_copy(rp, lp)
			report["down"].append(name)
		elif l_changed and r_changed:
			if FileAccess.get_md5(lp) != FileAccess.get_md5(rp):
				var copy := _conflict_name(local_dir, name)
				_copy(rp, local_dir.path_join(copy))
				_copy(lp, rp)
				_copy(local_dir.path_join(copy), remote_dir.path_join(copy))
				_remember(state, copy, local_dir, remote_dir)
				report["conflicts"].append(name)
		elif l_changed:
			_copy(lp, rp)
			report["up"].append(name)
		elif r_changed:
			_copy(rp, lp)
			report["down"].append(name)
		else:
			if l != last[0] or r != last[1]:  # same content, another time: remember it, no hashing next time
				state.set_value("files", name, [l, r, last[2], last[3]])
			continue
		_remember(state, name, local_dir, remote_dir)
	state.set_value("sync", "at", int(Time.get_unix_time_from_system()))
	SafeCfg.save(state, state_path)
	return report


## Whether a file differs from what the last sync left: by its time, and by its
## content when the time moved (a copy keeps it) or is too close to the sync to tell.
static func _changed(path: String, mtime: int, was_mtime: int, was_md5: String, synced_at: int) -> bool:
	if mtime == 0:
		return true
	if mtime != was_mtime:
		return FileAccess.get_md5(path) != was_md5
	return mtime >= synced_at - 1 and FileAccess.get_md5(path) != was_md5


static func _remember(state: ConfigFile, name: String, local_dir: String, remote_dir: String) -> void:
	var lp := local_dir.path_join(name)
	var rp := remote_dir.path_join(name)
	state.set_value("files", name, [Document.modified(lp), Document.modified(rp),
			FileAccess.get_md5(lp), FileAccess.get_md5(rp)])


static func _drawings(dir: String, rel: String, names: Dictionary) -> void:
	var at := dir.path_join(rel)
	for f in DirAccess.get_files_at(at):
		if Document.is_drawing(f):
			names[rel.path_join(f)] = true
	for d in DirAccess.get_directories_at(at):
		if not d.begins_with("."):  # .trash
			_drawings(dir, rel.path_join(d), names)


## A drawing and its thumbnail.
static func _copy(from: String, to: String) -> void:
	DirAccess.make_dir_recursive_absolute(to.get_base_dir())
	DirAccess.copy_absolute(from, to)
	var thumb := from.get_basename() + ".png"
	if FileAccess.file_exists(thumb):
		DirAccess.copy_absolute(thumb, to.get_basename() + ".png")


static func _trash(path: String, dir: String) -> void:
	var trash := dir.path_join(".trash")
	DirAccess.make_dir_recursive_absolute(trash)
	DirAccess.rename_absolute(path, trash.path_join(path.get_file()))
	var thumb := path.get_basename() + ".png"
	if FileAccess.file_exists(thumb):
		DirAccess.rename_absolute(thumb, trash.path_join(thumb.get_file()))


static func _conflict_name(dir: String, name: String) -> String:
	var stamp := Time.get_datetime_string_from_system().replace(":", "-").replace("T", " ")
	var ext := name.get_extension()
	var copy := "%s (other device %s).%s" % [name.get_basename(), stamp, ext]
	var k := 2
	while FileAccess.file_exists(dir.path_join(copy)):
		copy = "%s (other device %s %d).%s" % [name.get_basename(), stamp, k, ext]
		k += 1
	return copy
