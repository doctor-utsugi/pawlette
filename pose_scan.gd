class_name PoseScan
extends RefCounted

## A photo's pose (Formats.pose_scan: BlazePose on the device) on a figure: hips, chest and head turned
## by the lines through the hips, shoulders and ears; limbs aimed, elbows and knees bending their way.

const DETECTOR := "res://pose3d/scan/detector.onnx"
const LANDMARKS := "res://pose3d/scan/landmarks.onnx"
const HAND_DETECTOR := "res://pose3d/scan/hand_detector.onnx"
const HAND_LANDMARKS := "res://pose3d/scan/hand_landmarks.onnx"
## A hand's points by finger, knuckle to tip (0 is the wrist), and its palm's corners.
const HAND_POINTS := {"thumb": [1, 2, 3, 4], "index": [5, 6, 7, 8], "middle": [9, 10, 11, 12], "ring": [13, 14, 15, 16], "little": [17, 18, 19, 20]}
const MIXAMO_FINGERS := {"thumb": "Thumb", "index": "Index", "middle": "Middle", "ring": "Ring", "little": "Pinky"}

## BlazePose's points used here.
const NOSE := 0
const EAR_L := 7
const EAR_R := 8
const SHOULDER_L := 11
const SHOULDER_R := 12
const ELBOW_L := 13
const ELBOW_R := 14
const WRIST_L := 15
const WRIST_R := 16
const PINKY_L := 17
const PINKY_R := 18
const INDEX_L := 19
const INDEX_R := 20
const HIP_L := 23
const HIP_R := 24
const KNEE_L := 25
const KNEE_R := 26
const ANKLE_L := 27
const ANKLE_R := 28
const TOE_L := 31
const TOE_R := 32

## The bones each figure poses: the spine from the hips to the chest, neck, head, and per
## side each limb's three bones and the joint the last points at.
const MANNEQUIN := {"spine": ["hips", "spine", "chest"], "neck": "neck", "head": "head", "head_end": "head_top",
		"l": {"arm": ["shoulder_l", "elbow_l", "wrist_l", "hand_l"], "leg": ["hip_l", "knee_l", "ankle_l", "toe_l"]},
		"r": {"arm": ["shoulder_r", "elbow_r", "wrist_r", "hand_r"], "leg": ["hip_r", "knee_r", "ankle_r", "toe_r"]}}
const MIXAMO := {"spine": ["mixamorigHips", "mixamorigSpine", "mixamorigSpine1", "mixamorigSpine2"],
		"neck": "mixamorigNeck", "head": "mixamorigHead", "head_end": "mixamorigHeadTop_End",
		"l": {"arm": ["mixamorigLeftArm", "mixamorigLeftForeArm", "mixamorigLeftHand", "mixamorigLeftHandMiddle1"],
				"leg": ["mixamorigLeftUpLeg", "mixamorigLeftLeg", "mixamorigLeftFoot", "mixamorigLeftToeBase"],
				"across": ["mixamorigLeftHandPinky1", "mixamorigLeftHandIndex1"]},
		"r": {"arm": ["mixamorigRightArm", "mixamorigRightForeArm", "mixamorigRightHand", "mixamorigRightHandMiddle1"],
				"leg": ["mixamorigRightUpLeg", "mixamorigRightLeg", "mixamorigRightFoot", "mixamorigRightToeBase"],
				"across": ["mixamorigRightHandPinky1", "mixamorigRightHandIndex1"]}}
const POINTS := {"l": {"arm": [SHOULDER_L, ELBOW_L, WRIST_L], "leg": [HIP_L, KNEE_L, ANKLE_L, TOE_L], "hand": [PINKY_L, INDEX_L]},
		"r": {"arm": [SHOULDER_R, ELBOW_R, WRIST_R], "leg": [HIP_R, KNEE_R, ANKLE_R, TOE_R], "hand": [PINKY_R, INDEX_R]}}
const NOD := 0.3  # radians: the nose sits below the ears, so a level face points this far below the ear line


