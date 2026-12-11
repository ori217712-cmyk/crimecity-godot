class_name Pedestrian
extends CharacterBody3D
## Sidewalk pedestrian / police officer. Walks loops around blocks, flees from gunfire,
## dies with a fall animation. Officers draw a pistol and shoot at a wanted player.

enum S { WALK, FLEE, DEAD, ATTACK, IDLE }

const PED_MODELS := ["ped_01", "ped_02", "ped_03", "ped_04", "ped_05", "ped_06", "ped_07", "ped_08", "ped_09", "ped_10", "ped_11", "ped_12"]

var visual: HumanVisual
var state := S.WALK
var health := 100.0
var path: Array = []
var path_i := 0
var speed := 1.3
var flee_from := Vector3.ZERO
var flee_t := 0.0
var dead_t := 0.0
var is_cop := false
var shoot_cd := 1.0
var gun: Node3D
var _stuck_t := 0.0
var _last_pos := Vector3.ZERO

func setup(p_path: Array, start_i: int, cop := false) -> void:
	is_cop = cop
	path = p_path
	path_i = start_i
	collision_layer = 4
	collision_mask = 1 | 2 | 4 | 8
	floor_snap_length = 0.4
	add_to_group("peds")
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 1.75
	cs.shape = cap
	cs.position.y = 0.875
	add_child(cs)
	visual = HumanVisual.new()
	add_child(visual)
	var model: String = "police_m" if cop else PED_MODELS[randi() % PED_MODELS.size()]
	visual.load_model("res://assets/characters/%s.glb" % model)
	speed = randf_range(1.1, 1.5)
	if cop:
		state = S.ATTACK
		_attach_gun()

func _attach_gun() -> void:
	var att := BoneAttachment3D.new()
	att.bone_name = "RightHand"
	visual.skel.add_child(att)
	gun = Node3D.new()
	att.add_child(gun)
	var mi := MeshInstance3D.new()
	mi.mesh = PropLib.mesh("service_pistol")
	mi.rotation_degrees = Vector3(0, 90, 0)   # barrel (+X in the model) -> -Z
	mi.position = Vector3(0, -0.02, -0.06)
	gun.add_child(mi)

func _physics_process(delta: float) -> void:
	if Game.paused:
		return
	match state:
		S.DEAD:
			dead_t += delta
			velocity = Vector3(0, velocity.y - 18.0 * delta, 0)
			move_and_slide()
			if dead_t > 45.0:
				queue_free()
			return
		S.WALK:
			_walk(delta)
		S.FLEE:
			_flee(delta)
		S.ATTACK:
			_attack(delta)
		S.IDLE:
			velocity.x = 0; velocity.z = 0
			visual.locomotion(0)
	if not is_on_floor():
		velocity.y -= 18.0 * delta
	else:
		velocity.y = -0.5
	move_and_slide()

func _face(dir: Vector3, delta: float) -> void:
	if dir.length() > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-8.0 * delta))

func _walk(delta: float) -> void:
	if path.is_empty():
		return
	var target: Vector3 = path[path_i]
	var to := target - global_position
	to.y = 0
	if to.length() < 0.8:
		path_i = (path_i + 1) % path.size()
		if randf() < 0.08:
			state = S.IDLE
			get_tree().create_timer(randf_range(2.0, 6.0)).timeout.connect(func(): if state == S.IDLE: state = S.WALK)
		return
	var dir := to.normalized()
	# Keep personal space: steer around anyone directly ahead.
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1, 0), global_position + Vector3(0, 1, 0) + dir * 1.6, 2 | 4, [get_rid()])
	if not space.intersect_ray(q).is_empty():
		dir = (dir + Vector3(-dir.z, 0, dir.x) * 0.9).normalized()
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	_face(dir, delta)
	visual.locomotion(speed)

func _flee(delta: float) -> void:
	flee_t -= delta
	var away := global_position - flee_from
	away.y = 0
	var dir := away.normalized() if away.length() > 0.1 else Vector3.FORWARD
	# Avoid running into walls: if blocked, slide along.
	_stuck_t = _stuck_t + delta if global_position.distance_to(_last_pos) < 0.02 else 0.0
	_last_pos = global_position
	if _stuck_t > 0.5:
		dir = Vector3(-dir.z, 0, dir.x)
	velocity.x = dir.x * 4.6
	velocity.z = dir.z * 4.6
	_face(dir, delta)
	visual.locomotion(4.6)
	if flee_t <= 0.0:
		state = S.WALK
		path_i = _nearest_index()

func _nearest_index() -> int:
	var best := 0
	var bd := INF
	for k in path.size():
		var d := global_position.distance_to(path[k])
		if d < bd:
			bd = d
			best = k
	return best

func _attack(delta: float) -> void:
	var p := Game.player
	if p == null or Game.wanted == 0:
		state = S.WALK if not path.is_empty() else S.IDLE
		return
	var target: Vector3 = p.global_position if p.in_vehicle == null else p.in_vehicle.global_position
	var to := target - global_position
	to.y = 0
	var dist := to.length()
	var dir := to / maxf(dist, 0.01)
	_face(dir, delta)
	var aim := ((target + Vector3(0, 1.1, 0)) - (global_position + Vector3(0, 1.45, 0))).normalized()
	if visual.aim_mod:
		visual.aim_mod.aim_dir = aim
	if gun:
		var gdir := aim if dist <= 14.0 else (dir * 0.5 + Vector3.DOWN).normalized()
		gun.global_basis = Basis.looking_at(gdir, Vector3.UP)
	if dist > 14.0:
		velocity.x = dir.x * 4.2
		velocity.z = dir.z * 4.2
		visual.locomotion(4.2, false)
	else:
		velocity.x = 0; velocity.z = 0
		visual.locomotion(0.0, true)
		shoot_cd -= delta
		if shoot_cd <= 0.0 and dist < 45.0:
			shoot_cd = randf_range(0.6, 1.3)
			_shoot_at(target + Vector3(0, 1.2, 0))

func _shoot_at(target: Vector3) -> void:
	var from := global_position + Vector3(0, 1.45, 0)
	var spread := Vector3(randf_range(-1, 1), randf_range(-0.6, 0.6), randf_range(-1, 1)) * 0.9
	var to := from + ((target + spread) - from).normalized() * 60.0
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 2 | 4 | 8, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	AudioFx.gunshot(from)
	if hit:
		var c = hit.collider
		if c is Player or (c is Car and (c as Car).player_driving):
			c.take_damage(9.0, from, self)
		elif not (c is Pedestrian):
			Combat._spark(hit.position, hit.normal)

func hear_gunshot(from: Vector3) -> void:
	if state == S.DEAD or is_cop:
		return
	if global_position.distance_to(from) < 60.0:
		state = S.FLEE
		flee_from = from
		flee_t = randf_range(6.0, 10.0)

func take_damage(amount: float, from: Vector3, attacker = null) -> void:
	if state == S.DEAD:
		return
	health -= amount
	if health <= 0.0:
		state = S.DEAD
		visual.die()
		collision_layer = 0
		collision_mask = 1
		if attacker is Player or (attacker is Car and (attacker as Car).player_driving):
			Game.report_crime("kill_cop" if is_cop else "kill_ped", global_position)
			if randf() < 0.6 and not is_cop:
				MoneyPickup.drop(get_parent(), global_position, randi_range(20, 180))
		for other in get_tree().get_nodes_in_group("peds"):
			(other as Pedestrian).hear_gunshot(global_position)
	else:
		if not is_cop:
			state = S.FLEE
			flee_from = from
			flee_t = 10.0
