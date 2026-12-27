class_name PixelCache
extends RefCounted

## Each layer's pixels as last painted, kept in the app's data with a signature of the strokes
## they came from. Opening a drawing puts them back in one frame when the strokes are the same,
## instead of stamping every stroke again (2,500 strokes took seconds, the app frozen).

const DIR := "user://pixel_cache"
const KEEP := 12  # drawings kept, the least recently written let go


static func dir_of(doc: String) -> String:
	return "%s/%s" % [DIR, doc.md5_text()]


static func _file(doc: String, page: int, k: int, uid: int) -> String:
	return "%s/%d_%d_%d.bin" % [dir_of(doc), page, k, uid]


## {"area", "sig", "w", "h", "bytes"}, or {} when there is none.
static func read(doc: String, page: int, k: int, uid: int) -> Dictionary:
	var path := _file(doc, page, k, uid)
	if doc == "" or not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return {}
	var d: Variant = f.get_var()
	return d if d is Dictionary and d.has("bytes") and d.has("sig") else {}


## A page's pixels let go: after a flip a full-page picture keeps the signature it had.
static func forget(doc: String, page: int) -> void:
	if doc == "" or not DirAccess.dir_exists_absolute(dir_of(doc)):
		return
	for file in DirAccess.get_files_at(dir_of(doc)):
		if file.begins_with("%d_" % page):
			DirAccess.remove_absolute(dir_of(doc) + "/" + file)


## Written beside and put in place, so a write cut short is never read. Runs on a worker thread.
static func write(doc: String, page: int, k: int, uid: int, d: Dictionary) -> void:
	var path := _file(doc, page, k, uid)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var tmp := path + ".tmp"
	var f := FileAccess.open_compressed(tmp, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return
	f.store_var(d)
	f.close()
	DirAccess.rename_absolute(tmp, path)


static func prune() -> void:
	var dirs := []
	for name in DirAccess.get_directories_at(DIR):
		var newest := 0
		for file in DirAccess.get_files_at(DIR + "/" + name):
			newest = maxi(newest, FileAccess.get_modified_time(DIR + "/" + name + "/" + file))
		dirs.append([newest, name])
	if dirs.size() <= KEEP:
		return
	dirs.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for old in dirs.slice(KEEP):
		var at: String = DIR + "/" + old[1]
		for file in DirAccess.get_files_at(at):
			DirAccess.remove_absolute(at + "/" + file)
		DirAccess.remove_absolute(at)
