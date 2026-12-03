class_name AnimLibrary
extends RefCounted

## The pose library's animations as frames to take a pose from:
## per bone Euler XYZ in radians as int16, a thumbnail per clip.


static var _index := {}  # {"bones": [names], "anims": [{id, name, description, category, duration, at, frames, bones}]}
static var _bin: FileAccess
static var _thumbs: FileAccess
static var _thumb_at := {}  # clip id -> [offset, size]
static var _thumb_tex := {}


static func has_anims() -> bool:
	return FileAccess.file_exists(_path("anims.json")) and FileAccess.file_exists(_path("anims.bin"))


static func _path(file: String) -> String:
	return PoseLibrary.dir().path_join(file)


static func forget() -> void:
	_index = {}
	_bin = null
	_thumbs = null
	_thumb_at = {}
	_thumb_tex = {}


static func _load() -> void:
	if not _index.is_empty() or not has_anims():
		return
	_index = JSON.parse_string(FileAccess.get_file_as_string(_path("anims.json")))
	_bin = FileAccess.open(_path("anims.bin"), FileAccess.READ)


static func categories() -> Array:
	_load()
	var seen := {}
	for a: Dictionary in _index.get("anims", []):
		seen[a["category"]] = true
	var out := seen.keys()
	out.sort()
	return out


## The clips whose name or description holds every word of `words`, in `category` ("" any).
static func find(words: String, category := "") -> Array:
	_load()
	var parts := words.to_lower().split(" ", false)
	return _index.get("anims", []).filter(func(a: Dictionary) -> bool:
		if category != "" and a["category"] != category:
			return false
		var text := (String(a["name"]) + " " + String(a["description"])).to_lower()
		for w in parts:
			if not text.contains(w):
				return false
		return true)


## Frame `f` of clip `anim` as bone name -> Euler XYZ (radians), as PoseLibrary.bones_of gives a pose.
static func bones_at(anim: Dictionary, f: int) -> Dictionary:
	_load()
	var names: Array = _index["bones"]
	var bones: Array = anim["bones"]
	var k := clampi(f, 0, int(anim["frames"]) - 1)
	_bin.seek(int(anim["at"]) + k * bones.size() * 6)
	var data := _bin.get_buffer(bones.size() * 6)
	var out := {}
	for i in bones.size():
		out[names[int(bones[i])]] = Vector3(data.decode_s16(i * 6), data.decode_s16(i * 6 + 2), data.decode_s16(i * 6 + 4)) * (PI / 32767.0)
	return out


static func thumb(anim: Dictionary) -> Texture2D:
	var id: String = anim["id"]
	if _thumb_tex.has(id):
		return _thumb_tex[id]
	if _thumbs == null and FileAccess.file_exists(_path("anims_thumbs.bin")):
		_thumbs = FileAccess.open(_path("anims_thumbs.bin"), FileAccess.READ)
		if _thumbs.get_buffer(4).get_string_from_ascii() == "DCTH":
			for k in _thumbs.get_32():
				var name := _thumbs.get_buffer(_thumbs.get_16()).get_string_from_utf8()
				var size := _thumbs.get_32()
				_thumb_at[name] = [_thumbs.get_position(), size]
				_thumbs.seek(_thumbs.get_position() + size)
	if _thumbs == null or not _thumb_at.has(id):
		return null
	_thumbs.seek(_thumb_at[id][0])
	var img := Image.new()
	if img.load_webp_from_buffer(_thumbs.get_buffer(_thumb_at[id][1])) != OK:
		return null
	_thumb_tex[id] = ImageTexture.create_from_image(img)
	return _thumb_tex[id]
