class_name Player
extends CharacterBody3D
## On-foot player: camera-relative movement, sprint, jump, melee, pistol, entering vehicles.

signal health_changed(hp: float, armor: float)
signal weapon_changed(name: String, ammo: int, clip: int)

const WALK := 1.6
const JOG := 3.4
const SPRINT := 6.2
const ACCEL := 14.0
const TURN_RATE := 10.0
const GRAVITY := 18.0
const JUMP_V := 5.2

var visual: HumanVisual
var cam_rig: CameraRig
var health := 100.0
var armor := 50.0
var in_vehicle: Car = null
var weapons := ["fists", "pistol"]
var weapon_idx := 0
var ammo := {"pistol": 84}
var clip := {"pistol": 12}
var busy := 0.0          # time left in a one-shot animation
var shoot_cd := 0.0
var aiming := false
var walk_toggle := false
var dead := false
var gun: Node3D
var muzzle_light: OmniLight3D

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 4 | 8
	floor_snap_length = 0.4
	floor_max_angle = deg_to_rad(50)
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.75
	cs.shape = cap
	cs.position.y = 0.875
	add_child(cs)
	visual = HumanVisual.new()
	add_child(visual)
	var model_name: String = Game.appearance.get("model", "player")
	if not ResourceLoader.exists("res://assets/characters/%s.glb" % model_name):
		model_name = "player"
	visual.load_model("res://assets/characters/%s.glb" % model_name)
	visual.apply_appearance(Game.appearance)
	_attach_gun()
	Game.player = self

func _attach_gun() -> void:
	var att := BoneAttachment3D.new()
	att.bone_name = "RightHand"
	visual.skel.add_child(att)
	gun = Node3D.new()
	att.add_child(gun)
	var mi := MeshInstance3D.new()
	mi.mesh = PropLib.mesh("service_pistol")
	# The pistol model lies along its local X; turn it to point along the hand's forward axis.
	# Model barrel is +X, grip at the rear. Barrel -> -Z so the gun node can be aimed with looking_at.
	mi.rotation_degrees = Vector3(0, 90, 0)
	mi.position = Vector3(0, -0.02, -0.06)
	gun.add_child(mi)
	muzzle_light = OmniLight3D.new()
	muzzle_light.light_color = Color(1, 0.7, 0.3)
	muzzle_light.omni_range = 6.0
	muzzle_light.light_energy = 0.0
	muzzle_light.position = Vector3(0, 0.04, -0.24)
	gun.add_child(muzzle_light)
	gun.visible = false

func current_weapon() -> String:
	return weapons[weapon_idx]

func _physics_process(delta: float) -> void:
	if in_vehicle or dead or Game.paused:
		return
	busy = maxf(0.0, busy - delta)
	shoot_cd = maxf(0.0, shoot_cd - delta)
	muzzle_light.light_energy = maxf(0.0, muzzle_light.light_energy - delta * 60.0)
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	aiming = Input.is_action_pressed("aim") and current_weapon() == "pistol"
	var yaw := cam_rig.yaw
	var wish := Vector3(input.x, 0, input.y).rotated(Vector3.UP, yaw)
	var target_speed := JOG
	if Input.is_action_pressed("sprint") and not aiming:
		target_speed = SPRINT
	if aiming or Input.is_action_pressed("crouch"):
		target_speed = WALK
	if busy > 0.0 and visual.current == "punch":
		target_speed = 0.0
	var hv := Vector3(velocity.x, 0, velocity.z)
	hv = hv.move_toward(wish * target_speed, ACCEL * delta)
	velocity.x = hv.x
	velocity.z = hv.z
	if is_on_floor():
		velocity.y = -0.5
		if Input.is_action_just_pressed("jump") and busy <= 0.0:
			velocity.y = JUMP_V
			busy = 0.35
			visual.one_shot("jump", 1.6)
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()
	# Facing: movement direction, or the camera when aiming.
	var face_dir := Vector3.ZERO
	if aiming:
		face_dir = Vector3(0, 0, -1).rotated(Vector3.UP, yaw)
	elif hv.length() > 0.3:
		face_dir = hv.normalized()
	if face_dir != Vector3.ZERO:
		var target_yaw := atan2(-face_dir.x, -face_dir.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-TURN_RATE * delta))
	gun.visible = current_weapon() == "pistol"
	if gun.visible:
		# The hand bone roll varies by clip, so orient the gun from the aim instead of the hand.
		var aim_dir := Vector3(0, 0, -1).rotated(Vector3.RIGHT, cam_rig.pitch).rotated(Vector3.UP, yaw)
		visual.aim_mod.aim_dir = aim_dir
		var fwd := -global_transform.basis.z
		var gdir := aim_dir if aiming else (fwd * 0.5 + Vector3.DOWN).normalized()
		gun.global_basis = Basis.looking_at(gdir, Vector3.UP if absf(gdir.y) < 0.95 else fwd)
	if busy <= 0.0:
		var ground := Vector3(velocity.x, 0, velocity.z).length()
		visual.locomotion(ground if is_on_floor() else 0.0, aiming)
	_combat()
	if Input.is_action_just_pressed("weapon_next"):
		weapon_idx = (weapon_idx + 1) % weapons.size()
		_emit_weapon()
	if Input.is_action_just_pressed("reload"):
		_reload()
	if Input.is_action_just_pressed("interact") and Engine.get_physics_frames() > _exited_frame + 2 and not Game.place_prompt_active():
		_try_enter_vehicle()

