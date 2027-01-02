class_name PoseView
extends Node3D

## A pose layer's 3D scene, inside the layer's own viewport (a world of its
## own): a jointed mannequin, the objects set round it (CSP's 3D materials:
## boxes, balls, cylinders, a floor, a room, or a model from a glTF file), a
## camera orbiting it and a light. It renders
## once per change; the page coordinates of the layer are the viewport's
## pixels, so joints map to the page with the camera's own projection.

## name, parent, offset from the parent at rest (metres, facing +Z).
const JOINTS := [
	["hips", "", Vector3(0, 0.95, 0)],
	["spine", "hips", Vector3(0, 0.12, 0)],
	["chest", "spine", Vector3(0, 0.18, 0)],
	["neck", "chest", Vector3(0, 0.2, 0)],
	["head", "neck", Vector3(0, 0.12, 0)],
	["head_top", "head", Vector3(0, 0.13, 0)],
	["shoulder_l", "chest", Vector3(0.19, 0.15, 0)],
	["elbow_l", "shoulder_l", Vector3(0, -0.29, 0)],
	["wrist_l", "elbow_l", Vector3(0, -0.26, 0)],
	["hand_l", "wrist_l", Vector3(0, -0.1, 0)],
	["shoulder_r", "chest", Vector3(-0.19, 0.15, 0)],
	["elbow_r", "shoulder_r", Vector3(0, -0.29, 0)],
	["wrist_r", "elbow_r", Vector3(0, -0.26, 0)],
	["hand_r", "wrist_r", Vector3(0, -0.1, 0)],
	["hip_l", "hips", Vector3(0.1, -0.05, 0)],
	["knee_l", "hip_l", Vector3(0, -0.43, 0)],
	["ankle_l", "knee_l", Vector3(0, -0.42, 0)],
	["toe_l", "ankle_l", Vector3(0, -0.06, 0.15)],
	["hip_r", "hips", Vector3(-0.1, -0.05, 0)],
	["knee_r", "hip_r", Vector3(0, -0.43, 0)],
	["ankle_r", "knee_r", Vector3(0, -0.42, 0)],
	["toe_r", "ankle_r", Vector3(0, -0.06, 0.15)],
]
## The limb radius of the bone that ends at a joint.
const RADII := {"spine": 0.1, "chest": 0.11, "neck": 0.045, "elbow_l": 0.048, "wrist_l": 0.04, "elbow_r": 0.048,
		"wrist_r": 0.04, "knee_l": 0.07, "ankle_l": 0.052, "knee_r": 0.07, "ankle_r": 0.052}
## Joints the pen can take: dragging one turns its parent; the hips move
## the whole figure. (Shoulders, hip sockets and the spine sit too close
## to others to be told apart.)
const HANDLES := ["hips", "chest", "neck", "head", "head_top", "elbow_l", "wrist_l", "hand_l", "elbow_r", "wrist_r",
		"hand_r", "knee_l", "ankle_l", "toe_l", "knee_r", "ankle_r", "toe_r"]
const TARGET := Vector3(0, 0.9, 0)
## Fingers off each wrist: name, knuckle (from the wrist, left hand; the
## right mirrors x), segment lengths. The hand hangs palm in (towards the
## body), thumb forward; the fingers spread front to back along z.
const FINGERS := [
	["thumb", Vector3(-0.012, -0.03, 0.032), [0.035, 0.03]],
	["index", Vector3(0, -0.09, 0.024), [0.038, 0.024, 0.02]],
	["middle", Vector3(0, -0.092, 0.008), [0.042, 0.026, 0.021]],
	["ring", Vector3(0, -0.09, -0.008), [0.039, 0.025, 0.02]],
	["little", Vector3(0, -0.085, -0.023), [0.03, 0.02, 0.018]],
]
## Hand shapes: each finger's bend at each joint, degrees towards the palm.
const HAND_SHAPES := {
	"relaxed": {"thumb": [15, 10], "index": [18, 22, 12], "middle": [22, 26, 14], "ring": [26, 30, 16], "little": [30, 32, 18]},
	"open": {"thumb": [0, 0], "index": [0, 0, 0], "middle": [0, 0, 0], "ring": [0, 0, 0], "little": [-4, 0, 0]},
	"fist": {"thumb": [40, 45], "index": [85, 95, 60], "middle": [88, 98, 60], "ring": [90, 98, 60], "little": [92, 98, 60]},
	"point": {"thumb": [40, 45], "index": [0, 0, 0], "middle": [88, 98, 60], "ring": [90, 98, 60], "little": [92, 98, 60]},
}
const HAND_ORDER := ["relaxed", "open", "fist", "point"]
## How far each finger is bent in each shape, 0 open to 1 a fist: where the
## fine sliders start from when a shape is set.
const SHAPE_CURLS := {"relaxed": [0.25, 0.25, 0.27, 0.3, 0.33], "open": [0.0, 0.0, 0.0, 0.0, 0.0],
		"fist": [1.0, 1.0, 1.0, 1.0, 1.0], "point": [1.0, 0.0, 1.0, 1.0, 1.0]}

## The objects a pose can hold, each {"kind", "at" (Vector3, its base),
## "size" (metres), "yaw" (radians), and for a model "model" (the .glb bytes)}.
const PROP_KINDS := ["box", "ball", "cylinder", "floor", "room", "model", "figure"]
const MAX_MODEL_BYTES := 40 * 1024 * 1024

var figure: Node3D
var props_root: Node3D
var _prop_nodes: Array[Node3D] = []
var _picked := -1  # the object last picked: its axis gizmo shows
## What the rotation rings are round: "bone:<name>" (a PoseForge bone), "prop:<i>", or "".
var ring_target := ""
const RING_STEPS := 40
const AXES := {"x": Vector3.RIGHT, "y": Vector3.UP, "z": Vector3.BACK}
var _prop_sig := ""  # which objects _prop_nodes were built for: rebuilt only when that changes
static var _models := {}  # hash of a model's bytes -> its scene, parsed once, copied for each view
static var _heights := {}  # the same hash -> the model's height as made, before it is fitted to 1 m
var camera: Camera3D
const MANGA_FOV := 80.0
## How far a bone turns from its rest before it is hard to push (it never stops), in degrees, by a word in its name (the first found wins,
## else the last): [swing, twist]. Swing bends it off its rest direction; twist turns it about its own
## length (+Y in a Mixamo rig), which a body allows far less of: a forearm turns 80, a knee 15.
const JOINT_LIMITS := [["handthumb", 90.0, 35.0], ["handindex", 110.0, 20.0], ["handmiddle", 110.0, 20.0], ["handring", 110.0, 20.0],
		["handpinky", 110.0, 20.0], ["spine2", 40.0, 35.0], ["spine1", 40.0, 35.0], ["spine", 45.0, 40.0], ["chest", 40.0, 35.0],
		["neck", 60.0, 70.0], ["head", 60.0, 80.0], ["shoulder", 45.0, 30.0], ["forearm", 160.0, 110.0], ["lowerarm", 160.0, 110.0],
		["arm", 150.0, 110.0], ["hand", 95.0, 40.0], ["upleg", 130.0, 60.0], ["thigh", 130.0, 60.0], ["leg", 155.0, 35.0],
		["shin", 155.0, 35.0], ["foot", 80.0, 45.0], ["toe", 60.0, 20.0], ["", 90.0, 60.0]]
var joints := {}  # name -> Node3D
## The pen pulls the figure (Magic Poser's and DesignDoll's IK drag): a joint dragged is reached
## for by the chain above it, the limb most and the body a little; off, the bone it hangs from turns.
var follow := false
var _was_bones := {}  # the bones' turns before this pen step: what joint limits resist from
## How much of a reach each joint of a pulled chain takes, by how far up from the dragged one it
## is: the nearest all of it, then less and less, so a hand pulled bends the arm and barely the body.
const FOLLOW_SHARE := [1.0, 0.7, 0.15, 0.05, 0.02]
const FOLLOW_NEAR := 2  # joints this near the dragged one solve every round; further, once a step
var parent_of := {}

## PoseForge's figure (see PoseLibrary): a pose with "model" (its id) and
## "bones" (bone name, as PoseForge names it, -> Vector3 Euler XYZ in
## radians: PoseForge's own format, so its library applies as it is) shows
## that model instead of the jointed mannequin.
## Dragging a handle bone turns the bone it hangs from; the hips move the figure.
const PF_HANDLES := {"mixamorigHips": "", "mixamorigSpine2": "mixamorigSpine1", "mixamorigNeck": "mixamorigSpine2",
		"mixamorigHead": "mixamorigNeck", "mixamorigHeadTop_End": "mixamorigHead",
		"mixamorigLeftArm": "mixamorigLeftShoulder", "mixamorigLeftForeArm": "mixamorigLeftArm", "mixamorigLeftHand": "mixamorigLeftForeArm",
		"mixamorigLeftHandMiddle1": "mixamorigLeftHand",
		"mixamorigRightArm": "mixamorigRightShoulder", "mixamorigRightForeArm": "mixamorigRightArm", "mixamorigRightHand": "mixamorigRightForeArm",
		"mixamorigRightHandMiddle1": "mixamorigRightHand",
		"mixamorigLeftLeg": "mixamorigLeftUpLeg", "mixamorigLeftFoot": "mixamorigLeftLeg", "mixamorigLeftToeBase": "mixamorigLeftFoot",
		"mixamorigRightLeg": "mixamorigRightUpLeg", "mixamorigRightFoot": "mixamorigRightLeg", "mixamorigRightToeBase": "mixamorigRightFoot"}
## PoseForge's IK: a hand or foot dragged is reached for by its limb (two
## bones, upper and lower), the elbow or knee bending the way it bends now.
const PF_IK := {"mixamorigLeftHand": ["mixamorigLeftArm", "mixamorigLeftForeArm"],
		"mixamorigRightHand": ["mixamorigRightArm", "mixamorigRightForeArm"],
		"mixamorigLeftFoot": ["mixamorigLeftUpLeg", "mixamorigLeftLeg"],
		"mixamorigRightFoot": ["mixamorigRightUpLeg", "mixamorigRightLeg"]}
const PF_HEIGHT := 1.75  # PoseForge sets every model 1.75 m tall, on the ground
var model_id := ""
var model: Node3D
var _latest: Variant = null  # the last pose asked for, applied again once its figure is read
var _awaiting_model := false
var skeleton: Skeleton3D
var _bone := {}  # PoseForge's bone name (prefix as "mixamorig") -> index in `skeleton`
var _ground := 0.0  # the model's feet at rest, scaled: lifted by this to stand on y = 0
## PoseForge's shading modes for its figure: its own materials, toon
## (four steps), toon with a black outline, flat (matte, no shine) and clay
## (a warm matcap). Each keeps the model's colour and texture.
const SHADERS := ["realistic", "toon", "outline", "flat", "clay"]
var _shader := ""
var _guided := true  # the guide lines drawn on the figures that carry them
var _originals := {}  # MeshInstance3D -> its materials, by surface
static var _matcap: Texture2D
var _lights: Array[Node3D] = []  # the mannequin's light, or PoseForge's, as the figure shown wants


static func default_pose(mannequin := false) -> Dictionary:
	if PoseLibrary.has_models() and not mannequin:  # PoseForge's figure, at rest, from a little to the side and above
		return {"model": PoseLibrary.DEFAULT_MODEL, "bones": {}, "joints": {}, "yaw": 0.5, "pitch": 0.12, "dist": 4.5, "offset": Vector3.ZERO}
	# A relaxed A-pose, seen from a little to the side and above.
	return {"joints": {"shoulder_l": Quaternion(Vector3.BACK, 0.15), "shoulder_r": Quaternion(Vector3.BACK, -0.15)},
			"yaw": 0.5, "pitch": 0.12, "dist": 4.5, "offset": Vector3.ZERO}


