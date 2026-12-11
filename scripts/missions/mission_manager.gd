class_name MissionManager
extends Node3D
## Story missions, played in order. Walk into the yellow marker to start one.
## Each mission is a list of steps; a step finishes when its condition holds.
## Step kinds:
##   goto       {pos, r, text, vehicle (bool, optional), time (s, optional)}
##   in_car     {text}                      player must be driving any car
##   kill       {pos, text}                 spawns a target; done when it is dead
##   wanted_min {n, text}                   reach at least n stars
##   lose_cops  {text}                      wanted level back to 0

signal objective_changed(text: String)

var city: City
var missions: Array = []
var index := 0            # next mission to play
var active := false
var step_i := 0
var step_t := 0.0
var target: Pedestrian
var marker: Node3D        # start marker or current destination
var enabled := true       # false in free roam: no markers, no objectives
var _beam_mat: StandardMaterial3D
var _ring_mat: StandardMaterial3D

func setup(p_city: City) -> void:
	city = p_city
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.albedo_color = Color(1.0, 0.82, 0.15, 0.55)
	_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_beam_mat = _ring_mat.duplicate()
	_beam_mat.albedo_color = Color(1.0, 0.82, 0.15, 0.18)
	missions = _define()
	_show_start()

static func walk_pos(i: int, j: int, along := 0.0) -> Vector3:
	## A point on the sidewalk on the -x side of grid line i, at block row j, offset along z.
	return Vector3(City.line_pos(i) - City.ROAD_W * 0.5 - 2.0, City.KERB, (City.line_pos(j) + City.line_pos(j + 1)) * 0.5 + along)

static func road_pos(i: int, j: int, along := 0.0) -> Vector3:
	## Kerbside lane (right-hand traffic heading +z) on grid line i, block row j.
	return Vector3(City.line_pos(i) - City.LANE_W * 1.5, 0.0, (City.line_pos(j) + City.line_pos(j + 1)) * 0.5 + along)

func _define() -> Array:
	return [
		{"title": "First Wheels", "reward": 1500, "start": walk_pos(3, 2, 18.0), "steps": [
			{"kind": "in_car", "text": "Get a car. Any car."},
			{"kind": "goto", "pos": road_pos(6, 1), "r": 7.0, "vehicle": true, "text": "Drop the car at the industrial yard."},
		]},
		{"title": "Courier", "reward": 2200, "start": walk_pos(4, 4, -20.0), "steps": [
			{"kind": "goto", "pos": walk_pos(5, 3, 10.0), "r": 2.5, "text": "Pick up the package in Midtown."},
			{"kind": "goto", "pos": road_pos(2, 6), "r": 7.0, "time": 150.0, "text": "Deliver the package to the residential district."},
		]},
		{"title": "Loose Ends", "reward": 4000, "start": walk_pos(1, 3, 0.0), "steps": [
			{"kind": "kill", "pos": walk_pos(2, 1, -12.0) + Vector3(-20, 0, 0), "text": "Take out the informant in the park."},
			{"kind": "lose_cops", "text": "Lose the cops."},
		]},
		{"title": "Heat Check", "reward": 3000, "start": walk_pos(7, 5, 0.0), "steps": [
			{"kind": "wanted_min", "n": 2, "text": "Get a 2 star wanted level."},
			{"kind": "lose_cops", "text": "Lose the cops."},
		]},
		{"title": "Night Shift", "reward": 6000, "start": walk_pos(5, 6, 12.0), "steps": [
			{"kind": "in_car", "text": "Find a fast car."},
			{"kind": "goto", "pos": road_pos(1, 0), "r": 7.0, "vehicle": true, "time": 120.0, "text": "Race across town to the north-west corner."},
			{"kind": "goto", "pos": road_pos(8, 7), "r": 7.0, "vehicle": true, "time": 140.0, "text": "Now the south-east corner. Do not stop."},
		]},
	]

# ---------------------------------------------------------------- markers
func _make_marker(pos: Vector3, r: float) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	n.global_position = pos
	var ring := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r; cm.bottom_radius = r; cm.height = 1.0
	cm.cap_top = false; cm.cap_bottom = false
	ring.mesh = cm
	ring.material_override = _ring_mat
	ring.position.y = 0.5
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(ring)
	var beam := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.35; bm.bottom_radius = 0.35; bm.height = 60.0
	beam.mesh = bm
	beam.material_override = _beam_mat
	beam.position.y = 30.0
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(beam)
	return n

