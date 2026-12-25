class_name PoseLibrary
extends RefCounted

## Figures and poses (per bone Euler XYZ turns): the app's own in FREE, the pose library plugin's
## (res://pose3d stands in for it in a development tree) and the figures of model packs.

const SOURCE := "res://pose3d"
const FREE := "res://figures"  # tools/figures/make_figures.py
const DEFAULT_MODEL := "realistic_male"  # the library's; without it, FREE_MODEL stands in
const FREE_MODEL := "free_man"

static var _dir := ""
static var _models: Array = []
static var _packed := {}  # model id -> the model pack folder it is in
static var _index := {}  # {"bones": [names], "thumbs": base url, "poses": [{id, name, category, description, thumb, set, at, n}]}
static var _scenes := {}  # model id -> PackedScene
static var _index_task := -1  # the worker reading poses.json and poses.bin
static var _index_job := {}
static var _loading := {}  # model id -> its res:// path, being read by ResourceLoader's threads
static var _thumb_at := {}  # thumbnail file name -> [its thumbs.bin, open, offset, size]
static var _thumb_tex := {}  # thumbnail file name -> Texture2D made
static var _rests := {}  # model id -> {bone: [parent bone, rest Quaternion, towards its only child at rest]}, PoseForge's names


static func dir() -> String:
	if _dir == "":
		var installed := Plugins.dir_of("pose_library")
		_dir = installed if installed != "" else SOURCE
	return _dir


## Forgets what was read: a library installed or deleted.
static func forget() -> void:
	_dir = ""
	_models = []
	_packed = {}
	if _index_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_index_task)
		_index_task = -1
	_index = {}
	_scenes = {}
	_loading = {}
	_thumb_at = {}
	_thumb_tex = {}
	_rests = {}


static func models() -> Array:
	if _models.is_empty():
		for from: String in [FREE, dir()]:
			if FileAccess.file_exists(from + "/models.json"):
				_models.append_array(JSON.parse_string(FileAccess.get_file_as_string(from + "/models.json")))
		for from: String in Plugins.dirs_of("model_pack"):
			_add_pack(from)
		_models = _models.filter(func(m: Dictionary) -> bool: return _has_model(m["id"]))
	return _models


static func _add_pack(from: String) -> void:
	if not FileAccess.file_exists(from.path_join("models.json")):
		return
	var listed: Variant = JSON.parse_string(FileAccess.get_file_as_string(from.path_join("models.json")))
	for m: Variant in listed if listed is Array else []:
		if not (m is Dictionary and m.get("name") is String and m.get("category") is String):
			continue
		var id := str(m.get("id", ""))
		if Plugins.safe_file(id + ".glb") and not id.begins_with("free_") and not _packed.has(id):
			_packed[id] = from
			_models.append(m)


static func model_path(id: String) -> String:
	if id.begins_with("free_"):
		return "%s/%s.glb" % [FREE, id]
	models()  # fills _packed
	if _packed.has(id):
		return str(_packed[id]).path_join(id + ".glb")
	return "%s/models/%s.glb" % [SOURCE, id] if dir() == SOURCE else dir().path_join(id + ".glb")


## Whether the figure is part of the app's own files, loaded as any resource.
static func _built_in(id: String) -> bool:
	return id.begins_with("free_") or (dir() == SOURCE and not _packed.has(id))


static func _has_model(id: String) -> bool:
	return ResourceLoader.exists(model_path(id)) if _built_in(id) else FileAccess.file_exists(model_path(id))


## A figure's picture (its card in the gallery), or null.
static func model_thumb(id: String) -> Texture2D:
	if _built_in(id):
		var path := "%s/%s.png" % [FREE, id] if id.begins_with("free_") else "%s/model_thumbs/%s.png" % [SOURCE, id]
		return load(path) if ResourceLoader.exists(path) else null
	var file := model_path(id).get_basename() + ".png"
	var img := Image.load_from_file(file) if FileAccess.file_exists(file) else null
	return ImageTexture.create_from_image(img) if img else null


## The kinds of figure there are, in the order the list has them.
static func model_categories() -> Array:
	var out := []
	for m: Dictionary in models():
		if not out.has(m["category"]):
			out.append(m["category"])
	return out


static func has_models() -> bool:
	return not models().is_empty()


## The figure's scene; a figure of a library no longer here is stood in for.
static func model_scene(id: String) -> PackedScene:
	if not _has_model(id):
		id = DEFAULT_MODEL if _has_model(DEFAULT_MODEL) else FREE_MODEL
	if not _scenes.has(id):
		_scenes[id] = null
		if _loading.has(id):  # read on a thread: taken (waited for if not done yet)
			_scenes[id] = ResourceLoader.load_threaded_get(_loading[id])
			_loading.erase(id)
		if _scenes[id] == null and _has_model(id):
			_scenes[id] = load(model_path(id)) if _built_in(id) else _read_glb(model_path(id))
	return _scenes[id]