func _init() -> void:
	figure = Node3D.new()
	add_child(figure)
	props_root = Node3D.new()
	add_child(props_root)
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.8, 0.78, 0.75)
	skin.roughness = 0.8
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.55, 0.53, 0.5)
	dark.roughness = 0.8
	for j in JOINTS:
		var node := Node3D.new()
		node.name = j[0]
		node.position = j[2]
		(joints[j[1]] if j[1] != "" else figure).add_child(node)
		joints[j[0]] = node
		parent_of[j[0]] = j[1]
		if j[1] != "" and RADII.has(j[0]):
			_limb(joints[j[1]], j[2], RADII[j[0]], skin)
		if j[0] in ["elbow_l", "elbow_r", "knee_l", "knee_r", "wrist_l", "wrist_r", "ankle_l", "ankle_r", "neck"]:
			_ball(node, RADII.get(j[0], 0.05) * 1.05 if not j[0].begins_with("wrist") and not j[0].begins_with("ankle") else 0.042, dark)
	# Torso, head, hands and feet as a wooden drawing mannequin has them.
	_egg(joints["hips"], Vector3(0, -0.02, 0), Vector3(0.31, 0.2, 0.2), skin)
	_egg(joints["chest"], Vector3(0, 0.07, 0), Vector3(0.33, 0.34, 0.21), skin)
	var head := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.105
	sphere.height = 0.25
	head.mesh = sphere
	head.position = Vector3(0, 0.05, 0.01)
	head.material_override = skin
	joints["head"].add_child(head)
	_block(joints["head"], Vector3(0, 0.0, 0.1), Vector3(0.05, 0.05, 0.02), dark)  # the nose: which way it faces
	for side in ["l", "r"]:
		_block(joints["wrist_" + side], Vector3(0, -0.045, 0), Vector3(0.024, 0.09, 0.075), skin)  # the palm
		_build_fingers(side, skin)
		_block(joints["ankle_" + side], Vector3(0, -0.04, 0.06), Vector3(0.09, 0.06, 0.24), skin)
		_ball(joints["shoulder_" + side], 0.06, dark)
		_ball(joints["hip_" + side], 0.07, dark)
	camera = Camera3D.new()
	camera.fov = 30.0
	camera.current = true
	add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.7, 0.6, 0)
	sun.light_energy = 1.1
	add_child(sun)
	_lights.append(sun)
	# PoseForge's: a strong key light from above and to the side, casting a
	# soft shadow, and a weaker fill from behind the other way.
	var key := DirectionalLight3D.new()
	key.transform = Transform3D(Basis.looking_at(Vector3(0, 1, 0) - Vector3(3, 6, 2)), Vector3(3, 6, 2))
	key.light_energy = 0.48
	key.shadow_enabled = true
	key.shadow_blur = 1.5
	add_child(key)
	_lights.append(key)
	var fill := DirectionalLight3D.new()
	fill.transform = Transform3D(Basis.looking_at(Vector3(0, 1, 0) - Vector3(-3, 2, -2)), Vector3(-3, 2, -2))
	fill.light_energy = 0.2
	add_child(fill)
	_lights.append(fill)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.75, 0.8)
	env.environment.ambient_light_energy = 0.55
	add_child(env)
	_env = env.environment


var _env: Environment
var _panorama_key := 0


## CSP's fog, cast shadows on or off and a panorama all round as the background.
func _atmosphere(pose: Dictionary) -> void:
	var fog := float(pose.get("fog", 0.0))
	_env.fog_enabled = fog > 0.0
	_env.fog_density = fog * 0.25
	_env.fog_light_color = Color(0.88, 0.9, 0.95)
	_lights[1].shadow_opacity = 1.0 if pose.get("shadows", true) else 0.0  # shadow_enabled off darkens the whole light
	var pano: PackedByteArray = pose.get("panorama", PackedByteArray())
	if pano.is_empty():
		_env.background_mode = Environment.BG_CLEAR_COLOR
		_panorama_key = 0
		return
	var key := hash(pano)
	if key != _panorama_key:
		var img := Image.new()
		if img.load_png_from_buffer(pano) != OK and img.load_jpg_from_buffer(pano) != OK:
			return
		var sky := Sky.new()
		var mat := PanoramaSkyMaterial.new()
		mat.panorama = ImageTexture.create_from_image(img)
		sky.sky_material = mat
		_env.sky = sky
		_panorama_key = key
	_env.background_mode = Environment.BG_SKY


## The mannequin's one light, or PoseForge's key and fill with its brighter,
## whiter ambient (its figures are lit so).
func _use_lights(modelled: bool) -> void:
	_lights[0].visible = not modelled
	_lights[1].visible = modelled
	_lights[2].visible = modelled
	_env.ambient_light_color = Color(1, 1, 1) if modelled else Color(0.75, 0.75, 0.8)
	_env.ambient_light_energy = 0.18 if modelled else 0.55
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC if modelled else Environment.TONE_MAPPER_LINEAR


## A hand's fingers, a joint at each knuckle (named "<finger>_<side>_<k>"),
## a thin capsule along each segment.
func _build_fingers(side: String, mat: Material) -> void:
	var mirror := Vector3(-1, 1, 1) if side == "r" else Vector3.ONE
	for f in FINGERS:
		var parent: Node3D = joints["wrist_" + side]
		var at: Vector3 = f[1] * mirror
		var lengths: Array = f[2]
		for k in lengths.size():
			var node := Node3D.new()
			node.name = "%s_%s_%d" % [f[0], side, k]  # by name: a copied figure finds its fingers so
			node.position = at
			parent.add_child(node)
			joints[node.name] = node
			var down := Vector3(0, -float(lengths[k]), 0)
			if f[0] == "thumb":
				down = Vector3(0, -0.7, 0.7).normalized() * float(lengths[k])  # down and forward
			_limb(node, down, 0.0085 if f[0] != "thumb" else 0.0105, mat)
			parent = node
			at = down


## Bends a hand's fingers to a named shape ("relaxed", "open", "fist", "point").
func _shape_hand(side: String, shape: String) -> void:
	var bends: Dictionary = HAND_SHAPES.get(shape, HAND_SHAPES["relaxed"])
	# Towards the palm: the left palm faces -x, so its fingers turn about +z
	# the negative way; the right's the positive way. The thumb crosses the
	# palm instead, turning about x.
	var sign := -1.0 if side == "l" else 1.0
	for f in FINGERS:
		var angles: Array = bends[f[0]]
		for k in angles.size():
			var node: Node3D = joints["%s_%s_%d" % [f[0], side, k]]
			var a := deg_to_rad(float(angles[k]))
			node.quaternion = Quaternion(Vector3.RIGHT, -a) if f[0] == "thumb" else Quaternion(Vector3.BACK, sign * a)


## Each finger bent from open to as far as a fist bends it, by `curls`
## ("l_thumb"... "r_little", 0..1).
func _curl_hand(side: String, curls: Dictionary) -> void:
	var fist: Dictionary = HAND_SHAPES["fist"]
	var sign := -1.0 if side == "l" else 1.0
	for f in FINGERS:
		var c := clampf(float(curls.get("%s_%s" % [side, f[0]], 0.25)), 0.0, 1.0)
		var angles: Array = fist[f[0]]
		for k in angles.size():
			var node: Node3D = joints["%s_%s_%d" % [f[0], side, k]]
			var a := deg_to_rad(float(angles[k])) * c
			node.quaternion = Quaternion(Vector3.RIGHT, -a) if f[0] == "thumb" else Quaternion(Vector3.BACK, sign * a)


## A figure's fingers on `sides` bent as `pose["hands"]` says, written into its "bones": each
## joint turned towards the palm, about the line across its finger.
func shape_model_hands(pose: Dictionary, sides: Array) -> void:
	if not (pose.has("model") and PoseLibrary.has_models()):
		return
	_ensure_model(pose["model"])
	if skeleton == null:
		return
	var bones: Dictionary = pose.get("bones", {})
	var curls := curls_of(pose)
	var at := func(name: String) -> Vector3: return skeleton.get_bone_global_rest(_bone[name]).origin
	for side: String in sides:
		var shape: String = pose.get("hands", {}).get(side, "relaxed")
		var hand := "mixamorig%sHand" % ("Left" if side == "l" else "Right")
		if shape == "posed" or not (_bone.has(hand) and _bone.has(hand + "Index1") and _bone.has(hand + "Pinky1") and _bone.has(hand + "Middle1")):
			continue
		var palm: Vector3 = (at.call(hand + "Middle1") - at.call(hand)).cross(at.call(hand + "Index1") - at.call(hand + "Pinky1")).normalized()
		if palm.y > 0.0:  # the rest pose holds the palms down
			palm = -palm
		var bends: Dictionary = HAND_SHAPES["fist"] if shape == "curl" else HAND_SHAPES.get(shape, HAND_SHAPES["relaxed"])
		for f: Array in FINGERS:
			var chain: String = hand + PoseScan.MIXAMO_FINGERS[f[0]]
			var first := 2 if f[0] == "thumb" else 1  # the thumb's first bone is in the palm
			if not (_bone.has(chain + str(first)) and _bone.has(chain + str(first + 1))):
				continue
			var towards: Vector3 = at.call(hand + "Pinky1") - at.call(hand + "Index1") if f[0] == "thumb" else palm  # the thumb folds across the palm
			var axis: Vector3 = (at.call(chain + str(first + 1)) - at.call(chain + str(first))).cross(towards).normalized()
			var c := float(curls["%s_%s" % [side, f[0]]]) if shape == "curl" else 1.0
			var angles: Array = bends[f[0]]
			for j in angles.size():
				var name := chain + str(first + j)
				if not _bone.has(name):
					break
				var b: int = _bone[name]
				var local := (skeleton.get_bone_global_rest(b).basis.orthonormalized().inverse() * axis).normalized()
				var turn := skeleton.get_bone_rest(b).basis.get_rotation_quaternion() * Quaternion(local, deg_to_rad(float(angles[j])) * c)
				bones[name] = Basis(turn).get_euler(EULER_ORDER_XYZ)
	pose["bones"] = bones


## The curls a pose's hands show now, as the sliders read them.
static func curls_of(pose: Dictionary) -> Dictionary:
	var out := {}
	var hands: Dictionary = pose.get("hands", {})
	var held: Dictionary = pose.get("curl", {})
	for side in ["l", "r"]:
		var shape: String = hands.get(side, "relaxed")
		for k in FINGERS.size():
			var key := "%s_%s" % [side, FINGERS[k][0]]
			out[key] = float(held.get(key, 0.25)) if shape == "curl" else float(SHAPE_CURLS.get(shape, SHAPE_CURLS["relaxed"])[k])
	return out


func _limb(on: Node3D, to: Vector3, radius: float, mat: Material) -> void:
	var m := MeshInstance3D.new()
	var c := CapsuleMesh.new()
	c.radius = radius
	c.height = maxf(to.length() + radius, radius * 2.0)
	m.mesh = c
	m.material_override = mat
	var dir := to.normalized()
	if dir.y < 0.0:
		dir = -dir  # a capsule is the same either way up
	if not dir.is_equal_approx(Vector3.UP):
		m.quaternion = Quaternion(Vector3.UP, dir)
	m.position = to * 0.5
	on.add_child(m)


func _ball(on: Node3D, radius: float, mat: Material) -> void:
	var m := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	m.mesh = s
	m.material_override = mat
	on.add_child(m)


func _egg(on: Node3D, at: Vector3, size: Vector3, mat: Material) -> void:
	var m := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.5
	s.height = 1.0
	m.mesh = s
	m.position = at
	m.scale = size
	m.material_override = mat
	on.add_child(m)


