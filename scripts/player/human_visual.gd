class_name HumanVisual
extends Node3D
## Animated human model (MPFB mesh, CMU mocap retargeted in Blender).
## Handles looping, cross-fades, foot-synced playback speed and an upper-body aim layer.

const CLIP_SPEED := {"walk": 1.248, "jog": 2.81, "run": 3.714}
const UPPER := ["LowerBack", "Spine", "Spine1", "Neck", "Neck1", "Head", "LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand",
	"RightShoulder", "RightArm", "RightForeArm", "RightHand", "LThumb", "RThumb", "LeftFingerBase", "RightFingerBase",
	"LeftHandFinger1", "RightHandFinger1"]

var model: Node3D
var anim: AnimationPlayer
var skel: Skeleton3D
var current := ""
var dead := false
var _aim_built := false

var aim_mod: AimModifier

func load_model(path: String) -> void:
	var scene: PackedScene = load(path)
	model = scene.instantiate()
	model.rotation.y = PI  # GLB faces +Z; gameplay forward is -Z
	add_child(model)
	anim = model.find_child("AnimationPlayer", true, false)
	skel = model.find_child("Skeleton3D", true, false) as Skeleton3D
	for n in ["idle", "walk", "run", "jog"]:
		if anim.has_animation(n):
			anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_fix_materials(mi as MeshInstance3D)
	aim_mod = AimModifier.new()
	skel.add_child(aim_mod)
	play("idle")

## MPFB exports every material as alpha BLEND, which breaks depth sorting (skin shows through
## clothes, hair sorts wrong, no shadows received). Make them opaque or alpha-scissor instead.
## Imported materials are shared per GLB, so this runs once per resource.
const HAIR_KEYS := ["hair", "bob", "braid", "short0", "long0", "afro", "ponytail", "eyebrow", "eyelash"]

func _fix_materials(mi: MeshInstance3D) -> void:
	if mi.mesh == null:
		return
	for i in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(i) as StandardMaterial3D
		if m == null or m.has_meta("fixed"):
			continue
		m.set_meta("fixed", true)
		var n := m.resource_name.to_lower()
		var hairy := false
		for k in HAIR_KEYS:
			if n.contains(k):
				hairy = true
		m.metallic = 0.0
		if hairy:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			m.alpha_scissor_threshold = 0.35
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.roughness = 0.7
		elif n.contains("body"):
			m.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
			m.roughness = 0.55
		else:
			# Clothes and eyes: alpha only for the odd cut-out.
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			m.alpha_scissor_threshold = 0.2
			m.roughness = maxf(m.roughness, 0.6)

const TOP_KEYS := ["shirt", "sweater", "jacket", "blouse", "polo", "hood", "suit", "top"]
const BOTTOM_KEYS := ["jeans", "pants", "trouser", "skirt", "short_"]
const SHOE_KEYS := ["shoe", "sneaker", "boot", "flats", "oxford"]

## Which outfit slot a material belongs to: "top", "bottom", "shoes", "hair" or "".
static func slot_of(mat_name: String) -> String:
	var n := mat_name.to_lower()
	for k in ["eyebrow", "eyelash", "eye", "body", "skin", "teeth", "tongue"]:
		if n.contains(k) and not n.contains("shirt"):
			return ""
	for k in SHOE_KEYS:
		if n.contains(k): return "shoes"
	for k in BOTTOM_KEYS:
		if n.contains(k): return "bottom"
	for k in TOP_KEYS:
		if n.contains(k): return "top"
	for k in HAIR_KEYS:
		if n.contains(k): return "hair"
	return ""

## Tint outfit slots on this instance only (per-instance override materials).
## Texture colour is multiplied by the tint, so light garments take colour best.
func apply_appearance(app: Dictionary) -> void:
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		for i in m3.mesh.get_surface_count():
			var base := m3.mesh.surface_get_material(i) as StandardMaterial3D
			if base == null:
				continue
			var slot := slot_of(base.resource_name)
			var hex: String = String(app.get(slot, "")) if slot != "" else ""
			if hex == "":
				m3.set_surface_override_material(i, null)
				continue
			var dup := base.duplicate() as StandardMaterial3D
			# Plain dyed fabric: the garment texture is often dark, and multiplying it by a
			# colour stays dark, so the colour replaces the texture; the normal map keeps the weave.
			dup.albedo_texture = null
			dup.albedo_color = Color.html(hex)
			m3.set_surface_override_material(i, dup)

