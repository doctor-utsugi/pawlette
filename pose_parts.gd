class_name PoseParts
extends RefCounted

## Animal ears and tails (figures/parts/, from tools/figures/make_parts.py) any figure can wear,
## tinted like its hair or skin: ears fitted to the head as loose hairstyles are, a tail on the hips.

const DIR := "res://figures/parts"
const NODES := {"ears": "PawEars", "tail": "PawTail"}
const ROOT := 0.8  # the tail's root, up the hips' box from its bottom

static var _list: Array = []
static var _raw := {}  # id -> [points, normals, indices]


## The parts of one kind ("ears" or "tail"), each {"id", "name", "kind"}.
static func list(kind: String) -> Array:
	if _list.is_empty():
		var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR.path_join("parts.json")))
		for part: Variant in read if read is Array else []:
			if part is Dictionary and part.get("id") is String and part.get("name") is String:
				_list.append(part)
	return _list.filter(func(part: Dictionary) -> bool: return part.get("kind") == kind)


## The part alone as a plain mesh, for its picture in the library; null if unreadable.
static func mesh_of(id: String) -> ArrayMesh:
	if not _read(id):
		return null
	var raw: Array = _raw[id]
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array(raw[0])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array(raw[1])
	arrays[Mesh.ARRAY_INDEX] = raw[2]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.78, 0.62, 0.5)
	m.roughness = 0.8
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, m)
	return mesh


static func name_of(id: String) -> String:
	for part: Dictionary in list("ears") + list("tail"):
		if part["id"] == id:
			return part["name"]
	return "None"


## `model` wearing `ears` and `tail` ("" for none), nudged as `ears_fit` and `tail_fit` say
## (size, spread, up, forward, tilt; size, up, lift, swing); true if anything changed.
static func dress(model: Node3D, sk: Skeleton3D, bones: Dictionary, ears: String, tail: String, ears_fit := {}, tail_fit := {}) -> bool:
	var want := "%s|%s|%s|%s|%s" % [ears, tail, model.get_meta("hair", ""), ears_fit, tail_fit]  # ears stand on the hair worn
	if String(model.get_meta("parts", "|")) == want:
		return false
	model.set_meta("parts", want)
	for node: String in NODES.values():
		var old := sk.get_node_or_null(node)
		if old:
			sk.remove_child(old)
			old.queue_free()
	var head: int = bones.get("mixamorigHead", -1)
	if ears != "" and head >= 0 and _read(ears):
		var top := int(bones.get("mixamorigHeadTop_End", -1))
		if not model.has_meta("head_box"):
			model.set_meta("head_box", PoseHair._head_box(model, sk, head, top))
		var box: AABB = model.get_meta("head_box")
		var size := box.size
		var centre := box.get_center()
		var hair: Variant = PoseHair.bone_boxes(model, sk, [head, top], NODES.values()).get(false)
		if hair != null:  # out of the hair, as wide apart as it is
			centre.y += maxf(hair.end.y - box.end.y, 0.0) * 0.8
			size.x *= clampf(hair.size.x / box.size.x, 1.0, 1.3)
		centre += Vector3(0, float(ears_fit.get("up", 0.0)) * box.size.y, float(ears_fit.get("forward", 0.0)) * box.size.z)
		var lean := Basis.from_euler(Vector3(deg_to_rad(-float(ears_fit.get("tilt", 0.0))), 0, 0))
		_wear(model, sk, NODES["ears"], ears, head, centre, size * float(ears_fit.get("size", 1.0)), lean,
				float(ears_fit.get("spread", 0.0)) * box.size.x * 0.5)
	var hips: int = bones.get("mixamorigHips", -1)
	if tail != "" and hips >= 0 and _read(tail):
		if not model.has_meta("hips_box"):
			var got: Variant = PoseHair.bone_box(model, sk, [hips])
			var at := sk.get_bone_global_rest(hips).origin
			model.set_meta("hips_box", got if got != null else AABB(at - Vector3(0.17, 0.12, 0.12), Vector3(0.34, 0.24, 0.24)))
		var hb: AABB = model.get_meta("hips_box")
		var root := Vector3(hb.get_center().x, hb.position.y + hb.size.y * (ROOT + float(tail_fit.get("up", 0.0))), hb.position.z)
		var swing := Basis.from_euler(Vector3(deg_to_rad(-float(tail_fit.get("lift", 0.0))), deg_to_rad(float(tail_fit.get("swing", 0.0))), 0))
		_wear(model, sk, NODES["tail"], tail, hips, root, Vector3.ONE * hb.size.x * float(tail_fit.get("size", 1.0)), swing)
	return true