func _block(on: Node3D, at: Vector3, size: Vector3, mat: Material) -> void:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.position = at
	m.material_override = mat
	on.add_child(m)


## The model `id` in the scene (the one shown before goes), scaled and set
## on the ground as PoseForge sets it.
func _ensure_model(id: String) -> void:
	if id == model_id and model:
		return
	if model:
		model.queue_free()
	model = null
	skeleton = null
	_bone.clear()
	model_id = id
	_shader = ""
	_originals.clear()
	var scene := PoseLibrary.model_scene(id)
	if scene == null:
		return
	model = scene.instantiate()
	add_child(model)
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return
	skeleton = found[0]
	_bone = bone_map(skeleton)
	_ground = _fit(model, skeleton)
	_fit_k = model.scale.x


## PoseForge's bone names (whatever prefix a rig uses, as "mixamorig") ->
## the skeleton's indices.
static func bone_map(sk: Skeleton3D) -> Dictionary:
	var out := {}
	var prefix := RegEx.create_from_string("^mixamorig\\d*[:_-]?")
	for b in sk.get_bone_count():
		out["mixamorig" + prefix.sub(sk.get_bone_name(b), "")] = b
	return out


## A model scaled to PoseForge's height; returns how far up it goes to stand
## on the ground.
static func _fit(m: Node3D, sk: Skeleton3D) -> float:
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		mi.extra_cull_margin = 16384.0  # posed far from its rest, a skinned mesh's box says nothing
	var lo := INF
	var hi := -INF
	for b in sk.get_bone_count():
		var at := (sk.transform * sk.get_bone_global_rest(b)).origin
		lo = minf(lo, at.y)
		hi = maxf(hi, at.y)
	var k := PF_HEIGHT / maxf(hi - lo, 0.0001) * 0.93  # bones run from the ankles to the crown, inside the skin
	m.scale = Vector3.ONE * k
	return -lo * k + 0.07


var _fit_k := 1.0  # the model's scale fitted to PF_HEIGHT, before the body's height is applied

## CSP's 3D body shape on PoseForge's figure: head size, arm and leg length (the
## hand and foot kept their size), as factors of 1.
func _apply_shape(shape: Dictionary) -> void:
	var arms := float(shape.get("arms", 1.0))
	var legs := float(shape.get("legs", 1.0))
	_scale_bone("mixamorigHead", Vector3.ONE * float(shape.get("head", 1.0)))
	for side in ["Left", "Right"]:
		_scale_bone("mixamorig%sArm" % side, Vector3(1, arms, 1))
		_scale_bone("mixamorig%sHand" % side, Vector3(1, 1.0 / arms, 1))
		_scale_bone("mixamorig%sUpLeg" % side, Vector3(1, legs, 1))
		_scale_bone("mixamorig%sFoot" % side, Vector3(1, 1.0 / legs, 1))


func _scale_bone(name: String, s: Vector3) -> void:
	var b: int = _bone.get(name, -1)
	if b >= 0:
		skeleton.set_bone_pose_scale(b, s)


## CSP's light source: the key light from `around` and `height` (degrees) at
## `strength`, the fill from the other side. The default is PoseForge's.
var _light := {}
var light_tool := false  # the 3D bar's Light mode: the sun is shown and taken, the joints not
const SUN_REACH := 1.6  # m from the figure: where the light's handle sits


## The light's handle on the page: a sun on a sphere round the figure, on the side it shines from.
func sun_at() -> Vector2:
	return _project(_sun_world())


const SUN_SIZE := 0.13  # m: the handle's radius in the scene
static var _ico: Array = []  # [vertices, faces] of a unit icosahedron