## The photo's pose: {"score", "image", "world"} or {"error"}.
static func scan(image: Image) -> Dictionary:
	if not FileAccess.file_exists(DETECTOR) or not FileAccess.file_exists(LANDMARKS):
		return {"error": "The pose scanner's models are missing (tools/posescan/convert.py makes them)"}
	var img := image.duplicate() as Image
	if img.is_compressed():
		img.decompress()
	var longest := maxi(img.get_width(), img.get_height())
	if longest > 1600:  # the models see 256 px; a camera's 12 MP only costs time
		var k := 1600.0 / longest
		img.resize(maxi(1, roundi(img.get_width() * k)), maxi(1, roundi(img.get_height() * k)), Image.INTERPOLATE_BILINEAR)
	img.convert(Image.FORMAT_RGB8)
	return Formats.pose_scan(FileAccess.get_file_as_bytes(DETECTOR), FileAccess.get_file_as_bytes(LANDMARKS),
			img.get_data(), img.get_width(), img.get_height())


## The hand in a photo: {"score", "side" ("l" or "r": the photo's own hand), "world": 21 points
## as to_scene gives them}, {} when there is none, or {"error"}.
static func scan_hand(image: Image) -> Dictionary:
	if not FileAccess.file_exists(HAND_DETECTOR) or not FileAccess.file_exists(HAND_LANDMARKS):
		return {"error": "The hand scanner's models are missing (tools/posescan/convert.py makes them)"}
	var img := image.duplicate() as Image
	if img.is_compressed():
		img.decompress()
	var longest := maxi(img.get_width(), img.get_height())
	if longest > 1600:
		var k := 1600.0 / longest
		img.resize(maxi(1, roundi(img.get_width() * k)), maxi(1, roundi(img.get_height() * k)), Image.INTERPOLATE_BILINEAR)
	img.convert(Image.FORMAT_RGB8)
	var got: Dictionary = Formats.hand_scan(FileAccess.get_file_as_bytes(HAND_DETECTOR), FileAccess.get_file_as_bytes(HAND_LANDMARKS),
			img.get_data(), img.get_width(), img.get_height())
	if got.has("world"):
		got["world"] = to_scene(got["world"])
		got["side"] = "l" if float(got["right"]) > 0.5 else "r"  # MediaPipe names the hand as if mirrored
	return got


## Each finger bone's turn from its parent: `chains` finger -> its bones and the joint past them,
## `held` the posed turns the hand hangs from, `points` the hand's 21 in the rig's space.
static func solve_hand(rig: Dictionary, chains: Dictionary, held: Dictionary, points: PackedVector3Array) -> Dictionary:
	var rest_global := {}
	for name: String in rig:
		rest_global[name] = _rest_global(rig, name, rest_global)
	var global := held.duplicate()
	var out := {}
	for finger: String in chains:
		var bones: Array = chains[finger]
		var p: Array = HAND_POINTS[finger]
		for k in 3:
			if not rig.has(bones[k]):
				break
			var past: String = bones[k + 1] if k + 1 < bones.size() else ""
			var rest_dir: Vector3 = (rig[past]["at"] - rig[bones[k]]["at"]) if past != "" and rig.has(past) \
					else (rig[bones[k]]["at"] - rig[bones[k - 1]]["at"]) if k > 0 else Vector3.DOWN
			var turn := _aimed(rig, global, rest_global, bones[k], rest_dir, points[p[k + 1]] - points[p[k]], Vector3.ZERO, Vector3.ZERO)
			global[bones[k]] = turn
			var parent: String = rig[bones[k]]["parent"]
			out[bones[k]] = (Basis(global.get(parent, rest_global.get(parent, Basis()))).inverse() * turn).get_rotation_quaternion()
	return out


## The scanned hand's points moved into a posed hand: its palm (wrist, index and little
## knuckles, middle knuckle) laid on the hand's, from the wrist as it stands.
static func onto_hand(points: PackedVector3Array, wrist: Vector3, index: Vector3, little: Vector3, middle: Vector3) -> PackedVector3Array:
	var photo := _frame(points[5] - points[17], points[9] - points[0])
	var hand := _frame(index - little, middle - wrist)
	var turn := hand * photo.inverse()
	var out := PackedVector3Array()
	for q in points:
		out.append(wrist + turn * (q - points[0]))
	return out


