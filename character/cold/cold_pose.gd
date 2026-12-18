class_name ColdPose
extends SkeletonModifier3D

## Gana's body in the cold, layered on top of whatever animation plays
## (idle, walk, run): character/cold/cold_body.gd sets the values below
## every frame and this turns them into a pose.
##
##   posture     0..1: hunched spine, head forward, shoulders raised and
##               drawn in, elbows tucked to his sides, arms held close (less
##               swing when walking), knees softened (hips lowered, the legs
##               bent by IK so the feet stay exactly where the animation
##               put them).
##   chest       0..1 breath: the chest lifts and the shoulders rise a
##               touch breathing in, and settle breathing out.
##   shiver      0..1: small fast tremors in the spine, neck, shoulders and
##               arms, each bone at its own frequencies and directions, not
##               the whole body shaking.
##   gesture     one of "rub_arms", "rub_hands", "blow_hands", "curl", at
##               gesture_weight 0..1: the hands reach their targets by
##               two-bone IK (rubbing the opposite upper arm, rubbing the
##               hands together in front of him, cupped at his mouth).
##   daze        0..1 after the crash: heavier hunch, slow sway and nod.
##   flinch      0..1 a crack of thunder: shoulders jump up, head ducks.
##
## Skeleton space, as character/wrist_raise.gd: the body faces +Z, up is
## +Y, his left is +X; lengths are in the rig's centimetres. There are no
## finger bones, so hands move only at the wrist.

@export_range(0.0, 1.0) var posture := 0.0
@export_range(0.0, 1.0) var chest := 0.0
@export_range(0.0, 1.0) var shiver := 0.0
@export var gesture := ""
@export_range(0.0, 1.0) var gesture_weight := 0.0
@export_range(0.0, 1.0) var daze := 0.0
@export_range(0.0, 1.0) var flinch := 0.0
## 0 standing .. 1 running: less of the static posture while moving.
@export_range(0.0, 1.0) var moving := 0.0
@export_group("Tuning")
## Degrees of forward hunch through the spine at full cold.
@export var hunch_degrees := 11.0
@export var shoulder_raise_degrees := 9.0
## How far the knees soften (hips drop), cm.
@export var crouch_cm := 2.2
@export var shiver_intensity := 1.0
@export var shiver_frequency := 1.0

## Written each frame for cold_body.gd: the mouth and which way the face
## points (skeleton space).
## Seconds, from cold_body.gd (the rubbing and shivering run on it).
var time := 0.0
var mouth := Vector3.ZERO
var facing := Vector3.BACK

const UP := Vector3.UP
const FWD := Vector3.BACK      # +Z
const LEFT := Vector3.RIGHT    # +X

var _b := {}
var _ready_ok := false
var _mouth_in_head := Vector3.ZERO
var _face_in_head := Vector3.BACK
var _shiver_bones := []        # [bone, degrees, axis, freqs, phases]