## Whether model_scene(id) returns at once; if not, the figure is being read on ResourceLoader's
## threads. A figure from outside the project (a model pack) is still read where it is asked for:
## turning a .glb into a scene makes nodes and textures, main-thread work.
static func scene_ready(id: String) -> bool:
	if not _has_model(id):
		id = DEFAULT_MODEL if _has_model(DEFAULT_MODEL) else FREE_MODEL
	if _scenes.has(id) or not _has_model(id) or not _built_in(id):
		return true
	if not _loading.has(id):
		if ResourceLoader.load_threaded_request(model_path(id)) != OK:
			return true  # read in model_scene, as before
		_loading[id] = model_path(id)
	return ResourceLoader.load_threaded_get_status(_loading[id]) != ResourceLoader.THREAD_LOAD_IN_PROGRESS


## A .glb outside the project, read as it runs.
static func _read_glb(path: String) -> PackedScene:
	var gltf := GLTFDocument.new()
	var state := GLTFState.new()
	if gltf.append_from_file(path, state) != OK:
		print("PENPOSE unreadable model %s" % path)
		return null
	var root := gltf.generate_scene(state)
	for node in root.find_children("*", "", true, false):
		node.owner = root
	var scene := PackedScene.new()
	var packed := scene.pack(root)
	root.free()
	return scene if packed == OK else null


static func model_name(id: String) -> String:
	for m: Dictionary in models():
		if m["id"] == id:
			return m["name"]
	return id


## Starts reading the pose index on a worker thread; poses() and find() then wait only for what is left.
static func warm_index() -> void:
	if not _index.is_empty() or _index_task >= 0:
		return
	var froms := [FREE, dir()]
	var job := {}
	_index_job = job
	_index_task = WorkerThreadPool.add_task(func() -> void: job["poses"] = _read_index(froms))


static func index_ready() -> bool:
	warm_index()
	return not _index.is_empty() or WorkerThreadPool.is_task_completed(_index_task)


static func _load_index() -> void:
	if not _index.is_empty():
		return
	if _index_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_index_task)
		_index_task = -1
		_index = {"poses": _index_job["poses"]}
		return
	_index = {"poses": _read_index([FREE, dir()])}


## Touches no shared state: a worker thread can read it.
static func _read_index(froms: Array) -> Array:
	var all := []
	for from: String in froms:
		if not (FileAccess.file_exists(from + "/poses.json") and FileAccess.file_exists(from + "/poses.bin")):
			continue
		var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(from + "/poses.json"))
		var bin := FileAccess.get_file_as_bytes(from + "/poses.bin")
		for p: Dictionary in index["poses"]:
			p["names"] = index["bones"]
			p["bin"] = bin
			all.append(p)
	return all


## Every pose of `set` ("body" or "hand") whose name, description or
## categories hold `words` (all when ""), in the library's order.
static func poses(set: String, words := "", category := "") -> Array:
	_load_index()
	var w := words.strip_edges().to_lower()
	var c := category.to_lower()
	var out := []
	for p: Dictionary in _index.get("poses", []):
		if p["set"] != set:
			continue
		if c != "" and not String(p["category"]).to_lower().contains(c):
			continue
		if w != "" and not (String(p["name"]).to_lower().contains(w) or String(p["description"]).to_lower().contains(w)):
			continue
		out.append(p)
	return out


## The body poses' categories, the commonest first (as PoseForge's gallery
## lists its top ones).
static func categories(top := 30) -> Array:
	_load_index()
	var counts := {}
	for p: Dictionary in _index.get("poses", []):
		if p["set"] != "body":
			continue
		for c in String(p["category"]).split(",", false):
			var k := c.strip_edges().to_lower()
			if k != "":
				counts[k] = counts.get(k, 0) + 1
	var keys := counts.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return counts[a] > counts[b])
	return keys.slice(0, top)


## A pose's turns: bone name -> Vector3 (Euler XYZ, radians).
static func bones_of(pose: Dictionary) -> Dictionary:
	var names: Array = pose["names"]
	var bin: PackedByteArray = pose["bin"]
	var out := {}
	var at: int = pose["at"]
	for k in int(pose["n"]):
		var o := at + k * 13
		out[names[bin[o]]] = Vector3(bin.decode_float(o + 1), bin.decode_float(o + 5), bin.decode_float(o + 9))
	return out


static func find(id: String) -> Dictionary:
	_load_index()
	for p: Dictionary in _index.get("poses", []):
		if p["id"] == id:
			return p
	return {}


## Its thumbnail, from the ones the app carries; null if it has none.
static func thumb(pose: Dictionary) -> Texture2D:
	var name := String(pose["thumb"]).get_file()
	if _thumb_tex.has(name):
		return _thumb_tex[name]
	_open_thumbs()
	if not _thumb_at.has(name):
		return null
	var at: Array = _thumb_at[name]
	var f: FileAccess = at[0]
	f.seek(at[1])
	var img := Image.new()
	if img.load_webp_from_buffer(f.get_buffer(at[2])) != OK:
		return null
	_thumb_tex[name] = ImageTexture.create_from_image(img)
	return _thumb_tex[name]