static func _icosahedron() -> Array:
	if _ico.is_empty():
		var t := (1.0 + sqrt(5.0)) * 0.5
		var v: Array[Vector3] = []
		for q: Vector3 in [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
				Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
				Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]:
			v.append(q.normalized())
		var f := [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4],
				[11, 10, 2], [10, 7, 6], [7, 1, 8], [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9],
				[4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
		_ico = [v, f]
	return _ico


## The sun handle as faceted 3D: its faces facing the camera, far first, each [polygon, shade 0-1],
## and its orbit at its height as segments [a, b, behind the figure].
func sun_gizmo() -> Dictionary:
	var at := _sun_world()
	var eye := camera.global_position
	var basis := camera.global_transform.basis
	var key := (basis * Vector3(-0.45, 0.6, 0.65)).normalized()
	var ico := _icosahedron()
	var faces := []
	for f: Array in ico[1]:
		var w: Array[Vector3] = []
		for k: int in f:
			w.append(at + ico[0][k] * SUN_SIZE)
		var c := (w[0] + w[1] + w[2]) / 3.0
		var n := (w[1] - w[0]).cross(w[2] - w[0]).normalized()
		if n.dot(c - at) < 0.0:
			n = -n
		if n.dot(eye - c) <= 0.0:
			continue
		faces.append([c.distance_to(eye), PackedVector2Array([_project(w[0]), _project(w[1]), _project(w[2])]), maxf(n.dot(key), 0.0)])
	faces.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var ring := []
	var e := deg_to_rad(float(_light.get("height", 59.0)))
	var y := TARGET.y + sin(e) * SUN_REACH
	var r := cos(e) * SUN_REACH
	var prev := Vector3.ZERO
	for k in 65:
		var a := TAU * k / 64.0
		var q := Vector3(TARGET.x + sin(a) * r, y, TARGET.z + cos(a) * r)
		if k > 0:
			ring.append([_project(prev), _project(q), ((prev + q) * 0.5 - TARGET).dot(-basis.z) > 0.0])
		prev = q
	return {"faces": faces.map(func(x: Array) -> Array: return [x[1], x[2]]), "ring": ring,
			"centre": _project(TARGET), "at": _project(at)}


func _sun_world() -> Vector3:
	var a := deg_to_rad(float(_light.get("around", 56.0)))
	var e := deg_to_rad(float(_light.get("height", 59.0)))
	return TARGET + Vector3(sin(a) * cos(e), sin(e), cos(a) * cos(e)) * SUN_REACH


## The light as the sun dragged to `p`: over the front of its sphere, or the back while it is behind.
func _sun_dragged(light: Dictionary, p: Vector2) -> Dictionary:
	var o := camera.project_ray_origin(p)
	var d := camera.project_ray_normal(p)
	var oc := o - TARGET
	var b := oc.dot(d)
	var disc := b * b - (oc.length_squared() - SUN_REACH * SUN_REACH)
	var on: Vector3
	if disc >= 0.0:
		var behind := (_sun_world() - TARGET).dot(-camera.global_transform.basis.z) > 0.0
		on = o + d * (-b + (sqrt(disc) if behind else -sqrt(disc)))
	else:
		on = TARGET + (o + d * -b - TARGET).normalized() * SUN_REACH  # off the sphere: its rim
	var dir := (on - TARGET).normalized()
	var next := light.duplicate()
	next["around"] = roundf(rad_to_deg(atan2(dir.x, dir.z)))
	next["height"] = clampf(roundf(rad_to_deg(asin(clampf(dir.y, -1.0, 1.0)))), LightPad.LOWEST, 90.0)
	return next


func _aim_lights(light: Dictionary) -> void:
	_light = light
	var around := deg_to_rad(float(light.get("around", 56.0)))
	var height := deg_to_rad(float(light.get("height", 59.0)))
	var k := float(light.get("strength", 1.0))
	var at := func(a: float, e: float) -> Transform3D:
		var from := TARGET + Vector3(sin(a) * cos(e), sin(e), cos(a) * cos(e)) * 7.0
		return Transform3D(Basis.looking_at(TARGET - from, Vector3.UP if absf(e) < 1.5 else Vector3.FORWARD), from)
	_lights[0].transform = at.call(around, height)
	_lights[1].transform = at.call(around, height)
	_lights[2].transform = at.call(around + PI, deg_to_rad(20.0))
	_lights[0].light_energy = 1.1 * k
	_lights[1].light_energy = 0.48 * k
	_lights[2].light_energy = 0.2 * k


## Turns as a PoseForge pose gives them on a skeleton, from its rest.
static func pose_bones(sk: Skeleton3D, map: Dictionary, turns: Dictionary) -> void:
	sk.reset_bone_poses()
	for name: String in turns:
		var b: int = map.get(name, -1)
		if b >= 0:
			sk.set_bone_pose_rotation(b, Basis.from_euler(turns[name], EULER_ORDER_XYZ).get_rotation_quaternion())


## The model's surfaces in shading `mode` (see SHADERS).
func _shade(mode: String) -> void:
	_set_ink(mode == "outline")
	if mode == _shader or model == null:
		return
	_shader = mode
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if not _originals.has(mi):
			var mats := []
			for k in mi.mesh.get_surface_count():
				mats.append(mi.get_active_material(k))
			_originals[mi] = mats
		for k in mi.mesh.get_surface_count():
			var base: Material = _originals[mi][k]
			var shown: Material = null if mode == "realistic" else _shaded(base, mode)
			if _guided and base and mi.mesh.surface_get_format(k) & Mesh.ARRAY_FORMAT_TEX_UV2:
				shown = (shown if shown else base).duplicate()
				var last := shown
				while last.next_pass:
					last.next_pass = last.next_pass.duplicate()
					last = last.next_pass
				last.next_pass = _guide_material()
			mi.set_surface_override_material(k, shown)


func _shaded(base: Material, mode: String) -> Material:
	var color := Color(0.8, 0.8, 0.8)
	var tex: Texture2D = null
	if base is BaseMaterial3D:
		color = base.albedo_color
		tex = base.albedo_texture
	if mode == "clay":
		var sm := ShaderMaterial.new()
		sm.shader = _clay_shader()
		sm.set_shader_parameter("matcap", _matcap_texture())
		sm.set_shader_parameter("tint", color)
		sm.set_shader_parameter("use_tex", tex != null)
		if tex:
			sm.set_shader_parameter("tex", tex)
		return sm
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.albedo_texture = tex
	m.roughness = 1.0
	if mode == "flat":
		m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	else:  # toon and outline: lit in steps, as PoseForge's four-tone gradient
		m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		m.specular_mode = BaseMaterial3D.SPECULAR_TOON
	return m  # outline's lines are drawn over the whole view by _set_ink()


var _ink: MeshInstance3D
static var _ink_shader: Shader


## PoseForge's edge pass: the lines a draughtsman would see (silhouettes, one part in front of
## another, creases), found on screen from the depth, drawn over the cel shading.
func _set_ink(on: bool) -> void:
	if not on:
		if _ink:
			_ink.visible = false
		return
	if _ink == null:
		if _ink_shader == null:
			_ink_shader = Shader.new()
			_ink_shader.code = INK_SHADER
		var quad := QuadMesh.new()
		quad.size = Vector2(2, 2)
		var ink := ShaderMaterial.new()
		ink.shader = _ink_shader
		_ink = MeshInstance3D.new()
		_ink.mesh = quad
		_ink.material_override = ink
		_ink.extra_cull_margin = 16384.0
		_ink.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ink.position = Vector3(0, 0, -1)  # before the camera, so it is never culled
		camera.add_child(_ink)
	(_ink.material_override as ShaderMaterial).set_shader_parameter("far_z", camera.far)
	_ink.visible = true


const INK_SHADER := """shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec4 ink : source_color = vec4(0.07, 0.07, 0.09, 1.0);
uniform float depth_bias = 0.8;  // a jump of this much percent of the distance is an edge
uniform float crease = 0.4;  // how much the surface must turn between neighbours
uniform float far_z = 4000.0;
void vertex() {
	POSITION = vec4(VERTEX.xy, 0.0, 1.0);
}
vec3 at(vec2 uv, mat4 inv) {
	float d = texture(depth_tex, uv).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(uv, d) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(uv * 2.0 - 1.0, d);
#endif
	vec4 v = inv * vec4(ndc, 1.0);
	return v.xyz / v.w;
}
vec3 facing(vec2 uv, vec2 px, mat4 inv) {
	vec3 c = at(uv, inv);
	return normalize(cross(at(uv + vec2(px.x, 0.0), inv) - c, at(uv + vec2(0.0, px.y), inv) - c));
}
void fragment() {
	vec2 px = max(1.0, floor(VIEWPORT_SIZE.y / 900.0 + 0.5)) / VIEWPORT_SIZE;
	mat4 inv = INV_PROJECTION_MATRIX;
	vec2 uv = SCREEN_UV;
	float zc = -at(uv, inv).z;
	if (zc > far_z * 0.99) {
		discard;
	}
	float zl = -at(uv - vec2(px.x, 0.0), inv).z;
	float zr = -at(uv + vec2(px.x, 0.0), inv).z;
	float zd = -at(uv - vec2(0.0, px.y), inv).z;
	float zu = -at(uv + vec2(0.0, px.y), inv).z;
	float jump = max(max(abs(zc - zl), abs(zc - zr)), max(abs(zc - zd), abs(zc - zu)));
	float edge = step(depth_bias * 0.01 * zc, jump);
	vec3 n = facing(uv, px, inv);
	float turn = (1.0 - dot(n, facing(uv - vec2(px.x, 0.0), px, inv))) + (1.0 - dot(n, facing(uv + vec2(px.x, 0.0), px, inv)))
			+ (1.0 - dot(n, facing(uv - vec2(0.0, px.y), px, inv))) + (1.0 - dot(n, facing(uv + vec2(0.0, px.y), px, inv)));
	edge = max(edge, step(crease, turn));
	if (edge < 0.5) {
		discard;
	}
	ALBEDO = ink.rgb;
	ALPHA = ink.a;
}
"""


static var _clay: Shader
static var _guide: ShaderMaterial


## Lines over the skin like a reference bodysuit's: rings round the trunk and each limb, and
## lines down the front, sides and back. The figure's UV2 says where (make_figures.py guides()).
static func _guide_material() -> ShaderMaterial:
	if _guide == null:
		var shader := Shader.new()
		shader.code = """shader_type spatial;
render_mode unshaded, depth_draw_never, cull_back;
uniform vec4 ink : source_color = vec4(0.24, 0.42, 0.94, 1.0);
uniform float pixels = 1.3;  // the line's width on screen
void vertex() {
	VERTEX += NORMAL * 0.001;  // just over the skin it follows
}
float line(float t) {
	float d = abs(fract(t + 0.5) - 0.5) / max(fwidth(t), 1e-5);
	return 1.0 - smoothstep(pixels * 0.5, pixels * 0.5 + 1.0, d);
}
void fragment() {
	if (UV2.y < -0.5) {
		discard;
	}
	float a = max(line(UV2.x), line(UV2.y));  // the seam at the back falls on a line
	if (a < 0.01) {
		discard;
	}
	ALBEDO = ink.rgb;
	ALPHA = a * ink.a;
}
"""
		_guide = ShaderMaterial.new()
		_guide.shader = shader
		_guide.render_priority = 1
	return _guide


static func _clay_shader() -> Shader:
	if _clay == null:
		_clay = Shader.new()
		_clay.code = """shader_type spatial;
render_mode unshaded;
uniform sampler2D matcap : source_color, filter_linear;
uniform sampler2D tex : source_color, filter_linear;
uniform vec4 tint : source_color = vec4(1.0);
uniform bool use_tex = false;
void fragment() {
	vec3 lit = texture(matcap, NORMAL.xy * vec2(0.5, -0.5) + 0.5).rgb;
	vec3 base = use_tex ? texture(tex, UV).rgb : vec3(1.0);
	ALBEDO = lit * mix(vec3(1.0), base * tint.rgb, 0.35);
}
"""
	return _clay


## PoseForge's clay: a radial gradient, cream at the light through tan and
## brown to near black at the rim.
static func _matcap_texture() -> Texture2D:
	if _matcap == null:
		var n := 128
		var img := Image.create(n, n, false, Image.FORMAT_RGB8)
		var stops := [[0.0, Color("#fff5e6")], [0.45, Color("#c9a884")], [0.8, Color("#7a5a3c")], [1.0, Color("#1a1a1a")]]
		for y in n:
			for x in n:
				# The light from the upper left, as a matcap is lit.
				var d := Vector2(x - n * 0.38, y - n * 0.35).length() / (n * 0.75)
				var c: Color = stops[-1][1]
				for k in range(1, stops.size()):
					if d <= stops[k][0]:
						var t: float = (d - stops[k - 1][0]) / (stops[k][0] - stops[k - 1][0])
						c = (stops[k - 1][1] as Color).lerp(stops[k][1], t)
						break
				img.set_pixel(x, y, c)
		_matcap = ImageTexture.create_from_image(img)
	return _matcap


## The bone's place in the scene, posed.
func _bone_global(b: int) -> Transform3D:
	return skeleton.global_transform * skeleton.get_bone_global_pose(b)


## Puts the figure in `pose` (or hides it, for null) and renders once.
func apply(pose: Variant) -> void:
	_latest = pose
	_picked = int(pose.get("picked", -1)) if pose != null else -1
	var modelled: bool = pose != null and pose.has("model") and PoseLibrary.has_models()
	figure.visible = pose != null and pose.get("figure", true) and not modelled
	_use_lights(modelled)
	_aim_lights(pose.get("light", {}) if pose != null else {})
	if model:
		model.visible = false
	if pose == null:
		_sync_props([])
		_render()
		return
	_sync_props(pose.get("props", []))
	if modelled and not (pose["model"] == model_id and model) and not PoseLibrary.scene_ready(pose["model"]):
		_apply_once_read()  # the figure is read on ResourceLoader's threads: the rest shows meanwhile
	elif modelled:
		_ensure_model(pose["model"])
		if model and skeleton:
			model.visible = pose.get("figure", true)
			pose_bones(skeleton, _bone, pose.get("bones", {}))
			_apply_shape(pose.get("shape", {}))
			if PoseHair.dress(model, skeleton, _bone, String(pose.get("hair", "")), pose.get("hair_fit", {})):
				_shader = ""  # the new hair is shaded with the rest
			if PoseParts.dress(model, skeleton, _bone, String(pose.get("ears", "")), String(pose.get("tail", "")), pose.get("ears_fit", {}), pose.get("tail_fit", {})):
				_shader = ""
			if bool(pose.get("guides", true)) != _guided:
				_guided = not _guided
				_shader = ""
			_shade(String(pose.get("shader", "realistic")))
			var tall := float(pose.get("shape", {}).get("height", 1.0))
			model.scale = Vector3.ONE * _fit_k * tall
			var legs := float(pose.get("shape", {}).get("legs", 1.0))  # the hips come down with shorter legs: feet on the floor
			model.position = Vector3(pose["offset"]) + Vector3(0, _ground * tall - (1.0 - legs) * 0.47 * PF_HEIGHT * tall, 0)
			model.rotation = Vector3(0, float(pose.get("turn", 0.0)), 0)
	for name in joints:
		joints[name].quaternion = pose["joints"].get(name, Quaternion.IDENTITY)
	var hands: Dictionary = pose.get("hands", {})
	for side in ["l", "r"]:
		var shape: String = hands.get(side, "relaxed")
		if shape == "curl":  # each finger bent as far as its slider says
			_curl_hand(side, pose.get("curl", {}))
		elif shape != "posed":  # "posed": its fingers as "joints" has them
			_shape_hand(side, shape)
	figure.position = pose["offset"]
	var yaw: float = pose["yaw"]
	var pitch: float = pose["pitch"]
	var fov := float(pose.get("fov", 30.0))  # the lens: wide exaggerates the perspective, long flattens it
	var dist := float(pose["dist"])
	if pose.get("manga", false):  # CSP's manga perspective: very wide and close, the figure as big as before
		dist *= tan(deg_to_rad(fov) * 0.5) / tan(deg_to_rad(MANGA_FOV) * 0.5)
		fov = MANGA_FOV
	var aim: Vector3 = TARGET + Vector3(pose.get("focus", Vector3.ZERO))  # where the camera looks, moved by a two-finger pan
	var eye := aim + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist
	var look := Basis.looking_at(aim - eye, Vector3.UP)
	look = Basis(look.z, float(pose.get("roll", 0.0))) * look  # CSP's camera roll: about the line of sight
	camera.transform = Transform3D(look, eye)  # works out of the tree too
	camera.fov = fov
	# CSP's parallel projection: no perspective, framed as the lens framed the target
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL if pose.get("ortho", false) else Camera3D.PROJECTION_PERSPECTIVE
	camera.size = 2.0 * dist * tan(deg_to_rad(fov) * 0.5)
	# CSP's lens shift: the framing slid without turning the camera (no lines bent by it)
	var shift: Vector2 = pose.get("shift", Vector2.ZERO)
	camera.h_offset = shift.x * camera.size * 0.5
	camera.v_offset = shift.y * camera.size * 0.5
	_atmosphere(pose)
	_render()


func _render() -> void:
	var vp := get_viewport() as SubViewport
	if vp:
		vp.transparent_bg = _env.background_mode != Environment.BG_SKY  # a transparent viewport draws no sky
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE


## The objects as `props` says: built again only when which objects there
## are changes (a drag only moves them, so a model is never parsed twice).
func _sync_props(props: Array) -> void:
	var sig := ",".join(props.map(func(p: Dictionary) -> String: return p["kind"] + (str(hash(p["model"])) if p.has("model") else String(p.get("prop", "")))))
	if sig != _prop_sig:
		for n in _prop_nodes:
			n.queue_free()
		_prop_nodes.clear()
		for p: Dictionary in props:
			var holder := Node3D.new()
			holder.add_child(_make_prop(p))
			props_root.add_child(holder)
			_prop_nodes.append(holder)
		_prop_sig = sig
		_paint.clear()  # by index: read again from the pose for the objects as they are now
		_tris.clear()
	for i in props.size():
		var p: Dictionary = props[i]
		_prop_nodes[i].position = p.get("at", Vector3.ZERO)
		var tilt: Vector2 = p.get("tilt", Vector2.ZERO)  # turns about X and Z, beside the yaw
		_prop_nodes[i].rotation = Vector3(tilt.x, float(p.get("yaw", 0.0)), tilt.y)
		_prop_nodes[i].scale = Vector3.ONE * float(p.get("size", 1.0))
		_prop_nodes[i].visible = not p.get("hidden", false)
		_show_paint(i, p.get("paint", {}))
		if p["kind"] == "pfigure" and _prop_nodes[i].get_child_count() > 0:  # posed each time: a copy posed again is not built again
			var inner := _prop_nodes[i].get_child(0)
			var found := inner.find_children("*", "Skeleton3D", true, false)
			if not found.is_empty():
				var map := bone_map(found[0])
				pose_bones(found[0], map, p.get("bones", {}))
				PoseHair.dress(inner, found[0], map, String(p.get("hair", "")), p.get("hair_fit", {}))
				PoseParts.dress(inner, found[0], map, String(p.get("ears", "")), String(p.get("tail", "")), p.get("ears_fit", {}), p.get("tail_fit", {}))


# --- Painting on 3D (CSP 4.0) ---------------------------------------------------------------

const PAINT_SIZE := 1024  # each painted mesh's texture, a side
var _paint := {}  # "i:k" -> {"hash": of the PNG it came from, "image": Image, "texture": ImageTexture}
var _tris := {}  # "i:k" -> {"pos": PackedVector3Array (local, three a triangle), "uv": PackedVector2Array}


## An object's meshes that can be painted, in a fixed order (a figure's are posed: not these).
func _paint_meshes(i: int) -> Array:
	if i < 0 or i >= _prop_nodes.size():
		return []
	return _prop_nodes[i].find_children("*", "MeshInstance3D", true, false).filter(func(mi: MeshInstance3D) -> bool:
		return mi.mesh != null and mi.skin == null)


func _triangles(i: int, k: int, mi: MeshInstance3D) -> Dictionary:
	var key := "%d:%d" % [i, k]
	if _tris.has(key) and _tris[key]["mesh"] == mi.mesh:
		return _tris[key]
	var pos := PackedVector3Array()
	var uv := PackedVector2Array()
	for s in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] if arr[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if uvs.size() != verts.size():
			continue  # no UVs: nothing to paint on
		var count := idx.size() if not idx.is_empty() else verts.size()
		for c in count:
			var vi: int = idx[c] if not idx.is_empty() else c
			pos.append(verts[vi])
			uv.append(uvs[vi])
	_tris[key] = {"mesh": mi.mesh, "pos": pos, "uv": uv}
	return _tris[key]


## What the pen at page point `p` would paint: {"prop", "mesh", "uv", "texels" (texture pixels
## a world metre there), "depth"}, or {} over no paintable object.
func paint_hit(p: Vector2) -> Dictionary:
	var origin := camera.project_ray_origin(p)
	var dir := camera.project_ray_normal(p)
	var best := {}
	var nearest := INF
	for i in _prop_nodes.size():
		if not _prop_nodes[i].visible:
			continue
		var meshes := _paint_meshes(i)
		for k in meshes.size():
			var mi: MeshInstance3D = meshes[k]
			var inv := mi.global_transform.affine_inverse()
			var lo := inv * origin
			var ld := (inv.basis * dir)
			if not mi.get_aabb().grow(0.01).intersects_ray(lo, ld):
				continue
			var t := _triangles(i, k, mi)
			if t["pos"].is_empty():
				continue
			var hit: Vector4 = Formats.ray_triangles(lo, ld, t["pos"])
			if hit.x < 0.0:
				continue
			var world := mi.global_transform * (lo + ld * hit.x)
			var d := origin.distance_to(world)
			if d >= nearest:
				continue
			nearest = d
			var n := int(hit.y) * 3
			var a: Vector2 = t["uv"][n]
			var b: Vector2 = t["uv"][n + 1]
			var c: Vector2 = t["uv"][n + 2]
			var uv := a * (1.0 - hit.z - hit.w) + b * hit.z + c * hit.w
			var pa := mi.global_transform * Vector3(t["pos"][n])
			var pb := mi.global_transform * Vector3(t["pos"][n + 1])
			var pc := mi.global_transform * Vector3(t["pos"][n + 2])
			var world_area := (pb - pa).cross(pc - pa).length() * 0.5
			var uv_area := absf((b - a).cross(c - a)) * 0.5
			var texels := sqrt(uv_area / maxf(world_area, 1e-9)) * PAINT_SIZE
			best = {"prop": i, "mesh": k, "uv": uv, "texels": texels, "depth": d}
	return best


func _paint_entry(i: int, k: int) -> Dictionary:
	var key := "%d:%d" % [i, k]
	if not _paint.has(key):
		var img := Image.create(PAINT_SIZE, PAINT_SIZE, false, Image.FORMAT_RGBA8)
		_paint[key] = {"hash": 0, "image": img, "texture": ImageTexture.create_from_image(img)}
		_overlay(i, k, _paint[key]["texture"])
	return _paint[key]


func _overlay(i: int, k: int, tex: Texture2D) -> void:
	var meshes := _paint_meshes(i)
	if k >= meshes.size():
		return
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.9
	(meshes[k] as MeshInstance3D).material_overlay = mat


## A round dab of `color` (alpha its strength) at `uv` on object i's mesh k, `radius` texels;
## `erase` takes paint away instead. Shown at once; paint_png() reads it back to keep.
func paint_dab(i: int, k: int, uv: Vector2, radius: float, color: Color, erase := false) -> void:
	var e := _paint_entry(i, k)
	var img: Image = e["image"]
	var c := Vector2(fposmod(uv.x, 1.0), fposmod(uv.y, 1.0)) * PAINT_SIZE
	var r := clampf(radius, 0.75, 96.0)
	var x0 := maxi(0, floori(c.x - r))
	var x1 := mini(PAINT_SIZE - 1, ceili(c.x + r))
	var y0 := maxi(0, floori(c.y - r))
	var y1 := mini(PAINT_SIZE - 1, ceili(c.y + r))
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c)
			if d > r:
				continue
			var a := color.a * clampf((r - d) / maxf(r * 0.35, 0.75), 0.0, 1.0)  # a soft rim
			var was := img.get_pixel(x, y)
			if erase:
				was.a *= 1.0 - a
				img.set_pixel(x, y, was)
			else:
				var out_a := a + was.a * (1.0 - a)
				var rgb := (Vector3(color.r, color.g, color.b) * a + Vector3(was.r, was.g, was.b) * was.a * (1.0 - a)) / maxf(out_a, 1e-6)
				img.set_pixel(x, y, Color(rgb.x, rgb.y, rgb.z, out_a))
	(e["texture"] as ImageTexture).update(img)
	_render()  # the layer draws on change only: this dab is one


