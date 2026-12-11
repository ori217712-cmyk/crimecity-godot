class_name NpcManager
extends Node3D
## Spawns and recycles pedestrians and traffic around the player, and police by wanted level.
## Only simulates within SIM_RADIUS; anything further is removed.

const SIM_RADIUS := 170.0
var city: City
var lights: TrafficLights
var max_peds := 26
var max_cars := 16
var _t := 0.0

func setup(p_city: City, p_lights: TrafficLights) -> void:
	city = p_city; lights = p_lights

func _physics_process(delta: float) -> void:
	if Game.paused or Game.player == null:
		return
	_t += delta
	if _t < 0.5:
		return
	_t = 0.0
	max_peds = int(round(26.0 * float(Settings.get_v("ped_density"))))
	max_cars = int(round(16.0 * float(Settings.get_v("traffic_density"))))
	var pp: Vector3 = Game.player.global_position
	if Game.player.in_vehicle:
		pp = Game.player.in_vehicle.global_position
	var peds := get_tree().get_nodes_in_group("peds")
	for p in peds:
		if not p.has_meta("mission") and (p as Node3D).global_position.distance_to(pp) > SIM_RADIUS + 30.0:
			p.queue_free()
	if peds.size() < max_peds + 1:
		_spawn_ped(pp)
	var ai_cars := 0
	var police := 0
	for c in get_tree().get_nodes_in_group("cars"):
		var car := c as Car
		var far := car.global_position.distance_to(pp) > SIM_RADIUS + 60.0
		if car.player_driving:
			continue
		if far and (car.driver_ai != null or car.health <= 0.0):
			car.queue_free()
			continue
		if car.driver_ai is CarAI:
			if (car.driver_ai as CarAI).pursuit:
				police += 1
			else:
				ai_cars += 1
	if ai_cars < max_cars:
		_spawn_car(pp, false)
	var want_police: int = [0, 1, 2, 3, 4, 5][Game.wanted]
	if police < want_police:
		_spawn_car(pp, true)
	if Game.wanted == 0:
		for c in get_tree().get_nodes_in_group("cars"):
			var car := c as Car
			if car.driver_ai is CarAI and (car.driver_ai as CarAI).pursuit:
				car.siren_on = false
				(car.driver_ai as CarAI).pursuit = false
				_assign_lane(car.driver_ai as CarAI, car.global_position)

func _spawn_ped(pp: Vector3) -> void:
	# Pick a sidewalk loop near the player, spawn at a corner out of immediate sight distance.
	var candidates := []
	for path in city.ped_paths:
		var c: Vector3 = (path[0] + path[2]) * 0.5
		var d := c.distance_to(pp)
		if d < SIM_RADIUS and d > 25.0:
			candidates.append(path)
	if candidates.is_empty():
		return
	var path: Array = candidates[randi() % candidates.size()]
	var i := randi() % path.size()
	var ped := Pedestrian.new()
	add_child(ped)
	var a: Vector3 = path[i]
	var b: Vector3 = path[(i + 1) % path.size()]
	ped.global_position = a.lerp(b, randf()) + Vector3(0, 0.05, 0)
	ped.setup(path, (i + 1) % path.size(), false)
	ped.reset_physics_interpolation()

func _spawn_car(pp: Vector3, police: bool) -> void:
	var gi := randi_range(0, City.GN - 1)
	var gj := randi_range(0, City.GN - 1)
	var a := Vector2i(gi, gj)
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var d: Vector2i = dirs[randi() % 4]
	var b := a + d
	if b.x < 0 or b.y < 0 or b.x >= City.GN or b.y >= City.GN:
		return
	var pa := Vector3(City.line_pos(a.x), 0, City.line_pos(a.y))
	var pb := Vector3(City.line_pos(b.x), 0, City.line_pos(b.y))
	var mid := pa.lerp(pb, randf_range(0.3, 0.7))
	var dist := mid.distance_to(pp)
	if dist > SIM_RADIUS or dist < (60.0 if police else 45.0):
		return
	var dir := (pb - pa).normalized()
	var right := Vector3(-dir.z, 0, dir.x)
	var lane := randi() % 2
	var pos := mid + right * City.LANE_W * (0.5 + lane) + Vector3(0, 0.4, 0)
	# Do not spawn inside another car.
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var bs := BoxShape3D.new(); bs.size = Vector3(2.5, 2, 6)
	q.shape = bs
	q.transform = Transform3D(Basis(), pos + Vector3(0, 1, 0))
	q.collision_mask = 2 | 4 | 8
	if not space.intersect_shape(q, 1).is_empty():
		return
	var car := Car.new()
	var kinds := ["sedan", "sedan", "sedan", "suv"]
	car.setup("police" if police else kinds[randi() % kinds.size()])
	add_child(car)
	car.global_transform = Transform3D(Basis.looking_at(-dir, Vector3.UP), pos)
	car.reset_physics_interpolation()
	car.linear_velocity = dir * 8.0
	var ai := CarAI.new()
	car.add_child(ai)
	ai.setup(car, city, lights, a, b)
	ai.lane = lane
	if police:
		ai.pursuit = true
		car.siren_on = true
		car.set_headlights(true)
	elif Game.world and Game.world.day_night.night > 0.4:
		car.set_headlights(true)

func _assign_lane(ai: CarAI, pos: Vector3) -> void:
	var gi := clampi(int(round((pos.x + City.HALF) / City.BLOCK)), 0, City.GN - 1)
	var gj := clampi(int(round((pos.z + City.HALF) / City.BLOCK)), 0, City.GN - 1)
	ai.from_i = Vector2i(gi, gj)
	ai.to_i = Vector2i(gi + 1 if gi + 1 < City.GN else gi - 1, gj)
