class_name PluginStore
extends Node

## Downloads plugins from the catalog SOURCE names: RSA-signed catalog,
## each file checked by size and SHA-256 before installing.

signal listed(entries: Array, error: String)
signal finished(id: String, error: String)
signal icons_ready

const SOURCE := "res://plugins_bundled/source.cfg"  # [catalog] url="https://.../catalog.json"
const PUBLIC_KEY := "res://plugins_bundled/catalog_key.pub"
const MAX_FILE := 512 * 1024 * 1024
const ICONS := "user://plugin_icons"  # the catalog's, kept by their hash

var entries: Array = []  # the last catalog read
var downloading := ""  # the id being installed
var _http: HTTPRequest
var _icons: HTTPRequest
var _fetching_icons := false
var _total := 0
var _got := 0  # bytes of the files already in


## The catalog's address, "" if this build names none.
static func catalog_url() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(SOURCE) != OK:
		return ""
	var url := str(cfg.get_value("catalog", "url", ""))
	return url if url.begins_with("https://") else ""


func _ready() -> void:
	_http = HTTPRequest.new()
	_http.use_threads = true
	_http.download_chunk_size = 262144
	add_child(_http)
	_icons = HTTPRequest.new()
	add_child(_icons)


func fetch() -> void:
	var url := catalog_url()
	if url == "":
		listed.emit([], "This build names no plugin source.")
		return
	_http.cancel_request()
	_http.download_file = ""
	var catalog := await _body(url)
	var signature := await _body(url.get_basename() + ".sig") if not catalog.is_empty() else PackedByteArray()
	if catalog.is_empty() or signature.is_empty():
		listed.emit([], "The plugin list could not be read. Check the connection and refresh.")
		return
	if not _signed(catalog, signature):
		listed.emit([], "The plugin list is not signed as expected: it is not used.")
		return
	var v: Variant = JSON.parse_string(catalog.get_string_from_utf8())
	var list: Array = v.get("plugins", []) if v is Dictionary else []
	entries = list.filter(func(e: Variant) -> bool: return _usable(e))
	print("PENPLUGIN catalog entries=%d" % entries.size())
	listed.emit(entries, "")
	_fetch_icons()


## The catalog's file entry for `e`'s icon, {} if it names none.
static func _icon_file(e: Dictionary) -> Dictionary:
	for f: Dictionary in e["files"]:
		if f["name"] == str(e.get("icon", "")) and int(f["size"]) <= 1 << 20:
			return f
	return {}


## The before and after pictures (or the one picture) shown before installing; [] if it has none.
static func _preview_files(e: Dictionary) -> Array:
	var got: Variant = e.get("preview", [])
	if not (got is Array and got.size() in [1, 2]):
		return []
	for f: Variant in got:
		if not (f is Dictionary and str(f.get("name", "")).ends_with(".png") and str(f.get("url", "")).begins_with("https://")
				and int(f.get("size", 0)) > 0 and int(f.get("size", 0)) <= 1 << 20 and str(f.get("sha256", "")).length() == 64):
			return []
	return got


static func _kept(f: Dictionary) -> String:
	return ICONS.path_join(str(f["sha256"]).to_lower().validate_filename() + ".png")


func entry_of(id: String) -> Dictionary:
	for e: Dictionary in entries:
		if e["id"] == id:
			return e
	return {}


## The icon of catalog entry `id`, if it has arrived.
func icon_of(id: String) -> Texture2D:
	var f := _icon_file(entry_of(id)) if not entry_of(id).is_empty() else {}
	return Plugins.icon_at(_kept(f)) if not f.is_empty() else null


## Its preview pictures, once all of them have arrived.
func preview_of(id: String) -> Array:
	var e := entry_of(id)
	var out := []
	for f: Dictionary in _preview_files(e) if not e.is_empty() else []:
		var t := Plugins.icon_at(_kept(f))
		if t == null:
			return []
		out.append(t)
	return out


func _fetch_icons() -> void:
	if _fetching_icons:
		return
	_fetching_icons = true
	var arrived := false
	DirAccess.make_dir_recursive_absolute(ICONS)
	var wanted := []
	for e: Dictionary in entries.duplicate():
		var f := _icon_file(e)
		if not f.is_empty():
			wanted.append(f)
		wanted.append_array(_preview_files(e))
	for f: Dictionary in wanted:
		var sha := str(f["sha256"]).to_lower()
		var path := _kept(f)
		if FileAccess.file_exists(path):
			continue
		_icons.download_file = path
		if _icons.request(f["url"]) != OK:
			continue
		var r: Array = await _icons.request_completed
		if r[0] == HTTPRequest.RESULT_SUCCESS and r[1] == 200 and await _sha256(path) == sha:
			arrived = true
		else:
			DirAccess.remove_absolute(path)
	_fetching_icons = false
	if arrived:
		icons_ready.emit()