## Object i's painted meshes as PNGs to keep in the pose ({mesh index: bytes}), from what is shown.
func paint_png(i: int) -> Dictionary:
	var out := {}
	for k in _paint_meshes(i).size():
		var key := "%d:%d" % [i, k]
		if _paint.has(key):
			var bytes: PackedByteArray = (_paint[key]["image"] as Image).save_png_to_buffer()
			_paint[key]["hash"] = hash(bytes)  # what is shown is this: not read back again
			out[k] = bytes
	return out


## The pose's paint on object i's meshes, each read once (by its bytes) and laid over the mesh.
func _show_paint(i: int, paint: Dictionary) -> void:
	for k in paint:
		var key := "%d:%d" % [i, int(k)]
		var bytes: PackedByteArray = paint[k]
		var h := hash(bytes)
		if _paint.has(key) and _paint[key]["hash"] == h:
			var meshes := _paint_meshes(i)
			if int(k) < meshes.size() and (meshes[int(k)] as MeshInstance3D).material_overlay == null:
				_overlay(i, int(k), _paint[key]["texture"])  # the object was built again
			continue
		var img := Image.new()
		if img.load_png_from_buffer(bytes) != OK:
			continue
		img.convert(Image.FORMAT_RGBA8)
		if img.get_width() != PAINT_SIZE:
			img.resize(PAINT_SIZE, PAINT_SIZE)
		_paint[key] = {"hash": h, "image": img, "texture": ImageTexture.create_from_image(img)}
		_overlay(i, int(k), _paint[key]["texture"])
	for key: String in _paint.keys():  # paint taken away (an undo): off the mesh too
		var parts := key.split(":")
		if int(parts[0]) == i and not paint.has(int(parts[1])):
			var meshes := _paint_meshes(i)
			if int(parts[1]) < meshes.size():
				(meshes[int(parts[1])] as MeshInstance3D).material_overlay = null
			_paint.erase(key)


## One object at size 1, standing on its base at the origin.
func _make_prop(p: Dictionary) -> Node3D:
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color(0.72, 0.72, 0.74)
	grey.roughness = 0.9
	var m := MeshInstance3D.new()
	m.material_override = grey
	match p["kind"]:
		"box":
			var b := BoxMesh.new()
			m.mesh = b
			m.position.y = 0.5
		"ball":
			var s := SphereMesh.new()
			s.radius = 0.5
			s.height = 1.0
			m.mesh = s
			m.position.y = 0.5
		"cylinder":
			var c := CylinderMesh.new()
			c.top_radius = 0.5
			c.bottom_radius = 0.5
			c.height = 1.0
			m.mesh = c
			m.position.y = 0.5
		"floor":
			var f := PlaneMesh.new()
			f.size = Vector2(1, 1)  # sized by "size": 10 m by default
			m.mesh = f
			grey.albedo_color = Color(0.85, 0.85, 0.86)
		"room":
			# A floor and two walls, a corner to set a figure in (3 m high at size 1... times "size").
			var room := Node3D.new()
			for part in [[Vector3(0, 0, 0), Vector3(1, 0.02, 1)], [Vector3(0, 0.3, -0.5), Vector3(1, 0.6, 0.02)], [Vector3(-0.5, 0.3, 0), Vector3(0.02, 0.6, 1)]]:
				var w := MeshInstance3D.new()
				var box := BoxMesh.new()
				box.size = part[1]
				w.mesh = box
				w.position = part[0]
				w.material_override = grey
				room.add_child(w)
			return room
		"model":
			var scene := model_scene(p["model"] if p.has("model") else PropLibrary.bytes(String(p.get("prop", ""))))
			return scene if scene else Node3D.new()
		"pfigure":
			# Another of PoseForge's figures: its own model, posed as "bones" says.
			var scene := PoseLibrary.model_scene(String(p.get("model", PoseLibrary.DEFAULT_MODEL)))
			if scene == null:
				return Node3D.new()
			var other: Node3D = scene.instantiate()
			var found := other.find_children("*", "Skeleton3D", true, false)
			if not found.is_empty():
				other.position.y = _fit(other, found[0])
			return other
		"figure":
			# Another mannequin, held in the pose it was copied in: the live
			# one's geometry, each joint turned as "joints" says.
			var copy := figure.duplicate() as Node3D
			copy.position = Vector3.ZERO
			copy.visible = true
			var turns: Dictionary = p.get("joints", {})
			for name: String in turns:
				var j := copy.find_child(name, true, false) as Node3D
				if j:
					j.quaternion = turns[name]
			return copy
	return m


## A glTF binary (.glb, or a .gltf with everything embedded) as a scene,
## scaled to stand 1 m high on its base at the origin; null if it will not
## parse. Parsed once per model, copied for each view.
static func model_scene(bytes: PackedByteArray) -> Node3D:
	if bytes.is_empty() or bytes.size() > MAX_MODEL_BYTES:
		return null
	var key := hash(bytes)
	if not _models.has(key):
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var node: Node = null
		if doc.append_from_buffer(bytes, "", state) == OK:
			node = doc.generate_scene(state)
		if not node is Node3D:
			return null
		var box := _bounds(node as Node3D, Transform3D.IDENTITY)
		var fit := Node3D.new()
		fit.add_child(node)
		_heights[key] = box.size.y
		if box.size.y > 0.0001:
			var k := 1.0 / box.size.y
			(node as Node3D).scale = Vector3.ONE * k
			(node as Node3D).position = -Vector3(box.get_center().x, box.position.y, box.get_center().z) * k
		_models[key] = fit
	return (_models[key] as Node3D).duplicate()


## A Wavefront .obj (vertices, normals, texture coordinates, faces of any number of corners) as
## a .glb, so it is kept and drawn as every other model; empty if it holds no faces.
static func obj_to_glb(text: String) -> PackedByteArray:
	var vs: Array[Vector3] = []
	var ns: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := 0
	var has_normals := false
	for raw in text.split("\n"):
		var line := raw.strip_edges()
		var f := line.split(" ", false)
		if f.is_empty():
			continue
		match f[0]:
			"v":
				if f.size() >= 4:
					vs.append(Vector3(f[1].to_float(), f[2].to_float(), f[3].to_float()))
			"vn":
				if f.size() >= 4:
					ns.append(Vector3(f[1].to_float(), f[2].to_float(), f[3].to_float()))
			"vt":
				if f.size() >= 3:
					uvs.append(Vector2(f[1].to_float(), 1.0 - f[2].to_float()))
			"f":
				var corners := []
				for k in range(1, f.size()):
					var idx := f[k].split("/")
					var vi := idx[0].to_int()
					corners.append([vi - 1 if vi > 0 else vs.size() + vi,
							(idx[1].to_int() - 1) if idx.size() > 1 and idx[1] != "" else -1,
							(idx[2].to_int() - 1) if idx.size() > 2 and idx[2] != "" else -1])
				for k in range(1, corners.size() - 1):  # a fan of triangles, wound as glTF wants
					for c in [corners[0], corners[k + 1], corners[k]]:
						if c[2] >= 0 and c[2] < ns.size():
							st.set_normal(ns[c[2]])
							has_normals = true
						if c[1] >= 0 and c[1] < uvs.size():
							st.set_uv(uvs[c[1]])
						if c[0] >= 0 and c[0] < vs.size():
							st.add_vertex(vs[c[0]])
					faces += 1
	if faces == 0:
		return PackedByteArray()
	if not has_normals:
		st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var root := Node3D.new()
	root.add_child(mi)
	mi.owner = root
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var out := PackedByteArray()
	if doc.append_from_scene(root, state) == OK:
		out = doc.generate_buffer(state)
	root.free()
	return out


