class_name AimModifier
extends SkeletonModifier3D
## Procedural pistol aim on top of any animation: two-bone IK puts the right arm straight
## along the aim direction and brings the left hand in to support the grip.
## Runs after the AnimationPlayer each frame (SkeletonModifier3D pipeline).

var aim_dir := Vector3.FORWARD      # world space
var weight := 0.0                   # 0 = animation only, 1 = full aim
var target_weight := 0.0
var _ids := {}

func _ready() -> void:
	var sk := get_skeleton()
	for n in ["RightArm", "RightForeArm", "RightHand", "LeftArm", "LeftForeArm", "LeftHand", "Spine1"]:
		_ids[n] = sk.find_bone(n) if sk else -1

func _process(delta: float) -> void:
	weight = move_toward(weight, target_weight, delta * 6.0)

func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or weight <= 0.001 or _ids.get("RightArm", -1) < 0:
		return
	var inv := sk.global_transform.affine_inverse()
	var dir: Vector3 = (inv.basis * aim_dir).normalized()   # skeleton space
	var up := (inv.basis * Vector3.UP).normalized()
	var right_side := dir.cross(up).normalized()            # character's right when facing dir
	var sh := sk.get_bone_global_pose(_ids.RightArm).origin
	var l1 := sh.distance_to(sk.get_bone_global_pose(_ids.RightForeArm).origin)
	var l2 := sk.get_bone_global_pose(_ids.RightForeArm).origin.distance_to(sk.get_bone_global_pose(_ids.RightHand).origin)
	var hand_target := sh + dir * (l1 + l2) * 0.97
	_two_bone(sk, _ids.RightArm, _ids.RightForeArm, _ids.RightHand, hand_target, sh - up * 0.3 + right_side * 0.2)
	# Support hand: just below and left of the gun hand.
	var rh := sk.get_bone_global_pose(_ids.RightHand).origin
	var lsh := sk.get_bone_global_pose(_ids.LeftArm).origin
	_two_bone(sk, _ids.LeftArm, _ids.LeftForeArm, _ids.LeftHand, rh - right_side * 0.05 - up * 0.04 - dir * 0.04, lsh - up * 0.4 - right_side * 0.3)

## Aim bone `a` so its +Y axis (Blender bone direction) points at `to`, blended by weight.
func _point_bone(sk: Skeleton3D, a: int, to: Vector3) -> void:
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
	sk.set_bone_pose_rotation(a, anim_rot.slerp(local_rot, weight))

func _two_bone(sk: Skeleton3D, a: int, b: int, c: int, target: Vector3, pole: Vector3) -> void:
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
	_point_bone(sk, a, elbow)
	_point_bone(sk, b, pa + dir * d)