## The file's SHA-256, hashed on a worker thread (a plugin's files run to tens of MB).
func _sha256(path: String) -> String:
	var job := {}
	var task := WorkerThreadPool.add_task(func() -> void: job["sha"] = FileAccess.get_sha256(path))
	while not WorkerThreadPool.is_task_completed(task):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	return job["sha"]


func _body(url: String) -> PackedByteArray:
	if _http.request(url) != OK:
		return PackedByteArray()
	var r: Array = await _http.request_completed
	if r[0] != HTTPRequest.RESULT_SUCCESS or r[1] != 200:
		print("PENPLUGIN fetch result=%d code=%d" % [r[0], r[1]])
		return PackedByteArray()
	return r[3]


func _signed(data: PackedByteArray, signature: PackedByteArray) -> bool:
	var key := CryptoKey.new()
	if key.load_from_string(FileAccess.get_file_as_string(PUBLIC_KEY), true) != OK:
		return false
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(data)
	return Crypto.new().verify(HashingContext.HASH_SHA256, context.finish(), signature, key)


## A catalog entry whose engine this app has and whose files are named safely.
func _usable(e: Variant) -> bool:
	if not (e is Dictionary and Plugins.safe_id(str(e.get("id", ""))) and e.get("engine") in Plugins.ENGINES and e.get("files") is Array):
		return false
	return e["files"].all(func(f: Variant) -> bool:
		return f is Dictionary and Plugins.safe_file(str(f.get("name", ""))) and str(f.get("url", "")).begins_with("https://") \
				and int(f.get("size", 0)) > 0 and int(f.get("size", 0)) <= MAX_FILE and str(f.get("sha256", "")).length() == 64)


static func size_of(entry: Dictionary) -> int:
	var total := 0
	for f: Dictionary in entry["files"]:
		total += int(f["size"])
	return total


## 0..1 of the plugin being downloaded.
func progress() -> float:
	return clampf(float(_got + _http.get_downloaded_bytes()) / maxi(_total, 1), 0.0, 1.0) if downloading != "" else 0.0


func install(entry: Dictionary) -> void:
	if downloading != "":
		return
	var id: String = entry["id"]
	downloading = id
	_total = size_of(entry)
	_got = 0
	var tmp := Plugins.INSTALLED.path_join("." + id)
	Plugins.delete_dir(tmp)
	DirAccess.make_dir_recursive_absolute(tmp)
	for f: Dictionary in entry["files"]:
		var path := tmp.path_join(f["name"])
		_http.download_file = path
		if _http.request(f["url"]) != OK:
			_end(id, tmp, "The download could not start")
			return
		var r: Array = await _http.request_completed
		_http.download_file = ""
		if downloading != id:
			return  # cancelled
		if r[0] != HTTPRequest.RESULT_SUCCESS or r[1] != 200:
			_end(id, tmp, "The download failed")
			return
		var file := FileAccess.open(path, FileAccess.READ)
		var fits := file != null and file.get_length() == int(f["size"])
		file = null  # closed before it is hashed
		if not fits or await _sha256(path) != str(f["sha256"]).to_lower():
			_end(id, tmp, "What arrived is not what the list says: not installed")
			return
		if downloading != id:
			return  # cancelled while it was checked
		_got += int(f["size"])
	var m := Plugins.read(tmp)
	if m.is_empty() or m["id"] != id:
		_end(id, tmp, "The plugin is not one this app can use")
		return
	var to := Plugins.INSTALLED.path_join(id)
	Plugins.delete_dir(to)
	if DirAccess.rename_absolute(tmp, to) != OK:
		_end(id, tmp, "It could not be put in place")
		return
	Plugins.restore(id)
	print("PENPLUGIN installed %s" % id)
	_end(id, "", "")


func _end(id: String, tmp: String, error: String) -> void:
	if tmp != "":
		Plugins.delete_dir(tmp)
	downloading = ""
	finished.emit(id, error)


func cancel() -> void:
	if downloading == "":
		return
	var id := downloading
	downloading = ""
	_http.cancel_request()
	_http.download_file = ""
	Plugins.delete_dir(Plugins.INSTALLED.path_join("." + id))
	finished.emit(id, "")