func _emit_weapon() -> void:
	var w := current_weapon()
	weapon_changed.emit(w, ammo.get(w, 0), clip.get(w, 0))

func _reload() -> void:
	var need: int = 12 - clip.pistol
	var take: int = mini(need, ammo.pistol)
	clip.pistol += take
	ammo.pistol -= take
	_emit_weapon()

func _combat() -> void:
	if not Input.is_action_just_pressed("attack") and not (Input.is_action_pressed("attack") and current_weapon() == "pistol" and aiming):
		return
	if current_weapon() == "fists":
		if busy > 0.0:
			return
		busy = visual.one_shot("punch", 1.4) * 0.6
		await get_tree().create_timer(0.35).timeout
		_melee_hit()
	elif aiming and shoot_cd <= 0.0:
		if clip.pistol <= 0:
			_reload()
			return
		shoot_cd = 0.28
		clip.pistol -= 1
		_emit_weapon()
		muzzle_light.light_energy = 6.0
		AudioFx.gunshot(global_position)
		var hit := cam_rig.aim_ray(260.0, [get_rid()])
		Game.report_crime("shots_fired", global_position)
		if hit:
			Combat.apply_hit(hit, 34.0, self)

func _melee_hit() -> void:
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.6
	q.shape = sph
	q.transform = Transform3D(Basis(), global_position + Vector3(0, 1.2, 0) - global_transform.basis.z * 0.8)
	q.collision_mask = 4
	q.exclude = [get_rid()]
	for r in space.intersect_shape(q, 4):
		var c = r.collider
		if c.has_method("take_damage"):
			c.take_damage(25.0, global_position, self)
			Game.report_crime("assault", global_position)

func take_damage(amount: float, _from: Vector3, _attacker = null) -> void:
	if dead:
		return
	var absorbed := minf(armor, amount * 0.7)
	armor -= absorbed
	health -= amount - absorbed
	health_changed.emit(health, armor)
	if health <= 0.0:
		dead = true
		visual.die()
		Game.player_died.emit()

func _try_enter_vehicle() -> void:
	var best: Car = null
	var best_d := 3.5
	for c in get_tree().get_nodes_in_group("cars"):
		var car := c as Car
		var d := car.driver_door_position().distance_to(global_position)
		if d < best_d:
			best_d = d
			best = car
	if best:
		enter_vehicle(best)

func enter_vehicle(car: Car) -> void:
	if car.driver_ai:
		car.eject_driver()
		if car.is_police:
			Game.report_crime("robbery", global_position)
	in_vehicle = car
	visible = false
	for c in get_children():
		if c is CollisionShape3D:
			(c as CollisionShape3D).disabled = true
	process_mode = Node.PROCESS_MODE_DISABLED
	car.set_player_driver(true)
	cam_rig.follow_car(car)
	if Settings.get_v("show_hints"):
		Game.message("Press %s to exit" % Game.binding_text("interact").split(" / ")[0])

var _exited_frame := -100

func exit_vehicle() -> void:
	_exited_frame = Engine.get_physics_frames()
	var car := in_vehicle
	if car == null:
		return
	var spot := car.driver_door_position()
	# Find a free spot beside the car, falling back to the roof.
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new(); cap.radius = 0.3; cap.height = 1.75
	q.shape = cap
	q.collision_mask = 1 | 8
	var left := car.global_transform.basis.x
	for p in [spot, spot + left * 1.0, car.global_position - left * 2.4, car.global_position + Vector3(0, 1.8, 0)]:
		q.transform = Transform3D(Basis(), p + Vector3(0, 0.95, 0))
		if space.intersect_shape(q, 1).is_empty():
			spot = p
			break
	global_position = spot + Vector3(0, 0.05, 0)
	rotation.y = car.rotation.y
	velocity = Vector3.ZERO
	process_mode = Node.PROCESS_MODE_INHERIT
	for c in get_children():
		if c is CollisionShape3D:
			(c as CollisionShape3D).disabled = false
	visible = true
	in_vehicle = null
	car.set_player_driver(false)
	cam_rig.follow_player(self)
	reset_physics_interpolation()