## An .stl (binary or text: a 3D printer's figure) as a .glb, Z up turned to Y up. Corners in
## the same place are shared and smoothed, which also keeps a big print under MAX_MODEL_BYTES.
static func stl_to_glb(bytes: PackedByteArray) -> PackedByteArray:
	var corners := PackedVector3Array()
	var count := bytes.decode_u32(80) if bytes.size() >= 84 else 0
	if count > 0 and bytes.size() == 84 + 50 * count:
		corners.resize(count * 3)
		for t in count:
			for c in 3:
				var at := 84 + 50 * t + 12 + 12 * c
				corners[t * 3 + c] = Vector3(bytes.decode_float(at), bytes.decode_float(at + 4), bytes.decode_float(at + 8))
	else:
		for raw in bytes.get_string_from_utf8().split("\n"):
			var f := raw.strip_edges().split(" ", false)
			if f.size() >= 4 and f[0] == "vertex":
				corners.append(Vector3(f[1].to_float(), f[2].to_float(), f[3].to_float()))
		corners.resize(corners.size() - corners.size() % 3)
	if corners.is_empty():
		return PackedByteArray()
	var where := {}
	var verts := PackedVector3Array()
	var index := PackedInt32Array()
	index.resize(corners.size())
	for i in corners.size():
		var p := Vector3(corners[i].x, corners[i].z, -corners[i].y)
		var k: int = where.get(p, -1)
		if k < 0:
			k = verts.size()
			where[p] = k
			verts.append(p)
		index[i] = k
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	for t in range(0, index.size(), 3):
		var a := index[t]
		var b := index[t + 1]
		var c := index[t + 2]
		index[t + 1] = c  # Godot's front faces turn the other way from the file's
		index[t + 2] = b
		var n := (verts[b] - verts[a]).cross(verts[c] - verts[a])
		normals[a] += n
		normals[b] += n
		normals[c] += n
	for i in normals.size():
		normals[i] = normals[i].normalized()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var root := Node3D.new()
	root.add_child(mi)
	mi.owner = root
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var out := PackedByteArray()
	if doc.append_from_scene(root, state) == OK:
		out = doc.generate_buffer(state)
	root.free()
	return out


## A model's own height in its file's units (PoseForge's props: centimetres).
static func model_height(bytes: PackedByteArray) -> float:
	return _heights.get(hash(bytes), 1.0) if model_scene(bytes) else 1.0


## Every mesh's box under `n`, in n's parent's space.
static func _bounds(n: Node3D, xf: Transform3D) -> AABB:
	var here := xf * n.transform
	var out := AABB()
	var first := true
	if n is MeshInstance3D and (n as MeshInstance3D).mesh:
		out = here * (n as MeshInstance3D).mesh.get_aabb()
		first = false
	for c in n.get_children():
		if c is Node3D:
			var b := _bounds(c, here)
			if b.size != Vector3.ZERO:
				out = b if first else out.merge(b)
				first = false
	return out


## Where an object's handle is on the page: its middle (a floor's or room's
## at its base).
## A point of the scene on the layer; one the camera cannot see (behind it, or before the
## camera is placed) lies far off the page, never under a pen.
func _project(p: Vector3) -> Vector2:
	if camera.is_position_behind(p):
		return Vector2(-1e6, -1e6)
	return camera.unproject_position(p)


func prop_at(i: int) -> Vector2:
	var n := _prop_nodes[i]
	if not n.visible:
		return Vector2(-1e6, -1e6)  # a hidden object is not picked
	var up := 0.0 if n.get_child_count() > 0 and n.get_child(0) is MeshInstance3D and (n.get_child(0) as MeshInstance3D).mesh is PlaneMesh else 0.5
	return _project(n.global_position + Vector3.UP * up * n.scale.y)


## Every joint's turn as the figure stands now (fingers too): what a copy
## of it keeps.
func figure_joints() -> Dictionary:
	var out := {}
	for name: String in joints:
		out[name] = (joints[name] as Node3D).quaternion
	return out


func prop_count() -> int:
	return _prop_nodes.size()


## Where a joint is on the page ("bone:<name>" for the model's).
func joint_at(name: String) -> Vector2:
	if name.begins_with("bone:"):
		return _project(_bone_global(_bone[name.substr(5)]).origin)
	return _project(joints[name].global_position)


## The figure's box on the layer: round its joints, grown so the head and hands fall inside
## (the Object tool's box, to move and scale the whole reference). Empty when nothing shows.
func figure_rect() -> Rect2:
	var out := Rect2()
	var first := true
	for name: String in handle_names():
		var where: Vector3 = _bone_global(_bone[name.substr(5)]).origin if name.begins_with("bone:") else joints[name].global_position
		if camera.is_position_behind(where):
			continue
		var p := joint_at(name)
		out = Rect2(p, Vector2.ZERO) if first else out.expand(p)
		first = false
	if first:
		return Rect2()
	var pad := maxf(out.size.x, out.size.y) * 0.12
	return out.grow(pad)


## The handles there are now: the mannequin's joints, or the model's bones.
func handle_names() -> Array:
	if model and model.visible and skeleton:
		return PF_HANDLES.keys().filter(func(n: String) -> bool: return _bone.has(n)).map(func(n: String) -> String: return "bone:" + n)
	return HANDLES if figure.visible else []


## The picked object's middle in the scene, and its axis gizmo: ["axis:<x|y|z>:<i>", from, to]
## on the page for each axis seen (CSP's 3D object handles: a drag along one moves it along it).
func _prop_centre(i: int) -> Vector3:
	var n := _prop_nodes[i]
	var up := 0.0 if n.get_child_count() > 0 and n.get_child(0) is MeshInstance3D and (n.get_child(0) as MeshInstance3D).mesh is PlaneMesh else 0.5
	return n.global_position + Vector3.UP * up * n.scale.y


func axis_handles() -> Array:
	if _picked < 0 or _picked >= _prop_nodes.size() or not _prop_nodes[_picked].visible:
		return []
	var c := _prop_centre(_picked)
	var reach := 0.4 + _prop_nodes[_picked].scale.length() * 0.35
	var out := []
	for k: String in AXES:
		var tip: Vector3 = c + AXES[k] * reach
		if not camera.is_position_behind(c) and not camera.is_position_behind(tip):
			out.append(["axis:%s:%d" % [k, _picked], _project(c), _project(tip)])
	return out


## PoseForge's rotate gizmo: three rings round the bone or object picked (ring_target), one
## about each of the scene's axes, as ["ring:<x|y|z>:<target>", their points on the page].
func ring_handles() -> Array:
	var c: Variant = _ring_centre()
	if c == null or camera.is_position_behind(c):
		return []
	var radius := 0.07 * camera.global_position.distance_to(c)  # about the same size on the page however near
	var out := []
	for k: String in AXES:
		var axis: Vector3 = AXES[k]
		var u := axis.cross(Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT).normalized()
		var w := axis.cross(u)
		var pts := PackedVector2Array()
		for s in RING_STEPS + 1:
			var t := TAU * s / RING_STEPS
			pts.append(_project(c + (u * cos(t) + w * sin(t)) * radius))
		out.append(["ring:%s:%s" % [k, ring_target], pts])
	return out


func _ring_centre() -> Variant:
	if ring_target.begins_with("bone:"):
		var name := ring_target.substr(5)
		if skeleton == null or not _bone.has(name) or not (model and model.visible):
			return null
		return _bone_global(_bone[name]).origin
	if ring_target.begins_with("prop:"):
		var i := int(ring_target.substr(5))
		if i < 0 or i >= _prop_nodes.size() or not _prop_nodes[i].visible:
			return null
		return _prop_centre(i)
	return null


## The handle under `p` (page coordinates) within `reach`, or "".
func handle_at(p: Vector2, reach: float) -> String:
	if light_tool:  # the sun alone: anywhere else orbits
		return "sun" if sun_at().distance_to(p) < reach * 1.5 else ""
	var best := ""
	var best_d := reach
	for h: Array in axis_handles():  # the gizmo's tips first: they sit over the object's own handle
		var d: float = (h[2] as Vector2).distance_to(p)
		if d < best_d:
			best = h[0]
			best_d = d
	if best != "":
		return best
	for h: Array in ring_handles():  # then the rings, before the joints they circle
		var pts: PackedVector2Array = h[1]
		for s in pts.size() - 1:
			var d := Geometry2D.get_closest_point_to_segment(p, pts[s], pts[s + 1]).distance_to(p)
			if d < best_d * 0.6:
				best = h[0]
				best_d = d / 0.6
	if best != "":
		return best
	for i in _prop_nodes.size():
		if camera.is_position_behind(_prop_nodes[i].global_position):
			continue
		var dp := prop_at(i).distance_to(p)
		if dp < best_d:
			best = "prop:%d" % i
			best_d = dp
	for name: String in handle_names():
		var where: Vector3 = _bone_global(_bone[name.substr(5)]).origin if name.begins_with("bone:") else joints[name].global_position
		if camera.is_position_behind(where):
			continue
		var d := joint_at(name).distance_to(p)
		if d < best_d:
			best = name
			best_d = d
	return best


