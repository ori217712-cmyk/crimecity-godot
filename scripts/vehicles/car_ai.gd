class_name CarAI
extends Node
## NPC driver on the city grid. Keeps to the right-hand lane, stops at red/yellow lights on the
## stop line, picks a turn at each junction, brakes for anything ahead, honks when blocked.
## Police mode chases the player instead of following lanes.

var car: Car
var city: City
var lights: TrafficLights
var from_i := Vector2i.ZERO      # junction grid coords
var to_i := Vector2i.ZERO
var lane := 0                    # 0 inner, 1 outer
var cruise := 12.5               # m/s (45 km/h)
var turning := false
var turn_pts: Array[Vector3] = []
var turn_k := 0
var blocked_t := 0.0
var pursuit := false
var violations := 0
var _stopped_at_red := false
var _was_red_when_entered := false
var cops_deployed := false

func setup(p_car: Car, p_city: City, p_lights: TrafficLights, a: Vector2i, b: Vector2i) -> void:
	car = p_car; city = p_city; lights = p_lights
	from_i = a; to_i = b
	lane = randi() % 2
	cruise = randf_range(10.5, 14.0)
	car.driver_ai = self

func _jpos(g: Vector2i) -> Vector3:
	return Vector3(City.line_pos(g.x), 0, City.line_pos(g.y))

func _dir() -> Vector3:
	return (_jpos(to_i) - _jpos(from_i)).normalized()

func _lane_offset() -> float:
	return City.LANE_W * (0.5 + lane)

func _right(d: Vector3) -> Vector3:
	return Vector3(-d.z, 0, d.x)  # d x up: right-hand side of travel

func _physics_process(delta: float) -> void:
	if car == null or not is_instance_valid(car) or car.player_driving or car.driver_ai != self:
		queue_free()
		return
	if Game.paused:
		return
	if pursuit:
		_pursue(delta)
		return
	var pos := car.global_position
	var d := _dir()
	var right := _right(d)
	var target_speed := cruise
	var aim: Vector3
	if turning:
		aim = turn_pts[mini(turn_k, turn_pts.size() - 1)]
		if pos.distance_to(turn_pts[turn_k]) < 4.0:
			turn_k += 1
			if turn_k >= turn_pts.size():
				turning = false
		target_speed = 6.5
	else:
		var a := _jpos(from_i) + right * _lane_offset()
		var b := _jpos(to_i) + right * _lane_offset()
		var along := (pos - a).dot(d)
		aim = a + d * (along + 7.0 + car.linear_velocity.length() * 0.4)
		var stop_dist := (b - pos).dot(d) - (City.ROAD_W * 0.5 + 4.6)
		# Signals: red or (yellow and can still stop) -> stop at the line.
		var sig := lights.signal_index_near(_jpos(to_i))
		if sig >= 0 and stop_dist > -1.0:
			var axis := "ew" if absf(d.x) > 0.5 else "ns"
			var st := lights.state_at(sig, axis)
			var must_stop := st == 2 or (st == 1 and stop_dist > 8.0)
			if must_stop and stop_dist < 40.0:
				target_speed = minf(target_speed, maxf(0.0, (stop_dist - 0.5) * 0.55))
				if stop_dist < 1.0:
					target_speed = 0.0
					_stopped_at_red = true
			if stop_dist < 0.3 and stop_dist > -1.0 and st == 2 and not _stopped_at_red and car.linear_velocity.length() > 3.0:
				violations += 1  # logged by the self-test
		if stop_dist < 2.0 and target_speed > 0.0:
			_start_turn()
	# Obstacle ahead: cars, peds, player.
	var spd := car.linear_velocity.length()
	var look := 5.0 + spd * 1.3
	var fwd := car.global_transform.basis.z
	var space := car.get_world_3d().direct_space_state
	var origin := pos + Vector3(0, 0.8, 0) + fwd * 2.6
	var hit := false
	for off in [0.0, 0.7, -0.7]:
		var o: Vector3 = origin + car.global_transform.basis.x * off
		var q := PhysicsRayQueryParameters3D.create(o, o + fwd * look, 2 | 4 | 8, [car.get_rid()])
		var h := space.intersect_ray(q)
		if h:
			hit = true
			var dist: float = o.distance_to(h.position)
			target_speed = minf(target_speed, maxf(0.0, (dist - 3.0) * 0.6))
	if hit and spd < 0.5:
		blocked_t += delta
		if blocked_t > 4.0:
			AudioFx.horn(pos)
			blocked_t = 0.0
	else:
		blocked_t = 0.0
	_drive_to(aim, target_speed)

