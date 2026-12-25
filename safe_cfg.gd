class_name SafeCfg
extends RefCounted

## ConfigFiles written so a reboot cannot wipe them. A file written in place and lost before the
## system wrote it out came back as zeros (the tablet's settings and sync state, 24 Dec 2026):
## the app started from defaults and saved them over it. Here a file is written whole beside
## the old one and put in its place, and the last good one is kept as .bak to read instead.


static func save(cfg: ConfigFile, path: String, pass_key := "") -> Error:
	var tmp := path + ".tmp"
	var err := cfg.save(tmp) if pass_key == "" else cfg.save_encrypted_pass(tmp, pass_key)
	if err != OK:
		return err
	if FileAccess.file_exists(path) and _readable(path, pass_key):
		DirAccess.copy_absolute(path, path + ".bak")
	return DirAccess.rename_absolute(tmp, path)


## As save, from the text of ConfigFile.encode_to_text (the same as it writes): a worker thread
## can write it while the main thread goes on changing the ConfigFile.
static func save_text(text: String, path: String) -> Error:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(text)
	f.close()
	if FileAccess.file_exists(path) and _readable(path, ""):
		DirAccess.copy_absolute(path, path + ".bak")
	return DirAccess.rename_absolute(tmp, path)


## Reads `path`, or its last good copy when it is missing or unreadable (zeros, cut short).
static func load(cfg: ConfigFile, path: String, pass_key := "") -> Error:
	for p in [path, path + ".bak", path + ".tmp"]:
		if FileAccess.file_exists(p) and _read(cfg, p, pass_key) == OK:
			if p != path:
				print("PENCFG recovered=%s from=%s" % [path, p])
			return OK
	cfg.clear()
	return ERR_FILE_NOT_FOUND if not FileAccess.file_exists(path) else ERR_FILE_CORRUPT


static func _read(cfg: ConfigFile, p: String, pass_key: String) -> Error:
	cfg.clear()
	var err := cfg.load(p) if pass_key == "" else cfg.load_encrypted_pass(p, pass_key)
	if err == OK and cfg.get_sections().is_empty() and FileAccess.get_size(p) > 0 and pass_key == "":
		return ERR_FILE_CORRUPT  # zeros read as an empty file
	return err


static func _readable(p: String, pass_key: String) -> bool:
	return _read(ConfigFile.new(), p, pass_key) == OK
