class_name AimModifier
extends SkeletonModifier3D
## Procedural pistol aim on top of any animation: two-bone IK puts the right arm straight
## along the aim direction and brings the left hand in to support the grip.
## Runs after the AnimationPlayer each frame (SkeletonModifier3D pipeline).
## When not aiming it also poses relaxed arms: the retargeted mocap arms fold across the chest
## on this rig, so the arms hang at the sides and swing with the opposite leg instead.

var aim_dir := Vector3.FORWARD      # world space
var weight := 0.0                   # 0 = animation only, 1 = full aim
var target_weight := 0.0
var relax := 1.0                    # relaxed-arm strength; 0 while a clip owns the arms (punch)
var relax_target := 1.0
var _ids := {}

func _ready() -> void:
	var sk := get_skeleton()
	for n in ["RightArm", "RightForeArm", "RightHand", "LeftArm", "LeftForeArm", "LeftHand", "Spine1",
			"LeftUpLeg", "LeftFoot", "RightUpLeg", "RightFoot", "Hips"]:
		_ids[n] = sk.find_bone(n) if sk else -1

func _process(delta: float) -> void:
	weight = move_toward(weight, target_weight, delta * 6.0)
	relax = move_toward(relax, relax_target, delta * 8.0)

func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or _ids.get("RightArm", -1) < 0:
		return
	var rw := relax * (1.0 - weight)
	if rw > 0.001 and _ids.get("LeftFoot", -1) >= 0:
		_relaxed_arms(sk, rw)
	if weight <= 0.001:
		return
	var inv := sk.global_transform.affine_inverse()
	var dir: Vector3 = (inv.basis * aim_dir).normalized()   # skeleton space
	var up := (inv.basis * Vector3.UP).normalized()
	var right_side := dir.cross(up).normalized()            # character's right when facing dir
	var sh := sk.get_bone_global_pose(_ids.RightArm).origin
	var l1 := sh.distance_to(sk.get_bone_global_pose(_ids.RightForeArm).origin)
	var l2 := sk.get_bone_global_pose(_ids.RightForeArm).origin.distance_to(sk.get_bone_global_pose(_ids.RightHand).origin)
	var hand_target := sh + dir * (l1 + l2) * 0.97
	_two_bone(sk, _ids.RightArm, _ids.RightForeArm, _ids.RightHand, hand_target, sh - up * 0.3 + right_side * 0.2, weight)
	# Support hand: just below and left of the gun hand.
	var rh := sk.get_bone_global_pose(_ids.RightHand).origin
	var lsh := sk.get_bone_global_pose(_ids.LeftArm).origin
	_two_bone(sk, _ids.LeftArm, _ids.LeftForeArm, _ids.LeftHand, rh - right_side * 0.05 - up * 0.04 - dir * 0.04, lsh - up * 0.4 - right_side * 0.3, weight)

## Arms down at the sides, elbows slightly bent, each hand swinging with the opposite foot.
## Skeleton space; the body axes come from the hips so this works for any facing.
func _relaxed_arms(sk: Skeleton3D, w: float) -> void:
	var up := Vector3.UP
	var lhip := sk.get_bone_global_pose(_ids.LeftUpLeg).origin
	var rhip := sk.get_bone_global_pose(_ids.RightUpLeg).origin
	var left := lhip - rhip
	left.y = 0.0
	if left.length() < 0.01:
		return
	left = left.normalized()
	var fwd := left.cross(up).normalized()   # left x up = forward for a Y-up body
	for side in [["Right", "Left", -1.0], ["Left", "Right", 1.0]]:
		var a: int = _ids[side[0] + "Arm"]
		var b: int = _ids[side[0] + "ForeArm"]
		var c: int = _ids[side[0] + "Hand"]
		var sgn: float = side[2]
		var sh := sk.get_bone_global_pose(a).origin
		var l1 := sh.distance_to(sk.get_bone_global_pose(b).origin)
		var l2 := sk.get_bone_global_pose(b).origin.distance_to(sk.get_bone_global_pose(c).origin)
		# Opposite foot's offset from its hip along forward drives the swing.
		var foot := sk.get_bone_global_pose(_ids[side[1] + "Foot"]).origin
		var hip := sk.get_bone_global_pose(_ids[side[1] + "UpLeg"]).origin
		var stride := clampf((foot - hip).dot(fwd), -0.5, 0.5)
		var reach := (l1 + l2) * 0.93
		var hand := sh - up * reach + left * sgn * 0.07 + fwd * (0.06 + stride * 0.55)
		hand.y += absf(stride) * 0.12 + maxf(0.0, stride) * 0.1
		_two_bone(sk, a, b, c, hand, sh - up * 0.25 - fwd * 0.45 + left * sgn * 0.08, w)

## Aim bone `a` so its +Y axis (Blender bone direction) points at `to`, blended by weight.
func _point_bone(sk: Skeleton3D, a: int, to: Vector3, w: float) -> void:
	var g := sk.get_bone_global_pose(a)
	var cur_axis := g.basis.y.normalized()
	var want := (to - g.origin).normalized()
	if want.length() < 0.5:
		return
	var q := Quaternion(cur_axis, want)
	var new_basis := Basis(q) * g.basis
	var parent := sk.get_bone_parent(a)
	var pg := sk.get_bone_global_pose(parent) if parent >= 0 else Transform3D.IDENTITY
	var local_rot := (pg.basis.inverse() * new_basis).get_rotation_quaternion()
	var anim_rot := sk.get_bone_pose_rotation(a)
	sk.set_bone_pose_rotation(a, anim_rot.slerp(local_rot, w))

func _two_bone(sk: Skeleton3D, a: int, b: int, c: int, target: Vector3, pole: Vector3, w: float) -> void:
	var pa := sk.get_bone_global_pose(a).origin
	var pb := sk.get_bone_global_pose(b).origin
	var pc := sk.get_bone_global_pose(c).origin
	var l1 := pa.distance_to(pb)
	var l2 := pb.distance_to(pc)
	var to := target - pa
	var d := clampf(to.length(), 0.05, (l1 + l2) * 0.999)
	var dir := to.normalized()
	var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var sin_a := sqrt(1.0 - cos_a * cos_a)
	var pv := pole - pa
	var perp := (pv - dir * pv.dot(dir))
	perp = perp.normalized() if perp.length() > 0.001 else Vector3.DOWN
	var elbow := pa + dir * (l1 * cos_a) + perp * (l1 * sin_a)
	_point_bone(sk, a, elbow, w)
	_point_bone(sk, b, pa + dir * d, w)
