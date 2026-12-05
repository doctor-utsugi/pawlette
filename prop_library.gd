class_name PropLibrary
extends RefCounted

## 3D objects: the app's own (figures/, tools/figures/make_props.py), the pose library plugin's and
## model packs'. Each folder has props.json, props.bin (a .glb each) and props_thumbs.bin.


static var _list: Array = []
static var _packs := {}  # path -> [FileAccess, {name: [offset, size]}]
static var _thumb_tex := {}


static func forget() -> void:
	_list = []
	_packs = {}
	_thumb_tex = {}


static func all() -> Array:
	if _list.is_empty():
		var seen := {}
		for from: String in [PoseLibrary.FREE, PoseLibrary.dir()] + Plugins.dirs_of("model_pack"):
			if not FileAccess.file_exists(from.path_join("props.json")):
				continue
			var listed: Variant = JSON.parse_string(FileAccess.get_file_as_string(from.path_join("props.json")))
			for p: Variant in listed if listed is Array else []:
				if not (p is Dictionary and p.get("name") is String and p.get("category") is String) or seen.has(str(p.get("id", ""))):
					continue
				seen[str(p.get("id", ""))] = true
				p["description"] = p["category"]
				p["dir"] = from
				_list.append(p)
	return _list


static func find(words := "", category := "") -> Array:
	var w := words.strip_edges().to_lower()
	return all().filter(func(p: Dictionary) -> bool:
		return (category == "" or p["category"] == category) and (w == "" or String(p["name"]).to_lower().contains(w)))


static func categories() -> Array:
	var counts := {}
	for p: Dictionary in all():
		counts[p["category"]] = counts.get(p["category"], 0) + 1
	var keys := counts.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return counts[a] > counts[b])
	return keys


static func bytes(id: String) -> PackedByteArray:
	for p: Dictionary in all():
		if p["id"] == id:
			return _read(str(p["dir"]).path_join("props.bin"), "DCPR", id)
	return PackedByteArray()


static func thumb(entry: Dictionary) -> Texture2D:
	var name := String(entry.get("image", "")).get_file()
	if name == "":
		return null
	if not _thumb_tex.has(name):
		var img := Image.new()
		var data := _read(str(entry.get("dir", PoseLibrary.FREE)).path_join("props_thumbs.bin"), "DCTH", name)
		_thumb_tex[name] = ImageTexture.create_from_image(img) if not data.is_empty() and img.load_webp_from_buffer(data) == OK else null
	return _thumb_tex[name]


## One entry of a pack ("DCPR"/"DCTH", a count, then [u16 name][u32 size][data] each).
static func _read(path: String, magic: String, name: String) -> PackedByteArray:
	if not _packs.has(path):
		var f := FileAccess.open(path, FileAccess.READ) if FileAccess.file_exists(path) else null
		var index := {}
		if f and f.get_buffer(4).get_string_from_ascii() == magic:
			for k in f.get_32():
				var key := f.get_buffer(f.get_16()).get_string_from_utf8()
				var size := f.get_32()
				index[key] = [f.get_position(), size]
				f.seek(f.get_position() + size)
		_packs[path] = [f, index]
	var pack: Array = _packs[path]
	if pack[0] == null or not pack[1].has(name):
		return PackedByteArray()
	pack[0].seek(pack[1][name][0])
	return pack[0].get_buffer(pack[1][name][1])