func _ready() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for n in ["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head", "LeftShoulder", "RightShoulder", "LeftArm", "RightArm",
			"LeftForeArm", "RightForeArm", "LeftHand", "RightHand", "LeftUpLeg", "RightUpLeg", "LeftLeg", "RightLeg",
			"LeftFoot", "RightFoot"]:
		_b[n] = sk.find_bone("mixamorig_" + n)
	for v in _b.values():
		if v < 0:
			return
	var head_rest := sk.get_bone_global_rest(_b.Head)
	# The mouth: in front of and a little above the head joint (the rig's
	# "headfront" marker is 12 cm out, at the face).
	_mouth_in_head = head_rest.affine_inverse() * (head_rest.origin + Vector3(0, 3.5, 10.5))
	_face_in_head = head_rest.basis.inverse() * FWD
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	for spec in [["Spine1", 0.3], ["Spine2", 0.4], ["Neck", 0.45], ["Head", 0.35], ["LeftShoulder", 1.0], ["RightShoulder", 1.0],
			["LeftArm", 0.9], ["RightArm", 0.9], ["LeftForeArm", 1.2], ["RightForeArm", 1.2]]:
		var axis := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()
		var freqs := Vector3(rng.randf_range(8.0, 11.0), rng.randf_range(11.0, 14.5), rng.randf_range(14.5, 18.0))
		var phases := Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)
		_shiver_bones.append([_b[spec[0]], spec[1], axis, freqs, phases])
	_ready_ok = true


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or not _ready_ok:
		return
	var still := 1.0 - moving
	var w := posture * lerpf(1.0, 0.7, moving)
	var gw := gesture_weight if gesture != "" else 0.0
	var curl := gw if gesture == "curl" else 0.0
	var blow := gw if gesture == "blow_hands" else 0.0
	_update_mouth(sk)
	if w < 0.001 and chest < 0.001 and shiver < 0.001 and gw < 0.001 and daze < 0.001 and flinch < 0.001:
		return
	var feet := [sk.get_bone_global_pose(_b.LeftFoot), sk.get_bone_global_pose(_b.RightFoot)]

	# Knees soften: the hips drop and the legs bend to keep the feet put.
	var crouch := crouch_cm * (w + 0.5 * daze + 0.6 * curl) * lerpf(1.0, 0.5, moving)
	if crouch > 0.01:
		var h := sk.get_bone_global_pose(_b.Hips)
		h.origin -= UP * crouch
		sk.set_bone_global_pose(_b.Hips, h)

	# The spine curls forward; breathing in lifts the chest.
	var sway := sin(time * 0.55) * 2.2 * daze
	var hunch := hunch_degrees * w + 6.0 * daze + 7.0 * flinch + 10.0 * curl + 5.0 * blow
	_turn(sk, _b.Spine, LEFT, hunch * 0.35)
	_turn(sk, _b.Spine1, LEFT, hunch * 0.35 - 1.0 * chest)
	_turn(sk, _b.Spine1, FWD, sway)
	_turn(sk, _b.Spine2, LEFT, hunch * 0.3 - 1.2 * chest)
	# Head forward on the neck, but lifted back so he still looks ahead;
	# down into his hands or his chest when curling up or blowing.
	var nod := sin(time * 0.37 + 1.0) * 3.0 * daze
	_turn(sk, _b.Neck, LEFT, 4.0 * w + 5.0 * curl + 4.0 * flinch)
	_turn(sk, _b.Head, LEFT, -hunch * 0.45 + 12.0 * curl + 14.0 * blow + 6.0 * flinch + nod)

	# Shoulders up toward the ears and drawn forward.
	var lift := shoulder_raise_degrees * w + 2.0 * chest * (0.4 + w) + 15.0 * flinch + 4.0 * daze
	var forward := 6.0 * w + 4.0 * flinch + 4.0 * curl
	_turn(sk, _b.LeftShoulder, FWD, lift)
	_turn(sk, _b.RightShoulder, FWD, -lift)
	_turn(sk, _b.LeftShoulder, UP, -forward)
	_turn(sk, _b.RightShoulder, UP, forward)

	# Arms held in close: elbows tucked, forearms bent across the front, so
	# they swing less when he walks.
	var hold := w * lerpf(0.6, 0.45, moving) + 0.6 * flinch
	if hold > 0.001:
		_aim(sk, _b.LeftArm, _b.LeftForeArm, Vector3(0.04, -1.0, 0.16).normalized(), hold)
		_aim(sk, _b.RightArm, _b.RightForeArm, Vector3(-0.04, -1.0, 0.16).normalized(), hold)
		_aim(sk, _b.LeftForeArm, _b.LeftHand, Vector3(-0.38, -0.5, 0.78).normalized(), hold * 0.75 * (0.5 + 0.5 * still))
		_aim(sk, _b.RightForeArm, _b.RightHand, Vector3(0.38, -0.5, 0.78).normalized(), hold * 0.75 * (0.5 + 0.5 * still))

	# Gestures: hands to their targets by IK.
	if gw > 0.001:
		_gesture(sk, gw, curl, blow)

	# Shivers on top, bone by bone.
	if shiver > 0.001:
		var s := shiver * shiver_intensity
		var tt := time * shiver_frequency * TAU
		for sb in _shiver_bones:
			var f: Vector3 = sb[3]
			var ph: Vector3 = sb[4]
			var n := sin(tt * f.x + ph.x) * 0.5 + sin(tt * f.y + ph.y) * 0.3 + sin(tt * f.z + ph.z) * 0.2
			_turn(sk, sb[0], sb[2], float(sb[1]) * s * n)

	# Feet back where the animation had them, flat as they were.
	if crouch > 0.01:
		_leg(sk, _b.LeftUpLeg, _b.LeftLeg, _b.LeftFoot, feet[0])
		_leg(sk, _b.RightUpLeg, _b.RightLeg, _b.RightFoot, feet[1])
	_update_mouth(sk)