## The part's mesh, placed at `centre`, scaled by `size` and turned by `turn` there, each side
## `spread` further out (ears), all of it following `bone`.
static func _wear(model: Node3D, sk: Skeleton3D, node: String, id: String, bone: int, centre: Vector3, size: Vector3, turn := Basis.IDENTITY, spread := 0.0) -> void:
	var raw: Array = _raw[id]
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var weights := PackedFloat32Array()
	var skinned := PackedInt32Array()
	for i in raw[0].size():
		var at: Vector3 = raw[0][i] * size
		at.x += signf(at.x) * spread
		points.append(centre + turn * at)
		normals.append(turn * (raw[1][i] / size).normalized())
		skinned.append_array([bone, 0, 0, 0])
		weights.append_array([1.0, 0.0, 0.0, 0.0])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = raw[2]
	arrays[Mesh.ARRAY_BONES] = skinned
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _skin_material(model))
	var worn := MeshInstance3D.new()
	worn.name = node
	worn.mesh = mesh
	worn.skin = sk.create_skin_from_rest_transforms()
	worn.extra_cull_margin = 16384.0
	sk.add_child(worn)
	worn.skeleton = NodePath("..")


## A plain material the colour of the figure's hair, as an anime catgirl's ears and tail are,
## or of its skin when it has none (each texture's average).
static func _skin_material(model: Node3D) -> StandardMaterial3D:
	var key := "part_material|%s" % model.get_meta("hair", "")
	if model.has_meta(key):
		return model.get_meta(key)
	var hair: Variant = null
	var skin: Variant = null
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if String(mi.name) in NODES.values() or mi.mesh == null or not mi.visible:
			continue
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			if not m is BaseMaterial3D:
				continue
			var named := String(m.resource_name).to_lower()
			if hair == null and (String(mi.name) == PoseHair.NODE or String(mi.name).begins_with("Hair") or named.begins_with("hair")):
				hair = _tone(m)
			elif skin == null and named in PoseHair.SKINS:
				skin = _tone(m)
	var material := StandardMaterial3D.new()
	material.resource_name = "part"
	material.albedo_color = hair if hair != null else skin if skin != null else Color(0.8, 0.76, 0.72)
	material.roughness = 0.8
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	model.set_meta(key, material)
	return material


static func _tone(m: BaseMaterial3D) -> Color:
	var tone := m.albedo_color
	var img := m.albedo_texture.get_image() if m.albedo_texture else null
	if img:
		img = img.duplicate()
		if img.is_compressed():
			img.decompress()
		img.resize(1, 1, Image.INTERPOLATE_BILINEAR)
		tone *= img.get_pixel(0, 0)
	return tone


## <id>.bin, laid out as the hairstyles' (PoseHair._read); the uvs are not used.
static func _read(id: String) -> bool:
	if _raw.has(id):
		return true
	var f := FileAccess.open(DIR.path_join(id + ".bin"), FileAccess.READ)
	if f == null or f.get_buffer(4).get_string_from_ascii() != "PHAI":
		return false
	var count := f.get_32()
	var tris := f.get_32()
	if f.get_length() != 12 + count * 32 + tris * 12:
		return false
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for into: PackedVector3Array in [points, normals]:
		for i in count:
			into.append(Vector3(f.get_float(), f.get_float(), f.get_float()))
	f.seek(12 + count * 32)
	for i in tris:  # glTF winds the other way round
		var a := int(f.get_32())
		var b := int(f.get_32())
		var c := int(f.get_32())
		indices.append_array([a, c, b])
	_raw[id] = [points, normals, indices]
	return true