## The pose after the pen moved from `a` to `b` holding `grab`: a joint
## (its parent turns about the line of sight so the joint follows the pen),
## "hips" (the figure moves in the plane facing the camera) or "orbit" (the
## camera goes round the figure). The figure must be showing `pose`.
func dragged(pose: Dictionary, grab: String, a: Vector2, b: Vector2) -> Dictionary:
	_was_bones = pose.get("bones", {})
	var next := pose.duplicate(true)
	if grab == "sun":
		next["light"] = _sun_dragged(pose.get("light", {}), b)
		return next
	if grab == "orbit":
		next["yaw"] = float(pose["yaw"]) - (b.x - a.x) * 0.0025
		next["pitch"] = clampf(float(pose["pitch"]) + (b.y - a.y) * 0.0025, -1.4, 1.4)
		return next
	if grab.begins_with("axis:"):
		# Along one axis only: the pen's move measured along that axis as it shows on the page.
		var part := grab.split(":")
		var i := int(part[2])
		var props: Array = next.get("props", [])
		if i >= props.size() or i >= _prop_nodes.size():
			return next
		var axis: Vector3 = AXES[part[1]]
		var c := _prop_centre(i)
		var shown := _project(c + axis) - _project(c)
		if shown.length_squared() > 1.0:
			props[i]["at"] = Vector3(props[i].get("at", Vector3.ZERO)) + axis * (b - a).dot(shown) / shown.length_squared()
		next["picked"] = i
		return next
	if grab.begins_with("prop:"):
		# Over the ground, at its own height: where the pen points on that plane.
		var i := int(grab.substr(5))
		var props: Array = next.get("props", [])
		if i >= props.size():
			return next
		var at: Vector3 = props[i].get("at", Vector3.ZERO)
		var level := Plane(Vector3.UP, at.y)
		var ha: Variant = level.intersects_ray(camera.project_ray_origin(a), camera.project_ray_normal(a))
		var hb: Variant = level.intersects_ray(camera.project_ray_origin(b), camera.project_ray_normal(b))
		if ha is Vector3 and hb is Vector3:
			props[i]["at"] = at + (hb - ha)
		else:  # seen edge on: in the plane facing the camera
			var depth := -(camera.global_transform.affine_inverse() * at).z
			props[i]["at"] = at + camera.project_position(b, depth) - camera.project_position(a, depth)
		next["picked"] = i
		return next
	if grab.begins_with("bone:"):
		return _bone_dragged(next, grab.substr(5), a, b)
	if grab.begins_with("ring:"):
		return _ring_dragged(next, grab, a, b)
	if grab == "spin":  # the Turn tool: the figure round its own upright
		var by := (b.x - a.x) * 0.01
		if next.has("model"):
			next["turn"] = wrapf(float(next.get("turn", 0.0)) + by, -PI, PI)
		else:
			var hips: Quaternion = next["joints"].get("hips", Quaternion.IDENTITY)
			next["joints"]["hips"] = Quaternion(Vector3.UP, by) * hips
		return next
	if grab == "hips" or grab == "move":
		var at: Vector3 = joints["hips"].global_position
		var depth := -(camera.global_transform.affine_inverse() * at).z
		next["offset"] = pose["offset"] + camera.project_position(b, depth) - camera.project_position(a, depth)
		return next
	if follow:
		return _pulled_joints(next, grab, a, b)
	var pivot: String = parent_of[grab]
	var node: Node3D = joints[pivot]
	var p := joint_at(pivot)
	if a.distance_to(p) < 2.0 or b.distance_to(p) < 2.0:
		return next
	var angle := (b - p).angle() - (a - p).angle()
	# Looking along the camera, a turn about its forward axis by `angle` turns
	# the joint on the page by the same angle (both clockwise, y down).
	var forward := -camera.global_basis.z.normalized()
	var turned := Basis(forward, angle) * node.global_basis.orthonormalized()
	var local := (node.get_parent() as Node3D).global_basis.orthonormalized().inverse() * turned
	next["joints"][pivot] = local.get_rotation_quaternion()
	return next


## The model's turn of a dragged bone: the hips carry the figure in the
## plane facing the camera; another handle turns the bone it hangs from
## about the line of sight, so the handle follows the pen on the page.
func _bone_dragged(next: Dictionary, handle: String, a: Vector2, b: Vector2) -> Dictionary:
	var locked: Array = next.get("locked", [])
	if follow and PF_HANDLES.get(handle, "") != "":
		return _pulled_bones(next, handle, a, b)
	if PF_IK.has(handle) and _bone.has(PF_IK[handle][0]) and _bone.has(PF_IK[handle][1]):
		if PF_IK[handle][0] in locked or PF_IK[handle][1] in locked:
			return next  # CSP's fixed joint: the limb does not move
		return _limited(_reached(next, handle, a, b), [PF_IK[handle][0], PF_IK[handle][1]])
	var pivot: String = PF_HANDLES.get(handle, "")
	if pivot == "":
		var at := _bone_global(_bone[handle]).origin
		var depth := -(camera.global_transform.affine_inverse() * at).z
		next["offset"] = Vector3(next["offset"]) + camera.project_position(b, depth) - camera.project_position(a, depth)
		return next
	if not _bone.has(pivot) or pivot in locked:
		return next
	var pi: int = _bone[pivot]
	var p := _project(_bone_global(pi).origin)
	if a.distance_to(p) < 2.0 or b.distance_to(p) < 2.0:
		return next
	var angle := (b - p).angle() - (a - p).angle()
	var forward := -camera.global_basis.z.normalized()
	var turned := Basis(forward, angle) * _bone_global(pi).basis.orthonormalized()
	var parent := skeleton.get_bone_parent(pi)
	var above := (_bone_global(parent).basis if parent >= 0 else skeleton.global_basis).orthonormalized()
	var local := above.inverse() * turned
	var turns: Dictionary = next.get("bones", {}).duplicate()
	turns[pivot] = local.get_euler(EULER_ORDER_XYZ)
	next["bones"] = turns
	skeleton.set_bone_pose_rotation(pi, local.get_rotation_quaternion())  # shown so at once: the next step starts from it
	return _limited(next, [pivot])


## A ring dragged: a turn about its axis, as the pen goes round the ring's middle on the page;
## a ring seen edge on is turned by the pen's move across it instead.
func _ring_dragged(next: Dictionary, grab: String, a: Vector2, b: Vector2) -> Dictionary:
	var part := grab.split(":", true, 2)
	var axis: Vector3 = AXES[part[1]]
	var target := part[2]
	var c: Variant = _ring_centre()
	if c == null:
		return next
	var forward := -camera.global_basis.z.normalized()
	var facing := axis.dot(forward)
	var p := _project(c)
	var angle := 0.0
	if absf(facing) > 0.25 and a.distance_to(p) > 2.0 and b.distance_to(p) > 2.0:
		angle = wrapf((b - p).angle() - (a - p).angle(), -PI, PI) * signf(facing)
	else:
		var shown := (_project(c + axis) - p).normalized()
		angle = (b - a).dot(Vector2(-shown.y, shown.x)) * 0.01
	if target.begins_with("prop:"):
		var i := int(target.substr(5))
		var props: Array = next.get("props", [])
		if i >= props.size():
			return next
		match part[1]:
			"y":
				props[i]["yaw"] = wrapf(float(props[i].get("yaw", 0.0)) + angle, -PI, PI)
			"x":
				props[i]["tilt"] = Vector2(props[i].get("tilt", Vector2.ZERO)) + Vector2(angle, 0.0)
			"z":
				props[i]["tilt"] = Vector2(props[i].get("tilt", Vector2.ZERO)) + Vector2(0.0, angle)
		next["picked"] = i
		return next
	var name := target.substr(5)
	if not _bone.has(name) or name in next.get("locked", []):
		return next
	var bi: int = _bone[name]
	var turned := Basis(axis, angle) * _bone_global(bi).basis.orthonormalized()
	var parent := skeleton.get_bone_parent(bi)
	var above := (_bone_global(parent).basis if parent >= 0 else skeleton.global_basis).orthonormalized()
	var local := above.inverse() * turned
	var turns: Dictionary = next.get("bones", {}).duplicate()
	turns[name] = local.get_euler(EULER_ORDER_XYZ)
	next["bones"] = turns
	skeleton.set_bone_pose_rotation(bi, local.get_rotation_quaternion())
	return _limited(next, [name])


## With joint limits on, each named bone resists being turned far from rest (JOINT_LIMITS), its swing
## and twist apart: past SOFT of a range each step outwards counts for less, down to STIFF at the
## range's end and beyond it. A pull, never a wall: a pose past the range can still be made.
const SOFT := 0.6
const STIFF := 0.12


## How much of a step from `was` to `want` (one angle) its range lets through, STIFF..1.
static func _let_through(was: float, want: float, lim: float) -> float:
	if want <= was + 0.0001 or was <= lim * SOFT:
		return 1.0  # back towards rest, or still easy: free
	var left := clampf((lim - was) / (lim * (1.0 - SOFT)), 0.0, 1.0)
	return lerpf(STIFF, 1.0, left * left)


## A bone's turn from rest split into [swing, twist] (radians): twist about its own +Y, swing the rest.
static func _swing_twist(rest: Quaternion, q: Quaternion) -> Vector2:
	var d := (rest.inverse() * q).normalized()
	if d.w < 0.0:
		d = -d
	var twist := 2.0 * atan2(d.y, d.w)
	var t := Quaternion(0.0, d.y, 0.0, d.w)
	var swing := d * (t.normalized().inverse() if t.length() > 0.00001 else Quaternion.IDENTITY)
	return Vector2(absf(swing.normalized().get_angle()), absf(wrapf(twist, -PI, PI)))


func _limited(next: Dictionary, names: Array) -> Dictionary:
	if not next.get("limits", true):
		return next
	var turns: Dictionary = next.get("bones", {}).duplicate()
	for n: String in names:
		if not turns.has(n) or not _bone.has(n):
			continue
		var span := Vector2(60.0, 30.0)
		for row: Array in JOINT_LIMITS:
			if n.to_lower().contains(row[0]):
				span = Vector2(row[1], row[2])
				break
		var e: Vector3 = turns[n]
		var rest := skeleton.get_bone_rest(_bone[n]).basis.get_rotation_quaternion()
		var to := Basis.from_euler(e, EULER_ORDER_XYZ).get_rotation_quaternion()
		var from := Basis.from_euler(_was_bones[n], EULER_ORDER_XYZ).get_rotation_quaternion() if _was_bones.has(n) else rest
		var at := _swing_twist(rest, from)
		var going := _swing_twist(rest, to)
		# The whole step shortened by the stiffer of the two: each held on its own would turn the
		# bone off the axis it was turned about.
		var k := minf(_let_through(at.x, going.x, deg_to_rad(span.x)), _let_through(at.y, going.y, deg_to_rad(span.y)))
		if k >= 1.0:
			continue
		var held := from.slerp(to, k)
		turns[n] = Basis(held).get_euler(EULER_ORDER_XYZ)
		skeleton.set_bone_pose_rotation(_bone[n], held)
	next["bones"] = turns
	return next


## Where `end` (now at `at`) is pulled to: under the pen, at its own depth. The pen itself, not the
## end moved by the pen's step: out of reach, the end would fall further behind it each step.
func _pull_target(at: Vector3, _a: Vector2, b: Vector2) -> Vector3:
	return camera.project_position(b, -(camera.global_transform.affine_inverse() * at).z)


## CCD IK on the mannequin: each joint up from the end, to the hips, turns by its share
## (FOLLOW_SHARE) to swing the end towards the pen; the near ones a few rounds, the far ones once.
func _pulled_joints(next: Dictionary, grab: String, a: Vector2, b: Vector2) -> Dictionary:
	var locked: Array = next.get("locked", [])
	var chain := []
	var j: String = parent_of.get(grab, "")
	while j != "" and j != "hips" and chain.size() < 5:
		if j not in locked:
			chain.append(j)
		j = parent_of.get(j, "")
	var end: Node3D = joints[grab]
	var target := _pull_target(end.global_position, a, b)
	for _k in 6:
		for n in chain.size():
			if _k > 0 and n >= FOLLOW_NEAR:
				break
			var name: String = chain[n]
			var node: Node3D = joints[name]
			var from := end.global_position - node.global_position
			var to := target - node.global_position
			if from.length() < 0.001 or to.length() < 0.001:
				continue
			var turn := Quaternion.IDENTITY.slerp(Quaternion(from.normalized(), to.normalized()), FOLLOW_SHARE[n])
			var turned := Basis(turn) * node.global_basis.orthonormalized()
			node.quaternion = ((node.get_parent() as Node3D).global_basis.orthonormalized().inverse() * turned).get_rotation_quaternion()
	for name: String in chain:
		next["joints"][name] = (joints[name] as Node3D).quaternion
	return next


