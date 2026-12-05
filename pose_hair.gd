class_name PoseHair
extends RefCounted

## Loose hairstyles (figures/hair/ and model packs) put on any figure's head, fitted to its
## box and then nudged as the pose's "hair_fit" says.

const DIR := "res://figures/hair"
const NONE := "none"  # bald: a figure made with hair hides it
const NODE := "PawHair"
const WORN := ["PawHair", "PawEars", "PawTail"]  # what a figure is dressed in here, not measured
const SKINS := ["character", "skin"]  # the surfaces that give a head its size, hats and helmets aside

static var _list: Array = []
static var _raw := {}  # id -> [positions in head boxes, normals, uvs, indices, material]


## Every style at hand, each with the "dir" its files are in.
static func list() -> Array:
	if _list.is_empty():
		var seen := {}
		for from: String in [DIR] + Plugins.dirs_of("model_pack"):
			if not FileAccess.file_exists(from.path_join("hair.json")):
				continue
			var styles: Variant = JSON.parse_string(FileAccess.get_file_as_string(from.path_join("hair.json")))
			for style: Variant in styles if styles is Array else []:
				if not (style is Dictionary and style.get("name") is String):
					continue
				var id := str(style.get("id", ""))
				if Plugins.safe_file(id + ".bin") and not seen.has(id):
					seen[id] = true
					style["dir"] = from
					_list.append(style)
	return _list


## Forgets what was read: a model pack installed or deleted.
static func forget() -> void:
	_list = []
	_raw = {}


## Who made a style that asks to be credited, "" for the others.
static func credit(id: String) -> String:
	var style := _entry(id)
	return "%s by %s, %s" % [style["name"], style.get("by", ""), style["licence"]] if style.has("licence") else ""


static func thumb(id: String) -> Texture2D:
	return _picture(id, "png")


static func _entry(id: String) -> Dictionary:
	for style: Dictionary in list():
		if style["id"] == id:
			return style
	return {}


## A style's picture: an imported resource in the app, a plain file in a pack.
static func _picture(id: String, kind: String) -> Texture2D:
	var path := str(_entry(id).get("dir", DIR)).path_join("%s.%s" % [id, kind])
	if path.begins_with("res://"):
		return load(path) if ResourceLoader.exists(path) else null
	var img := Image.load_from_file(path) if FileAccess.file_exists(path) else null
	if img == null:
		return null
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## `model` wearing `id` ("" as it was made, NONE bald); true if anything changed.
static func dress(model: Node3D, sk: Skeleton3D, bones: Dictionary, id: String, fit: Dictionary) -> bool:
	var want := "%s|%s" % [id, fit]
	if String(model.get_meta("hair", "|{}")) == want:
		return false
	model.set_meta("hair", want)
	var loose := id != "" and id != NONE and _read(id)  # a style no longer here leaves the figure as made
	for own: MeshInstance3D in model.find_children("Hair*", "MeshInstance3D", true, false):
		own.visible = not (loose or id == NONE)
	var old := sk.get_node_or_null(NODE)
	if old:
		sk.remove_child(old)
		old.queue_free()
	var head: int = bones.get("mixamorigHead", -1)
	if head < 0 or not loose:
		return true
	if not model.has_meta("head_box"):  # measured once: a slider asks again at every step
		model.set_meta("head_box", _head_box(model, sk, head, int(bones.get("mixamorigHeadTop_End", -1))))
	var box: AABB = model.get_meta("head_box")
	var raw: Array = _raw[id]
	var turn := Basis.from_euler(Vector3(deg_to_rad(float(fit.get("tilt", 0.0))), deg_to_rad(float(fit.get("turn", 0.0))), 0))
	var size := box.size * float(fit.get("size", 1.0))
	var centre := box.get_center() + Vector3(0, float(fit.get("up", 0.0)), float(fit.get("forward", 0.0))) * box.size
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var weights := PackedFloat32Array()
	var skinned := PackedInt32Array()
	for i in raw[0].size():  # in the skeleton's own space, all of it following the head bone
		points.append(centre + turn * (raw[0][i] * size))
		normals.append(turn * raw[1][i])
		skinned.append_array([head, 0, 0, 0])
		weights.append_array([1.0, 0.0, 0.0, 0.0])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = raw[2]
	arrays[Mesh.ARRAY_INDEX] = raw[3]
	arrays[Mesh.ARRAY_BONES] = skinned
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, raw[4])
	var worn := MeshInstance3D.new()
	worn.name = NODE
	worn.mesh = mesh
	worn.skin = sk.create_skin_from_rest_transforms()
	worn.extra_cull_margin = 16384.0
	sk.add_child(worn)
	worn.skeleton = NodePath("..")
	return true