## thumbs.bin's index, read once: "DCTH", a count, then [name, size, WebP]
## after one another (see tools/poseforge/thumbs.py).
static func _open_thumbs() -> void:
	if not _thumb_at.is_empty():
		return
	for from: String in [FREE, dir()]:
		var path := from + "/thumbs.bin"
		var f := FileAccess.open(path, FileAccess.READ) if FileAccess.file_exists(path) else null
		if f == null or f.get_buffer(4).get_string_from_ascii() != "DCTH":
			continue
		for k in f.get_32():
			var name := f.get_buffer(f.get_16()).get_string_from_utf8()
			var size := f.get_32()
			_thumb_at[name] = [f, f.get_position(), size]
			f.seek(f.get_position() + size)


## The figure a pose's turns were made on: the app's own poses suit its own figures
## (bones unturned at rest), the library's suit PoseForge's (each bone with a rest turn of its own).
static func frame_of(pose: Dictionary) -> String:
	if pose.has("model"):
		return String(pose["model"])
	return FREE_MODEL if String(pose.get("id", "")).begins_with("free_") else DEFAULT_MODEL


static func _rest_of(id: String) -> Dictionary:
	if _rests.has(id):
		return _rests[id]
	_rests[id] = {}
	if _has_model(id):
		var scene := model_scene(id)
		var m: Node = scene.instantiate() if scene else null
		var found := m.find_children("*", "Skeleton3D", true, false) if m else []
		if not found.is_empty():
			var sk: Skeleton3D = found[0]
			var names := {}
			var map := PoseView.bone_map(sk)
			for name: String in map:
				names[map[name]] = name
			for b in sk.get_bone_count():
				var parent := sk.get_bone_parent(b)
				var kids := sk.get_bone_children(b)
				var along := sk.get_bone_rest(kids[0]).origin.normalized() if kids.size() == 1 else Vector3.ZERO
				_rests[id][names[b]] = [names.get(parent, ""), sk.get_bone_rest(b).basis.get_rotation_quaternion(), along]
		if m:
			m.free()
	return _rests[id]


## Turns made on figure `from` as figure `to` takes them, each limb pointing the same way:
## the rigs' bones rest turned differently, so the same numbers would bend another figure wrong.
static func retarget(turns: Dictionary, from: String, to: String) -> Dictionary:
	if from == to or turns.is_empty():
		return turns
	var a := _rest_of(from)
	var b := _rest_of(to)
	if a.is_empty() or b.is_empty():
		return turns
	var same := true
	for name: String in b:
		if a.has(name) and not (a[name][1] as Quaternion).is_equal_approx(b[name][1]):
			same = false
			break
	if same:
		return turns
	var world := {}  # bone -> its global rotations (see _retarget_bone)
	var out := {}
	for name: String in b:
		_retarget_bone(name, turns, a, b, world)
	for name: String in turns:
		if b.has(name):
			var parent: String = b[name][0]
			var up: Quaternion = world[parent][1] if world.has(parent) else Quaternion.IDENTITY
			out[name] = Basis(up.inverse() * world[name][1]).get_euler(EULER_ORDER_XYZ)
	return out


static func _retarget_bone(name: String, turns: Dictionary, a: Dictionary, b: Dictionary, world: Dictionary) -> void:
	if world.has(name):
		return
	var parent: String = b[name][0]
	if parent != "" and b.has(parent):
		_retarget_bone(parent, turns, a, b, world)
	# [turn in world axes, target posed, source at rest, source posed, target at rest], all global
	var up: Array = world.get(parent, [Quaternion.IDENTITY, Quaternion.IDENTITY, Quaternion.IDENTITY, Quaternion.IDENTITY, Quaternion.IDENTITY])
	var spin: Quaternion = up[0]  # inherited: a bone the source has not turns with its parent
	var src_rest: Quaternion = up[2]
	var src_posed: Quaternion = up[3]
	if a.has(name):
		var rest: Quaternion = a[name][1]
		var turn: Quaternion = Basis.from_euler(turns[name], EULER_ORDER_XYZ).get_rotation_quaternion() if turns.has(name) else rest
		src_rest = src_rest * rest
		src_posed = src_posed * turn
		spin = src_posed * src_rest.inverse()
	var dst_rest: Quaternion = up[4] * b[name][1]
	# The figures rest differently shaped (MakeHuman's fingers half bent, Mixamo's straight): the
	# bone is first laid along the source's at rest, so the pose bends it no further than meant.
	var lay := Quaternion.IDENTITY
	if a.has(name) and a[name][2] != Vector3.ZERO and b[name][2] != Vector3.ZERO:
		lay = Quaternion((dst_rest * Vector3(b[name][2])).normalized(), (src_rest * Vector3(a[name][2])).normalized())
	world[name] = [spin, spin * lay * dst_rest, src_rest, src_posed, dst_rest]
