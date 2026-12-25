class_name Fonts
extends RefCounted

## The faces lettering can be set in: Godot's own default, the bundled ones, the user's (a TTF
## or OTF imported into user://fonts, "file:<name>") and the system's ("sys:<family>").

const DIR := "user://fonts"
## The faces that come with the app: Inter for the interface, and for lettering free comic faces,
## each under the SIL Open Font License 1.1 (their licences beside them in fonts/comic).
const BUNDLED := {"inter": "res://fonts/Inter.ttf",
		"comic_neue": "res://fonts/comic/ComicNeue-Regular.ttf", "comic_neue_bold": "res://fonts/comic/ComicNeue-Bold.ttf",
		"shantell": "res://fonts/comic/ShantellSans.ttf", "patrick_hand": "res://fonts/comic/PatrickHand-Regular.ttf",
		"kalam": "res://fonts/comic/Kalam-Regular.ttf", "bangers": "res://fonts/comic/Bangers-Regular.ttf",
		"mochiy_pop": "res://fonts/comic/MochiyPopOne-Regular.ttf"}
const BUNDLED_NAMES := {"inter": "Inter", "comic_neue": "Comic Neue (dialogue)", "comic_neue_bold": "Comic Neue Bold (shouts)",
		"shantell": "Shantell Sans (comic lettering)", "patrick_hand": "Patrick Hand (hand-lettered)", "kalam": "Kalam (handwriting)",
		"bangers": "Bangers (sound effects, titles)", "mochiy_pop": "Mochiy Pop One (Japanese, manga)"}
static var _cache := {}


static var _system: Array = []
static var _system_task := -1  # the worker listing the system's faces
static var _system_job := {}
static var _system_done := false


## Starts listing the system's faces on a worker thread (slow on a tablet); once is enough.
static func warm() -> void:
	if _system_task >= 0 or _system_done:
		return
	var job := {}
	_system_job = job
	_system_task = WorkerThreadPool.add_task(_list_system.bind(job))


static func _list_system(job: Dictionary) -> void:
	var names := Array(OS.get_system_fonts())
	names.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	var found := []
	for n: String in names:
		found.append(["sys:" + n, n])
	job["found"] = found


## Whether the system's faces are listed; starts the listing when it has not been.
static func system_ready() -> bool:
	if _system_done:
		return true
	warm()
	if not WorkerThreadPool.is_task_completed(_system_task):
		return false
	WorkerThreadPool.wait_for_task_completion(_system_task)
	_system = _system_job.get("found", [])
	_system_done = true
	return true


## [id, name] for every face there is, the default first, the system's last
## (left out until the worker has listed them: see system_ready).
static func all() -> Array:
	var out := [["", "Default"]]
	for id: String in BUNDLED:
		out.append([id, BUNDLED_NAMES.get(id, id)])
	var d := DirAccess.open(DIR)
	if d:
		for f in d.get_files():
			if f.get_extension().to_lower() in ["ttf", "otf"]:
				out.append(["file:" + f.get_basename(), f.get_basename()])
	system_ready()
	out.append_array(_system)
	return out


## CSP's mixing font, as an id: Latin letters and digits in `latin`, every other character in
## `main` (the Latin face falls back to it for what it lacks). No `latin`: `main` alone.
static func mixed(latin: String, main: String) -> String:
	return main if latin == "" or latin == main else "mix:%s|%s" % [latin, main]


static func main_of(id: String) -> String:
	return id.get_slice("|", 1) if id.begins_with("mix:") else id


static func latin_of(id: String) -> String:
	return id.trim_prefix("mix:").get_slice("|", 0) if id.begins_with("mix:") else ""


static func name_of(id: String) -> String:
	var name := _name(main_of(id), "Default")
	return name if latin_of(id) == "" else "%s + %s" % [name, _name(latin_of(id), "?")]


## One face's name without listing every face; a system face before the list is ready goes by its family.
static func _name(id: String, missing: String) -> String:
	if id == "":
		return "Default"
	if BUNDLED.has(id):
		return BUNDLED_NAMES.get(id, id)
	if id.begins_with("file:"):
		for f in DirAccess.get_files_at(DIR):
			if f.get_extension().to_lower() in ["ttf", "otf"] and "file:" + f.get_basename() == id:
				return f.get_basename()
		return missing
	if id.begins_with("sys:"):
		if not system_ready():
			return id.trim_prefix("sys:")
		for f: Array in _system:
			if f[0] == id:
				return f[1]
	return missing


## Every face falls back to Mochiy Pop One for what it lacks (kana, kanji, full-width marks).
static func font(id: String) -> Font:
	if not _cache.has(id):
		var fv := FontVariation.new()
		if id.begins_with("mix:"):
			fv.base_font = _load(latin_of(id))
			fv.fallbacks = [_load(main_of(id)), load(BUNDLED["mochiy_pop"])]
		else:
			fv.base_font = _load(id)
			if id != "mochiy_pop":
				fv.fallbacks = [load(BUNDLED["mochiy_pop"])]
		_cache[id] = fv
	return _cache[id]


## The face itself, no fallbacks; a face that went missing reads in the default.
static func _load(id: String) -> Font:
	var f: Font = null
	if BUNDLED.has(id):
		f = load(BUNDLED[id])
	elif id.begins_with("sys:"):
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray([id.trim_prefix("sys:")])
		f = sf
	elif id.begins_with("file:"):
		for ext in ["ttf", "otf"]:
			var path: String = DIR + "/" + id.trim_prefix("file:") + "." + ext
			if FileAccess.file_exists(path):
				var ff := FontFile.new()
				if ff.load_dynamic_font(path) == OK:
					f = ff
				break
	return f if f else ThemeDB.fallback_font


## A font file copied in among the user's faces; its id, or "".
static func import_font(path: String) -> String:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() < 12:
		return ""
	var ext := "otf" if bytes[0] == 0x4F and bytes[1] == 0x54 else "ttf"  # "OTTO" opens a CFF face
	var name := path.uri_decode().get_file().get_basename()  # a picked content:// path comes percent-encoded
	if name == "" or name.is_valid_int():
		name = "font_%d" % Time.get_unix_time_from_system()  # a picked content:// file has no name to go by
	DirAccess.make_dir_recursive_absolute(DIR)
	var f := FileAccess.open(DIR + "/" + name + "." + ext, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_buffer(bytes)
	f.close()
	_cache.erase("file:" + name)
	return "file:" + name
