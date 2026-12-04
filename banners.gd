class_name Banners
extends RefCounted

## The desktop launch window's artwork: one approved submission a week, from the loader-art
## branch (see loader-art.yml), downloaded after a launch for the next one.

const REMOTE := "https://raw.githubusercontent.com/doctor-utsugi/pawlette/loader-art/"
const SUBMIT_URL := "https://github.com/doctor-utsugi/pawlette/issues/new?template=loader.yml"
const CACHE := "user://loader_art/"
const FALLBACK := {"file": "default.svg"}


static func of_week() -> Dictionary:
	var list := _entries(FileAccess.get_file_as_string(CACHE + "banners.json") if FileAccess.file_exists(CACHE + "banners.json") else "")
	if list.is_empty():
		return FALLBACK
	var entry: Dictionary = list[_week() % list.size()]
	return entry if FileAccess.file_exists(_cached(entry)) else FALLBACK


static func picture(entry: Dictionary) -> Texture2D:
	if entry != FALLBACK:
		var img := Image.new()
		if img.load_png_from_buffer(FileAccess.get_file_as_bytes(_cached(entry))) == OK:
			return ImageTexture.create_from_image(img)
	return load("res://banners/default.svg")


## "Title by Artist", or "" for an entry that credits nobody.
static func credit(entry: Dictionary) -> String:
	if String(entry.get("artist", "")) == "":
		return ""
	var title := String(entry.get("title", ""))
	return "%s by %s" % [title, entry["artist"]] if title != "" else "Art by %s" % entry["artist"]


## Fetches the list and this week's and next week's pictures; what left the list is deleted.
static func refresh(host: Node) -> void:
	var body := await _fetch(host, REMOTE + "banners.json", 1 << 20)
	var text := body.get_string_from_utf8()
	if body.is_empty() or not JSON.parse_string(text) is Array:
		return  # offline or nothing published yet: keep what there is
	DirAccess.make_dir_recursive_absolute(CACHE)
	var list := _entries(text)
	var names := list.map(func(e: Dictionary) -> String: return _cached(e).get_file())
	for file in DirAccess.get_files_at(CACHE):
		if file.ends_with(".png") and not names.has(file):
			DirAccess.remove_absolute(CACHE + file)
	_store(CACHE + "banners.json", body)
	for ahead in 2:
		if list.is_empty():
			return
		var entry: Dictionary = list[(_week() + ahead) % list.size()]
		if not FileAccess.file_exists(_cached(entry)) and is_instance_valid(host):
			var png := await _fetch(host, REMOTE + String(entry["file"]), 8 << 20)
			if not png.is_empty():
				_store(_cached(entry), png)


## Only entries whose file is art/<number>.png: the name becomes a path on disk.
static func _entries(text: String) -> Array:
	var read: Variant = JSON.parse_string(text) if text != "" else null
	var wanted := RegEx.create_from_string("^art/[0-9]+\\.png$")
	return (read if read is Array else []).filter(func(e: Variant) -> bool:
		return e is Dictionary and wanted.search(String(e.get("file", ""))) != null)


static func _cached(entry: Dictionary) -> String:
	return CACHE + String(entry.get("file", "")).get_file()


static func _week() -> int:
	@warning_ignore("integer_division")
	return (int(Time.get_unix_time_from_system()) + 3 * 86400) / (7 * 86400)  # weeks from Monday


static func _fetch(host: Node, url: String, limit: int) -> PackedByteArray:
	var http := HTTPRequest.new()
	http.timeout = 30.0
	http.body_size_limit = limit
	host.add_child(http)
	if http.request(url) != OK:
		http.queue_free()
		return PackedByteArray()
	var got: Array = await http.request_completed
	http.queue_free()
	return got[3] if got[0] == HTTPRequest.RESULT_SUCCESS and got[1] == 200 else PackedByteArray()


static func _store(path: String, data: PackedByteArray) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_buffer(data)
