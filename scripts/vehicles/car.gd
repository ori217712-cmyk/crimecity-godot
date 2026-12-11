class_name Car
extends VehicleBody3D
## Drivable car: Godot VehicleBody3D (ray-cast suspension per wheel), engine/brake/steer model,
## handbrake drift, lights, damage (smoke, broken lights), engine audio. Driven by the player or by CarAI.

const SPECS := {
	"sedan": {"mass": 1450.0, "engine": 5200.0, "top": 52.0, "wheel_r": 0.36, "axles": [-1.42, 1.40], "track": 0.80, "large": false, "body": Vector3(1.85, 0.75, 4.6), "cabin": Vector3(1.5, 0.55, 2.2)},
	"police": {"mass": 1550.0, "engine": 6200.0, "top": 58.0, "wheel_r": 0.36, "axles": [-1.42, 1.40], "track": 0.80, "large": false, "body": Vector3(1.85, 0.75, 4.6), "cabin": Vector3(1.5, 0.55, 2.2)},
	"suv": {"mass": 2050.0, "engine": 6400.0, "top": 47.0, "wheel_r": 0.40, "axles": [-1.48, 1.45], "track": 0.84, "large": true, "body": Vector3(1.95, 0.95, 4.75), "cabin": Vector3(1.6, 0.7, 3.0)},
}
const PAINTS := [Color(0.55, 0.04, 0.03), Color(0.05, 0.07, 0.12), Color(0.75, 0.75, 0.78), Color(0.08, 0.08, 0.08),
	Color(0.12, 0.25, 0.5), Color(0.9, 0.9, 0.88), Color(0.3, 0.32, 0.3), Color(0.55, 0.4, 0.15), Color(0.15, 0.3, 0.2)]

var kind := "sedan"
var spec: Dictionary
var is_police := false
var is_large := false
var player_driving := false
var driver_ai: Node = null        # CarAI when an NPC drives
var throttle := 0.0
var brake_in := 0.0
var steer_in := 0.0
var handbrake := false
var health := 100.0
var headlights_on := false
var wheels: Array[VehicleWheel3D] = []
var paint_mat: StandardMaterial3D
var glass_mat: StandardMaterial3D
var head_mat: StandardMaterial3D
var tail_mat: StandardMaterial3D
var bar_red: StandardMaterial3D
var bar_blue: StandardMaterial3D
var head_lights: Array[SpotLight3D] = []
var smoke: GPUParticles3D
var engine_audio: EngineAudio
var siren_on := false
var _siren_t := 0.0
var _steer := 0.0
var _last_v := Vector3.ZERO
var lights_broken := false

func setup(p_kind: String, paint := Color(-1, 0, 0)) -> void:
	kind = p_kind
	spec = SPECS[kind]
	is_police = kind == "police"
	is_large = spec.large
	mass = spec.mass
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.35, 0.05)
	collision_layer = 8
	collision_mask = 1 | 2 | 4 | 8
	contact_monitor = true
	max_contacts_reported = 4
	continuous_cd = true
	can_sleep = true
	angular_damp = 0.6
	add_to_group("cars")
	_build_visual(paint)
	_build_collision()
	_build_wheels()
	_build_lights()
	_build_smoke()
	engine_audio = EngineAudio.new()
	add_child(engine_audio)
	body_entered.connect(_on_body_entered)
	# Cars are the biggest draw-call source (about 250 with parked ones): drop them past street distance.
	var far := 190.0 * (0.4 if City.LOWCOST else 1.0)
	for gi in find_children("*", "GeometryInstance3D", true, false):
		var g := gi as GeometryInstance3D
		g.visibility_range_end = far
		g.visibility_range_end_margin = 10.0
		if not (g is GPUParticles3D):
			g.lod_bias = 0.5

func _build_visual(paint: Color) -> void:
	var file := "suv" if kind == "suv" else ("police" if kind == "police" else "sedan")
	var scene: PackedScene = load("res://assets/vehicles/%s_body.glb" % file)
	var model := scene.instantiate()
	model.name = "Model"
	add_child(model)
	if paint.r < 0:
		paint = Color(0.92, 0.92, 0.94) if is_police else PAINTS[randi() % PAINTS.size()]
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for s in m.mesh.get_surface_count():
			var mat := m.mesh.surface_get_material(s) as StandardMaterial3D
			if mat == null:
				continue
			var nm := String(mat.resource_name)
			var dup := mat.duplicate() as StandardMaterial3D
			match nm:
				"Paint":
					dup.albedo_color = paint
					dup.metallic = 0.55
					dup.roughness = 0.25
					dup.clearcoat_enabled = true
					dup.clearcoat = 1.0
					dup.clearcoat_roughness = 0.08
					paint_mat = dup
				"Glass":
					dup.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					dup.albedo_color = Color(0.03, 0.04, 0.05, 0.5)
					glass_mat = dup
					dup.metallic = 0.4
					dup.roughness = 0.03
				"Headlight":
					dup.emission_enabled = true
					dup.emission_energy_multiplier = 0.3
					head_mat = dup
				"Taillight":
					dup.emission_enabled = true
					dup.emission_energy_multiplier = 0.4
					tail_mat = dup
				"Interior":
					dup.albedo_color = Color(0.07, 0.07, 0.075)
					dup.roughness = 0.8
					dup.metallic = 0.0
				"LightRed":
					bar_red = dup
				"LightBlue":
					bar_blue = dup
			m.set_surface_override_material(s, dup)
	if is_police and paint_mat:
		paint_mat.albedo_color = Color(0.06, 0.07, 0.1)