func _update_mouth(sk: Skeleton3D) -> void:
	var head := sk.get_bone_global_pose(_b.Head)
	mouth = head * _mouth_in_head
	facing = (head.basis * _face_in_head).normalized()


# ---------------------------------------------------------- gestures

func _gesture(sk: Skeleton3D, gw: float, curl: float, blow: float) -> void:
	var la := sk.get_bone_global_pose(_b.LeftArm).origin
	var ra := sk.get_bone_global_pose(_b.RightArm).origin
	var rub := sin(time * TAU * 1.15)
	match gesture:
		"rub_arms", "curl":
			# Arms wrapped across the chest, each hand on the other upper arm,
			# rubbing up and down it (holding still when curled up).
			var r := 0.0 if gesture == "curl" else rub
			# (Wrists in front of the upper arms; the forearms lie across the
			# chest, elbows well forward so they clear it.)
			var l_target := ra + Vector3(-1.0, -12.0, 10.0) + Vector3(0, 4.5, 0.8) * r
			var r_target := la + Vector3(1.0, -9.0, 12.5) + Vector3(0, -4.5, 0.8) * r
			_arm_ik(sk, true, l_target, la + Vector3(6, -24, 34), gw)
			_arm_ik(sk, false, r_target, ra + Vector3(-6, -24, 34), gw)
		"rub_hands":
			# Hands together in front of his stomach, rubbing.
			var sp := sk.get_bone_global_pose(_b.Spine1).origin
			var c := sp + Vector3(0, -6.0, 30.0)
			var o := Vector3(0, sin(time * TAU * 2.1) * 1.8, cos(time * TAU * 2.1) * 2.2)
			_arm_ik(sk, true, c + Vector3(2.6, 0, 0) + o, la + Vector3(26, -30, 6), gw)
			_arm_ik(sk, false, c + Vector3(-2.6, 0, 0) - o, ra + Vector3(-26, -30, 6), gw)
		"blow_hands":
			# Hands cupped at his mouth: the wrists below and in front of his
			# chin, so the hands rise from them to just in front of his lips.
			var c := mouth + facing * 12.0 + Vector3(0, -13.0, 0)
			var o := Vector3(0, sin(time * TAU * 0.9) * 0.7, 0)
			_arm_ik(sk, true, c + Vector3(4.0, 0, 0) + o, la + Vector3(22, -32, -4), gw)
			_arm_ik(sk, false, c + Vector3(-4.0, 0, 0) - o, ra + Vector3(-22, -32, -4), gw)