func _start_turn() -> void:
	var d := to_i - from_i
	var options: Array[Vector2i] = []
	for nd in [d, Vector2i(-d.y, d.x), Vector2i(d.y, -d.x)]:  # straight, left, right
		var n: Vector2i = to_i + nd
		if n.x >= 0 and n.x < City.GN and n.y >= 0 and n.y < City.GN:
			options.append(n)
	if options.is_empty():
		options.append(from_i)  # dead end (never happens on a full grid)
	var straight_bias := options[0] == to_i + d
	var next: Vector2i = options[0] if straight_bias and randf() < 0.5 else options[randi() % options.size()]
	var d0 := _dir()
	var r0 := _right(d0)
	var d1 := (_jpos(next) - _jpos(to_i)).normalized()
	var r1 := _right(d1)
	var c := _jpos(to_i)
	var hw := City.ROAD_W * 0.5
	var p0 := c - d0 * (hw + 1.0) + r0 * _lane_offset()
	var p2 := c + d1 * (hw + 2.0) + r1 * _lane_offset()
	var p1 := c + r0 * _lane_offset() + r1 * _lane_offset() if d0 != d1 else (p0 + p2) * 0.5
	if d0.dot(d1) > 0.9:
		p1 = (p0 + p2) * 0.5
	turn_pts.clear()
	for k in 5:
		var t := (k + 1) / 5.0
		turn_pts.append(p0.lerp(p1, t).lerp(p1.lerp(p2, t), t))
	turn_k = 0
	turning = true
	_stopped_at_red = false
	from_i = to_i
	to_i = next

func _drive_to(aim: Vector3, target_speed: float) -> void:
	var local := car.global_transform.affine_inverse() * aim
	var ang := atan2(local.x, local.z)
	car.steer_in = clampf(ang * 2.2, -1.0, 1.0)
	var v := car.forward_speed()
	var err := target_speed - v
	if err > 0.5:
		car.throttle = clampf(err * 0.25, 0.0, 1.0)
		car.brake_in = 0.0
	elif err < -0.8 or target_speed < 0.2:
		car.throttle = 0.0
		car.brake_in = clampf(-err * 0.3, 0.2, 1.0) if v > 0.6 else 0.0
	else:
		car.throttle = 0.0
		car.brake_in = 0.0
	car.handbrake = target_speed < 0.2 and v < 0.6

func _pursue(_delta: float) -> void:
	var p := Game.player
	if p == null:
		return
	var tgt: Vector3 = p.global_position if p.in_vehicle == null else p.in_vehicle.global_position
	var dist := car.global_position.distance_to(tgt)
	var spd := 26.0 if dist > 40.0 else clampf(dist * 0.6, 0.0, 20.0)
	if p.in_vehicle == null and dist < 14.0:
		spd = 0.0
		if not cops_deployed and car.linear_velocity.length() < 1.5:
			cops_deployed = true
			for k in 2:
				var cop := Pedestrian.new()
				car.get_parent().add_child(cop)
				cop.global_position = car.global_transform * Vector3(1.6 if k == 0 else -1.6, 0.1, 0.3)
				cop.setup([], 0, true)
				cop.reset_physics_interpolation()
	_drive_to(tgt, spd)
	if car.linear_velocity.length() < 0.5 and car.throttle > 0.5:
		blocked_t += _delta
		if blocked_t > 2.5:  # reverse out of a wall
			car.throttle = 0.0
			car.brake_in = 1.0
			car.steer_in = -car.steer_in
			if blocked_t > 4.0:
				blocked_t = 0.0
	else:
		blocked_t = 0.0

func on_crash(_body: Node) -> void:
	pass

## Driver leaves the car (carjacked): becomes a fleeing pedestrian.
func eject() -> void:
	var ped := Pedestrian.new()
	car.get_parent().add_child(ped)
	ped.global_position = car.driver_door_position()
	ped.setup([], 0, false)
	ped.hear_gunshot(car.global_position)
	queue_free()