func _build_collision() -> void:
	var b: Vector3 = spec.body
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = b
	cs.shape = box
	cs.position = Vector3(0, 0.32 + b.y * 0.5, 0)
	add_child(cs)
	var c: Vector3 = spec.cabin
	var cs2 := CollisionShape3D.new()
	var box2 := BoxShape3D.new()
	box2.size = c
	cs2.shape = box2
	cs2.position = Vector3(0, 0.32 + b.y + c.y * 0.5, -0.1)
	add_child(cs2)

func _build_wheels() -> void:
	var wscene: PackedScene = load("res://assets/vehicles/%s_wheel.glb" % ("suv" if kind == "suv" else "sedan"))
	var r: float = spec.wheel_r
	var axles: Array = spec.axles
	# Blender -Y (front) becomes Godot +Z; front axle is the negative Blender Y value.
	for k in 4:
		var front := k < 2
		var left := k % 2 == 0
		var w := VehicleWheel3D.new()
		w.position = Vector3(spec.track * (1.0 if left else -1.0), r + 0.02, -axles[0] if front else -axles[1])
		w.wheel_radius = r
		w.wheel_rest_length = 0.16
		w.suspension_travel = 0.22
		w.suspension_stiffness = 42.0 if not is_large else 38.0
		w.suspension_max_force = mass * 9.8 * 1.6
		w.damping_compression = 0.9
		w.damping_relaxation = 1.4
		w.wheel_friction_slip = 2.6
		w.wheel_roll_influence = 0.12
		w.use_as_steering = front
		w.use_as_traction = not front or is_large
		add_child(w)
		var vis := wscene.instantiate()
		if not left:
			(vis as Node3D).rotation.y = PI
		w.add_child(vis)
		wheels.append(w)

func _build_lights() -> void:
	for side in [-0.62, 0.62]:
		var sl := SpotLight3D.new()
		sl.position = Vector3(side, 0.7, 2.45 if not is_large else 2.5)
		sl.rotation = Vector3(-0.09, PI, 0)
		sl.spot_range = 45.0
		sl.spot_angle = 26.0
		sl.light_energy = 0.0
		sl.light_color = Color(1, 0.95, 0.85)
		sl.shadow_enabled = false
		sl.distance_fade_enabled = true
		sl.distance_fade_begin = 90.0
		add_child(sl)
		head_lights.append(sl)