## The box round the head at rest, in the skeleton's space.
static func _head_box(model: Node3D, sk: Skeleton3D, head: int, top: int) -> AABB:
	var got: Variant = bone_box(model, sk, [head, top])
	if got != null:
		return got
	# No skinned head to measure: the bones say how tall it is.
	var at := sk.get_bone_global_rest(head).origin
	var tall := (sk.get_bone_global_rest(top).origin - at).length() if top >= 0 else 0.2
	return AABB(at - Vector3(tall * 0.4, 0, tall * 0.45), Vector3(tall * 0.8, tall, tall * 0.9))


## The box round the vertices mostly on `bones` at rest, in the skeleton's space: the skin's
## if there is any (hats and helmets aside), null if none follows them.
static func bone_box(model: Node3D, sk: Skeleton3D, bones: Array) -> Variant:
	var found := bone_boxes(model, sk, bones, WORN)
	return found.get(true, found.get(false))


## The same boxes, the skin's under true and the rest's (hair, hats) under false, leaving out
## the meshes named in `skip` and those hidden.
static func bone_boxes(model: Node3D, sk: Skeleton3D, bones: Array, skip: Array) -> Dictionary:
	var found := {}  # whether from a skin surface -> [min, max]
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if String(mi.name) in skip or mi.skin == null or not mi.visible:
			continue
		var ours := []  # the skin's bind indices that are one of `bones`
		var place := Transform3D.IDENTITY  # the mesh's own space -> the skeleton's, at rest
		for b in mi.skin.get_bind_count():
			var named := mi.skin.get_bind_name(b)
			var bone := sk.find_bone(named) if named != &"" else mi.skin.get_bind_bone(b)
			if bone >= 0 and bone in bones:
				ours.append(b)
				place = sk.get_bone_global_rest(bone) * mi.skin.get_bind_pose(b)
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			if points.is_empty() or joints.is_empty():
				continue
			var material := mi.mesh.surface_get_material(s)
			var skin := material != null and material.resource_name in SKINS
			var per := joints.size() / points.size()
			for i in points.size():
				var share := 0.0
				for k in per:
					if int(joints[i * per + k]) in ours:
						share += weights[i * per + k]
				if share <= 0.5:
					continue
				var point := place * points[i]
				if not found.has(skin):
					found[skin] = [point, point]
				found[skin] = [Vector3(found[skin][0]).min(point), Vector3(found[skin][1]).max(point)]
	var boxes := {}
	for skin: bool in found:
		boxes[skin] = AABB(found[skin][0], found[skin][1] - found[skin][0])
	return boxes


## <id>.bin: "PHAI", vertex and triangle counts, then positions, normals, uvs, indices.
static func _read(id: String) -> bool:
	if _raw.has(id):
		return true
	var f := FileAccess.open(str(_entry(id).get("dir", DIR)).path_join(id + ".bin"), FileAccess.READ)
	if f == null or f.get_buffer(4).get_string_from_ascii() != "PHAI":
		return false
	var count := f.get_32()
	var tris := f.get_32()
	if f.get_length() != 12 + count * 32 + tris * 12:
		return false
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for into: PackedVector3Array in [points, normals]:
		for i in count:
			into.append(Vector3(f.get_float(), f.get_float(), f.get_float()))
	for i in count:
		uvs.append(Vector2(f.get_float(), f.get_float()))
	for i in tris:  # glTF winds the other way round
		var a := int(f.get_32())
		var b := int(f.get_32())
		var c := int(f.get_32())
		indices.append_array([a, c, b])
	var material := StandardMaterial3D.new()
	material.albedo_texture = _picture(id, "jpg")
	material.roughness = 1.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_raw[id] = [points, normals, uvs, indices, material]
	return true