func _clear_marker() -> void:
	if marker and is_instance_valid(marker):
		marker.queue_free()
	marker = null

## Free roam turns the story off; an active mission is abandoned without penalty.
func set_enabled(on: bool) -> void:
	enabled = on
	if not on:
		if active:
			active = false
			if target and is_instance_valid(target):
				target.queue_free()
			target = null
		_clear_marker()
		objective_changed.emit("")
	else:
		_show_start()

## Story mode from the New Game screen: begin the next mission where the player stands.
func start_now() -> void:
	if enabled and not active and index < missions.size():
		_begin()

func _show_start() -> void:
	_clear_marker()
	if not enabled:
		objective_changed.emit("")
		return
	if index >= missions.size():
		objective_changed.emit("")
		return
	marker = _make_marker(missions[index].start, 1.4)
	objective_changed.emit("Mission available: %s (yellow marker)" % missions[index].title)

# ---------------------------------------------------------------- flow
func _player_pos() -> Vector3:
	var p: Node3D = Game.player
	if p.in_vehicle:
		return p.in_vehicle.global_position
	return p.global_position

func _process(delta: float) -> void:
	if not enabled or Game.paused or Game.player == null or (Game.player as Player).dead:
		return
	var pp := _player_pos()
	if not active:
		if index < missions.size() and Game.player.in_vehicle == null and _flat_dist(pp, missions[index].start) < 1.6 and Game.wanted == 0:
			_begin()
		return
	var step: Dictionary = missions[index].steps[step_i]
	step_t += delta
	if step.has("time"):
		var left: float = float(step.time) - step_t
		objective_changed.emit("%s  %d s" % [step.text, ceili(maxf(left, 0.0))])
		if left <= 0.0:
			_fail("Out of time.")
			return
	match step.kind:
		"goto":
			var ok: bool = _flat_dist(pp, step.pos) < float(step.r)
			if step.get("vehicle", false) and Game.player.in_vehicle == null:
				ok = false
			if ok:
				_next_step()
		"in_car":
			if Game.player.in_vehicle != null:
				_next_step()
			else:
				_mark_nearest_car(pp)
		"kill":
			if target == null or not is_instance_valid(target) or target.state == Pedestrian.S.DEAD:
				target = null
				_next_step()
		"wanted_min":
			if Game.wanted >= step.n:
				_next_step()
		"lose_cops":
			if Game.wanted == 0:
				_next_step()

## Keep a marker floating over the closest empty car, so "get a car" always has a target.
func _mark_nearest_car(pp: Vector3) -> void:
	var best: Car = null
	var bd := 60.0
	for c in get_tree().get_nodes_in_group("cars"):
		var car := c as Car
		if car.is_police or car.driver_ai != null:
			continue
		var d := car.global_position.distance_to(pp)
		if d < bd:
			bd = d; best = car
	if best == null:
		return
	if marker == null or not is_instance_valid(marker) or marker.get_parent() != best:
		_clear_marker()
		marker = _make_marker(best.global_position, 2.6)
		marker.reparent(best)
		marker.position = Vector3(0, 0, 0)

func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func _begin() -> void:
	active = true
	step_i = -1
	Game.message("MISSION: " + missions[index].title)
	_next_step()

func _next_step() -> void:
	_clear_marker()
	step_i += 1
	step_t = 0.0
	var m: Dictionary = missions[index]
	if step_i >= m.steps.size():
		_complete()
		return
	var step: Dictionary = m.steps[step_i]
	objective_changed.emit(step.text)
	match step.kind:
		"goto":
			marker = _make_marker(step.pos, step.r * 0.6)
		"kill":
			target = Pedestrian.new()
			target.set_meta("mission", true)
			add_child(target)
			target.global_position = step.pos + Vector3(0, 0.1, 0)
			target.setup([step.pos], 0, false)
			target.state = Pedestrian.S.IDLE
			target.reset_physics_interpolation()
			marker = _make_marker(step.pos, 0.8)
			marker.reparent(target)

func _complete() -> void:
	var m: Dictionary = missions[index]
	Game.add_money(m.reward)
	Game.message("MISSION PASSED  +$%d" % m.reward)
	active = false
	index += 1
	Game.mission_index = index
	_show_start()

func _fail(reason: String) -> void:
	Game.message("MISSION FAILED  " + reason)
	active = false
	if target and is_instance_valid(target):
		target.queue_free()
	target = null
	_show_start()

## Debug helper for the test harness: list of [title, start] for the current mission.
func current_start() -> Vector3:
	return missions[mini(index, missions.size() - 1)].start