func _build_smoke() -> void:
	smoke = GPUParticles3D.new()
	smoke.amount = 40
	smoke.lifetime = 2.2
	smoke.emitting = false
	smoke.position = Vector3(0, 1.0, 1.7)
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 25.0
	pm.initial_velocity_min = 0.8
	pm.initial_velocity_max = 1.6
	pm.gravity = Vector3(0, 0.6, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.6
	pm.color = Color(0.25, 0.25, 0.25, 0.55)
	smoke.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(1.2, 1.2)
	var sm := StandardMaterial3D.new()
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm.vertex_color_use_as_albedo = true
	sm.albedo_texture = _soft_dot()
	q.material = sm
	smoke.draw_pass_1 = q
	add_child(smoke)

static func _soft_dot() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	return t

func driver_door_position() -> Vector3:
	return global_transform * Vector3(1.55, 0.1, 0.25)

func driver_eye_local() -> Vector3:
	return Vector3(0.4, 1.25 if not is_large else 1.48, -0.3)

## First-person driving: near-clear glass from inside so the road reads through the windscreen.
func set_interior_view(on: bool) -> void:
	if glass_mat:
		glass_mat.albedo_color.a = 0.1 if on else 0.5

func forward_speed() -> float:
	return linear_velocity.dot(global_transform.basis.z)

var _entered_frame := -100

func set_player_driver(on: bool) -> void:
	player_driving = on
	if on:
		_entered_frame = Engine.get_physics_frames()
		driver_ai = null
		sleeping = false
	else:
		throttle = 0.0; brake_in = 0.0; steer_in = 0.0
		handbrake = true

func eject_driver() -> void:
	if driver_ai and driver_ai.has_method("eject"):
		driver_ai.eject()
	driver_ai = null

var _auto_lights_state := -1   # last automatic decision: 0 off, 1 on

func _auto_headlights() -> void:
	## Lights follow dusk and dawn for any occupied car. The player can still toggle with L in between.
	if driver_ai == null and not player_driving:
		return
	var w = Game.world
	if w == null or w.get("day_night") == null:
		return
	var want := 1 if float(w.day_night.night) > 0.35 else 0
	if want != _auto_lights_state:
		_auto_lights_state = want
		set_headlights(want == 1)

func _physics_process(delta: float) -> void:
	if Engine.get_physics_frames() % 30 == 0:
		_auto_headlights()
	if player_driving and not Game.paused:
		_player_input()
	var v := absf(forward_speed())
	# Speed-sensitive steering: full lock at walking pace, ~25% at top speed.
	var max_steer := lerpf(0.6, 0.14, clampf(v / 40.0, 0.0, 1.0))
	_steer = move_toward(_steer, steer_in * max_steer, delta * 2.6)
	steering = _steer
	var top: float = spec.top
	var fwd := forward_speed()
	var ef := 0.0
	var bf := 0.0
	if throttle > 0.0:
		if fwd < -1.0:
			bf = 40.0
		else:
			ef = throttle * float(spec.engine) * clampf(1.0 - fwd / top, 0.0, 1.0)
	if brake_in > 0.0:
		if fwd > 1.0:
			bf = 45.0 * brake_in
		else:
			ef = -brake_in * float(spec.engine) * 0.5 * clampf(1.0 + fwd / 12.0, 0.0, 1.0)
	if throttle == 0.0 and brake_in == 0.0:
		bf = 2.0  # engine braking
	engine_force = ef
	brake = bf
	for k in 4:
		var w := wheels[k]
		if k >= 2:
			w.wheel_friction_slip = 1.15 if handbrake else 2.6
			w.brake = 60.0 if handbrake else bf
		if health < 25.0 and k == 0:
			w.wheel_friction_slip = 2.0  # bent wheel
	# Aerodynamic drag
	apply_central_force(-linear_velocity * linear_velocity.length() * 0.42)
	brake_lights(brake_in > 0.0 or handbrake)
	engine_audio.update(v / top, throttle, player_driving or v > 1.0)
	if siren_on:
		_siren_t += delta
		var ph := fmod(_siren_t, 0.5) < 0.25
		if bar_red: bar_red.emission_energy_multiplier = 8.0 if ph else 0.3
		if bar_blue: bar_blue.emission_energy_multiplier = 0.3 if ph else 8.0
	_last_v = linear_velocity

func _player_input() -> void:
	throttle = Input.get_action_strength("move_forward")
	brake_in = Input.get_action_strength("move_back")
	steer_in = Input.get_action_strength("move_left") - Input.get_action_strength("move_right")
	handbrake = Input.is_action_pressed("handbrake")
	if Input.is_action_just_pressed("headlights"):
		set_headlights(not headlights_on)
	if Input.is_action_just_pressed("horn"):
		AudioFx.horn(global_position)
	# The F press that put the player in this car must not also take them out (same frame).
	if Input.is_action_just_pressed("interact") and Game.player and Game.player.in_vehicle == self \
			and Engine.get_physics_frames() > _entered_frame + 2 and not Game.place_prompt_active():
		if absf(forward_speed()) < 4.0:
			Game.player.exit_vehicle()

func set_headlights(on: bool) -> void:
	headlights_on = on and not lights_broken
	for l in head_lights:
		l.light_energy = 6.0 if headlights_on else 0.0
	if head_mat:
		head_mat.emission_energy_multiplier = 5.0 if headlights_on else 0.3
	if tail_mat and not lights_broken:
		tail_mat.emission_energy_multiplier = 1.5 if headlights_on else 0.4

func brake_lights(on: bool) -> void:
	if tail_mat and not lights_broken:
		tail_mat.emission_energy_multiplier = 6.0 if on else (1.5 if headlights_on else 0.4)

## Crash damage = impulse from mass and change in velocity.
func _on_body_entered(body: Node) -> void:
	var dv := (_last_v - linear_velocity).length()
	if dv < 3.0:
		return
	var dmg := dv * dv * 0.08 * (mass / 1500.0)
	take_damage(dmg, global_position, null)
	AudioFx.impact(global_position, clampf(dv / 20.0, 0.2, 1.0))
	if body is Pedestrian and dv > 0.0:
		(body as Pedestrian).take_damage(dv * 12.0, global_position, self if player_driving else null)
		if player_driving:
			Game.report_crime("run_over_ped", global_position)
	if body is Car and (body as Car).is_police and player_driving:
		Game.report_crime("ram_cop", global_position)
	if driver_ai and driver_ai.has_method("on_crash"):
		driver_ai.on_crash(body)

func repair() -> void:
	health = 100.0
	smoke.emitting = false
	lights_broken = false
	if paint_mat:
		paint_mat.roughness = 0.25
		paint_mat.albedo_color = Color.from_hsv(randf(), randf_range(0.2, 0.8), randf_range(0.15, 0.8))

func take_damage(amount: float, _from: Vector3, attacker = null) -> void:
	health = maxf(0.0, health - amount)
	if health < 45.0 and not smoke.emitting:
		smoke.emitting = true
	if health < 60.0 and not lights_broken and randf() < 0.5:
		lights_broken = true
		set_headlights(false)
		if head_mat: head_mat.emission_energy_multiplier = 0.0
	if paint_mat:
		paint_mat.roughness = lerpf(0.25, 0.7, 1.0 - health / 100.0)  # scuffed paint
	if attacker is Player and is_police:
		Game.report_crime("shoot_cop", global_position)