func play(name: String, blend := 0.2, speed := 1.0) -> void:
	if dead:
		return
	if current != name:
		anim.play(name, blend)
		current = name
	anim.speed_scale = speed

## Locomotion picks the clip from ground speed and scales playback so feet do not slide.
func locomotion(speed: float, aiming := false) -> void:
	var suffix := ""
	if aim_mod:
		aim_mod.target_weight = 1.0 if aiming else 0.0
		aim_mod.relax_target = 1.0
	if speed < 0.15:
		play("idle" + suffix, 0.25)
	elif speed < 2.1:
		play("walk" + suffix, 0.2, speed / CLIP_SPEED.walk)
	elif speed < 4.4:
		play("jog" + suffix, 0.2, speed / CLIP_SPEED.jog)
	else:
		play("run" + suffix, 0.2, speed / CLIP_SPEED.run)

func one_shot(name: String, speed := 1.0) -> float:
	if dead or not anim.has_animation(name):
		return 0.0
	anim.play(name, 0.12)
	anim.speed_scale = speed
	current = name
	if aim_mod:
		aim_mod.relax_target = 0.0 if name == "punch" else 1.0
	return anim.get_animation(name).length / speed

func die() -> void:
	if dead:
		return
	if aim_mod:
		aim_mod.relax_target = 0.0
		aim_mod.target_weight = 0.0
	anim.play("fall", 0.15)
	anim.speed_scale = 1.3
	current = "fall"
	dead = true

## Upper-body aim pose: take the frame of the 'shoot' clip where the right hand is highest
## (arm raised, pointing), then bake it over the upper-body tracks of each locomotion clip.
func _build_aim_variants() -> void:
	if not anim.has_animation("shoot") or skel == null:
		return
	var shoot := anim.get_animation("shoot")
	var hand := skel.find_bone("RightHand")
	var shoulder := skel.find_bone("RightArm")
	if hand < 0 or shoulder < 0:
		return
	var best_t := 0.0
	var best := -INF
	anim.play("shoot")
	var steps := 30
	for k in steps:
		var t := shoot.length * k / steps
		anim.seek(t, true)
		var hp := skel.get_bone_global_pose(hand).origin
		var sp := skel.get_bone_global_pose(shoulder).origin
		var score := (hp.y - sp.y) * -1.0 + absf(hp.z - sp.z) * 2.0  # hand forward and near shoulder height
		score = -absf(hp.y - sp.y) * 2.0 + (hp - sp).length()
		if score > best:
			best = score
			best_t = t
	var pose := {}
	anim.seek(best_t, true)
	for bn in UPPER:
		var bi := skel.find_bone(bn)
		if bi >= 0:
			pose[bn] = skel.get_bone_pose_rotation(bi)
	anim.stop()
	var lib := anim.get_animation_library("")
	for base in ["idle", "walk", "jog", "run"]:
		if not anim.has_animation(base):
			continue
		var a: Animation = anim.get_animation(base).duplicate(true)
		for ti in a.get_track_count():
			if a.track_get_type(ti) != Animation.TYPE_ROTATION_3D:
				continue
			var path := String(a.track_get_path(ti))
			var bone := path.get_slice(":", 1)
			if pose.has(bone):
				for ki in a.track_get_key_count(ti):
					a.track_set_key_value(ti, ki, pose[bone])
		lib.add_animation(base + "_aim", a)
	_aim_built = true

func bone_global(name: String) -> Transform3D:
	var bi := skel.find_bone(name)
	if bi < 0:
		return global_transform
	return skel.global_transform * skel.get_bone_global_pose(bi)

func set_meshes_layer(layer_bits: int, name_filter := "") -> void:
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		if name_filter == "" or String(mi.name).to_lower().contains(name_filter):
			(mi as MeshInstance3D).layers = layer_bits