## BlazePose's metres (x right, y down, z away) as the 3D scene's, seen from its front camera.
static func to_scene(world: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for p in world:
		out.append(Vector3(p.x, -p.y, -p.z))
	return out


## A Skeleton3D's rig: bone -> {"parent", "rest" (local turn), "at" (rest position, skeleton space)}.
static func skeleton_rig(sk: Skeleton3D, names: Dictionary) -> Dictionary:
	var rig := {}
	for name: String in names:
		var b: int = names[name]
		var parent := sk.get_bone_parent(b)
		rig[name] = {"parent": sk.get_bone_name(parent) if parent >= 0 else "", "index": b,
				"rest": sk.get_bone_rest(b).basis.get_rotation_quaternion(), "at": sk.get_bone_global_rest(b).origin}
	var by_index := {}
	for name: String in rig:
		by_index[sk.get_bone_name(rig[name]["index"])] = name
	for name: String in rig:  # the parent by PoseForge's name, whatever the rig's prefix
		rig[name]["parent"] = by_index.get(rig[name]["parent"], "")
	return rig


## The mannequin's rig (PoseView.JOINTS): every joint at rest unturned.
static func mannequin_rig() -> Dictionary:
	var rig := {}
	for j: Array in PoseView.JOINTS:
		var at: Vector3 = j[2] + (rig[j[1]]["at"] if j[1] != "" else Vector3.ZERO)
		rig[j[0]] = {"parent": j[1], "rest": Quaternion.IDENTITY, "at": at}
	return rig


## Each bone's turn from its parent (Skeleton3D's pose rotation, rest included) for `points`
## (to_scene's, in the rig's space).
static func solve(rig: Dictionary, roles: Dictionary, points: PackedVector3Array) -> Dictionary:
	var rest_global := {}
	for name: String in rig:
		rest_global[name] = _rest_global(rig, name, rest_global)
	var at := func(name: String) -> Vector3: return rig[name]["at"]
	var spine: Array = roles["spine"]
	var rest_frame := _frame(at.call(roles["l"]["leg"][0]) - at.call(roles["r"]["leg"][0]), at.call(spine[-1]) - at.call(spine[0]))
	var mid := func(a: int, b: int) -> Vector3: return (points[a] + points[b]) * 0.5
	var hips_c: Vector3 = mid.call(HIP_L, HIP_R)
	var up: Vector3 = mid.call(SHOULDER_L, SHOULDER_R) - hips_c
	var hips_t := _frame(points[HIP_L] - points[HIP_R], up) * rest_frame.inverse()
	var chest_t := _frame(points[SHOULDER_L] - points[SHOULDER_R], up) * rest_frame.inverse()
	var face: Vector3 = points[NOSE] - mid.call(EAR_L, EAR_R)
	var ears := points[EAR_L] - points[EAR_R]
	var head_frame := _frame(ears, face.cross(ears)).rotated(ears.normalized(), -NOD)
	var head_t := head_frame * rest_frame.inverse()

	var global := {}  # bone -> its new turn in the rig's space
	var out := {}
	var place := func(name: String, turn: Basis) -> void:
		global[name] = turn
		var parent: String = rig[name]["parent"]
		var p: Basis = global.get(parent, rest_global.get(parent, Basis()))
		out[name] = (p.inverse() * turn).get_rotation_quaternion()
	var qh := hips_t.get_rotation_quaternion()
	var qc := chest_t.get_rotation_quaternion()
	for k in spine.size():
		var t := Basis(qh.slerp(qc, float(k) / (spine.size() - 1)))
		place.call(spine[k], t * rest_global[spine[k]])
	if rig.has(roles["neck"]):
		place.call(roles["neck"], Basis(qc.slerp(head_t.get_rotation_quaternion(), 0.5)) * rest_global[roles["neck"]])
	place.call(roles["head"], head_t * rest_global[roles["head"]])

	var forward := rest_frame.z
	for side in ["l", "r"]:
		var arm: Array = roles[side]["arm"]
		var leg: Array = roles[side]["leg"]
		var pa: Array = POINTS[side]["arm"]
		var pl: Array = POINTS[side]["leg"]
		for limb: Array in [[arm, pa, forward], [leg, pl, -forward]]:
			var bones: Array = limb[0]
			var p: Array = limb[1]
			var upper := points[p[1]] - points[p[0]]
			var lower := points[p[2]] - points[p[1]]
			var bend := upper.cross(lower)
			var hinge_rest: Vector3 = (at.call(bones[1]) - at.call(bones[0])).cross(limb[2])
			# the bones between the spine and the limb (a collarbone) keep their rest turn
			var parent: String = rig[bones[0]]["parent"]
			while parent != "" and not global.has(parent) and rig.has(parent):
				place.call(parent, global.get(rig[parent]["parent"], rest_global.get(rig[parent]["parent"], Basis())) * Basis(rig[parent]["rest"]))
				parent = rig[parent]["parent"]
			place.call(bones[0], _aimed(rig, global, rest_global, bones[0], at.call(bones[1]) - at.call(bones[0]), upper,
					hinge_rest, bend if bend.length() > 0.15 * upper.length() * lower.length() else Vector3.ZERO))
			place.call(bones[1], _aimed(rig, global, rest_global, bones[1], at.call(bones[2]) - at.call(bones[1]), lower,
					Vector3.ZERO, Vector3.ZERO))
		var hand := points[(POINTS[side]["hand"][0])].lerp(points[POINTS[side]["hand"][1]], 0.5) - points[pa[2]]
		var across_rest := Vector3.ZERO
		var across := Vector3.ZERO
		if roles[side].has("across") and rig.has(roles[side]["across"][0]) and rig.has(roles[side]["across"][1]):
			across_rest = at.call(roles[side]["across"][1]) - at.call(roles[side]["across"][0])
			across = points[POINTS[side]["hand"][1]] - points[POINTS[side]["hand"][0]]
		if rig.has(arm[3]):
			place.call(arm[2], _aimed(rig, global, rest_global, arm[2], at.call(arm[3]) - at.call(arm[2]), hand, across_rest, across))
		if rig.has(leg[3]):
			place.call(leg[2], _aimed(rig, global, rest_global, leg[2], at.call(leg[3]) - at.call(leg[2]),
					points[pl[3]] - points[pl[2]], Vector3.ZERO, Vector3.ZERO))
	return out


static func _rest_global(rig: Dictionary, name: String, memo: Dictionary) -> Basis:
	if memo.has(name):
		return memo[name]
	var parent: String = rig[name]["parent"]
	var b := Basis(rig[name]["rest"])
	if parent != "" and rig.has(parent):
		b = _rest_global(rig, parent, memo) * b
	memo[name] = b
	return b


## A body's turn from its left and its up: x left, y up, z forward.
static func _frame(left: Vector3, up: Vector3) -> Basis:
	var y := up.normalized()
	var x := (left - y * left.dot(y)).normalized()
	return Basis(x, y, x.cross(y))


## The bone turned so `rest_dir` lies along `target` and, given, `side_rest` (across it at rest)
## towards `side`; else the least turn from where its parent leaves it.
static func _aimed(rig: Dictionary, global: Dictionary, rest_global: Dictionary, name: String, rest_dir: Vector3,
		target: Vector3, side_rest: Vector3, side: Vector3) -> Basis:
	var parent: String = rig[name]["parent"]
	var now: Basis = global.get(parent, rest_global.get(parent, Basis())) * Basis(rig[name]["rest"])
	var to_local: Basis = rest_global[name].inverse()
	var d := (to_local * rest_dir).normalized()
	if target.length() < 0.0001:
		return now
	var t := target.normalized()
	if side.length() > 0.0001 and side_rest.length() > 0.0001:
		var s := to_local * side_rest
		var a := Basis(d, (s - d * s.dot(d)).normalized(), d.cross((s - d * s.dot(d)).normalized()))
		var sb := side - t * side.dot(t)
		if sb.length() > 0.0001:
			sb = sb.normalized()
			return Basis(t, sb, t.cross(sb)) * a.inverse()
	var from := now * d
	var axis := from.cross(t)
	if axis.length() < 0.000001:
		return now if from.dot(t) > 0.0 else Basis(now.x.normalized(), PI) * now
	return Basis(axis.normalized(), from.angle_to(t)) * now
