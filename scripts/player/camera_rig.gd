class_name CameraRig
extends Node3D
## Third- and first-person camera for on-foot and driving.
## Rules: follow the physics-interpolated transform (no stutter), exponential smoothing with a fixed
## rate (frame-rate independent), collision via SpringArm3D, no shake, no motion blur.

enum Mode { FOOT_3P, FOOT_1P, CAR_3P, CAR_1P }

var mode := Mode.FOOT_3P
var yaw := 0.0
var pitch := -0.15
var cam: Camera3D
var arm: SpringArm3D
var pivot: Node3D
var player: Player
var car: Car
var _last_mouse := 0.0
var _follow := Vector3.ZERO
var _fov := 70.0
var _arm_len := 3.4
var _car_yaw := 0.0
var _was_inside := false

func _ready() -> void:
	top_level = true
	pivot = Node3D.new()
	add_child(pivot)
	arm = SpringArm3D.new()
	arm.collision_mask = 1
	arm.margin = 0.25
	var sph := SphereShape3D.new()
	sph.radius = 0.25
	arm.shape = sph
	pivot.add_child(arm)
	cam = Camera3D.new()
	cam.near = 0.05
	cam.far = 3000.0
	cam.current = true
	arm.add_child(cam)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func follow_player(p: Player) -> void:
	player = p
	if car and is_instance_valid(car):
		car.set_interior_view(false)
	car = null
	arm.clear_excluded_objects()
	arm.add_excluded_object(p.get_rid())
	mode = Mode.FOOT_1P if mode == Mode.CAR_1P else Mode.FOOT_3P
	yaw = p.rotation.y
	_follow = p.global_position
	_set_head_visible(true)

func follow_car(c: Car) -> void:
	car = c
	arm.clear_excluded_objects()
	arm.add_excluded_object(c.get_rid())
	mode = Mode.CAR_1P if mode == Mode.FOOT_1P else Mode.CAR_3P
	_was_inside = not (mode == Mode.CAR_1P)  # force a refresh on the next frame
	yaw = c.rotation.y + PI
	_car_yaw = yaw
	_follow = c.global_position

func _unhandled_input(event: InputEvent) -> void:
	if Game.paused:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var s: float = Settings.get_v("mouse_sensitivity") * 0.01
		yaw -= event.relative.x * s
		var inv := -1.0 if Settings.get_v("invert_y") else 1.0
		pitch = clampf(pitch - event.relative.y * s * inv, -1.25, 0.9)
		_last_mouse = 0.0
	if event.is_action_pressed("camera_toggle"):
		match mode:
			Mode.FOOT_3P: mode = Mode.FOOT_1P
			Mode.FOOT_1P: mode = Mode.FOOT_3P
			Mode.CAR_3P: mode = Mode.CAR_1P
			Mode.CAR_1P: mode = Mode.CAR_3P
		_set_head_visible(mode != Mode.FOOT_1P)

func _set_head_visible(v: bool) -> void:
	if player == null:
		return
	# First person: hide hair/eyebrows/eyes so they never clip the lens; the body stays visible.
	for f in ["hair", "short", "long", "bob", "braid", "ponytail", "afro", "eyebrow", "low-poly"]:
		for mi in player.visual.model.find_children("*", "MeshInstance3D", true, false):
			if String(mi.name).to_lower().contains(f):
				(mi as MeshInstance3D).visible = v

func _process(delta: float) -> void:
	_last_mouse += delta
	var base_fov: float = Settings.get_v("fov")
	match mode:
		Mode.FOOT_3P, Mode.FOOT_1P:
			if player == null:
				return
			var target := player.get_global_transform_interpolated().origin
			var aiming := player.aiming
			if mode == Mode.FOOT_3P:
				_follow = _follow.lerp(target, 1.0 - exp(-18.0 * delta))
				pivot.global_position = _follow + Vector3(0, 1.6, 0)
				var want_len := 1.6 if aiming else float(Settings.get_v("cam_distance"))
				_arm_len = lerpf(_arm_len, want_len, 1.0 - exp(-10.0 * delta))
				arm.spring_length = _arm_len
				var side := 0.55 if aiming else 0.35
				arm.position = Vector3(side, 0.05, 0).rotated(Vector3.UP, 0)
				_fov = lerpf(_fov, base_fov - (15.0 if aiming else 0.0), 1.0 - exp(-10.0 * delta))
			else:
				var head := player.visual.bone_global("Head").origin
				pivot.global_position = head + Vector3(0, 0.06, 0) + Vector3(0, 0, -0.14).rotated(Vector3.UP, yaw)
				arm.spring_length = 0.0
				arm.position = Vector3.ZERO
				_fov = lerpf(_fov, base_fov - (20.0 if aiming else 0.0), 1.0 - exp(-10.0 * delta))
			pivot.rotation = Vector3(pitch, yaw, 0)
		Mode.CAR_3P:
			if car == null:
				return
			var xf := car.get_global_transform_interpolated()
			var target := xf.origin
			_follow = target  # lock to the car: smoothing happens on the orbit angle only
			var fwd := xf.basis.z
			var car_yaw := atan2(fwd.x, fwd.z) + PI
			var spd := car.linear_velocity.length()
			# Auto-centre behind the car after 1.2 s without mouse input, faster at speed.
			if _last_mouse > 1.2 and spd > 2.0 and Settings.get_v("car_cam_autocenter"):
				yaw = lerp_angle(yaw, car_yaw, 1.0 - exp(-(1.5 + spd * 0.06) * delta))
				pitch = lerpf(pitch, -0.18, 1.0 - exp(-2.0 * delta))
			pivot.global_position = target + Vector3(0, 1.5, 0)
			pivot.rotation = Vector3(pitch, yaw, 0)
			arm.position = Vector3.ZERO
			arm.spring_length = float(Settings.get_v("car_cam_distance")) + (1.3 if car.is_large else 0.0)
			# FOV widens with time spent fast, not with instantaneous speed.
			var fast := clampf((spd - 18.0) / 25.0, 0.0, 1.0)
			_fov = lerpf(_fov, base_fov + 10.0 * fast, 1.0 - exp(-1.2 * delta))
		Mode.CAR_1P:
			if car == null:
				return
			var xf := car.get_global_transform_interpolated()
			pivot.global_position = xf * car.driver_eye_local()
			var car_yaw := atan2(xf.basis.z.x, xf.basis.z.z) + PI
			if _last_mouse > 1.0:
				yaw = lerp_angle(yaw, car_yaw, 1.0 - exp(-4.0 * delta))
				pitch = lerpf(pitch, -0.08, 1.0 - exp(-4.0 * delta))
			pivot.rotation = Vector3(pitch, yaw, 0)
			arm.spring_length = 0.0
			arm.position = Vector3.ZERO
			_fov = lerpf(_fov, base_fov + 5.0, 1.0 - exp(-4.0 * delta))
	cam.fov = _fov
	if car and is_instance_valid(car):
		var inside := mode == Mode.CAR_1P
		if inside != _was_inside:
			_was_inside = inside
			car.set_interior_view(inside)

## Ray from the screen centre. Returns {position, normal, collider} or {}.
func aim_ray(dist: float, exclude: Array) -> Dictionary:
	var from := cam.global_position
	var to := from - cam.global_transform.basis.z * dist
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 4 | 8, exclude)
	q.collide_with_areas = false
	return get_world_3d().direct_space_state.intersect_ray(q)