## The same pull on a PoseForge figure's bones, from the bone the handle hangs from up to the hips;
## joint limits (when on) hold each bone in its range.
func _pulled_bones(next: Dictionary, handle: String, a: Vector2, b: Vector2) -> Dictionary:
	var locked: Array = next.get("locked", [])
	var hips: int = _bone.get("mixamorigHips", -1)
	var names := {}
	for n: String in _bone:
		names[_bone[n]] = n
	var chain := []  # [index, name]
	var i: int = _bone.get(String(PF_HANDLES.get(handle, "")), -1)
	while i >= 0 and i != hips and chain.size() < 5:
		if names.has(i) and String(names[i]) not in locked:
			chain.append([i, names[i]])
		i = skeleton.get_bone_parent(i)
	if chain.is_empty() or not _bone.has(handle):
		return next
	var end: int = _bone[handle]
	var target := _pull_target(_bone_global(end).origin, a, b)
	var turns: Dictionary = next.get("bones", {}).duplicate()
	for _k in 6:
		for n in chain.size():
			if _k > 0 and n >= FOLLOW_NEAR:
				break
			var link: Array = chain[n]
			var bi: int = link[0]
			var at := _bone_global(bi).origin
			var from := _bone_global(end).origin - at
			var to := target - at
			if from.length() < 0.001 or to.length() < 0.001:
				continue
			var turn := Quaternion.IDENTITY.slerp(Quaternion(from.normalized(), to.normalized()), FOLLOW_SHARE[n])
			var turned := Basis(turn) * _bone_global(bi).basis.orthonormalized()
			var parent := skeleton.get_bone_parent(bi)
			var above := (_bone_global(parent).basis if parent >= 0 else skeleton.global_basis).orthonormalized()
			var local := above.inverse() * turned
			skeleton.set_bone_pose_rotation(bi, local.get_rotation_quaternion())
			turns[link[1]] = local.get_euler(EULER_ORDER_XYZ)
	next["bones"] = turns
	return _limited(next, chain.map(func(l: Array) -> String: return l[1]))


## Two-bone IK: the limb's end moved as the pen moved (in the plane facing
## the camera), the upper bone turned so the middle joint lies where the
## two lengths meet the new reach, on the side it was bent to, then the
## lower bone turned onto the end.
func _reached(next: Dictionary, handle: String, a: Vector2, b: Vector2) -> Dictionary:
	var upper: int = _bone[PF_IK[handle][0]]
	var lower: int = _bone[PF_IK[handle][1]]
	var end: int = _bone[handle]
	var A := _bone_global(upper).origin
	var B := _bone_global(lower).origin
	var C := _bone_global(end).origin
	var depth := -(camera.global_transform.affine_inverse() * C).z
	var T := C + camera.project_position(b, depth) - camera.project_position(a, depth)
	var la := A.distance_to(B)
	var lb := B.distance_to(C)
	var reach := clampf(A.distance_to(T), absf(la - lb) + 0.0001, la + lb - 0.0001)
	var u := (T - A).normalized()
	var side := (B - A) - u * (B - A).dot(u)  # the way the joint is bent now
	if side.length() < 0.00001:
		side = u.cross(-camera.global_basis.z).cross(u)  # straight: bend it across the view
	side = side.normalized()
	var cos_a := clampf((la * la + reach * reach - lb * lb) / (2.0 * la * reach), -1.0, 1.0)
	var B2 := A + la * (u * cos_a + side * sqrt(1.0 - cos_a * cos_a))
	var r1 := Quaternion((B - A).normalized(), (B2 - A).normalized())
	var g_upper := Basis(r1) * _bone_global(upper).basis.orthonormalized()
	var C1 := B2 + Basis(r1) * (C - B)
	var r2 := Quaternion((C1 - B2).normalized(), (A + u * reach - B2).normalized())
	var g_lower := Basis(r2) * Basis(r1) * _bone_global(lower).basis.orthonormalized()
	var parent := skeleton.get_bone_parent(upper)
	var above := (_bone_global(parent).basis if parent >= 0 else skeleton.global_basis).orthonormalized()
	var local_upper := above.inverse() * g_upper
	var local_lower := g_upper.inverse() * g_lower
	var turns: Dictionary = next.get("bones", {}).duplicate()
	turns[PF_IK[handle][0]] = local_upper.get_euler(EULER_ORDER_XYZ)
	turns[PF_IK[handle][1]] = local_lower.get_euler(EULER_ORDER_XYZ)
	next["bones"] = turns
	skeleton.set_bone_pose_rotation(upper, local_upper.get_rotation_quaternion())
	skeleton.set_bone_pose_rotation(lower, local_lower.get_rotation_quaternion())
	return next


func _apply_once_read() -> void:
	if _awaiting_model:
		return
	_awaiting_model = true
	var tree := Engine.get_main_loop() as SceneTree  # (the layer's viewport may be parked off the tree)
	while _latest is Dictionary and _latest.has("model") and not PoseLibrary.scene_ready(_latest["model"]):
		await tree.process_frame
	_awaiting_model = false
	apply(_latest)


## Turns the camera to a named view: "front", "side", "back", "three_quarter".
## `pose` with its figure in the pose of `points` (PoseScan.to_scene's), seen from the front
## as the photo was, the feet on the floor; the fingers stay as they were.
func scanned(pose: Dictionary, points: PackedVector3Array) -> Dictionary:
	var next := viewed_from(pose, "front")
	next["view"] = "front"
	next["pitch"] = 0.0
	next["turn"] = 0.0
	var modelled: bool = pose.has("model") and PoseLibrary.has_models()
	if modelled:
		_ensure_model(pose["model"])
	if modelled and skeleton:
		var space := (model.global_transform.affine_inverse() * skeleton.global_transform).basis.orthonormalized()
		var local := PackedVector3Array()
		for p in points:
			local.append(space.inverse() * p)
		var turns := PoseScan.solve(PoseScan.skeleton_rig(skeleton, _bone), PoseScan.MIXAMO, local)
		var bones := {}
		for name: String in pose.get("bones", {}):
			if RegEx.create_from_string("Hand(Thumb|Index|Middle|Ring|Pinky)").search(name):
				bones[name] = pose["bones"][name]
		for name: String in turns:
			bones[name] = Basis(turns[name]).get_euler(EULER_ORDER_XYZ)
		next["bones"] = bones
		next["offset"] = Vector3(pose["offset"]) * Vector3(1, 0, 1) + Vector3(0, _lift(bones), 0)
		return next
	var joint_turns := PoseScan.solve(PoseScan.mannequin_rig(), PoseScan.MANNEQUIN, points)
	var held: Dictionary = pose.get("joints", {}).duplicate()
	for j: Array in JOINTS:
		held.erase(j[0])
	for name: String in joint_turns:
		held[name] = joint_turns[name]
	next["joints"] = held
	var low := INF
	for name in ["ankle_l", "toe_l", "ankle_r", "toe_r"]:
		low = minf(low, _posed_joint(name, held).y)
	next["offset"] = Vector3(pose["offset"]) * Vector3(1, 0, 1) + Vector3(0, -low, 0)
	return next


## `pose` with one hand's fingers as in a photo (PoseScan.scan_hand's points), the arm as it was.
func hand_scanned(pose: Dictionary, side: String, points: PackedVector3Array) -> Dictionary:
	var next := pose.duplicate(true)
	var modelled: bool = pose.has("model") and PoseLibrary.has_models()
	if modelled:
		_ensure_model(pose["model"])
	if modelled and skeleton:
		pose_bones(skeleton, _bone, pose.get("bones", {}))
		var hand := "mixamorig%sHand" % ("Left" if side == "l" else "Right")
		var at := func(name: String) -> Vector3: return skeleton.get_bone_global_pose(_bone[name]).origin if _bone.has(name) else Vector3.ZERO
		if not _bone.has(hand) or not _bone.has(hand + "Index1") or not _bone.has(hand + "Pinky1") or not _bone.has(hand + "Middle1"):
			return next
		var held := {}
		for name: String in _bone:
			held[name] = skeleton.get_bone_global_pose(_bone[name]).basis.orthonormalized()
		var chains := {}
		for finger: String in PoseScan.MIXAMO_FINGERS:
			var f: String = hand + PoseScan.MIXAMO_FINGERS[finger]
			chains[finger] = [f + "1", f + "2", f + "3", f + "4"]
		var local := PoseScan.onto_hand(points, at.call(hand), at.call(hand + "Index1"), at.call(hand + "Pinky1"), at.call(hand + "Middle1"))
		var turns := PoseScan.solve_hand(PoseScan.skeleton_rig(skeleton, _bone), chains, held, local)
		var bones: Dictionary = next.get("bones", {})
		for name: String in turns:
			bones[name] = Basis(turns[name]).get_euler(EULER_ORDER_XYZ)
		next["bones"] = bones
		return next
	# The mannequin: its fingers hang off the wrist, at rest straight (see _build_fingers).
	var mirror := Vector3(-1, 1, 1) if side == "r" else Vector3.ONE
	var rig := {"wrist": {"parent": "", "rest": Quaternion.IDENTITY, "at": Vector3.ZERO}}
	var chains := {}
	for f: Array in FINGERS:
		var at: Vector3 = f[1] * mirror
		var parent := "wrist"
		var names := []
		for k in f[2].size():
			var name := "%s_%s_%d" % [f[0], side, k]
			rig[name] = {"parent": parent, "rest": Quaternion.IDENTITY, "at": at}
			names.append(name)
			var down := Vector3(0, -float(f[2][k]), 0) if f[0] != "thumb" else Vector3(0, -0.7, 0.7).normalized() * float(f[2][k])
			at += down
			parent = name
		var end := "%s_%s_end" % [f[0], side]
		rig[end] = {"parent": parent, "rest": Quaternion.IDENTITY, "at": at}
		names.append(end)
		chains[f[0]] = names
	var knuckle := func(finger: String) -> Vector3: return rig["%s_%s_0" % [finger, side]]["at"]
	var local := PoseScan.onto_hand(points, Vector3.ZERO, knuckle.call("index"), knuckle.call("little"), knuckle.call("middle"))
	var turns := PoseScan.solve_hand(rig, chains, {"wrist": Basis()}, local)
	var held: Dictionary = next.get("joints", {})
	for name: String in turns:
		held[name] = turns[name]
	next["joints"] = held
	var hands: Dictionary = next.get("hands", {})
	hands[side] = "posed"
	next["hands"] = hands
	return next


## How far the model goes up (or down) so its lowest foot bone is as high as at rest.
func _lift(bones: Dictionary) -> float:
	var feet := []
	for name: String in ["mixamorigLeftFoot", "mixamorigLeftToeBase", "mixamorigLeftToe_End", "mixamorigRightFoot",
			"mixamorigRightToeBase", "mixamorigRightToe_End"]:
		if _bone.has(name):
			feet.append(_bone[name])
	if feet.is_empty():
		return 0.0
	var k := (model.global_transform.affine_inverse() * skeleton.global_transform)
	var rest := INF
	for b: int in feet:
		rest = minf(rest, (k * skeleton.get_bone_global_rest(b)).origin.y)
	pose_bones(skeleton, _bone, bones)
	var posed := INF
	for b: int in feet:
		posed = minf(posed, (k * skeleton.get_bone_global_pose(b)).origin.y)
	return (rest - posed) * model.scale.y


## Where a mannequin joint is with the joints turned as `turns` has them, the hips at the origin.
static func _posed_joint(name: String, turns: Dictionary) -> Vector3:
	var chain := []
	var at := name
	while at != "":
		chain.push_front(at)
		at = _joint_parent(at)
	var pos := Vector3.ZERO
	var turn := Basis()
	for j: String in chain:
		pos += turn * _joint_offset(j)
		turn = turn * Basis(turns.get(j, Quaternion.IDENTITY))
	return pos


static func _joint_parent(name: String) -> String:
	for j: Array in JOINTS:
		if j[0] == name:
			return j[1]
	return ""


static func _joint_offset(name: String) -> Vector3:
	for j: Array in JOINTS:
		if j[0] == name:
			return j[2]
	return Vector3.ZERO


static func viewed_from(pose: Dictionary, view: String) -> Dictionary:
	var next := pose.duplicate(true)
	next["yaw"] = {"front": 0.0, "side": PI * 0.5, "back": PI, "three_quarter": 0.6}.get(view, 0.5)
	next["pitch"] = 0.05
	return next