func _arm_ik(sk: Skeleton3D, left: bool, target: Vector3, pole: Vector3, w: float) -> void:
	var up_b: int = _b.LeftArm if left else _b.RightArm
	var lo_b: int = _b.LeftForeArm if left else _b.RightForeArm
	var end_b: int = _b.LeftHand if left else _b.RightHand
	var hand := sk.get_bone_global_pose(end_b).origin
	var elbow := sk.get_bone_global_pose(lo_b).origin
	# Blend by moving the targets from where the hand and elbow are now.
	_two_bone(sk, up_b, lo_b, end_b, hand.lerp(target, w), elbow.lerp(pole, w))


# ---------------------------------------------------------- legs

func _leg(sk: Skeleton3D, up_b: int, lo_b: int, foot_b: int, foot: Transform3D) -> void:
	var knee := sk.get_bone_global_pose(lo_b).origin
	_two_bone(sk, up_b, lo_b, foot_b, foot.origin, knee + FWD * 30.0)
	var f := sk.get_bone_global_pose(foot_b)
	sk.set_bone_global_pose(foot_b, Transform3D(foot.basis, f.origin))


# ---------------------------------------------------------- helpers

## Turn a bone by `degrees` about a skeleton-space axis (its children follow).
func _turn(sk: Skeleton3D, b: int, axis: Vector3, degrees: float) -> void:
	if absf(degrees) < 0.0005:
		return
	var g := sk.get_bone_global_pose(b)
	g.basis = Basis(axis.normalized(), deg_to_rad(degrees)) * g.basis
	sk.set_bone_global_pose(b, g)


## Swing a bone so it points (towards its child) along `dir`, by `w` of the way.
func _aim(sk: Skeleton3D, b: int, child: int, dir: Vector3, w: float) -> void:
	var g := sk.get_bone_global_pose(b)
	var cur := sk.get_bone_global_pose(child).origin - g.origin
	if cur.length() < 0.001:
		return
	var q := Quaternion(cur.normalized(), dir.normalized())
	g.basis = Basis(Quaternion.IDENTITY.slerp(q, clampf(w, 0.0, 1.0))) * g.basis
	sk.set_bone_global_pose(b, g)


## Two-bone IK: bend the chain up_b -> lo_b -> end_b so end_b reaches
## `target`, the middle joint bending towards `pole`. Bone lengths are kept.
func _two_bone(sk: Skeleton3D, up_b: int, lo_b: int, end_b: int, target: Vector3, pole: Vector3) -> void:
	var gu := sk.get_bone_global_pose(up_b)
	var a_pos := gu.origin
	var b_pos := sk.get_bone_global_pose(lo_b).origin
	var c_pos := sk.get_bone_global_pose(end_b).origin
	var la := a_pos.distance_to(b_pos)
	var lb := b_pos.distance_to(c_pos)
	if la < 0.001 or lb < 0.001:
		return
	var to := target - a_pos
	var d := clampf(to.length(), absf(la - lb) + 0.01, (la + lb) * 0.999)
	var dir := to.normalized() if to.length() > 0.001 else (c_pos - a_pos).normalized()
	var cos_a := clampf((la * la + d * d - lb * lb) / (2.0 * la * d), -1.0, 1.0)
	var pd := pole - a_pos
	pd = pd - dir * pd.dot(dir)
	if pd.length() < 0.001:
		pd = (b_pos - a_pos) - dir * (b_pos - a_pos).dot(dir)
	pd = pd.normalized()
	var mid := a_pos + dir * la * cos_a + pd * la * sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
	# Upper bone to the new middle joint.
	gu.basis = Basis(Quaternion((b_pos - a_pos).normalized(), (mid - a_pos).normalized())) * gu.basis
	sk.set_bone_global_pose(up_b, gu)
	# Lower bone from there to the target.
	var gl := sk.get_bone_global_pose(lo_b)
	var c_now := sk.get_bone_global_pose(end_b).origin
	var reach := a_pos + dir * d
	gl.basis = Basis(Quaternion((c_now - gl.origin).normalized(), (reach - gl.origin).normalized())) * gl.basis
	sk.set_bone_global_pose(lo_b, gl)
